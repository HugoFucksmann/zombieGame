"""
make_human_math_raycast_v2.py

Uso:
  blender --background --python make_human_math_raycast_v2.py -- \
      <ref.glb> <target.glb> <out.glb> [--smooth N] [--zones basic|full] [--design-height H]

Cambios principales respecto a v1 (ver README en el chat):
  * Todas las constantes de proporcion escalan con S = altura_real / DESIGN_HEIGHT.
  * Centro de cada anillo refinado con sondas (centroide iterado) en vez de "by * 0.5".
  * Cada anillo se guarda como (centro, direcciones, radios). Los radios se suavizan con
    Taubin (lambda|mu) sobre la grilla anillos x segmentos: sin encogimiento, sin romper
    planos de anillo ni la correspondencia de indices L/R.
  * Hombros: busqueda de caras O(valence) y fila del hombro calculada, sin codigo muerto.
  * Pesos: aislamiento L/R antes Y despues del smooth (en v1 el smooth re-filtraba pesos
    a traves de la entrepierna), y fallback analitico (distancia a capsula) para vertices
    que el heat-diffusion deje sin peso.
  * Normales/smooth directo en bmesh (menos cambios de modo).
  * Zonas de color por coordenadas normalizadas (camisa, pelo, botas ademas de shorts).
  * Reportes de diagnostico: topologia, rayos fallidos, alineacion de aros vs joints, pesos.
"""
import argparse
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# ----------------------------------------------------------------------------
# Diseno (unidades de la altura de diseno; se multiplican por S en runtime)
# ----------------------------------------------------------------------------
DESIGN_HEIGHT = 1.75
SHOULDER_Z = 1.385
TORSO_Z = [
    0.90, 0.95, 1.00, 1.05, 1.11, 1.18, 1.25, 1.32, 1.38, 1.43,
    1.47, 1.51, 1.55, 1.58, 1.61, 1.64, 1.67, 1.70, 1.725,
]
N_TORSO = 20
LEG_Z = [0.82, 0.74, 0.63, 0.52, 0.48, 0.44, 0.34, 0.23, 0.13, 0.09, 0.04]
ARM_X = [0.22, 0.27, 0.34, 0.41, 0.44, 0.47, 0.54, 0.61, 0.66, 0.69, 0.75, 0.82]
N_LIMB = 12
CROTCH_Z = 0.835
MEDIAL_CLEARANCE = 0.018

PALETTE_SKIN, PALETTE_BROW, PALETTE_EYES, PALETTE_SHORTS = 0, 1, 2, 3
PALETTE_HAIR, PALETTE_SHIRT, PALETTE_BOOTS, PALETTE_ACCENT = 4, 5, 6, 7


# ----------------------------------------------------------------------------
# Paleta / UV
# ----------------------------------------------------------------------------
def make_palette_image():
    img = bpy.data.images.new("human_math_palette", width=8, height=2, alpha=False)
    swatches = [
        (0.76, 0.57, 0.45, 1.0),  # 0: Human Skin
        (0.56, 0.39, 0.30, 1.0),  # 1: Brow / Subtle Shadow
        (0.09, 0.08, 0.09, 1.0),  # 2: Eyes
        (0.13, 0.14, 0.17, 1.0),  # 3: Tactical Shorts
        (0.16, 0.12, 0.10, 1.0),  # 4: Hair Dark
        (0.24, 0.28, 0.33, 1.0),  # 5: Shirt Muted
        (0.10, 0.09, 0.09, 1.0),  # 6: Boots
        (0.68, 0.20, 0.18, 1.0),  # 7: Accent
    ] * 2
    flat = []
    for c in swatches:
        flat.extend(c)
    img.pixels = flat
    img.pack()
    return img


def swatch_uv(idx):
    return ((idx + 0.5) / 8.0, 0.25)


