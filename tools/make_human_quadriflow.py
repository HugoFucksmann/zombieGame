"""
make_human_quadriflow.py  (v2)
==============================
Toma un cuerpo low-poly en T-pose + un esqueleto de referencia y genera una base
humana de quads (QuadriFlow) con paleta por regiones y rig en A-pose.

Uso:
    blender --background --python make_human_quadriflow.py -- \
        <ref.glb> <target.glb> <out.glb> [faces] [opciones]

Opciones (después del "--"):
    --sym {auto,neg,pos,none}  lado que se copia al otro (auto = el lado sin herida)
    --height M                 reescala el cuerpo a M metros (por defecto respeta el original)
    --apose-deg D              ángulo de los brazos bajo la horizontal (por defecto el del esqueleto ref)
    --shirt                    pinta remera (por defecto va sin remera, como antes)
    --no-hair / --no-boots     no pintar pelo / botas
    --no-refit                 no ajustar rodillas/codos/muñecas a la malla

Qué editar (todo está arriba, en CONFIG):
    SWATCHES      colores de la paleta (piel, pelo, short, remera, botas...)
    PROP          proporciones en FRACCIONES de la altura H (así no dependen de los metros)
    faces (CLI)   densidad de quads; 3200 por defecto, más = más detalle
"""
import argparse
import sys

import bpy  # noqa: I001  (bpy primero: habilita bmesh/mathutils al usarlo como módulo)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree

# ===========================================================================
# CONFIG
# ===========================================================================
# Orden = índice en la textura de paleta (8x2 px). Mantener el orden original.
SWATCHES = [
    ("skin",   (0.76, 0.57, 0.45, 1.0)),
    ("brow",   (0.56, 0.39, 0.30, 1.0)),
    ("eyes",   (0.09, 0.08, 0.09, 1.0)),
    ("shorts", (0.13, 0.14, 0.17, 1.0)),
    ("hair",   (0.16, 0.12, 0.10, 1.0)),
    ("shirt",  (0.24, 0.28, 0.33, 1.0)),
    ("boots",  (0.10, 0.09, 0.09, 1.0)),
    ("accent", (0.68, 0.20, 0.18, 1.0)),
]
SW = {name: i for i, (name, _) in enumerate(SWATCHES)}

# Fracciones de la altura total H (pies en 0, tope de la cabeza en 1).
# Referencia: canon de 8 cabezas.
PROP = {
    "crotch": 0.470,            # entrepierna
    "waist": 0.595,             # borde superior del short / cintura
    "shorts_hem": 0.370,        # dobladillo del short (sobre la rodilla)
    "shorts_half_width": 0.133, # semiancho máximo del short
    "shirt_top": 0.830,         # base del cuello
    "sleeve_end": 0.280,        # |x|/H donde terminan las mangas
    "chin": 0.870,
    "hairline_front": 0.960,
    "hairline_back": 0.900,     # nuca
    "boot_top": 0.085,
    "thigh_gap_half": 0.0133,   # semi-separación mínima entre muslos
    "thigh_gap_blend": 0.030,   # largo de la transición bajo la entrepierna
    "leg_split_x": 0.003,       # |x| mínimo para aislar pesos izquierda/derecha
    "voxel": 0.0044,            # tamaño de voxel del remesh previo
}
WEIGHT_SMOOTH_ALPHA = 0.35
WEIGHT_SMOOTH_ITERS = 2
MAX_INFLUENCES = 4

LEG_BONES = ["UpperLeg", "LowerLeg", "Foot", "Toes"]
ARM_BONES = ["UpperArm", "LowerArm", "Hand"]


def log(msg):
    print(f"[human] {msg}")


# ===========================================================================
# Utilidades de Blender / numpy
# ===========================================================================
def to_object_mode():
    obj = bpy.context.view_layer.objects.active
    if obj is not None and obj.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")


