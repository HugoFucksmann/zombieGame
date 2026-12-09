"""Personaje jugable base ("héroe"): humano MPFB realista, rig Mixamo, piel PBR horneada, ojos y dientes propios.

Uso (desde la raíz del proyecto, con rutas ABSOLUTAS en Windows/Git Bash):
  blender --background --python tools/blender/build_hero_base.py -- --out <ruta.glb> [--render <prefijo>]
          [--gender male|female] [--tex-dir <dir>] [--tex 2048] [--jpeg] [--no-bake] [--seed 1]

Partes exportadas (todas con el rig `mixamorig:*`, misma estructura que los mutados):
  HeroBody (piel: albedo/normal/roughness horneados), HeroUnderwear (ropa interior base), HeroEyes (color por
  vértice: iris, pupila, limbo, esclerótica), HeroTeeth (dientes + lengua).
Convenciones: Z arriba, mira a -Y, izquierda del personaje = +X. `--jpeg` solo para visores web (Godot no importa
el albedo JPEG embebido: el GLB de juego debe ir en PNG).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, kdtree, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER = arg("--render")
GENDER = arg("--gender", "male")
FEMALE = GENDER == "female"
SEED = int(arg("--seed", "1"))
TEX = int(arg("--tex", "2048"))
TEX_DIR = arg("--tex-dir") or (os.path.dirname(OUT) if OUT else None)
DO_BAKE = "--no-bake" not in argv
USE_JPEG = "--jpeg" in argv
ASSETS = arg("--assets", "C:/Users/hugof/Downloads/makehuman_system_assets_cc0")   # pack CC0 de MakeHuman ya descargado
PRESET = arg("--preset")
rng = random.Random(SEED)

# Personajes: skin = tono base lineal; hair_tint multiplica la textura de pelo (>1 aclara); iris = (oscuro, claro)
BROWN = ((0.045, 0.024, 0.010), (0.13, 0.07, 0.025))
BLUE = ((0.03, 0.07, 0.10), (0.07, 0.16, 0.19))
GREEN = ((0.03, 0.06, 0.03), (0.09, 0.15, 0.06))
PRESETS = {
    "leo":    dict(gender="male", muscle=0.62, weight=0.48, height=0.52, skin=(0.62, 0.42, 0.33), hair="short02", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow003", lashes="eyelashes01", clothes=["male_casualsuit03"], shoes="shoes01", iris=BROWN),
    "marcus": dict(gender="male", muscle=0.78, weight=0.55, height=0.60, skin=(0.19, 0.115, 0.08), hair="short04", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow006", lashes="eyelashes01", clothes=["male_worksuit01"], shoes="shoes04", iris=BROWN),
    "diego":  dict(gender="male", muscle=0.45, weight=0.38, height=0.50, skin=(0.42, 0.26, 0.17), hair="short03", hair_tint=(0.8, 0.8, 0.8), brows="eyebrow001", lashes="eyelashes02", clothes=["male_casualsuit05"], shoes="shoes02", iris=GREEN),
    "ana":    dict(gender="female", muscle=0.40, weight=0.42, height=0.45, skin=(0.66, 0.45, 0.36), hair="ponytail01", hair_tint=(1.5, 1.3, 1.0), brows="eyebrow002", lashes="eyelashes03", clothes=["female_casualsuit01"], shoes="shoes03", iris=BLUE),
    "mia":    dict(gender="female", muscle=0.55, weight=0.40, height=0.50, skin=(0.21, 0.125, 0.09), hair="afro01", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow004", lashes="eyelashes04", clothes=["female_sportsuit01"], shoes="shoes05", iris=BROWN),
    "clara":  dict(gender="female", muscle=0.35, weight=0.46, height=0.42, skin=(0.50, 0.31, 0.23), hair="bob01", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow008", lashes="eyelashes02", clothes=["female_casualsuit02"], shoes="shoes06", iris=BROWN),
}
PRESETS.update({
    "viktor": dict(gender="male", muscle=0.7, weight=0.58, height=0.58, skin=(0.55, 0.36, 0.28), hair="culturalibre_hair_01", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow005", lashes="eyelashes01",
                   items=["toigo_fisherman_sweater", "cortu_cargo_pants", "toigo_ankle_boots_male", "wdg_scruffy_beard"], iris=GREEN),
    "kane":   dict(gender="male", muscle=0.72, weight=0.5, height=0.55, skin=(0.32, 0.2, 0.14), hair=None, hair_tint=(1, 1, 1), brows="eyebrow002", lashes="eyelashes01",
                   items=["culturalibre_hero_suit_2", "culturalibre_hero_boots_2", "culturalibre_hero-heroine_gloves_2", "mrgreaterthan_m1_helmet"], iris=BROWN),
    "raven":  dict(gender="female", muscle=0.45, weight=0.38, height=0.48, skin=(0.60, 0.40, 0.31), hair="toigo_blunt_bob", hair_tint=(0.35, 0.35, 0.4), brows="eyebrow009", lashes="eyelashes03",
                   items=["culturalibre_heroine_suit_2", "culturalibre_heroine_boots_1", "culturalibre_hero-heroine_gloves_1", "joepal_medical_mouth_protection"], iris=BLUE),
    "nora":   dict(gender="female", muscle=0.4, weight=0.45, height=0.45, skin=(0.45, 0.28, 0.2), hair="elvs_reverse_french_braid_bun", hair_tint=(1.0, 1.0, 1.0), brows="eyebrow003", lashes="eyelashes02",
                   items=["toigo_turtleneck_halter_top", "cortu_cargo_pants", "toigo_ankle_boots_female", "kwnet_at_optical_glasses"], iris=GREEN),
})
P = PRESETS.get(PRESET) if PRESET else None
if P:
    GENDER = P["gender"]
    FEMALE = GENDER == "female"

bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
from bl_ext.blender_org.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.blender_org.mpfb.services.targetservice import TargetService  # noqa: E402


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ================================================================ 1. cuerpo base
macro = TargetService.get_default_macro_info_dict()
if P:
    macro.update({"gender": 0.0 if FEMALE else 1.0, "age": 0.5, "muscle": P["muscle"], "weight": P["weight"], "proportions": 0.55, "height": P["height"]})
elif FEMALE:
    macro.update({"gender": 0.0, "age": 0.5, "muscle": 0.40, "weight": 0.42, "proportions": 0.55, "height": 0.45})
else:
    macro.update({"gender": 1.0, "age": 0.5, "muscle": 0.68, "weight": 0.50, "proportions": 0.55, "height": 0.52})
body = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                 feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
body.name = "HeroBody"
# pequeños ajustes de carácter (sin deformar: es la base neutra)
EXTRA = [("neck-scale-vert-incr", 0.15), ("torso-vshape-incr", 0.4 if not FEMALE else 0.0)]
for name, w in EXTRA:
    path = TargetService.target_full_path(name)
    if path and w > 0:
        TargetService.load_target(body, path, weight=w, name=name)
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
mesh = body.data
vg = {g.name: g.index for g in body.vertex_groups}


def group_center(name):
    idx = vg[name]
    pts = [v.co for v in mesh.vertices if any(g.group == idx for g in v.groups)]
    return sum(pts, Vector()) / len(pts)


body_idx = vg["body"]
L_EYE, R_EYE = group_center("joint-l-eye"), group_center("joint-r-eye")
eye_c = (L_EYE + R_EYE) / 2
mouth_c = group_center("joint-mouth")
bb = [Vector(c) for c in body.bound_box]
z_min, z_max = min(v.z for v in bb), max(v.z for v in bb)
H = z_max - z_min
# puntos de referencia de la cara para el material (en coordenadas de objeto de la piel)
nose_tip = min((v.co for v in mesh.vertices if abs(v.co.x) < 0.012 and mouth_c.z + 0.01 < v.co.z < eye_c.z), key=lambda c: c.y)
ear_band = [v.co for v in mesh.vertices if eye_c.z - 0.055 < v.co.z < eye_c.z + 0.02 and abs(v.co.y - eye_c.y) < 0.06]
ear_l = max(ear_band, key=lambda c: c.x)
ear_r = min(ear_band, key=lambda c: c.x)

# ================================================================ 2. rig Mixamo
arm = HumanService.add_builtin_rig(body, "mixamo", import_weights=True)
print("HERO: rig", arm.name, len(arm.data.bones), "huesos")
bpy.context.view_layer.update()
vg = {g.name: g.index for g in body.vertex_groups}

# ---- activos del pack MakeHuman (pelo, pestañas, cejas, ropa, zapatos): se ajustan a la malla base completa ANTES de borrar helpers
import glob  # noqa: E402


CACHE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets_cache", "packs")


def find_mhclo(name):
    """Busca `<name>/<name>.mhclo` en el pack base y en los packs descargados (tools/assets_cache/packs/*)."""
    hits = glob.glob(f"{ASSETS}/*/{name}/{name}.mhclo") + glob.glob(f"{CACHE}/*/*/{name}/{name}.mhclo")
    if not hits:
        raise FileNotFoundError("asset no encontrado: " + name)
    return hits[0].replace("\\", "/")


def load_asset(kind, folder, name):
    mhclo = find_mhclo(name)
    obj = HumanService.add_mhclo_asset(mhclo, body, asset_type=kind, subdiv_levels=0, material_type="NONE",
                                       set_up_rigging=True, interpolate_weights=True, import_subrig=False, import_weights=False)
    obj.name = f"Hero_{name}"
    for m in list(obj.modifiers):
        if m.type != "ARMATURE":
            obj.modifiers.remove(m)
    obj.data.materials.clear()
    return obj, os.path.dirname(mhclo)


EXTRA_OBJS = []
ASSET_SPECS = []
CLOTHED = False
if P:
    tint = P["hair_tint"]
    for kind, folder, key, tnt, alpha, rough in (("Hair", "hair", "hair", tint, True, 0.55), ("Eyebrows", "eyebrows", "brows", tint, True, 0.6),
                                                  ("Eyelashes", "eyelashes", "lashes", (0.5, 0.5, 0.5), True, 0.6)):
        if not P.get(key):
            continue
        o_, d_ = load_asset(kind, folder, P[key])
        ASSET_SPECS.append((o_, d_, tnt, alpha, rough, min(TEX, 1024)))
        EXTRA_OBJS.append(o_)
    for nm_ in P.get("clothes", []):
        o_, d_ = load_asset("Clothes", "clothes", nm_)
        ASSET_SPECS.append((o_, d_, (1, 1, 1), False, 0.85, min(TEX, 2048)))
        EXTRA_OBJS.append(o_)
        CLOTHED = True
    for it in P.get("items", []):
        o_, d_ = load_asset("Clothes", "clothes", it[0] if isinstance(it, (tuple, list)) else it)
        itint = it[1] if isinstance(it, (tuple, list)) else (1, 1, 1)
        ASSET_SPECS.append((o_, d_, itint, False, 0.8, min(TEX, 1024)))
        EXTRA_OBJS.append(o_)
        CLOTHED = True
    if P.get("shoes"):
        o_, d_ = load_asset("Clothes", "clothes", P["shoes"])
        ASSET_SPECS.append((o_, d_, (1, 1, 1), False, 0.6, min(TEX, 1024)))
        EXTRA_OBJS.append(o_)
    bpy.context.view_layer.update()
    print("HERO: activos", [(o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in EXTRA_OBJS])

# máscara de uñas: peso en las falanges distales de los dedos (para tinte de uña)
nail_groups = [n for n in vg if n.startswith("mixamorig:") and "Hand" in n and n.endswith("4")]


def weight_of(v, names):
    idx = [vg[n] for n in names if n in vg]
    return min(1.0, sum(g.weight for g in v.groups if g.group in idx))


# ================================================================ 3. ojos, dientes y limpieza de helpers
def extract(name, groups, subdiv=0):
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    bpy.context.scene.collection.objects.link(obj)
    gi = [obj.vertex_groups[g].index for g in groups]
    bm_ = bmesh.new()
    bm_.from_mesh(obj.data)
    dl = bm_.verts.layers.deform.verify()
    bmesh.ops.delete(bm_, geom=[v for v in bm_.verts if not any(g in v[dl] for g in gi)], context="VERTS")
    bm_.to_mesh(obj.data)
    bm_.free()
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    head = obj.vertex_groups.new(name="mixamorig:Head")
    head.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    if subdiv:
        sm = obj.modifiers.new("Smooth", "SUBSURF")
        sm.levels = subdiv
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=sm.name)
    for pl in obj.data.polygons:
        pl.use_smooth = True
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


eyes = extract("HeroEyes", ["helper-l-eye", "helper-r-eye"], subdiv=2)
teeth = extract("HeroTeeth", ["helper-upper-teeth", "helper-lower-teeth"], subdiv=1)
tongue = extract("HeroTongue", ["helper-tongue"], subdiv=1)

bm = bmesh.new()
bm.from_mesh(mesh)
dl = bm.verts.layers.deform.verify()
bmesh.ops.delete(bm, geom=[v for v in bm.verts if body_idx not in v[dl]], context="VERTS")
bm.to_mesh(mesh)
bm.free()
mesh.update()
for pl in mesh.polygons:
    pl.use_smooth = True
print("HERO: piel", len(mesh.vertices), "verts,", sum(len(p.vertices) - 2 for p in mesh.polygons), "tris")


def paint(obj, fn):
    ca = obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(obj.data.vertices):
        ca.data[i].color = fn(v.co)


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


IRIS, IRIS_LIGHT = P["iris"] if P else (BROWN if not FEMALE else BLUE)
EYE_R = (L_EYE - R_EYE).length * 0.0 + 0.0126


def eye_color(co):
    c = L_EYE if co.x > eye_c.x else R_EYE
    d = (co - c)
    d = d.normalized() if d.length > 0 else Vector((0, -1, 0))
    front = max(0.0, -d.y)                                   # coseno al eje de la mirada
    ang = math.acos(min(1.0, front))
    sclera = lerp3((0.62, 0.60, 0.57), (0.50, 0.27, 0.24), sstep(0.5, 1.0, abs(d.x)) * 0.55)   # venas hacia las comisuras
    r_iris = math.radians(31)
    if ang < r_iris:
        t = ang / r_iris
        fib = 0.5 + 0.5 * noise.noise(Vector((math.atan2(d.z, d.x) * 3.0, t * 4.0, 1.3)))
        col = lerp3(IRIS, IRIS_LIGHT, sstep(0.2, 0.85, t) * (0.4 + 0.6 * fib))
        col = lerp3(col, (0.03, 0.02, 0.015), sstep(0.78, 1.0, t))                      # limbo oscuro
        if ang < math.radians(10.5):
            col = lerp3(col, (0.005, 0.004, 0.004), sstep(math.radians(11.5), math.radians(8.0), ang))   # pupila
        return (*col, 1)
    k = sstep(r_iris, r_iris + math.radians(5), ang)
    return (*lerp3((0.03, 0.02, 0.015), sclera, k), 1)


paint(eyes, eye_color)
paint(teeth, lambda co: (0.62, 0.55, 0.42, 1))
paint(tongue, lambda co: (0.42, 0.14, 0.14, 1))
bpy.ops.object.select_all(action="DESELECT")
teeth.select_set(True)
tongue.select_set(True)
bpy.context.view_layer.objects.active = teeth
bpy.ops.object.join()
teeth.name = "HeroTeeth"

# ================================================================ 4. ropa interior base (malla aparte, pegada a la piel)
Z0 = z_min


def make_cloth(name, keep, offset, lines=()):
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    bpy.context.scene.collection.objects.link(obj)
    for ca_ in list(obj.data.color_attributes):
        obj.data.color_attributes.remove(ca_)
    b2 = bmesh.new()
    b2.from_mesh(obj.data)
    b2.normal_update()
    for v in b2.verts:
        v.co += v.normal * offset
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(b2, geom=[v for v in b2.verts if not v.link_faces], context="VERTS")
    for v in b2.verts:   # bordes limpios: los vértices de borde se ajustan a la línea de corte más cercana
        if any(e.is_boundary for e in v.link_edges) and lines:
            ln = min(lines, key=lambda z: abs(v.co.z - z))
            if abs(v.co.z - ln) < 0.04:
                v.co.z = ln
    b2.to_mesh(obj.data)
    b2.free()
    return obj


def hem(x, y, base, amp):
    """Borde casi recto con una leve ondulación (costura, no rasgado)."""
    return base + amp * math.sin(x * 41 + 0.7) * 0.5


briefs_top = H * (0.545 if not FEMALE else 0.535)
briefs_bot = H * (0.395 if not FEMALE else 0.46)
under = make_cloth("HeroUnderwear",
                   lambda c: (briefs_top > c.z - Z0 > briefs_bot and abs(c.x) < 0.30)
                   or (FEMALE and H * 0.745 > c.z - Z0 > H * 0.675 and abs(c.x) < 0.19),
                   0.004, lines=[Z0 + briefs_top, Z0 + briefs_bot] + ([Z0 + H * 0.745, Z0 + H * 0.675] if FEMALE else []))
for pl in under.data.polygons:
    pl.use_smooth = True
bpy.ops.object.select_all(action="DESELECT")
under.select_set(True)
bpy.context.view_layer.objects.active = under
so = under.modifiers.new("Solidify", "SOLIDIFY")
so.thickness = 0.0025
so.offset = -1.0
bpy.ops.object.modifier_apply(modifier=so.name)
mod = under.modifiers.new("Armature", "ARMATURE")
mod.object = arm

# ================================================================ 5. materiales procedurales + horneado


def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m


class NB:
    """Ayudante mínimo para armar nodos."""

    def __init__(self, mat):
        self.N, self.L = mat.node_tree.nodes, mat.node_tree.links
        self.tc = self.N.new("ShaderNodeTexCoord")

    def node(self, kind, **props):
        n = self.N.new(kind)
        for k, val in props.items():
            setattr(n, k, val)
        return n

    def noise(self, scale, detail=6.0, rough=0.55, distort=0.0):
        n = self.node("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distort
        self.L.new(self.tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Fac"]

    def voronoi(self, scale):
        n = self.node("ShaderNodeTexVoronoi")
        n.feature = "F1"
        n.inputs["Scale"].default_value = scale
        self.L.new(self.tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Distance"]

    def ramp(self, src, stops):
        r = self.node("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        while len(els) < len(stops):
            els.new(0.5)
        for e, (pos, col) in zip(els, stops):
            e.position, e.color = pos, col
        self.L.new(src, r.inputs["Fac"])
        return r.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        mx = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        if isinstance(fac, (int, float)):
            mx.inputs["Factor"].default_value = fac
        else:
            self.L.new(fac, mx.inputs["Factor"])
        for i, s_ in ((6, a), (7, b)):
            if isinstance(s_, tuple):
                mx.inputs[i].default_value = s_
            else:
                self.L.new(s_, mx.inputs[i])
        return mx.outputs[2]

    def math(self, op, a, b=None):
        m = self.node("ShaderNodeMath", operation=op)
        self.L.new(a, m.inputs[0]) if not isinstance(a, (int, float)) else setattr(m.inputs[0], "default_value", a)
        if b is not None:
            self.L.new(b, m.inputs[1]) if not isinstance(b, (int, float)) else setattr(m.inputs[1], "default_value", b)
        return m.outputs[0]

    def blob(self, center, radii, soft=0.35):
        """Máscara elíptica 1 dentro / 0 fuera en coordenadas de objeto."""
        sub = self.node("ShaderNodeVectorMath", operation="SUBTRACT")
        sub.inputs[1].default_value = tuple(center)
        self.L.new(self.tc.outputs["Object"], sub.inputs[0])
        dv = self.node("ShaderNodeVectorMath", operation="DIVIDE")
        dv.inputs[1].default_value = tuple(radii)
        self.L.new(sub.outputs[0], dv.inputs[0])
        ln = self.node("ShaderNodeVectorMath", operation="LENGTH")
        self.L.new(dv.outputs[0], ln.inputs[0])
        return self.ramp(ln.outputs["Value"], [(1.0 - soft, (1, 1, 1, 1)), (1.0, (0, 0, 0, 1))])


def ao_nodes(b, dist):
    n = b.node("ShaderNodeAmbientOcclusion")
    n.samples = 16
    n.inputs["Distance"].default_value = dist
    ao = n.outputs["AO"]
    cav = b.ramp(ao, [(0.2, (1, 1, 1, 1)), (0.9, (0, 0, 0, 1))])
    return ao, cav


def skin_material():
    m = new_mat("HeroSkin")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    att = b.node("ShaderNodeAttribute", attribute_name="Col")
    nail = att.outputs["Fac"]
    ao, cav = ao_nodes(b, 0.06)
    ex, ey, ez = L_EYE.x, eye_c.y, eye_c.z
    # tono base y variación suave de enrojecimiento / amarilleo
    base = (*P["skin"], 1) if P else ((0.50, 0.31, 0.23, 1) if not FEMALE else (0.55, 0.36, 0.28, 1))
    col = b.mix(b.ramp(b.noise(2.2, 4), [(0.35, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), base, tuple(min(1.0, c * 1.1) for c in base[:3]) + (1,))
    col = b.mix(b.math("MULTIPLY", b.ramp(b.noise(7.0, 5), [(0.4, (0, 0, 0, 1)), (0.75, (1, 1, 1, 1))]), 0.35), col, (0.58, 0.28, 0.22, 1))
    # rubor: mejillas, nariz, orejas, nudillos/codos (por cavidad inversa leve)
    for c, r in (((ex * 1.1, ey - 0.01, ez - 0.045), (0.032, 0.03, 0.028)), ((-ex * 1.1, ey - 0.01, ez - 0.045), (0.032, 0.03, 0.028)),
                 ((nose_tip.x, nose_tip.y + 0.004, nose_tip.z), (0.015, 0.015, 0.014)),
                 ((ear_l.x, ear_l.y, ear_l.z), (0.018, 0.03, 0.035)), ((ear_r.x, ear_r.y, ear_r.z), (0.018, 0.03, 0.035))):
        col = b.mix(b.math("MULTIPLY", b.blob(c, r), 0.45), col, (0.62, 0.24, 0.20, 1))
    # labios
    lips = b.blob((0, mouth_c.y - 0.004, mouth_c.z + 0.004), (0.027, 0.02, 0.0105), 0.4)
    col = b.mix(b.math("MULTIPLY", lips, 0.85), col, (0.50, 0.20, 0.19, 1))
    # ojeras y cuencas: sombra azulada/violácea
    for sx in (1, -1):
        col = b.mix(b.math("MULTIPLY", b.blob((sx * ex, ey - 0.006, ez - 0.012), (0.026, 0.03, 0.017)), 0.35), col, (0.30, 0.19, 0.20, 1))
    # cejas
    brow_noise = b.ramp(b.noise(900.0, 2), [(0.30, (0.2, 0.2, 0.2, 1)), (0.6, (1, 1, 1, 1))])
    brow = b.math("MULTIPLY", b.math("ADD", b.blob((ex * 1.0, ey - 0.012, ez + 0.018), (0.026, 0.03, 0.0048), 0.5),
                                      b.blob((-ex * 1.0, ey - 0.012, ez + 0.018), (0.026, 0.03, 0.0048), 0.5)), brow_noise)
    col = b.mix(b.math("MULTIPLY", brow, 0.0 if P else 0.92), col, (0.045, 0.028, 0.02, 1))
    # barba/cuero cabelludo rapado: puntos oscuros (solo hombres en la cara; cuero cabelludo ambos)
    pts = b.ramp(b.voronoi(1100.0), [(0.0, (1, 1, 1, 1)), (0.35, (0, 0, 0, 1))])
    scalp_z = b.math("ADD", sep.outputs["Z"], b.math("MULTIPLY", b.math("SUBTRACT", b.noise(60.0, 3), 0.5), 0.016))
    scalp = b.ramp(scalp_z, [(ez + 0.038, (0, 0, 0, 1)), (ez + 0.062, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", b.math("MULTIPLY", scalp, b.math("ADD", b.math("MULTIPLY", pts, 0.9), 0.35)), 0.0 if P else 1.0), col, (0.06, 0.04, 0.03, 1))
    if not FEMALE:
        beard = b.blob((0, ey - 0.01, mouth_c.z - 0.02), (0.088, 0.13, 0.062), 0.6)
        no_lip = b.ramp(lips, [(0.0, (1, 1, 1, 1)), (0.6, (0, 0, 0, 1))])
        col = b.mix(b.math("MULTIPLY", b.math("MULTIPLY", beard, no_lip), b.math("MULTIPLY", pts, 0.8)), col, (0.07, 0.05, 0.04, 1))
    # pecas / lunares dispersos
    fr = b.ramp(b.voronoi(180.0), [(0.0, (1, 1, 1, 1)), (0.1, (0, 0, 0, 1))])
    frm = b.ramp(b.noise(3.0, 2), [(0.55, (0, 0, 0, 1)), (0.75, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", b.math("MULTIPLY", fr, frm), 0.55), col, (0.36, 0.20, 0.13, 1))
    # venas sutiles (antebrazos, manos, pies) y capilares
    vn = b.math("ABSOLUTE", b.math("SUBTRACT", b.noise(16.0, 3, 0.5, 1.2), 0.5))
    veins = b.ramp(vn, [(0.0, (1, 1, 1, 1)), (0.03, (0, 0, 0, 1))])
    col = b.mix(b.math("MULTIPLY", veins, 0.22), col, (0.30, 0.30, 0.38, 1))
    # uñas: tinte rosado y más claro
    col = b.mix(b.math("MULTIPLY", nail, 0.55), col, (0.72, 0.50, 0.46, 1))
    # suciedad mínima en pies, y cavidades más oscuras (sin exagerar: es la base limpia)
    dirt = b.ramp(sep.outputs["Z"], [(z_min + 0.03, (1, 1, 1, 1)), (z_min + 0.09, (0, 0, 0, 1))])
    col = b.mix(b.math("MULTIPLY", dirt, 0.3), col, (0.22, 0.15, 0.11, 1))
    col = b.mix(b.math("MULTIPLY", cav, 0.28), col, (0.28, 0.12, 0.10, 1))
    col = b.mix(1.0, col, b.ramp(ao, [(0.0, (0.72, 0.72, 0.72, 1)), (0.8, (1, 1, 1, 1))]), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    # relieve: poros finos + microarrugas + arrugas de expresión en frente y comisuras
    pores = b.ramp(b.voronoi(520.0), [(0.0, (0, 0, 0, 1)), (0.25, (1, 1, 1, 1))])
    h1 = b.noise(160.0, 3)
    h2 = b.noise(40.0, 6)
    height = b.math("ADD", b.math("ADD", b.math("MULTIPLY", pores, 0.5), b.math("MULTIPLY", h1, 0.3)), b.math("MULTIPLY", h2, 0.2))
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.13
    bump.inputs["Distance"].default_value = 0.004
    b.L.new(height, bump.inputs["Height"])
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # rugosidad: piel seca ~0.55, brillo en zona T / nariz / frente, labios húmedos
    rough = b.ramp(b.noise(26.0, 4), [(0.3, (0.46, 0.46, 0.46, 1)), (0.7, (0.64, 0.64, 0.64, 1))])
    oil = b.math("MAXIMUM", b.blob((0, ey - 0.012, ez + 0.03), (0.05, 0.05, 0.05), 0.6), b.blob((nose_tip.x, nose_tip.y, nose_tip.z), (0.02, 0.025, 0.04), 0.6))
    rough = b.mix(b.math("MULTIPLY", oil, 0.5), rough, (0.34, 0.34, 0.34, 1))
    rough = b.mix(b.math("MULTIPLY", lips, 0.9), rough, (0.30, 0.30, 0.30, 1))
    b.L.new(rough, bsdf.inputs["Roughness"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.14
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def cloth_material():
    m = new_mat("HeroUnderwearMat")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    ao, cav = ao_nodes(b, 0.04)
    color = (0.075, 0.08, 0.09)
    col = b.ramp(b.noise(30.0, 6), [(0.35, (*[c * 0.7 for c in color], 1)), (0.7, (*color, 1))])
    weave = b.ramp(b.math("ABSOLUTE", b.math("SINE", b.math("MULTIPLY", sep.outputs["Z"], 1400.0))), [(0.0, (0.85, 0.85, 0.85, 1)), (1.0, (1, 1, 1, 1))])
    col = b.mix(1.0, col, weave, "MULTIPLY")
    col = b.mix(1.0, col, b.ramp(ao, [(0.0, (0.5, 0.5, 0.5, 1)), (0.8, (1, 1, 1, 1))]), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.4
    bump.inputs["Distance"].default_value = 0.002
    b.L.new(b.math("ADD", b.noise(180.0, 2, 0.4), b.math("MULTIPLY", weave, 0.5)), bump.inputs["Height"])
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.85
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def vertex_color_material(name, rough, coat=0.0, spec=0.5):
    m = new_mat(name)
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    att = b.node("ShaderNodeAttribute", attribute_name="Col")
    b.L.new(att.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    if coat:
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.03
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def set_mat(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)


def bake_set(obj, mat, tag, size):
    """Hornea albedo / normal / roughness del material procedural y devuelve un material con imágenes."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 10
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    imgs = {}
    for kind, cs, sz in (("DIFFUSE", "sRGB", size), ("NORMAL", "Non-Color", size), ("ROUGHNESS", "Non-Color", max(512, size // 2))):
        img = bpy.data.images.new(f"{tag}_{kind.lower()}", sz, sz)
        img.colorspace_settings.name = cs
        tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        mat.node_tree.nodes.active = tn
        for n_ in mat.node_tree.nodes:
            n_.select = (n_.name == tn.name)
        kw = {"pass_filter": {"COLOR"}} if kind == "DIFFUSE" else {}
        bpy.ops.object.bake(type=kind, use_clear=True, **kw)
        mat.node_tree.nodes.remove(tn)
        if TEX_DIR:
            os.makedirs(TEX_DIR, exist_ok=True)
            ext = "jpg" if (USE_JPEG and kind != "NORMAL") else "png"
            img.filepath_raw = os.path.join(TEX_DIR, f"{tag}_{kind.lower()}.{ext}")
            img.file_format = "JPEG" if ext == "jpg" else "PNG"
            scene.render.image_settings.quality = 90
            img.save()
        else:
            img.pack()
        imgs[kind] = img
    fm = new_mat(tag + "_baked")
    b = NB(fm)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    for kind, sock in (("DIFFUSE", "Base Color"), ("ROUGHNESS", "Roughness")):
        t = b.node("ShaderNodeTexImage")
        t.image = imgs[kind]
        b.L.new(t.outputs["Color"], bsdf.inputs[sock])
    tn_ = b.node("ShaderNodeTexImage")
    tn_.image = imgs["NORMAL"]
    nm = b.node("ShaderNodeNormalMap")
    b.L.new(tn_.outputs["Color"], nm.inputs["Color"])
    b.L.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.08
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return fm


def shrink_image(img, size):
    if img.size[0] > size:
        img.scale(size, size)


def asset_material(obj, adir, tint=(1, 1, 1), alpha=False, rough=0.8, tex_size=1024):
    tag = os.path.basename(adir)
    dif = nor = None
    for mh in glob.glob(adir + "/*.mhmat"):
        for line in open(mh, encoding="utf-8", errors="ignore"):
            parts = line.strip().split(None, 1)
            if parts == ["transparent", "True"]:
                alpha = True
            if len(parts) == 2 and parts[0] in ("diffuseTexture", "normalmapTexture"):
                fp = os.path.join(adir, parts[1].strip())
                if os.path.exists(fp):
                    if parts[0] == "diffuseTexture":
                        dif = dif or fp
                    else:
                        nor = nor or fp
    if dif is None:   # sin textura: color plano gris
        files = glob.glob(adir + "/*.png")
        dif = files[0] if files else None
    m = new_mat("M_" + tag)
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    uv = b.node("ShaderNodeUVMap")
    uv.uv_map = obj.data.uv_layers[0].name
    if dif is None:
        bsdf.inputs["Base Color"].default_value = (*[0.5 * c for c in tint], 1)
        bsdf.inputs["Roughness"].default_value = rough
        b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        obj.data.materials.append(m)
        return
    t = b.node("ShaderNodeTexImage")
    t.image = bpy.data.images.load(dif)
    shrink_image(t.image, tex_size)
    if not alpha and USE_JPEG:
        t.image.file_format = "JPEG"
    b.L.new(uv.outputs["UV"], t.inputs["Vector"])
    col = t.outputs["Color"]
    if tint != (1, 1, 1):
        col = b.mix(1.0, col, (*tint, 1), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    if alpha:
        b.L.new(t.outputs["Alpha"], bsdf.inputs["Alpha"])
        try:
            m.blend_method = "CLIP"
            m.alpha_threshold = 0.5
        except Exception:
            pass
    if nor and not USE_JPEG:
        tn_ = b.node("ShaderNodeTexImage")
        tn_.image = bpy.data.images.load(nor)
        tn_.image.colorspace_settings.name = "Non-Color"
        shrink_image(tn_.image, tex_size)
        b.L.new(uv.outputs["UV"], tn_.inputs["Vector"])
        nm = b.node("ShaderNodeNormalMap")
        b.L.new(tn_.outputs["Color"], nm.inputs["Color"])
        b.L.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = rough
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    obj.data.materials.append(m)
    for pl in obj.data.polygons:
        pl.use_smooth = True


for spec in ASSET_SPECS:
    asset_material(*spec)

# máscara de uñas en la piel (atributo "Col": 1 en falanges distales de los dedos, suavizado)
nl = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for v in mesh.vertices:
    w = weight_of(v, nail_groups)
    nl.data[v.index].color = (w, w, w, 1)

set_mat(body, skin_material())
set_mat(under, cloth_material())
if CLOTHED:
    bpy.data.objects.remove(under)
    under = None
set_mat(eyes, vertex_color_material("EyeMat", 0.03, coat=1.0))
set_mat(teeth, vertex_color_material("TeethMat", 0.35))
if DO_BAKE:
    final = {body: bake_set(body, body.data.materials[0], "hero_skin", TEX)}
    if under is not None:
        final[under] = bake_set(under, under.data.materials[0], "hero_underwear", max(512, TEX // 2))
    for obj, fm in final.items():
        set_mat(obj, fm)
    print("HERO: horneado")

# ================================================================ 6. pies en z=0, escena, render
bpy.context.view_layer.update()
zmin_w = min(v.co.z for v in mesh.vertices)
arm.location.z -= zmin_w
bpy.context.view_layer.update()
HW = max(v.co.z for v in mesh.vertices) - zmin_w
HEAD_Z = eye_c.z - zmin_w
print("HERO: altura", round(HW, 3), "m")

scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in {"LIGHT", "CAMERA"} or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)
world = bpy.data.worlds.new("W") if not scene.world else scene.world
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.07, 0.075, 0.08, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
for nm_, loc, en, rot, sz in (("key", (-2.5, -3.0, 3.0), 260, (55, 0, -40), 2.5), ("fill", (3.0, -2.5, 1.5), 90, (75, 0, 50), 3.0),
                              ("rim", (2.5, 3.0, 2.5), 200, (-125, 0, -35), 2.0)):
    ld = bpy.data.lights.new(nm_, "AREA")
    ld.energy, ld.size = en, sz
    lo = bpy.data.objects.new(nm_, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = tuple(math.radians(a) for a in rot)
cam_d = bpy.data.cameras.new("cam")
cam = bpy.data.objects.new("cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 800, 1100
for attr_, val_ in (('taa_render_samples', 64), ('use_raytracing', True), ('use_shadows', True)):
    try:
        setattr(scene.eevee, attr_, val_)
    except Exception:
        pass
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"

if RENDER:
    shots = [("front", 0, 3.4, 50, HW * 0.5), ("q3", 40, 3.4, 50, HW * 0.5), ("back", 180, 3.4, 50, HW * 0.5),
             ("side", 90, 3.4, 50, HW * 0.5), ("face", 20, 0.75, 70, HEAD_Z - 0.01), ("profile", 90, 0.75, 70, HEAD_Z - 0.01),
             ("eyes", 0, 0.32, 70, HEAD_Z)]
    for tag, ang, dist, lens, zc in shots:
        cam_d.lens = lens
        a = math.radians(ang)
        center = Vector((0, eye_c.y if tag in ("face", "profile", "eyes") else 0, zc))
        cam.location = center + Vector((-math.sin(a), -math.cos(a), 0)) * dist
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_{tag}.png"
        bpy.ops.render.render(write_still=True)


# ================================================================ 7. export
def fix_unweighted(obj):
    """Vértices sin peso en huesos mixamorig:* -> el exportador crea `neutral_bone` y Godot los estira."""
    deform = {g.index for g in obj.vertex_groups if g.name.startswith("mixamorig:")}
    if not deform:
        return 0
    me = obj.data
    wsum = [sum(g.weight for g in v.groups if g.group in deform) for v in me.vertices]
    good = [i for i, s in enumerate(wsum) if s > 0.001]
    bad = [i for i, s in enumerate(wsum) if s <= 0.001]
    if not bad or not good:
        return 0
    kd = kdtree.KDTree(len(good))
    for n_, i in enumerate(good):
        kd.insert(me.vertices[i].co, n_)
    kd.balance()
    for i in bad:
        _, n_, _ = kd.find(me.vertices[i].co)
        src = me.vertices[good[n_]]
        for g in src.groups:
            if g.group in deform:
                obj.vertex_groups[g.group].add([i], g.weight, "REPLACE")
    return len(bad)


# la ropa interior hereda pesos de la piel (copia de la malla): comprobar y reparar
ALL = [o for o in (body, under, eyes, teeth) if o is not None] + EXTRA_OBJS
for o_ in ALL:
    nfix = fix_unweighted(o_)
    if nfix:
        print("HERO: pesos reparados", o_.name, nfix)

if OUT:
    bpy.ops.object.select_all(action="DESELECT")
    for o_ in ALL + [arm]:
        o_.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_apply=False, export_yup=True,
                              export_image_format="AUTO")
    print("HERO: exportado", OUT)