def zone_swatch(c, S, full=True):
    """Swatch segun la posicion del centro de la cara en coords normalizadas (c/S).
    Frente del personaje = -Y. Todo en unidades de diseno: ajusta aqui los cortes."""
    x, y, z = abs(c.x) / S, c.y / S, c.z / S
    if 0.78 < z < 1.05 and x < 0.24:
        return PALETTE_SHORTS
    if not full:
        return PALETTE_SKIN
    if z < 0.10:
        return PALETTE_BOOTS
    if 1.05 <= z <= 1.47 and x < 0.46:
        return PALETTE_SHIRT
    if z >= 1.66 and (y > -0.04 or z >= 1.70):
        return PALETTE_HAIR
    return PALETTE_SKIN


# ----------------------------------------------------------------------------
# Geometria base
# ----------------------------------------------------------------------------
def get_meshes_bbox(meshes):
    min_v = Vector((float("inf"), float("inf"), float("inf")))
    max_v = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in meshes:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def align_pose_bone_world_dir(arm_obj, bone_name, target_dir):
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    bpy.context.view_layer.update()
    mat_world = arm_obj.matrix_world @ pb.matrix
    cur_dir = (mat_world.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    tgt_dir = target_dir.normalized()
    rot_world = cur_dir.rotation_difference(tgt_dir).to_matrix()
    new_world_3x3 = rot_world @ mat_world.to_3x3()
    new_local_3x3 = arm_obj.matrix_world.to_3x3().inverted() @ new_world_3x3
    pb_mat = pb.matrix.copy()
    new_mat = new_local_3x3.to_4x4()
    new_mat.translation = pb_mat.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def build_bvh_from_filtered_mesh(src_obj, keep_fn):
    bm = bmesh.new()
    bm.from_mesh(src_obj.data)
    bm.verts.ensure_lookup_table()
    to_del = [f for f in bm.faces if not keep_fn(f.calc_center_median())]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    return bvh


# ----------------------------------------------------------------------------
# Matematica de anillos: centro, radios, suavizado
# ----------------------------------------------------------------------------
def refine_center(bvh, origin, u, v, max_d, iters=2, n_probe=24):
    """Centroide iterado de la seccion: lanza n_probe rayos outside-in en el plano (u, v),
    mueve el origen a la media de los impactos y repite. La componente axial no cambia
    porque los rayos son perpendiculares al eje."""
    o = origin.copy()
    dirs = []
    for k in range(n_probe):
        a = 2.0 * math.pi * k / n_probe
        dirs.append(u * math.cos(a) + v * math.sin(a))
    for _ in range(iters):
        pts = []
        for d in dirs:
            hit = bvh.ray_cast(o + d * max_d, -d, max_d)[0]
            if hit is not None:
                pts.append(hit)
        if len(pts) < n_probe // 2:
            break
        acc = Vector((0.0, 0.0, 0.0))
        for p in pts:
            acc = acc + p
        o = acc / len(pts)
    return o


def cast_radii(bvh, origin, dirs, max_d, fallback_r):
    """Radio de la superficie exterior a lo largo de cada direccion. Devuelve (radios, fallos)."""
    radii, misses = [], 0
    for d in dirs:
        hit = bvh.ray_cast(origin + d * max_d, -d, max_d)[0]
        if hit is None:
            hit = bvh.ray_cast(origin, d, max_d * 0.64)[0]
        if hit is None:
            radii.append(fallback_r)
            misses += 1
        else:
            radii.append((hit - origin).dot(d))
    return radii, misses


def taubin_radii(R, iters=2, lam=0.5, mu=-0.53, floor=1e-4):
    """Suavizado Taubin (paso lambda positivo + paso mu negativo) sobre el campo de radios
    R[anillo][segmento]. Circular en segmentos; primer y ultimo anillo fijos.
    Al actuar sobre radios (no posiciones) los anillos siguen siendo planares y cada
    vertice conserva su direccion -> los indices L/R y el puenteo no se alteran."""
    n_r, n_s = len(R), len(R[0])

    def step(src, k):
        out = [row[:] for row in src]
        for r in range(1, n_r - 1):
            for i in range(n_s):
                nb = [src[r][(i - 1) % n_s], src[r][(i + 1) % n_s], src[r - 1][i], src[r + 1][i]]
                avg = sum(nb) / 4.0
                out[r][i] = max(floor, src[r][i] + k * (avg - src[r][i]))
        return out

    cur = [row[:] for row in R]
    for _ in range(iters):
        cur = step(cur, lam)
        cur = step(cur, mu)
    return cur


def sample_bone_chain_xy(bones_pts, z):
    pts = sorted(bones_pts, key=lambda p: p.z)
    if z <= pts[0].z:
        return pts[0].x, pts[0].y
    if z >= pts[-1].z:
        return pts[-1].x, pts[-1].y
    for i in range(len(pts) - 1):
        p0, p1 = pts[i], pts[i + 1]
        if p0.z <= z <= p1.z:
            t = (z - p0.z) / max(1e-5, p1.z - p0.z)
            return p0.x + (p1.x - p0.x) * t, p0.y + (p1.y - p0.y) * t
    return 0.0, 0.0


def add_quad_tube(bm, rings_pts, cap_start=True, cap_end=True):
    n_seg = len(rings_pts[0])
    ring_verts = [[bm.verts.new(p) for p in pts] for pts in rings_pts]

    for r_idx in range(len(ring_verts) - 1):
        r0, r1 = ring_verts[r_idx], ring_verts[r_idx + 1]
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            except ValueError:
                pass

    if cap_start:
        c0 = sum((v.co for v in ring_verts[0]), Vector((0, 0, 0))) / n_seg
        vc0 = bm.verts.new(c0)
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((ring_verts[0][j], ring_verts[0][i], vc0))
            except ValueError:
                pass

    if cap_end:
        c1 = sum((v.co for v in ring_verts[-1]), Vector((0, 0, 0))) / n_seg
        vc1 = bm.verts.new(c1)
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((ring_verts[-1][i], ring_verts[-1][j], vc1))
            except ValueError:
                pass
    return ring_verts


def find_face_by_verts(vert_a, quad_set):
    for f in vert_a.link_faces:
        if len(f.verts) == len(quad_set) and set(f.verts) == quad_set:
            return f
    return None


def open_shoulder_socket(bm, torso_verts, n_torso, cols, r_bot):
    """Borra el parche 4x2 de quads y devuelve el loop de 12 vertices del socket."""
    r_top = r_bot + 2
    c_end = (cols[-1] + 1) % n_torso
    to_del = []
    for r_i in (r_bot, r_bot + 1):
        for c_i in cols:
            c_next = (c_i + 1) % n_torso
            quad = {torso_verts[r_i][c_i], torso_verts[r_i][c_next],
                    torso_verts[r_i + 1][c_next], torso_verts[r_i + 1][c_i]}
            f = find_face_by_verts(torso_verts[r_i][c_i], quad)
            if f is not None:
                to_del.append(f)
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    return [
        torso_verts[r_top][c_end],
        torso_verts[r_top][cols[3]],
        torso_verts[r_top][cols[2]],
        torso_verts[r_top][cols[1]],
        torso_verts[r_top][cols[0]],
        torso_verts[r_bot + 1][cols[0]],
        torso_verts[r_bot][cols[0]],
        torso_verts[r_bot][cols[1]],
        torso_verts[r_bot][cols[2]],
        torso_verts[r_bot][cols[3]],
        torso_verts[r_bot][c_end],
        torso_verts[r_bot + 1][c_end],
    ]


# ----------------------------------------------------------------------------
# Pesos: aislamiento L/R, fallback analitico, reportes
# ----------------------------------------------------------------------------
def point_seg_dist(p, a, b):
    ab = b - a
    t = (p - a).dot(ab) / max(ab.length_squared, 1e-12)
    t = min(1.0, max(0.0, t))
    return (p - (a + ab * t)).length


def isolate_leg_weights(obj, S):
    left = [obj.vertex_groups.get(n) for n in ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"]]
    right = [obj.vertex_groups.get(n) for n in ["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]]
    eps = 0.005 * S
    for v in obj.data.vertices:
        if v.co.z < 0.90 * S:
            if v.co.x < -eps:
                for vg in left:
                    if vg:
                        vg.remove([v.index])
            elif v.co.x > eps:
                for vg in right:
                    if vg:
                        vg.remove([v.index])


def fallback_weights(obj, arm_obj, S):
    """Vertices sin peso (heat-diffusion fallo) -> hueso mas cercano (distancia a segmento),
    respetando el lado: Left* solo en x >= -eps, Right* solo en x <= +eps."""
    eps = 0.005 * S
    mw = arm_obj.matrix_world
    segs = []
    for b in arm_obj.data.bones:
        if b.use_deform:
            segs.append((b.name, mw @ b.head_local, mw @ b.tail_local))
    fixed = 0
    for v in obj.data.vertices:
        if sum(g.weight for g in v.groups) > 1e-4:
            continue
        best, best_d = None, 1e9
        for name, a, b in segs:
            if name.startswith("Left") and v.co.x < -eps:
                continue
            if name.startswith("Right") and v.co.x > eps:
                continue
            d = point_seg_dist(v.co, a, b)
            if d < best_d:
                best, best_d = name, d
        if best is not None:
            vg = obj.vertex_groups.get(best) or obj.vertex_groups.new(name=best)
            vg.add([v.index], 1.0, "REPLACE")
            fixed += 1
    return fixed


def report_weights(obj, S):
    unweighted = over4 = leaks = 0
    eps = 0.01 * S
    names = {g.index: g.name for g in obj.vertex_groups}
    for v in obj.data.vertices:
        gs = [g for g in v.groups if g.weight > 1e-4]
        if not gs:
            unweighted += 1
        if len(gs) > 4:
            over4 += 1
        for g in gs:
            n = names.get(g.group, "")
            if (n.startswith("Left") and v.co.x < -eps) or (n.startswith("Right") and v.co.x > eps):
                leaks += 1
                break
    print(f"[weights] sin peso: {unweighted} | >4 influencias: {over4} | fuga L/R: {leaks}")


def report_topology(bm):
    open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    tris = sum(1 for f in bm.faces if len(f.verts) == 3)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-9)
    print(f"[topology] verts={len(bm.verts)} faces={len(bm.faces)} tris={tris} "
          f"aristas abiertas/no-manifold={open_edges} caras degeneradas={degenerate}")


def report_joint_alignment(bone_head, S):
    """Compara donde estan los aros de articulacion con los huesos (warning si > 2 cm*S)."""
    tol = 0.02 * S
    checks = [
        ("rodilla", bone_head("LeftLowerLeg").z, [z * S for z in LEG_Z]),
        ("tobillo", bone_head("LeftFoot").z, [z * S for z in LEG_Z]),
    ]
    ua, la, hand = bone_head("LeftUpperArm"), bone_head("LeftLowerArm"), bone_head("LeftHand")
    if ua.length > 1e-6 and la.length > 1e-6:
        elbow_x = abs(ua.x) + (la - ua).length
        wrist_x = elbow_x + (hand - la).length
        checks.append(("codo (pose T)", elbow_x, [x * S for x in ARM_X]))
        checks.append(("muneca (pose T)", wrist_x, [x * S for x in ARM_X]))
    for name, target, levels in checks:
        d = min(abs(target - l) for l in levels)
        flag = "OK " if d <= tol else "WARN"
        print(f"[joints] {flag} {name}: aro mas cercano a {d * 100:.1f} cm")


# ----------------------------------------------------------------------------
# Build
# ----------------------------------------------------------------------------
def build_math_human(ref_glb, target_glb, out_glb, smooth_iters=2, full_zones=True,
                     design_height=DESIGN_HEIGHT):
    ref_glb, target_glb, out_glb = (os.path.abspath(p) for p in (ref_glb, target_glb, out_glb))
    for label, path in (("ref", ref_glb), ("target", target_glb)):
        if not os.path.isfile(path):
            raise SystemExit(f"[error] No existe el archivo {label}: {path}\n"
                             f"        (las rutas relativas se resuelven desde: {os.getcwd()})")
    os.makedirs(os.path.dirname(out_glb), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Esqueleto de referencia
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm_obj is None:
        raise SystemExit("ref.glb no contiene Armature")
    ref_body = bpy.data.objects.get("Body") or next(
        (o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"), None)
    if ref_body is None:
        raise SystemExit("ref.glb no contiene un mesh 'Body' (o equivalente) para medir la altura")
    ref_min, ref_max = get_meshes_bbox([ref_body])
    ref_height = ref_max.z - ref_min.z
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # 2. Mesh objetivo: limpiar, soldar, simetrizar
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=target_glb)
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    src_obj = next(o for o in new_objs if o.type == "MESH")

    bpy.ops.object.select_all(action="DESELECT")
    src_obj.select_set(True)
    bpy.context.view_layer.objects.active = src_obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new_objs:
        if o != src_obj and o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)

    t_min, t_max = get_meshes_bbox([src_obj])
    t_height = t_max.z - t_min.z
    cx = (t_min.x + t_max.x) * 0.5
    cy = (t_min.y + t_max.y) * 0.5
    src_obj.location = Vector((-cx, -cy, -t_min.z))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.mesh.symmetrize(direction="NEGATIVE_X")
    bpy.ops.object.mode_set(mode="OBJECT")

    # Factor de escala de TODAS las proporciones de diseno
    S = t_height / design_height
    print(f"[scale] altura objetivo={t_height:.4f} m, S={S:.4f}")
    max_d = 0.55 * S

    # Esqueleto a la altura del objetivo
    ratio = t_height / ref_height if ref_height > 0.001 else 1.0
    if abs(ratio - 1.0) > 0.002:
        arm_obj.scale = (ratio, ratio, ratio)
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    def bone_head(name):
        b = arm_obj.data.bones.get(name)
        return (arm_obj.matrix_world @ b.head_local) if b else Vector((0, 0, 0))

    spine_chain = [bone_head(n) for n in ("Hips", "Spine", "Chest", "Neck", "Head")]
    leg_l_chain = [bone_head(n) for n in ("LeftUpperLeg", "LeftLowerLeg", "LeftFoot")]
    leg_r_chain = [bone_head(n) for n in ("RightUpperLeg", "RightLowerLeg", "RightFoot")]
    report_joint_alignment(bone_head, S)

    # BVH por region (todas las constantes escaladas)
    bvh_torso_head = build_bvh_from_filtered_mesh(
        src_obj, lambda c: (c.z >= 0.88 * S and (abs(c.x) <= 0.215 * S or c.z >= 1.47 * S)))
    bvh_arm_l = build_bvh_from_filtered_mesh(src_obj, lambda c: (c.z >= 1.20 * S and c.x >= 0.16 * S))
    bvh_arm_r = build_bvh_from_filtered_mesh(src_obj, lambda c: (c.z >= 1.20 * S and c.x <= -0.16 * S))
    bvh_leg_l = build_bvh_from_filtered_mesh(src_obj, lambda c: (c.z <= 0.92 * S and c.x >= 0.020 * S))
    bvh_leg_r = build_bvh_from_filtered_mesh(src_obj, lambda c: (c.z <= 0.92 * S and c.x <= -0.020 * S))

    bm = bmesh.new()
    total_misses = 0
    X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

    # A. Torso + cuello + cabeza (20 segmentos: i=0 +X, i=5 +Y atras, i=10 -X, i=15 -Y frente)
    torso_dirs = [Vector((math.cos(2 * math.pi * i / N_TORSO), math.sin(2 * math.pi * i / N_TORSO), 0.0))
                  for i in range(N_TORSO)]
    torso_z = [z * S for z in TORSO_Z]
    centers, R = [], []
    for z in torso_z:
        _, by = sample_bone_chain_xy(spine_chain, z)
        guess = Vector((0.0, by * 0.5, z))
        o = refine_center(bvh_torso_head, guess, X, Y, max_d)
        o.x = 0.0  # mantener simetria exacta
        radii, miss = cast_radii(bvh_torso_head, o, torso_dirs, max_d, 0.11 * S)
        total_misses += miss
        centers.append(o)
        R.append(radii)
    R = taubin_radii(R, iters=smooth_iters)
    torso_rings = [[centers[r] + torso_dirs[i] * R[r][i] for i in range(N_TORSO)] for r in range(len(torso_z))]
    torso_verts = add_quad_tube(bm, torso_rings, cap_start=False, cap_end=True)

    # B. Bifurcacion pelvis -> piernas
    pelvis_ring = torso_verts[0]
    p_back, p_front = pelvis_ring[5].co, pelvis_ring[15].co
    v_crotch = bm.verts.new(Vector((0.0, (p_back.y + p_front.y) * 0.5, CROTCH_Z * S)))
    left_top_loop = [pelvis_ring[i] for i in [0, 1, 2, 3, 4, 5]] + [v_crotch] + [pelvis_ring[i] for i in [15, 16, 17, 18, 19]]
    right_top_loop = [pelvis_ring[i] for i in [10, 11, 12, 13, 14, 15]] + [v_crotch] + [pelvis_ring[i] for i in [5, 6, 7, 8, 9]]

    lim = MEDIAL_CLEARANCE * S
    for sign, bvh_leg, leg_chain, top_loop in [
        (1.0, bvh_leg_l, leg_l_chain, left_top_loop),
        (-1.0, bvh_leg_r, leg_r_chain, right_top_loop),
    ]:
        dirs = []
        for i in range(N_LIMB):
            ang = (2.0 * math.pi * i) / N_LIMB if sign > 0 else (math.pi - (2.0 * math.pi * i) / N_LIMB)
            dirs.append(Vector((math.cos(ang), math.sin(ang), 0.0)))
        centers, R = [], []
        for zd in LEG_Z:
            z = zd * S
            bx, by = sample_bone_chain_xy(leg_chain, z)
            # Sin refine_center: la cara medial esta abierta en este BVH y sesgaria el centroide.
            o = Vector((bx, by * 0.5, z))
            radii, miss = cast_radii(bvh_leg, o, dirs, max_d, 0.06 * S)
            total_misses += miss
            centers.append(o)
            R.append(radii)
        R = taubin_radii(R, iters=smooth_iters)
        leg_rings = []
        for r in range(len(LEG_Z)):
            pts = []
            for i in range(N_LIMB):
                pt = centers[r] + dirs[i] * R[r][i]
                if sign > 0 and pt.x < lim:
                    pt.x = lim
                elif sign < 0 and pt.x > -lim:
                    pt.x = -lim
                pts.append(pt)
            leg_rings.append(pts)

        leg_verts = add_quad_tube(bm, leg_rings, cap_start=False, cap_end=True)
        first = leg_verts[0]
        for i in range(N_LIMB):
            j = (i + 1) % N_LIMB
            try:
                if sign > 0:
                    bm.faces.new((top_loop[j], top_loop[i], first[i], first[j]))
                else:
                    bm.faces.new((top_loop[i], top_loop[j], first[j], first[i]))
            except ValueError:
                pass

    # C. Bifurcacion hombro -> brazos. Fila central del socket = fila mas cercana al hombro.
    k = min(range(len(torso_z)), key=lambda r: abs(torso_z[r] - SHOULDER_Z * S))
    r_bot = max(0, min(k - 1, len(torso_z) - 3))
    left_loop = open_shoulder_socket(bm, torso_verts, N_TORSO, [18, 19, 0, 1], r_bot)
    right_loop = open_shoulder_socket(bm, torso_verts, N_TORSO, [8, 9, 10, 11], r_bot)

    for sign, bvh_arm, sh_loop in [(1.0, bvh_arm_l, left_loop), (-1.0, bvh_arm_r, right_loop)]:
        sh_center = sum((v.co for v in sh_loop), Vector((0, 0, 0))) / len(sh_loop)
        dirs = []
        for v in sh_loop:
            ang = math.atan2(v.co.z - sh_center.z, v.co.y - sh_center.y)
            dirs.append(Vector((0.0, math.cos(ang), math.sin(ang))))

        centers, R = [], []
        for ax in ARM_X:
            x = sign * ax * S
            z_c = (SHOULDER_Z - (ax - 0.16) * 0.075) * S
            y_c = (0.045 - max(0.0, ax - 0.55) * 0.12) * S
            o = refine_center(bvh_arm, Vector((x, y_c, z_c)), Y, Z, max_d)
            o.x = x
            radii, miss = cast_radii(bvh_arm, o, dirs, max_d, 0.045 * S)
            total_misses += miss
            centers.append(o)
            R.append(radii)
        R = taubin_radii(R, iters=smooth_iters)
        arm_rings = [[centers[r] + dirs[i] * R[r][i] for i in range(N_LIMB)] for r in range(len(ARM_X))]
        arm_verts = add_quad_tube(bm, arm_rings, cap_start=False, cap_end=True)

        first = arm_verts[0]
        for i in range(N_LIMB):
            j = (i + 1) % N_LIMB
            try:
                bm.faces.new((sh_loop[i], sh_loop[j], first[j], first[i]))
            except ValueError:
                pass

    bpy.data.objects.remove(src_obj, do_unlink=True)

    print(f"[raycast] rayos sin impacto (usaron radio de reserva): {total_misses}")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.smooth = True
    report_topology(bm)

    new_mesh = bpy.data.meshes.new("HumanMath")
    bm.to_mesh(new_mesh)
    bm.free()

    math_obj = bpy.data.objects.new("HumanMath", new_mesh)
    bpy.context.scene.collection.objects.link(math_obj)

    # Material + UV por zonas
    human_img = make_palette_image()
    mat = bpy.data.materials.new(name="HumanMathPalette")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.84
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = human_img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])
    new_mesh.materials.append(mat)
    uv_layer = new_mesh.uv_layers.new(name="UVMap").data
    for poly in new_mesh.polygons:
        u, v = swatch_uv(zone_swatch(poly.center, S, full_zones))
        for li in poly.loop_indices:
            uv_layer[li].uv = (u, v)

    # Rig: T-pose para bindear, luego A-pose
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    arm_bones = ["LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"]
    orig_dirs = {}
    for bname in arm_bones:
        pb = arm_obj.pose.bones.get(bname)
        if pb:
            mat_w = arm_obj.matrix_world @ pb.matrix
            orig_dirs[bname] = (mat_w.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()

    for bname in ("LeftUpperArm", "LeftLowerArm", "LeftHand"):
        align_pose_bone_world_dir(arm_obj, bname, Vector((1.0, 0.0, 0.0)))
    for bname in ("RightUpperArm", "RightLowerArm", "RightHand"):
        align_pose_bone_world_dir(arm_obj, bname, Vector((-1.0, 0.0, 0.0)))
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Pesos: aislar -> smooth -> aislar (el smooth re-filtra pesos por la entrepierna) -> limitar
    isolate_leg_weights(math_obj, S)
    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    bpy.context.view_layer.objects.active = math_obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.35, repeat=2)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.mode_set(mode="OBJECT")
    isolate_leg_weights(math_obj, S)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    fixed = fallback_weights(math_obj, arm_obj, S)
    if fixed:
        print(f"[weights] fallback por distancia a capsula en {fixed} vertices")
    report_weights(math_obj, S)

    # Volver a A-pose y hornear
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for bname in arm_bones:
        if bname in orig_dirs:
            align_pose_bone_world_dir(arm_obj, bname, orig_dirs[bname])
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    bpy.context.view_layer.objects.active = math_obj
    for mod in list(math_obj.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    mod = math_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=False, export_apply=False)
    print(f"Exported mathematical human base to: {out_glb}")


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python make_human_math_raycast_v2.py -- "
                         "<ref.glb> <target.glb> <out.glb> [--smooth N] [--zones basic|full] [--design-height H]")
    ap = argparse.ArgumentParser()
    ap.add_argument("ref")
    ap.add_argument("target")
    ap.add_argument("out")
    ap.add_argument("--smooth", type=int, default=2, help="iteraciones Taubin (0 = sin suavizado)")
    ap.add_argument("--zones", choices=["basic", "full"], default="full")
    ap.add_argument("--design-height", type=float, default=DESIGN_HEIGHT)
    a = ap.parse_args(argv[argv.index("--") + 1:])
    build_math_human(a.ref, a.target, a.out, smooth_iters=a.smooth,
                     full_zones=(a.zones == "full"), design_height=a.design_height)