def select_only(*objs, active=None):
    to_object_mode()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def get_co(mesh):
    n = len(mesh.vertices)
    a = np.empty(n * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", a)
    return a.reshape(n, 3)


def set_co(mesh, a):
    mesh.vertices.foreach_set("co", np.ascontiguousarray(a, dtype=np.float32).ravel())
    mesh.update()


def poly_centers(mesh):
    n = len(mesh.polygons)
    a = np.empty(n * 3, dtype=np.float32)
    mesh.polygons.foreach_get("center", a)
    return a.reshape(n, 3)


def poly_loop_info(mesh):
    """(loop_start, loop_total) por polígono, sin depender de loop_total."""
    n = len(mesh.polygons)
    start = np.empty(n, dtype=np.int32)
    mesh.polygons.foreach_get("loop_start", start)
    total = np.diff(np.append(start, len(mesh.loops))).astype(np.int32)
    return start, total


def get_meshes_bbox(meshes):
    min_v = Vector((float("inf"),) * 3)
    max_v = Vector((float("-inf"),) * 3)
    for obj in meshes:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            for i in range(3):
                min_v[i] = min(min_v[i], wc[i])
                max_v[i] = max(max_v[i], wc[i])
    return min_v, max_v


def find_symmetry_x(co, H):
    """x0 del plano de espejo que mejor superpone la malla con su reflejo.

    Minimiza la mediana de la distancia de cada vértice reflejado (2*x0 - x) al vértice más
    cercano. La mediana ignora el lado herido (colgajos, bultos). Parte del centro de la caja
    (en T-pose los brazos fijan el eje) y refina con una grilla gruesa y otra fina.
    """
    kd = KDTree(len(co))
    for i, p in enumerate(co):
        kd.insert((float(p[0]), float(p[1]), float(p[2])), i)
    kd.balance()
    rng = np.random.default_rng(0)
    pts = co if len(co) <= 3000 else co[rng.choice(len(co), 3000, replace=False)]

    def cost(x0):
        d = [kd.find((2.0 * x0 - float(p[0]), float(p[1]), float(p[2])))[2] for p in pts]
        return float(np.median(d))

    c_box = 0.5 * float(co[:, 0].min() + co[:, 0].max())
    best_x, best_c = c_box, cost(c_box)
    for span, n in ((0.08 * H, 33), (0.006 * H, 13)):
        centre = best_x
        for x0 in np.linspace(centre - span, centre + span, n):
            c = cost(float(x0))
            if c < best_c:
                best_x, best_c = float(x0), c
    log(f"eje de simetría X={best_x:.4f} m (centro de caja {c_box:.4f}, desvío {(best_x - c_box) / H:.3f} H)")
    return best_x


def mirror_map(co, tol):
    """Para cada vértice, el índice de su espejo en X (o él mismo si no hay) y la distancia."""
    kd = KDTree(len(co))
    for i, p in enumerate(co):
        kd.insert((float(p[0]), float(p[1]), float(p[2])), i)
    kd.balance()
    idx = np.arange(len(co))
    dist = np.zeros(len(co), dtype=np.float32)
    for i, p in enumerate(co):
        _, j, d = kd.find((-float(p[0]), float(p[1]), float(p[2])))
        dist[i] = d
        if d <= tol:
            idx[i] = j
    return idx, dist


# ===========================================================================
# Paleta, UVs y regiones
# ===========================================================================
def make_palette_image():
    img = bpy.data.images.new("human_quad_palette", width=8, height=2, alpha=False)
    row = [c for _, c in SWATCHES]
    flat = []
    for c in row * 2:
        flat.extend(c)
    img.pixels = flat
    img.pack()
    return img


def swatch_uv(idx):
    return ((idx + 0.5) / 8.0, 0.25)


def detect_facing(co, H):
    """+1 si el personaje mira a +Y, -1 si mira a -Y. Los pies sobresalen hacia adelante."""
    z = co[:, 2] / H
    feet = co[z < 0.04]
    shin = co[(z > 0.12) & (z < 0.25)]
    if len(feet) < 4 or len(shin) < 4:
        return -1.0
    return 1.0 if feet[:, 1].mean() - shin[:, 1].mean() > 0 else -1.0


def classify_regions(mesh, H, facing, opts):
    cen = poly_centers(mesh)
    z = cen[:, 2] / H
    ax = np.abs(cen[:, 0]) / H
    y = cen[:, 1]
    lab = np.full(len(cen), SW["skin"], dtype=np.int32)

    if opts.shirt:
        m = (z > PROP["waist"]) & (z < PROP["shirt_top"]) & (ax < PROP["sleeve_end"])
        lab[m] = SW["shirt"]

    m = (z > PROP["shorts_hem"]) & (z < PROP["waist"]) & (ax < PROP["shorts_half_width"])
    lab[m] = SW["shorts"]

    if opts.boots:
        lab[z < PROP["boot_top"]] = SW["boots"]

    if opts.hair:
        head = z > PROP["chin"]
        if head.any():
            cy = y[head].mean()
            half = max((y[head].max() - y[head].min()) * 0.5, 1e-6)
            f = facing * (y - cy) / half                 # +1 frente, -1 nuca
            b = np.clip((0.15 - f) / 0.85, 0.0, 1.0)     # 0 en la cara, 1 atrás
            hairline = PROP["hairline_front"] + (PROP["hairline_back"] - PROP["hairline_front"]) * b
            lab[head & (z > hairline)] = SW["hair"]
    return lab


def smooth_labels(mesh, labels, passes=2):
    """Filtro de moda sobre la adyacencia de caras: borra polígonos de color sueltos."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    nbrs = [[f2.index for e in f.edges for f2 in e.link_faces if f2 is not f] for f in bm.faces]
    bm.free()
    labels = labels.copy()
    changed = 0
    for _ in range(passes):
        new = labels.copy()
        for i, nb in enumerate(nbrs):
            if not nb:
                continue
            counts = np.bincount(labels[nb], minlength=len(SWATCHES))
            top = int(counts.argmax())
            if top != labels[i] and counts[top] * 2 > len(nb) + 1:
                new[i] = top
                changed += 1
        labels = new
    log(f"filtro de bordes de color: {changed} polígonos corregidos")
    return labels


def paint_regions(mesh_obj, H, facing, opts):
    mesh = mesh_obj.data
    labels = classify_regions(mesh, H, facing, opts)
    labels = smooth_labels(mesh, labels)

    while mesh.uv_layers:
        mesh.uv_layers.remove(mesh.uv_layers[0])
    for ca in list(mesh.color_attributes):
        mesh.color_attributes.remove(ca)
    uv_layer = mesh.uv_layers.new(name="UVMap")

    start, total = poly_loop_info(mesh)
    loop_poly = np.repeat(np.arange(len(labels)), total)
    table = np.array([swatch_uv(i) for i in range(len(SWATCHES))], dtype=np.float32)
    uv = table[labels[loop_poly]]
    uv_layer.data.foreach_set("uv", uv.ravel())

    human_img = make_palette_image()
    mat = bpy.data.materials.new(name="HumanQuadPalette")
    try:
        mat.use_nodes = True  # deprecado en Blender 5, inocuo
    except Exception:
        pass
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
    mesh.materials.clear()
    mesh.materials.append(mat)

    counts = np.bincount(labels, minlength=len(SWATCHES))
    log("regiones: " + ", ".join(f"{n}={counts[i]}" for i, (n, _) in enumerate(SWATCHES) if counts[i]))


# ===========================================================================
# Malla: simetría, remesh
# ===========================================================================
def pick_symmetry(mesh_obj, mode):
    table = {"neg": "NEGATIVE_X", "pos": "POSITIVE_X"}
    if mode in table:
        return table[mode]
    if mode == "none":
        return None
    default = "NEGATIVE_X"
    mesh = mesh_obj.data
    mat = mesh.materials[0] if mesh.materials else None
    if not (mat and mat.node_tree and mesh.uv_layers.active):
        return default
    img = next((n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
    if img is None:
        return default
    w, h = img.size[0], img.size[1]
    if w == 0 or h == 0:
        return default

    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    nl = len(mesh.loops)
    uv = np.empty(nl * 2, dtype=np.float32)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(nl, 2)
    start, total = poly_loop_info(mesh)
    cu = np.add.reduceat(uv[:, 0], start) / total
    cv = np.add.reduceat(uv[:, 1], start) / total
    ix = np.clip(((cu % 1.0) * w).astype(np.int64), 0, w - 1)
    iy = np.clip(((cv % 1.0) * h).astype(np.int64), 0, h - 1)
    idx = (iy * w + ix) * 4
    wound = px[idx] > px[idx + 1] + 0.10
    cx = poly_centers(mesh)[:, 0]
    neg = int((wound & (cx < 0)).sum())
    pos = int((wound & (cx >= 0)).sum())
    side = "NEGATIVE_X" if neg <= pos else "POSITIVE_X"
    log(f"heridas neg_x={neg}, pos_x={pos} -> simetrizo desde {side}")
    return side


def apply_smooth(obj, factor, iterations):
    select_only(obj)
    m = obj.modifiers.new(name="TmpSmooth", type="SMOOTH")
    m.factor = factor
    m.iterations = iterations
    bpy.ops.object.modifier_apply(modifier=m.name)


def taubin_smooth(obj, rounds=2, lam=0.5, mu=-0.53):
    """Suavizado lambda|mu (Taubin): filtra el escalonado del voxel sin encoger el volumen."""
    for _ in range(rounds):
        apply_smooth(obj, lam, 1)
        apply_smooth(obj, mu, 1)


def weld_and_fix_normals(mesh, recalc=True, dist=0.0001):
    """Suelda duplicados. recalc=False deja las normales originales (en mallas abiertas o con
    piezas superpuestas, recalcular puede invertir caras y romper el voxel remesh)."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def count_non_manifold(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    n = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    return n


def repair_manifold(mesh_obj):
    """Limpia sueltos, borra vértices no-manifold, tapa los huecos y unifica normales."""
    select_only(mesh_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="VERT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    for _ in range(3):
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.mesh.select_non_manifold(
            extend=False, use_wire=True, use_boundary=True, use_multi_face=True,
            use_non_contiguous=True, use_verts=True)
        bm = bmesh.from_edit_mesh(mesh_obj.data)
        if not any(v.select for v in bm.verts):
            break
        bpy.ops.mesh.delete(type="VERT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.fill_holes(sides=0)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def remesh_to_quads(mesh_obj, H, faces):
    """Voxel remesh -> reparar -> Taubin -> QuadriFlow, con reintentos más gruesos si falla."""
    base = mesh_obj.data.copy()
    attempts = [(1.0, True), (1.5, True), (2.0, True), (3.0, False)]
    for k, (scale, taubin) in enumerate(attempts, 1):
        mesh_obj.data = base.copy()
        select_only(mesh_obj)
        vox = mesh_obj.modifiers.new(name="VoxelClean", type="REMESH")
        vox.mode = "VOXEL"
        vox.voxel_size = PROP["voxel"] * H * scale
        vox.use_smooth_shade = False
        bpy.ops.object.modifier_apply(modifier=vox.name)
        weld_and_fix_normals(mesh_obj.data)
        repair_manifold(mesh_obj)
        log(f"intento {k}: voxel x{scale}, aristas no-manifold tras reparar = {count_non_manifold(mesh_obj.data)}")
        if taubin:
            taubin_smooth(mesh_obj)
        try:
            run_quadriflow(mesh_obj, faces)
            return
        except RuntimeError as e:
            log(f"intento {k} falló: {e}")
    raise RuntimeError("QuadriFlow no pudo remallar el cuerpo ni con voxel más grueso; "
                       "revisá que el cuerpo original sea una malla cerrada")


def run_quadriflow(mesh_obj, target_faces):
    select_only(mesh_obj)
    for symmetric in (True, False):
        try:
            res = bpy.ops.object.quadriflow_remesh(
                use_mesh_symmetry=symmetric,
                use_preserve_sharp=False,
                use_preserve_boundary=False,
                smooth_normals=False,
                mode="FACES",
                target_faces=target_faces,
            )
        except RuntimeError as e:
            log(f"QuadriFlow falló (simetría={symmetric}): {e}")
            continue
        if "FINISHED" in res and len(mesh_obj.data.polygons) > 0:
            return
    raise RuntimeError("QuadriFlow no pudo remallar el cuerpo (¿malla con huecos?)")


# ===========================================================================
# Esqueleto
# ===========================================================================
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
    new_mat = new_local_3x3.to_4x4()
    new_mat.translation = pb.matrix.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def side_sign_of_left(arm_obj):
    """+1 si 'Left' está en +X (convención glTF/Blender habitual)."""
    b = arm_obj.data.bones.get("LeftUpperLeg") or arm_obj.data.bones.get("LeftUpperArm")
    if b is None:
        return 1.0
    return 1.0 if b.head_local.x >= 0 else -1.0


def refit_joints(arm_obj, co, H, left_sign):
    """Mueve rodillas, codos y muñecas al centro real de la sección de la malla.

    Corta la malla con un plano fino perpendicular al eje del miembro y usa el centro de
    la caja de esa rebanada (no el centroide: no depende de la densidad de vértices).
    Los brazos (en T-pose) se ajustan a una recta horizontal por mínimos cuadrados de
    2-3 secciones. Se ignora cualquier ajuste mayor a 6% de H (probable falso positivo).
    """
    select_only(arm_obj)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_obj.data.edit_bones
    t = 0.012 * H
    max_shift = 0.06 * H

    def band(axis, value, mask):
        m = mask & (np.abs(co[:, axis] - value) < t)
        if m.sum() < 8:
            return None
        pts = co[m]
        return (pts.min(0) + pts.max(0)) * 0.5

    for side, s in (("Left", left_sign), ("Right", -left_sign)):
        up, lo = f"{side}UpperLeg", f"{side}LowerLeg"
        if up in eb and lo in eb:
            p = eb[up].tail.copy()
            mask = (s * co[:, 0] > 0.004 * H) & (co[:, 2] < PROP["crotch"] * H * 0.95)
            c = band(2, p.z, mask)
            if c is not None:
                new = Vector((float(c[0]), float(c[1]), p.z))
                shift = (new - p).length / H
                if shift * H < max_shift:
                    eb[up].tail = new
                    eb[lo].head = new
                    log(f"{side} rodilla movida {shift:.3f} H")
                else:
                    log(f"{side} rodilla: ajuste {shift:.3f} H descartado")

        ua, la, hd = f"{side}UpperArm", f"{side}LowerArm", f"{side}Hand"
        if ua in eb and la in eb and hd in eb:
            sh, el, wr = eb[ua].head.copy(), eb[ua].tail.copy(), eb[la].tail.copy()
            samples = []
            for xj, zref in ((el.x, el.z), (0.5 * (el.x + wr.x), el.z), (wr.x, wr.z)):
                mask = (s * co[:, 0] > 0.0) & (co[:, 2] > 0.6 * H) & (np.abs(co[:, 2] - zref) < 0.08 * H)
                c = band(0, xj, mask)
                if c is not None:
                    samples.append(c)
            if len(samples) >= 2:
                yl = float(np.mean([c[1] for c in samples]))
                zl = float(np.mean([c[2] for c in samples]))
                shift = max(abs(yl - el.y), abs(zl - el.z))
                if shift < max_shift:
                    eb[ua].use_connect = False
                    eb[ua].head = Vector((sh.x, yl, zl))
                    eb[ua].tail = Vector((el.x, yl, zl))
                    eb[la].head = Vector((el.x, yl, zl))
                    eb[la].tail = Vector((wr.x, yl, zl))
                    eb[hd].head = Vector((wr.x, yl, zl))
                    ht = eb[hd].tail.copy()
                    eb[hd].tail = Vector((ht.x, yl, zl))
                    log(f"{side} brazo alineado a y={yl:.3f}, z={zl:.3f} (desvío {shift / H:.3f} H)")
                else:
                    log(f"{side} brazo: ajuste {shift / H:.3f} H descartado")
    bpy.ops.object.mode_set(mode="OBJECT")


# ===========================================================================
# Pesos de skinning (todo en numpy, sin modos de pintura)
# ===========================================================================
def segment_distance_weights(co, heads, tails, eps, power=4.0, k=MAX_INFLUENCES):
    ab = tails - heads
    ab2 = np.maximum((ab * ab).sum(1), 1e-12)
    ap = co[:, None, :] - heads[None, :, :]
    t = np.clip((ap * ab[None]).sum(2) / ab2[None], 0.0, 1.0)
    closest = heads[None] + t[..., None] * ab[None]
    d = np.linalg.norm(co[:, None, :] - closest, axis=2)
    w = 1.0 / (d + eps) ** power
    return limit_influences(w, k)


def limit_influences(W, k):
    if W.shape[1] <= k:
        return W
    idx = np.argpartition(-W, k - 1, axis=1)[:, :k]
    mask = np.zeros(W.shape, dtype=bool)
    np.put_along_axis(mask, idx, True, axis=1)
    return np.where(mask, W, 0.0)


def normalize_rows(W):
    return W / np.maximum(W.sum(1), 1e-8)[:, None]


def swap_side(name):
    if name.startswith("Left"):
        return "Right" + name[4:]
    if name.startswith("Right"):
        return "Left" + name[5:]
    for a, b in ((".L", ".R"), (".R", ".L"), ("_L", "_R"), ("_R", "_L")):
        if name.endswith(a):
            return name[: -len(a)] + b
    return name


def smooth_weights(W, edges, alpha, iters):
    e0, e1 = edges[:, 0], edges[:, 1]
    deg = np.bincount(np.concatenate([e0, e1]), minlength=W.shape[0]).astype(np.float32)
    deg = np.maximum(deg, 1.0)[:, None]
    for _ in range(iters):
        S = np.zeros_like(W)
        np.add.at(S, e0, W[e1])
        np.add.at(S, e1, W[e0])
        W = (1.0 - alpha) * W + alpha * S / deg
    return W


def build_weights(mesh_obj, arm_obj, H, left_sign):
    mesh = mesh_obj.data
    co = get_co(mesh)
    n = len(co)
    bones = [b for b in arm_obj.data.bones if b.use_deform]
    names = [b.name for b in bones]
    for nm in names:
        if nm not in mesh_obj.vertex_groups:
            mesh_obj.vertex_groups.new(name=nm)
    col = {mesh_obj.vertex_groups[nm].index: i for i, nm in enumerate(names)}

    W = np.zeros((n, len(names)), dtype=np.float32)
    for v in mesh.vertices:
        for g in v.groups:
            c = col.get(g.group)
            if c is not None:
                W[v.index, c] = g.weight

    heads = np.array([list(b.head_local) for b in bones], dtype=np.float32)
    tails = np.array([list(b.tail_local) for b in bones], dtype=np.float32)
    Wd = segment_distance_weights(co, heads, tails, eps=0.005 * H)

    empty = W.sum(1) <= 1e-6
    log(f"bone-heat sin peso en {int(empty.sum())}/{n} vértices -> relleno por distancia a huesos")
    W[empty] = Wd[empty]

    # Simetría: w'_g(v) = 0.5 * (w_g(v) + w_swap(g)(espejo(v)))
    partner, mdist = mirror_map(co, tol=0.01 * H)
    P = np.array([names.index(swap_side(nm)) if swap_side(nm) in names else i
                  for i, nm in enumerate(names)])
    Wm = W[partner][:, P]
    has_partner = partner != np.arange(n)
    W = np.where(has_partner[:, None], 0.5 * (W + Wm), W)

    # Suavizado laplaciano de pesos sobre las aristas
    ed = np.empty(len(mesh.edges) * 2, dtype=np.int32)
    mesh.edges.foreach_get("vertices", ed)
    W = smooth_weights(W, ed.reshape(-1, 2), WEIGHT_SMOOTH_ALPHA, WEIGHT_SMOOTH_ITERS)

    # Aislamiento estricto de piernas L/R (los muslos nunca se jalan entre sí)
    side_x = left_sign * co[:, 0]
    thr = PROP["leg_split_x"] * H
    zmask = co[:, 2] < 0.5 * H
    for side, sel in (("Left", side_x < -thr), ("Right", side_x > thr)):
        rows = zmask & sel
        for b in LEG_BONES:
            nm = f"{side}{b}"
            if nm in names:
                W[rows, names.index(nm)] = 0.0

    W = limit_influences(W, MAX_INFLUENCES)
    empty = W.sum(1) <= 1e-6
    W[empty] = Wd[empty]
    W = normalize_rows(W)

    for nm in names:
        mesh_obj.vertex_groups.remove(mesh_obj.vertex_groups[nm])
    for c, nm in enumerate(names):
        vg = mesh_obj.vertex_groups.new(name=nm)
        for i in np.nonzero(W[:, c] > 1e-4)[0]:
            vg.add([int(i)], float(W[i, c]), "REPLACE")
    return int((W.sum(1) < 0.99).sum())


# ===========================================================================
# Pipeline principal
# ===========================================================================
def build(args):
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Esqueleto de referencia (se descartan sus mallas)
    bpy.ops.import_scene.gltf(filepath=args.ref)
    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm_obj is None:
        raise RuntimeError(f"No armature found in reference: {args.ref}")
    ref_body = bpy.data.objects.get("Body") or next(
        (o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"), None)
    if ref_body is not None:
        r_min, r_max = get_meshes_bbox([ref_body])
        ref_height = r_max.z - r_min.z
    else:
        zs = [(arm_obj.matrix_world @ b.head_local).z for b in arm_obj.data.bones]
        zs += [(arm_obj.matrix_world @ b.tail_local).z for b in arm_obj.data.bones]
        ref_height = max(zs) - min(zs)
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # 2. Cuerpo original en T-pose
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=args.target)
    new_objs = [o for o in bpy.data.objects if o not in before]
    new_names = [o.name for o in new_objs]
    target_meshes = [o for o in new_objs if o.type == "MESH"]
    if not target_meshes:
        raise RuntimeError(f"No mesh found in target: {args.target}")
    select_only(*target_meshes)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(target_meshes) > 1:
        bpy.ops.object.join()
    mesh_obj = bpy.context.view_layer.objects.active
    for nm in new_names:
        o = bpy.data.objects.get(nm)
        if o is not None and o != mesh_obj:
            bpy.data.objects.remove(o, do_unlink=True)
    for m in list(mesh_obj.modifiers):
        mesh_obj.modifiers.remove(m)
    mesh_obj.vertex_groups.clear()
    if mesh_obj.data.shape_keys:
        mesh_obj.shape_key_clear()
    mesh_obj.name = "HumanQuad"
    mesh = mesh_obj.data

    # Centrado: X por el torso (ignora brazos y heridas), Y por bbox, pies en Z=0
    co = get_co(mesh)
    mn, mx = co.min(0), co.max(0)
    H0 = float(mx[2] - mn[2])
    zf = (co[:, 2] - mn[2]) / H0
    # X: plano de espejo óptimo (robusto a heridas/colgajos de un solo lado)
    cx = find_symmetry_x(co, H0)
    # Y: mediana de muslos + torso (eje del cuerpo, no de los pies)
    band = co[(zf > 0.30) & (zf < 0.85)]
    cy = float(np.median(band[:, 1])) if len(band) else 0.5 * float(mn[1] + mx[1])
    co[:, 0] -= cx
    co[:, 1] -= cy
    co[:, 2] -= mn[2]
    if args.height:
        co *= args.height / H0
    set_co(mesh, co)
    H = float(co[:, 2].max())
    facing = detect_facing(co, H)
    log(f"altura H={H:.3f} m, mira a {'+Y' if facing > 0 else '-Y'}")

    # Soldar duplicados (sin tocar normales: el voxel remesh depende de ellas)
    weld_and_fix_normals(mesh, recalc=False)

    # Simetría
    sym_dir = pick_symmetry(mesh_obj, args.sym)
    if sym_dir:
        select_only(mesh_obj)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.symmetrize(direction=sym_dir)
        bpy.ops.object.mode_set(mode="OBJECT")
    mesh = mesh_obj.data

    # Separación entre muslos: sube suave desde la entrepierna (smoothstep), así no estira el periné
    co = get_co(mesh)
    gap = PROP["thigh_gap_half"] * H
    w = np.clip((PROP["crotch"] * H - co[:, 2]) / (PROP["thigh_gap_blend"] * H), 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    sign = np.where(co[:, 0] >= 0.0, 1.0, -1.0)
    co[:, 0] = sign * np.maximum(np.abs(co[:, 0]), gap * w)
    set_co(mesh, co)

    # 3. Voxel remesh -> Taubin -> QuadriFlow
    remesh_to_quads(mesh_obj, H, args.faces)
    mesh = mesh_obj.data
    weld_and_fix_normals(mesh)
    select_only(mesh_obj)
    bpy.ops.object.shade_smooth()
    log(f"QuadriFlow: {len(mesh.vertices)} verts, {len(mesh.polygons)} polys")

    # 4. Paleta + regiones
    paint_regions(mesh_obj, H, facing, args)

    # 5. Rig: escalar y alinear esqueleto, T-pose -> ajuste a la malla -> pesos -> A-pose
    ratio = H / ref_height if ref_height > 1e-3 else 1.0
    select_only(arm_obj)
    if abs(ratio - 1.0) > 0.002:
        arm_obj.scale = (ratio, ratio, ratio)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    left_sign = side_sign_of_left(arm_obj)

    arm_bones = [f"{s}{b}" for s in ("Left", "Right") for b in ARM_BONES]
    bpy.ops.object.mode_set(mode="POSE")
    orig_dirs = {}
    for bname in arm_bones:
        pb = arm_obj.pose.bones.get(bname)
        if pb:
            orig_dirs[bname] = ((arm_obj.matrix_world @ pb.matrix).to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    if args.apose_deg is not None:
        ang = np.radians(args.apose_deg)
        for bname in arm_bones:
            sx = left_sign if bname.startswith("Left") else -left_sign
            orig_dirs[bname] = Vector((sx * float(np.cos(ang)), 0.0, -float(np.sin(ang))))

    for bname in arm_bones:
        sx = left_sign if bname.startswith("Left") else -left_sign
        align_pose_bone_world_dir(arm_obj, bname, Vector((sx, 0.0, 0.0)))
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    if not args.no_refit:
        refit_joints(arm_obj, get_co(mesh_obj.data), H, left_sign)

    select_only(mesh_obj, arm_obj, active=arm_obj)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    low = build_weights(mesh_obj, arm_obj, H, left_sign)
    log(f"vértices con suma de pesos < 0.99: {low}")

    # A-pose y bake
    select_only(arm_obj)
    bpy.ops.object.mode_set(mode="POSE")
    for bname in arm_bones:
        if bname in orig_dirs:
            align_pose_bone_world_dir(arm_obj, bname, orig_dirs[bname])
    bpy.ops.object.mode_set(mode="OBJECT")

    select_only(mesh_obj)
    for mod in list(mesh_obj.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    select_only(arm_obj)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    if mesh_obj.parent != arm_obj:
        mesh_obj.parent = arm_obj

    report(mesh_obj, arm_obj, H)

    to_object_mode()
    bpy.ops.export_scene.gltf(
        filepath=args.out,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    log(f"Exportado: {args.out}")


def report(mesh_obj, arm_obj, H):
    mesh = mesh_obj.data
    _, total = poly_loop_info(mesh)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    co = get_co(mesh)
    _, md = mirror_map(co, tol=0.0)
    infl = max((len(v.groups) for v in mesh.vertices), default=0)
    unweighted = sum(1 for v in mesh.vertices if not v.groups)
    mn, mx = co.min(0), co.max(0)
    log("---- reporte ----")
    log(f"quads={(total == 4).sum()} tris={(total == 3).sum()} ngons={(total > 4).sum()}")
    log(f"aristas no-manifold={nonman}  desfase de espejo X (mediana/máx)={np.median(md):.4f}/{md.max():.4f} m")
    log(f"influencias máx por vértice={infl}  sin pesos={unweighted}")
    log(f"bbox A-pose: ancho={mx[0] - mn[0]:.3f} alto={mx[2] - mn[2]:.3f} prof={mx[1] - mn[1]:.3f}")
    log(f"huesos deform={sum(b.use_deform for b in arm_obj.data.bones)}")


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    if len([a for a in argv if not a.startswith("--")]) < 3:
        raise SystemExit(
            "\nFaltan argumentos. Después del '--' van tres rutas: ref.glb target.glb out.glb\n"
            "Todo en UNA sola línea (si cortás la línea con \\ y tu terminal no lo soporta, "
            "Blender arranca sin argumentos):\n\n"
            '  blender --background --python make_human_quadriflow.py -- ref.glb target.glb out.glb\n\n'
            f"Argumentos recibidos: {argv or 'ninguno'}\n"
            "Opcionales: [faces] --shirt --no-hair --no-boots --sym auto|neg|pos|none "
            "--height M --apose-deg D --no-refit\n")
    p = argparse.ArgumentParser(
        prog="blender --background --python make_human_quadriflow.py --",
        description="Base humana de quads con rig en A-pose.")
    p.add_argument("ref", help="GLB con el esqueleto de referencia")
    p.add_argument("target", help="GLB del cuerpo low-poly en T-pose")
    p.add_argument("out", help="GLB de salida")
    p.add_argument("faces", nargs="?", type=int, default=3200, help="quads objetivo (3200)")
    p.add_argument("--sym", choices=["auto", "neg", "pos", "none"], default="auto")
    p.add_argument("--height", type=float, default=None)
    p.add_argument("--apose-deg", type=float, default=None)
    p.add_argument("--shirt", action="store_true")
    p.add_argument("--no-hair", dest="hair", action="store_false")
    p.add_argument("--no-boots", dest="boots", action="store_false")
    p.add_argument("--no-refit", action="store_true")
    args = p.parse_args(argv)
    import os
    for label, path in (("ref", args.ref), ("target", args.target)):
        if not os.path.isfile(path):
            raise SystemExit(f"No existe el archivo {label}: {path}\n(directorio actual: {os.getcwd()})")
    return args


if __name__ == "__main__":
    build(parse_args())