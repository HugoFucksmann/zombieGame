"""Superviviente humano MPFB (cuerpo + pelo + ropa desgastada + rig Mixamo + texturas horneadas), pensado para
ejecutarse DENTRO de un Blender abierto (por ejemplo vía Blender MCP `execute_blender_code`):

    CFG = {...}                       # ver DEFAULT más abajo
    exec(open("C:/.../build_survivor_live.py", encoding="utf8").read())

Deja la escena con los objetos `Survivor*` (rig + 7 mallas) listos para revisar; con CFG["out"] exporta el GLB.
Barba de malla reservada para otro personaje (el usuario la quiere "a mano"): extra=[("wdg_scruffy_beard", color_pelo, 0.6)]
SIN `snug` (pegada se arruga); sobresale con pelo corto prolijo, encaja mejor con pelo largo/desprolijo.
Convenciones: Z arriba, mira a -Y, izquierda del personaje = +X. Rig `mixamorig:*` (52 huesos), pies en z=0.
Trampas ya resueltas: los modificadores Mask que MPFB añade a la piel bajo cada prenda se eliminan (si no, al
romper la ropa el cuerpo "desaparece"); los pesos se copian de un cuerpo de referencia con rig (Data Transfer).
"""
import math
import os
import glob

import bmesh
import bpy
from mathutils import Vector, noise
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

DEFAULT = dict(
    macro=dict(gender=1.0, age=0.5, muscle=0.5, weight=0.5, proportions=0.55, height=0.52),
    assets="C:/Users/hugof/Downloads/makehuman_system_assets_cc0",
    cache="C:/Users/hugof/Documents/zombie-game/tools/assets_cache/packs",
    shorts_bias=0.0,                                   # empuja el pantalón hacia afuera (m): evita que la piel asome en prendas ceñidas
    outfit="suit", tee="elvs_crude_t-shirt_male", shorts_z=-0.22,   # outfit: suit | shorts_tee
    tee_color=(0.30, 0.20, 0.04), shorts_color=(0.04, 0.05, 0.09),
    stubble=0.0,                                       # 0..1: barba de pocos días pintada en la piel (sin malla)
    stubble_wild=0.0,                                  # 0..1: qué tan desprolija es la barba pintada
    hair_clean=0, hair_decimate=1.0,                   # hair_clean: borra islas de < N caras; hair_decimate: ratio de decimado
    tee_crop=0.0,                                      # >0: corta la remera a esa altura (m) sobre su borde inferior
    lip_scale=1.0,                                     # <1 = labios pintados más finos
    hairline=0.075,                                    # altura (sobre los ojos, m) donde empieza el pelo rapado al frente; menos = frente más baja
    scalp=0.0,                                         # 0..1: pelado (sin malla de pelo) con sombra de pelo rapado pintada
    hair_snug=0.0,                                     # >0: corte al ras (distancia máx. pelo-cráneo en metros)
    snug=0.0,                                      # >0: pega los `extra` al cuerpo (distancia máx. en metros)
    targets=[],                                      # [(nombre de target MPFB, peso)], p. ej. ("stomach-pregnant-incr", 0.7)
    hair="short01", hair_color=(0.035, 0.02, 0.012),
    brows="eyebrow003", lashes="eyelashes01",
    clothes="male_casualsuit03", extra=[],            # extra: [(nombre, color, rugosidad)]
    skin=(0.31, 0.174, 0.122), lip=(0.23, 0.081, 0.072), blush=(0.36, 0.163, 0.122),
    iris=((0.10, 0.20, 0.07), (0.04, 0.08, 0.03)),    # (claro, oscuro) lineal
    shirt=(0.11, 0.13, 0.06), pants=(0.03, 0.045, 0.075), dirt=(0.045, 0.032, 0.02),
    tears=True, sleeve_cut=True, tex=2048, out=None, seed=0.0,
)
CFG = {**DEFAULT, **globals().get("CFG", {})}
C = CFG


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def n3(p, s, o=0.0):
    o = o + C["seed"]
    return noise.noise(Vector((p.x * s + o, p.y * s + o * 2, p.z * s + o * 3)))


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def flat_mat(name, col, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value = (*col, 1)
    p.inputs["Roughness"].default_value = rough
    return m


def attr_mat(name, rough, scale, mix):
    """Material con color por vértice ('Col') x ruido fino + bump: es lo que se hornea."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out, b = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeBsdfPrincipled")
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Col"
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 5
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type, mx.blend_type = "RGBA", "MULTIPLY"
    mx.inputs[0].default_value = mix
    nt.links.new(a.outputs["Color"], mx.inputs[6])
    nt.links.new(nz.outputs["Color"], mx.inputs[7])
    nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    nt.links.new(b.outputs[0], out.inputs[0])
    return m


def find_mhclo(name):
    hits = glob.glob(f"{C['assets']}/*/{name}/{name}.mhclo") + glob.glob(f"{C['cache']}/**/{name}.mhclo", recursive=True)
    if not hits:
        raise FileNotFoundError(name)
    return hits[0].replace("\\", "/")


# ------------------------------------------------------------------ 0. limpiar
for o in list(bpy.data.objects):
    if o.type not in {"LIGHT", "CAMERA"}:
        bpy.data.objects.remove(o, do_unlink=True)

macro = TargetService.get_default_macro_info_dict()
macro.update(C["macro"])


def new_human(name):
    h = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                  feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
    h.name = name
    select_only(h)
    for t_name, t_w in C["targets"]:     # morfologías extra (barriga, brazos...) además de los macros
        path = TargetService.target_full_path(t_name)
        if path:
            TargetService.load_target(h, path, weight=t_w, name=t_name)
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    return h


body = new_human("SurvivorBody")
ref = new_human("RefBody")
rig = HumanService.add_builtin_rig(ref, "mixamo", import_weights=True)
rig.name = "SurvivorRig"
MIX = [g.name for g in ref.vertex_groups if g.name.startswith("mixamorig:")]


# ------------------------------------------------------------------ 1. activos (se ajustan a la malla completa)
def load(kind, name, tag):
    o = HumanService.add_mhclo_asset(find_mhclo(name), body, asset_type=kind, subdiv_levels=0, material_type="NONE",
                                     set_up_rigging=False, interpolate_weights=False, import_subrig=False, import_weights=False)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.data.materials.clear()
    for p in o.data.polygons:
        p.use_smooth = True
    o.name = tag
    return o


hair = load("Hair", C["hair"], "SurvivorHair")
hair.data.materials.append(flat_mat("hair", C["hair_color"], 0.45))
if C["hair_clean"]:     # quita mechones sueltos (islas pequeñas) y reduce triángulos
    bm = bmesh.new()
    bm.from_mesh(hair.data)
    bm.faces.ensure_lookup_table()
    seen, small = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        st, comp = [f], [f]
        seen.add(f.index)
        while st:
            x = st.pop()
            for e in x.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
                        comp.append(g)
        if len(comp) < C["hair_clean"]:
            small += comp
    bmesh.ops.delete(bm, geom=small, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(hair.data)
    bm.free()
if C["hair_decimate"] < 1.0:
    select_only(hair)
    dm = hair.modifiers.new("D", "DECIMATE")
    dm.ratio, dm.use_collapse_triangulate = C["hair_decimate"], True
    bpy.ops.object.modifier_apply(modifier=dm.name)
    for p in hair.data.polygons:
        p.use_smooth = True
brows = load("Eyebrows", C["brows"], "SurvivorBrows")
brows.data.materials.append(flat_mat("brows", tuple(c * 0.85 for c in C["hair_color"]), 0.6))
lashes = None
if C["lashes"]:       # None = sin pestañas (las del pack incluyen las inferiores, que se ven como una sombra bajo el ojo)
    lashes = load("Eyelashes", C["lashes"], "SurvivorLashes")
    lashes.data.materials.append(flat_mat("lashes", (0.02, 0.015, 0.01), 0.6))
clothes = load("Clothes", C["clothes"], "SurvivorClothes")
extras = []
for nm, col, r in C["extra"]:
    e_ = load("Clothes", nm, "Survivor_" + nm)
    e_.data.materials.append(flat_mat(nm, col, r))
    extras.append(e_)
if C["snug"]:     # barba/pelo pegados a la piel: acota la distancia máxima de cada vértice a la malla del cuerpo
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for o_ in extras:
        inv_o = o_.matrix_world.inverted()
        for v in o_.data.vertices:
            loc, nrm, _i, dist = bvh.find_nearest(body.matrix_world.inverted() @ (o_.matrix_world @ v.co))
            if loc is not None:
                v.co = inv_o @ (body.matrix_world @ (loc + nrm * min(dist, C["snug"])))
if C["hair_snug"]:   # pelo al ras: pega el pelo al cuero cabelludo (casquete de este grosor, en metros)
    from mathutils.bvhtree import BVHTree
    bpy.context.view_layer.update()
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    inv_h = hair.matrix_world.inverted()
    for v in hair.data.vertices:
        loc, nrm, _i, dist = bvh.find_nearest(body.matrix_world.inverted() @ (hair.matrix_world @ v.co))
        if loc is not None:
            v.co = inv_h @ (body.matrix_world @ (loc + nrm * min(dist, C["hair_snug"])))
if C["scalp"]:     # pelado: sin malla de pelo, solo sombra de pelo rapado pintada en el cráneo
    bpy.data.objects.remove(hair, do_unlink=True)
    hair = None
eyes = load("Eyes", "high-poly", "SurvivorEyes")


def extract(name, groups):
    o = body.copy()
    o.data = body.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    gi = [o.vertex_groups[g].index for g in groups]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    dl = bm.verts.layers.deform.verify()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not any(g in v[dl] for g in gi)], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.vertex_groups.clear()
    return o


tmp = extract("TmpEyes", ["helper-l-eye", "helper-r-eye"])
EC = sum((v.co for v in tmp.data.vertices), Vector()) / len(tmp.data.vertices)
bpy.data.objects.remove(tmp, do_unlink=True)
teeth = extract("SurvivorTeeth", ["helper-upper-teeth", "helper-lower-teeth"])
sm_ = teeth.modifiers.new("S", "SUBSURF")
sm_.levels = 1
select_only(teeth)
bpy.ops.object.modifier_apply(modifier=sm_.name)
teeth.data.materials.append(flat_mat("teeth", (0.85, 0.82, 0.7), 0.4))

# piel: fuera helpers y fuera los Mask que MPFB añade bajo cada prenda
bm = bmesh.new()
bm.from_mesh(body.data)
dl = bm.verts.layers.deform.verify()
bi = body.vertex_groups["body"].index
bmesh.ops.delete(bm, geom=[v for v in bm.verts if bi not in v[dl]], context="VERTS")
bm.to_mesh(body.data)
bm.free()
for o in (body, teeth):
    for m in list(o.modifiers):
        if m.type == "MASK":
            o.modifiers.remove(m)
for p in body.data.polygons:
    p.use_smooth = True
print("SURV: piel", len(body.data.vertices), "verts")

# ------------------------------------------------------------------ 2. color de la piel (rubor, labios)
me = body.data
mouth = Vector((0, EC.y, EC.z - 0.066))
nose = min((v.co for v in me.vertices if abs(v.co.x) < 0.012 and mouth.z + 0.012 < v.co.z < EC.z), key=lambda c: c.y)
ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
SK, LP, BL = C["skin"], C["lip"], C["blush"]
for i, v in enumerate(me.vertices):
    p, c = v.co, list(SK)

    def mix(col, t):
        for k in range(3):
            c[k] += (col[k] - c[k]) * t
    if p.y < nose.y + 0.03:
        mix(LP, (1 - smooth(0.7, 1.2, math.hypot(p.x / (0.028 * C["lip_scale"]), (p.z - mouth.z) / (0.011 * C["lip_scale"])))) * 0.9)
    for sx in (1, -1):
        mix(BL, (1 - smooth(0.5, 1.3, math.hypot((p.x - sx * 0.04) / 0.03, (p.z - (EC.z - 0.04)) / 0.025))) * 0.45)
    mix(BL, (1 - smooth(0.6, 1.2, math.hypot(p.x / 0.014, (p.z - nose.z) / 0.012))) * 0.5)
    if abs(p.x) > 0.065 and EC.z - 0.05 < p.z < EC.z + 0.03 and abs(p.y - EC.y) < 0.06:
        mix(BL, 0.5)
    if C["scalp"]:      # sombra de cabeza rapada: casi todo el cráneo salvo la frente
        zf = smooth(EC.z + C["hairline"], EC.z + C["hairline"] + 0.03, p.z) if p.y < EC.y + 0.02 else smooth(EC.z + 0.02, EC.z + 0.045, p.z)
        mix(tuple(h * 0.9 for h in C["hair_color"]), C["scalp"] * zf * (0.8 + 0.2 * n3(p, 350, 7)))
    if C["stubble"] and p.y < EC.y + 0.03:      # barba de pocos días: sombra oscura en mentón, mandíbula y bigote
        wd = C["stubble_wild"]      # 0 = barba prolija; 1 = desprolija (sube a las mejillas, baja al cuello, con zonas ralas)
        jaw = smooth(EC.z - 0.135 - 0.04 * wd, EC.z - 0.095 - 0.03 * wd, p.z) * (1 - smooth(EC.z - 0.058 + 0.03 * wd, EC.z - 0.043 + 0.035 * wd, p.z))
        side = 1 - smooth(0.05 + 0.02 * wd, 0.085 + 0.03 * wd, abs(p.x))
        lip_cut = 1 - 0.7 * (1 - smooth(0.7, 1.2, math.hypot(p.x / (0.028 * C["lip_scale"]), (p.z - mouth.z) / (0.011 * C["lip_scale"]))))
        patch = 1.0 - wd * (0.55 - 0.55 * (n3(p, 90, 6) * 0.5 + 0.5))   # manchones ralos
        mix(tuple(h * 0.5 for h in C["hair_color"]), min(1.0, C["stubble"] * jaw * side * lip_cut * patch * (0.75 + 0.25 * n3(p, 400, 5))))
    ca.data[i].color = (*c, 1)
body.data.materials.append(attr_mat("skin_src", 0.55, 900, 0.25))

# ------------------------------------------------------------------ 3. ojos (iris pintado sobre la malla del pack)
select_only(eyes)
sm_ = eyes.modifiers.new("S", "SUBSURF")
sm_.levels = 2
bpy.ops.object.modifier_apply(modifier=sm_.name)
dm = eyes.modifiers.new("D", "DECIMATE")
dm.ratio, dm.use_collapse_triangulate = 0.05, True
bpy.ops.object.modifier_apply(modifier=dm.name)
em = eyes.data
cen = {}
for s in (1, -1):
    pts = [v.co for v in em.vertices if (v.co.x > 0) == (s > 0)]
    cen[s] = sum(pts, Vector()) / len(pts)
for n_ in list(em.color_attributes):
    em.color_attributes.remove(n_)
ca = em.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
IL, ID = C["iris"]
for i, v in enumerate(em.vertices):
    d = (v.co - cen[1 if v.co.x > 0 else -1]).normalized()
    ang = math.acos(max(-1, min(1, -d.y)))
    if ang < 0.20:
        c = (0.004, 0.004, 0.004)
    elif ang < 0.52:
        t = (ang - 0.20) / 0.32
        c = tuple(IL[k] + (ID[k] - IL[k]) * t for k in range(3))
    elif ang < 0.58:
        c = (0.01, 0.01, 0.01)
    else:
        c = (0.85, 0.82, 0.78)
    ca.data[i].color = (*c, 1)
for p in em.polygons:
    p.use_smooth = True
eyes.data.materials.append(attr_mat("eyes_src", 0.12, 1, 0.0))

# ------------------------------------------------------------------ 4. ropa: color, desgaste y roturas
SHIRT_OBJ = None
if C["outfit"] == "suit":
    cm = clothes.data
    bm = bmesh.new()
    bm.from_mesh(cm)
    isl, k = {}, 0
    for f in bm.faces:
        if f.index in isl:
            continue
        st = [f]
        isl[f.index] = k
        while st:
            x = st.pop()
            for e in x.edges:
                for g in e.link_faces:
                    if g.index not in isl:
                        isl[g.index] = k
                        st.append(g)
        k += 1
    zmax = {}
    for f in bm.faces:
        zmax[isl[f.index]] = max(zmax.get(isl[f.index], -9), f.calc_center_median().z)
    SHIRT = max(zmax, key=zmax.get)
    vis = {v.index: isl[f.index] for f in bm.faces for v in f.verts}
    bm.normal_update()
    for v in bm.verts:   # arrugas
        v.co = v.co + v.normal * (C["shorts_bias"] + 0.004 * n3(v.co, 28, 20) + 0.002 * n3(v.co, 70, 21))
    bnd0 = {v.index for v in bm.verts if v.is_boundary}
    bm.to_mesh(cm)
    bm.free()
    ca = cm.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in cm.vertices:
        p = v.co
        c = list(C["shirt"] if vis[v.index] == SHIRT else C["pants"])
        lum = sum(c) / 3
        f = 0.30 + 0.25 * (n3(p, 6, 30) * 0.5 + 0.5)
        c = [c[i] + (lum * 1.15 - c[i]) * f for i in range(3)]
        d = 0.0
        d += 0.55 * (1 - smooth(-0.75, -0.35, p.z)) if p.z < 0.0 else 0.0
        d += 0.5 * (1 - smooth(0.10, 0.30, p.z)) if p.z > 0.0 else 0.0
        d += 0.5 * max(0.0, n3(p, 10, 31)) ** 1.3 * 1.6
        for cx, cz in ((0.18, -0.28), (-0.17, -0.28)):
            d += 0.5 * (1 - smooth(0.0, 0.09, ((p.x - cx) ** 2 + (p.z - cz) ** 2) ** 0.5))
        if abs(p.x) > 0.28 and p.z > 0.1:
            d += 0.4 * (1 - smooth(0.0, 0.12, abs(abs(p.x) - 0.34)))
        d += 0.55 * max(0, n3(p, 45, 32))
        if v.index in bnd0:
            d += 0.35
        d = min(0.92, max(0.0, d))
        c = [c[i] + (C["dirt"][i] - c[i]) * d for i in range(3)]
        kk = 0.8 + 0.3 * (n3(p, 60, 33) * 0.5 + 0.5)
        ca.data[v.index].color = (c[0] * kk, c[1] * kk, c[2] * kk, 1)
    for p in cm.polygons:
        p.use_smooth = True
    clothes.data.materials.append(attr_mat("cloth_src", 0.95, 500, 0.5))

    if C["tears"]:
        bm = bmesh.new()
        bm.from_mesh(cm)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.faces.ensure_lookup_table()
        isl, k = {}, 0
        for f in bm.faces:
            if f.index in isl:
                continue
            st = [f]
            isl[f.index] = k
            while st:
                x = st.pop()
                for e in x.edges:
                    for g in e.link_faces:
                        if g.index not in isl:
                            isl[g.index] = k
                            st.append(g)
            k += 1
        zm = {}
        for f in bm.faces:
            zm[isl[f.index]] = max(zm.get(isl[f.index], -9), f.calc_center_median().z)
        shirt = max(zm, key=zm.get)
        sv = [v.co for f in bm.faces if isl[f.index] == shirt for v in f.verts]
        HZ = min(p.z for p in sv)
        torso = [p for p in sv if abs(p.x) < 0.15]
        YM = (min(p.y for p in torso) + max(p.y for p in torso)) / 2
        # centros de agujeros del pantalón: vértice de pantalón más cercano al punto objetivo (cara frontal)
        pv = [v.co.copy() for f in bm.faces if isl[f.index] != shirt for v in f.verts]
        holes = []
        for tgt, r, o in ((Vector((-0.17, -0.5, -0.26)), 0.05, 13), (Vector((0.19, -0.5, -0.05)), 0.04, 14)):
            cand = [p for p in pv if p.y < YM and abs(p.x - tgt.x) < 0.1 and abs(p.z - tgt.z) < 0.06]
            if cand:     # si el pantalón no llega a esa altura (shorts), no hay agujero ahí
                holes.append((min(cand, key=lambda p: p.y), r, o))
        kill = []
        for f in bm.faces:
            c = f.calc_center_median()
            d = False
            if isl[f.index] == shirt:
                w = smooth(YM - 0.04, YM + 0.04, c.y)
                if w > 0 and c.z < HZ + w * (0.12 + 0.07 * n3(c, 9, 1) + 0.035 * n3(c, 28, 2) + 0.015 * n3(c, 70, 3)):
                    d = True
                if C["sleeve_cut"] and c.x > 0.34 + 0.05 * n3(c, 12, 3) + 0.02 * n3(c, 45, 4):
                    d = True
            else:
                for c0, r, o in holes:
                    if (c - c0).length < r + 0.025 * n3(c, 40, o) + 0.012 * n3(c, 90, o):
                        d = True
            if d:
                kill.append(f)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.faces.ensure_lookup_table()
        seen, small = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            st, comp = [f], [f]
            seen.add(f.index)
            while st:
                x = st.pop()
                for e in x.edges:
                    for g in e.link_faces:
                        if g.index not in seen:
                            seen.add(g.index)
                            st.append(g)
                            comp.append(g)
            if len(comp) < 20:
                small += comp
        bmesh.ops.delete(bm, geom=small, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(cm)
        bm.free()
        select_only(clothes)
        dm = clothes.modifiers.new("D", "DECIMATE")
        dm.ratio, dm.use_collapse_triangulate = 0.4, True
        bpy.ops.object.modifier_apply(modifier=dm.name)
        for p in cm.polygons:
            p.use_smooth = True
        bm = bmesh.new()
        bm.from_mesh(cm)
        bnd = {v.index for v in bm.verts if v.is_boundary}
        bm.free()
        ca = cm.color_attributes["Col"]
        for i in bnd:
            c = ca.data[i].color
            ca.data[i].color = (c[0] * 0.6, c[1] * 0.6, c[2] * 0.6, 1)


if C["outfit"] == "shorts_tee":
    # shorts = pantalón del traje cortado sobre la rodilla (se descarta la camisa); remera = prenda aparte del pack
    def islands_of(bm):
        isl, k = {}, 0
        for f in bm.faces:
            if f.index in isl:
                continue
            st = [f]
            isl[f.index] = k
            while st:
                x = st.pop()
                for e in x.edges:
                    for g in e.link_faces:
                        if g.index not in isl:
                            isl[g.index] = k
                            st.append(g)
            k += 1
        return isl

    def drop_small(bm, n=20):
        bm.faces.ensure_lookup_table()
        seen, small = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            st, comp = [f], [f]
            seen.add(f.index)
            while st:
                x = st.pop()
                for e in x.edges:
                    for g in e.link_faces:
                        if g.index not in seen:
                            seen.add(g.index)
                            st.append(g)
                            comp.append(g)
            if len(comp) < n:
                small += comp
        bmesh.ops.delete(bm, geom=small, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    def paint_wear(obj, base):
        m_ = obj.data
        zmin_ = min(v.co.z for v in m_.vertices)
        bmx = bmesh.new()
        bmx.from_mesh(m_)
        bnd_ = {v.index for v in bmx.verts if v.is_boundary}
        bmx.free()
        ca_ = m_.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for v in m_.vertices:
            p = v.co
            c = list(base)
            lum = sum(c) / 3
            f = 0.30 + 0.25 * (n3(p, 6, 30) * 0.5 + 0.5)
            c = [c[i] + (lum * 1.15 - c[i]) * f for i in range(3)]
            d = 0.5 * (1 - smooth(zmin_, zmin_ + 0.2, p.z))
            d += 0.5 * max(0.0, n3(p, 10, 31)) ** 1.3 * 1.6 + 0.55 * max(0, n3(p, 45, 32))
            if v.index in bnd_:
                d += 0.5
            d = min(0.92, max(0.0, d))
            c = [c[i] + (C["dirt"][i] - c[i]) * d for i in range(3)]
            kk = 0.8 + 0.3 * (n3(p, 60, 33) * 0.5 + 0.5)
            ca_.data[v.index].color = (c[0] * kk, c[1] * kk, c[2] * kk, 1)
        for pl in m_.polygons:
            pl.use_smooth = True

    def wrinkle_subdivide(bm, bias=0.0):     # bias: empuja la prenda hacia fuera (evita que la piel asome en hombros musculosos)
        bm.normal_update()
        for v in bm.verts:
            v.co = v.co + v.normal * (bias + 0.004 * n3(v.co, 28, 20) + 0.002 * n3(v.co, 70, 21))
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.faces.ensure_lookup_table()

    def decimate(obj, ratio):
        select_only(obj)
        dm_ = obj.modifiers.new("D", "DECIMATE")
        dm_.ratio, dm_.use_collapse_triangulate = ratio, True
        bpy.ops.object.modifier_apply(modifier=dm_.name)
        for pl in obj.data.polygons:
            pl.use_smooth = True

    # --- shorts
    bm = bmesh.new()
    bm.from_mesh(clothes.data)
    isl = islands_of(bm)
    zm = {}
    for f in bm.faces:
        zm[isl[f.index]] = max(zm.get(isl[f.index], -9), f.calc_center_median().z)
    top = max(zm, key=zm.get)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if isl[f.index] == top], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.faces.ensure_lookup_table()
    wrinkle_subdivide(bm, C["shorts_bias"])
    kill = [f for f in bm.faces if (lambda c: c.z < C["shorts_z"] + 0.025 * n3(c, 14, 40) + 0.012 * n3(c, 60, 41))(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    drop_small(bm)
    bm.to_mesh(clothes.data)
    bm.free()
    decimate(clothes, 0.5)
    paint_wear(clothes, C["shorts_color"])
    clothes.data.materials.clear()
    clothes.data.materials.append(attr_mat("cloth_src", 0.95, 500, 0.5))

    # --- remera
    SHIRT_OBJ = load("Clothes", C["tee"], "SurvivorShirt")
    sh = SHIRT_OBJ.data
    bm = bmesh.new()
    bm.from_mesh(sh)
    sv = [v.co for v in bm.verts]
    HZ = min(p.z for p in sv)
    torso = [p for p in sv if abs(p.x) < 0.15]
    YM = (min(p.y for p in torso) + max(p.y for p in torso)) / 2
    wrinkle_subdivide(bm, 0.006)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        if C["tee_crop"] and c.z < HZ + C["tee_crop"] + 0.006 * n3(c, 25, 50):   # remera corta a la cintura
            kill.append(f)
            continue
        w = smooth(YM - 0.04, YM + 0.04, c.y)
        if w > 0 and c.z < HZ + w * (0.05 + 0.04 * n3(c, 9, 1) + 0.025 * n3(c, 28, 2) + 0.012 * n3(c, 70, 3)):
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    drop_small(bm)
    bm.to_mesh(sh)
    bm.free()
    decimate(SHIRT_OBJ, 0.5)
    paint_wear(SHIRT_OBJ, C["tee_color"])
    SHIRT_OBJ.data.materials.clear()
    SHIRT_OBJ.data.materials.append(attr_mat("shirt_src", 0.9, 500, 0.5))
# ------------------------------------------------------------------ 5. pesos del rig + armature
ALL = [body, clothes, brows] + ([lashes] if lashes else []) + ([hair] if hair else []) + extras + ([SHIRT_OBJ] if SHIRT_OBJ else [])
for o in ALL:
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    for g in MIX:
        o.vertex_groups.new(name=g)
    m = o.modifiers.new("DT", "DATA_TRANSFER")
    m.object, m.use_vert_data = ref, True
    m.data_types_verts = {"VGROUP_WEIGHTS"}
    m.vert_mapping = "NEAREST" if o is body else "POLYINTERP_NEAREST"
    m.layers_vgroup_select_src, m.layers_vgroup_select_dst = "ALL", "NAME"
    select_only(o)
    bpy.ops.object.modifier_apply(modifier=m.name)
for o in (eyes, teeth):
    for g in list(o.vertex_groups):
        o.vertex_groups.remove(g)
    vg = o.vertex_groups.new(name="mixamorig:Head")
    vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
PARTS = ALL + [eyes, teeth]
for o in PARTS:
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = rig
    o.parent = rig
    o.matrix_parent_inverse = rig.matrix_world.inverted()
ref.hide_viewport = ref.hide_render = True


def unweighted(o):
    d = {g.index for g in o.vertex_groups if g.name.startswith("mixamorig:")}
    return sum(1 for v in o.data.vertices if sum(g.weight for g in v.groups if g.group in d) < 0.001)


print("SURV: sin peso", {o.name: unweighted(o) for o in PARTS})

# ------------------------------------------------------------------ 6. hornear y materiales finales
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples, sc.cycles.device, sc.render.bake.margin = 4, "CPU", 8


def bake(o, size, tag):
    mat = o.data.materials[0]
    nt = mat.node_tree
    img = bpy.data.images.new(tag + "_albedo", size, size)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.nodes.active = tn
    for n_ in nt.nodes:
        n_.select = n_ == tn
    select_only(o)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True)
    nt.nodes.remove(tn)
    img.pack()
    m = bpy.data.materials.new("Survivor_" + tag)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = {"skin": 0.6, "cloth": 0.95, "shirt": 0.9, "eyes": 0.12}[tag]
    m.use_backface_culling = tag not in ("cloth", "shirt")
    o.data.materials.clear()
    o.data.materials.append(m)


bake(body, C["tex"], "skin")
bake(clothes, C["tex"], "cloth")
if SHIRT_OBJ:
    bake(SHIRT_OBJ, C["tex"], "shirt")
bake(eyes, 512, "eyes")
try:
    sc.render.engine = "BLENDER_EEVEE"
except TypeError:
    sc.render.engine = "BLENDER_EEVEE_NEXT"

# ------------------------------------------------------------------ 7. pies en z=0 y export
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
zmin = min(v.co.z for v in body.evaluated_get(dg).to_mesh().vertices)
rig.location.z -= zmin
bpy.context.view_layer.update()
print("SURV: tris", {o.name: tris(o) for o in PARTS}, "total", sum(tris(o) for o in PARTS))
for w in bpy.context.window_manager.windows:
    for a in w.screen.areas:
        if a.type == "VIEW_3D":
            a.spaces[0].shading.type = "MATERIAL"
if C["out"]:
    assert not os.path.exists(C["out"]), "ya existe: " + C["out"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in PARTS + [rig]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=C["out"], use_selection=True, export_apply=False, export_yup=True, export_image_format="AUTO")
    print("SURV: exportado", C["out"], round(os.path.getsize(C["out"]) / 1e6, 1), "MB")
