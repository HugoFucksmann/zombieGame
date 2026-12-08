"""Genera el Mutado común (humano mutado) a partir de un cuerpo MPFB, con rig Mixamo.

Uso (desde la raíz del proyecto):
  blender --background --python tools/blender/build_mutant_common.py -- --out <ruta.glb> [--render <prefijo>] [--seed 1]

Pasos: cuerpo MPFB (flaco, envejecido) -> targets de deformación -> encorvado -> rig `mixamo` (huesos `mixamorig:*`,
compatibles con assets/animations/bonemaps/mixamo_bonemap.tres) -> borrar geometría auxiliar -> material -> render/export.
Requiere la extensión MPFB habilitada (se activa sola).
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER = arg("--render")
SEED = int(arg("--seed", "1"))
rng = random.Random(SEED)

bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
from bl_ext.blender_org.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.blender_org.mpfb.services.targetservice import TargetService  # noqa: E402

# ---------------------------------------------------------------- cuerpo base
macro = TargetService.get_default_macro_info_dict()
macro.update({"gender": 1.0, "age": 0.62, "muscle": 0.12, "weight": 0.18, "proportions": 0.5, "height": 0.56})
body = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                 feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
body.name = "MutantCommon"

# Deformaciones (nombre de target relativo a data/targets, peso). Variación leve por semilla.
MUT = [
    ("neck/neck-trans-forward", 0.9), ("neck/neck-scale-vert-incr", 0.5),
    ("head/head-trans-forward", 0.5), ("head/head-age-incr", 0.8), ("head/head-scale-horiz-decr", 0.3),
    ("torso/torso-scale-depth-decr", 0.3), ("torso/torso-vshape-incr", 0.4),
    ("stomach/stomach-pregnant-incr", 0.25),
    ("arms/l-upperarm-scale-vert-incr", 0.9), ("arms/r-upperarm-scale-vert-incr", 0.9),
    ("arms/l-lowerarm-scale-vert-incr", 1.0), ("arms/r-lowerarm-scale-vert-incr", 1.0),
    ("arms/l-lowerarm-scale-horiz-decr", 0.6), ("arms/r-lowerarm-scale-horiz-decr", 0.6),
    ("legs/l-upperleg-scale-horiz-decr", 0.4), ("legs/r-upperleg-scale-horiz-decr", 0.4),
    ("asym/asym-jaw-1-l", 0.7), ("asym/asym-eye-1-r", 0.6),
]
missing = []
for name, w in MUT:
    path = TargetService.target_full_path(name.split("/")[-1])
    if not path:
        missing.append(name)
        continue
    TargetService.load_target(body, path, weight=min(1.0, w * rng.uniform(0.85, 1.15)), name=name.split("/")[-1])
if missing:
    print("MUTANT: targets no encontrados:", missing)

# Hornear el mix de shape keys en la malla
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.shape_key_remove(all=True, apply_mix=True)

# ---------------------------------------------------------------- encorvado (antes del rig: el esqueleto se ajusta solo)
bb = [body.matrix_world @ Vector(c) for c in body.bound_box]
z_min, z_max = min(v.z for v in bb), max(v.z for v in bb)
H = z_max - z_min
pivot_z = z_min + H * 0.52          # cadera/cintura
BEND_MAX = math.radians(24)         # inclinación máxima hacia delante (cabeza)
mesh = body.data
for v in mesh.vertices:
    t = (v.co.z - pivot_z) / (z_max - pivot_z)
    if t <= 0:
        continue
    a = BEND_MAX * min(1.0, t) ** 1.3
    y, z = v.co.y, v.co.z - pivot_z
    v.co.y = y * math.cos(a) - z * math.sin(a)   # hacia -Y (frente)
    v.co.z = pivot_z + y * math.sin(a) + z * math.cos(a)
mesh.update()

# ---------------------------------------------------------------- rig Mixamo
arm = HumanService.add_builtin_rig(body, "mixamo", import_weights=True)
print("MUTANT: rig", arm.name if arm else None, len(arm.data.bones) if arm else 0)

# ---------------------------------------------------------------- limpiar geometría auxiliar (helpers)
bm = bmesh.new()
bm.from_mesh(body.data)
deform = bm.verts.layers.deform.verify()
gi = body.vertex_groups.get("body").index if body.vertex_groups.get("body") else None
if gi is not None:
    kill = [v for v in bm.verts if gi not in v[deform]]
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
bm.to_mesh(body.data)
bm.free()
print("MUTANT: verts finales", len(body.data.vertices), "tris aprox", sum(len(p.vertices) - 2 for p in body.data.polygons))

# ---------------------------------------------------------------- mutaciones asimétricas (sobre la malla ya con pesos)
bpy.context.view_layer.update()
vg = {g.name: g.index for g in body.vertex_groups}


def weight_of(v, names):
    idx = [vg[n] for n in names if n in vg]
    return min(1.0, sum(g.weight for g in v.groups if g.group in idx))


def bone_head(name):
    return arm.data.bones[name].head_local.copy()


# 1) brazo hipertrofiado (lado derecho del personaje): antebrazo + mano, escala desde el codo
SIDE = "Right"
elbow = bone_head(f"mixamorig:{SIDE}ForeArm")
FORE = [f"mixamorig:{SIDE}ForeArm", f"mixamorig:{SIDE}Hand"] + [n for n in vg if n.startswith(f"mixamorig:{SIDE}Hand")]
W = [weight_of(v, FORE) for v in body.data.vertices]
nbrs = [[] for _ in body.data.vertices]
for e in body.data.edges:
    a_, b_ = e.vertices
    nbrs[a_].append(b_)
    nbrs[b_].append(a_)
for _ in range(14):  # suavizado para evitar escalón en el codo
    W = [(W[i] + sum(W[j] for j in nbrs[i])) / (1 + len(nbrs[i])) if nbrs[i] else W[i] for i in range(len(W))]
for v in body.data.vertices:
    w = min(1.0, W[v.index] * 1.35)
    if w > 0.01:
        d = v.co - elbow
        v.co = elbow + Vector((d.x * (1 + 0.9 * w), d.y * (1 + 0.9 * w), d.z * (1 + 0.55 * w)))
# 2) vértebras salientes en la espalda
zs = [v.co.z for v in body.data.vertices]
sp_lo, sp_hi = z_min + H * 0.52, z_min + H * 0.80
spine_y = sum(v.co.y for v in body.data.vertices if sp_lo < v.co.z < sp_hi and abs(v.co.x) < 0.06) / max(1, sum(1 for v in body.data.vertices if sp_lo < v.co.z < sp_hi and abs(v.co.x) < 0.06)) - 0.01
for v in body.data.vertices:
    if sp_lo < v.co.z < sp_hi and abs(v.co.x) < 0.06 and v.co.y > spine_y:
        phase = math.cos(2 * math.pi * (v.co.z - sp_lo) / 0.075)
        bump = max(0.0, phase) ** 6 * (1 - abs(v.co.x) / 0.06) ** 1.5
        v.co.y += 0.07 * bump
body.data.update()

# pies en z=0
bpy.context.view_layer.update()
zmin = min((body.matrix_world @ v.co).z for v in body.data.vertices)
Z0 = zmin
arm.location.z -= zmin
bpy.context.view_layer.update()
H = max((body.matrix_world @ v.co).z for v in body.data.vertices)

# ---------------------------------------------------------------- material (procedural; se hornea después)
m = bpy.data.materials.new("MutantSkin")
m.use_nodes = True
nt = m.node_tree
nt.nodes.clear()
N = nt.nodes
L = nt.links


def node(kind, **props):
    n = N.new(kind)
    for k, val in props.items():
        setattr(n, k, val)
    return n


out = node("ShaderNodeOutputMaterial")
bsdf = node("ShaderNodeBsdfPrincipled")
tc = node("ShaderNodeTexCoord")
sep = node("ShaderNodeSeparateXYZ")
L.new(tc.outputs["Object"], sep.inputs[0])


def noise(scale, detail=6.0, rough=0.55, distort=0.0):
    n = node("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    n.inputs["Distortion"].default_value = distort
    L.new(tc.outputs["Object"], n.inputs["Vector"])
    return n


def ramp(src, stops):
    r = node("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    while len(els) < len(stops):
        els.new(0.5)
    for e, (pos, col) in zip(els, stops):
        e.position, e.color = pos, col
    L.new(src, r.inputs["Fac"])
    return r


def mix_rgb(fac, a, b):
    mx = node("ShaderNodeMix", data_type="RGBA")
    L.new(fac, mx.inputs["Factor"])
    L.new(a, mx.inputs[6]) if not isinstance(a, tuple) else setattr(mx.inputs[6], "default_value", a)
    L.new(b, mx.inputs[7]) if not isinstance(b, tuple) else setattr(mx.inputs[7], "default_value", b)
    return mx.outputs[2]


# base: gris verdoso <-> pálido cerúleo con variación a gran escala
base = ramp(noise(3.0, 5).outputs["Fac"], [(0.35, (0.30, 0.36, 0.28, 1)), (0.65, (0.58, 0.55, 0.50, 1))]).outputs["Color"]
# moretones / podredumbre
bruise = ramp(noise(2.2, 6).outputs["Fac"], [(0.55, (0, 0, 0, 1)), (0.78, (1, 1, 1, 1))]).outputs["Color"]
col = mix_rgb(bruise, base, (0.14, 0.05, 0.09, 1))
# venas: banda estrecha alrededor de 0.5 de un noise distorsionado
vn = noise(14.0, 3, 0.5, 1.2)
vabs = node("ShaderNodeMath", operation="SUBTRACT")
L.new(vn.outputs["Fac"], vabs.inputs[0])
vabs.inputs[1].default_value = 0.5
vabs2 = node("ShaderNodeMath", operation="ABSOLUTE")
L.new(vabs.outputs[0], vabs2.inputs[0])
veins = ramp(vabs2.outputs[0], [(0.0, (1, 1, 1, 1)), (0.05, (0, 0, 0, 1))]).outputs["Color"]
vmask = ramp(noise(2.0, 2).outputs["Fac"], [(0.35, (0, 0, 0, 1)), (0.55, (1, 1, 1, 1))]).outputs["Color"]
vfac = node("ShaderNodeMath", operation="MULTIPLY")
L.new(veins, vfac.inputs[0])
L.new(vmask, vfac.inputs[1])
col = mix_rgb(vfac.outputs[0], col, (0.12, 0.10, 0.28, 1))
# suciedad hacia los pies
dirt = ramp(sep.outputs["Z"], [(0.0, (1, 1, 1, 1)), (0.55, (0, 0, 0, 1))]).outputs["Color"]
dn = ramp(noise(9.0, 8).outputs["Fac"], [(0.35, (0.4, 0.4, 0.4, 1)), (0.7, (1, 1, 1, 1))]).outputs["Color"]
dmul = node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
dmul.inputs["Factor"].default_value = 1.0
L.new(dirt, dmul.inputs[6])
L.new(dn, dmul.inputs[7])
col = mix_rgb(dmul.outputs[2], col, (0.10, 0.08, 0.06, 1))
L.new(col, bsdf.inputs["Base Color"])
rough = ramp(noise(30.0, 4).outputs["Fac"], [(0.3, (0.45, 0.45, 0.45, 1)), (0.7, (0.85, 0.85, 0.85, 1))])
L.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
bsdf.inputs["Subsurface Weight"].default_value = 0.12
L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
body.data.materials.clear()
body.data.materials.append(m)

# ---------------------------------------------------------------- ropa rasgada (copia de la piel con offset y borde irregular)
def make_cloth(name, keep, color, offset=0.007):
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    scene_coll = bpy.context.scene.collection
    scene_coll.objects.link(obj)
    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    bm2.normal_update()
    for v in bm2.verts:
        v.co += v.normal * offset
    bmesh.ops.delete(bm2, geom=[f for f in bm2.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm2, geom=[v for v in bm2.verts if not v.link_faces], context="VERTS")
    bm2.to_mesh(obj.data)
    bm2.free()
    cm = bpy.data.materials.new(name + "Mat")
    cm.use_nodes = True
    b = cm.node_tree.nodes["Principled BSDF"]
    nz = cm.node_tree.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 18.0
    nz.inputs["Detail"].default_value = 8.0
    cr = cm.node_tree.nodes.new("ShaderNodeValToRGB")
    cr.color_ramp.elements[0].color = (color[0] * 0.35, color[1] * 0.35, color[2] * 0.35, 1)
    cr.color_ramp.elements[1].color = (*color, 1)
    cr.color_ramp.elements[0].position = 0.35
    cr.color_ramp.elements[1].position = 0.7
    cm.node_tree.links.new(nz.outputs["Fac"], cr.inputs["Fac"])
    cm.node_tree.links.new(cr.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.92
    obj.data.materials.clear()
    obj.data.materials.append(cm)
    return obj


def ragged(x, y, base, amp):
    return base + amp * (0.6 * math.sin(x * 38 + 1.3) + 0.4 * math.sin(y * 52 + 0.4) * math.sin(x * 17))


pants = make_cloth("MutantPants", lambda c: H * 0.575 > c.z - Z0 > ragged(c.x, c.y, H * 0.24, 0.045) and abs(c.x) < 0.26, (0.16, 0.19, 0.24), 0.008)
shirt = make_cloth("MutantShirt", lambda c: H * 0.80 > c.z - Z0 > ragged(c.x, c.y, H * 0.54, 0.05) and abs(c.x) < 0.30, (0.34, 0.30, 0.22), 0.009)

# ---------------------------------------------------------------- escena de render
scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in {"LIGHT", "CAMERA"} or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)
world = bpy.data.worlds.new("W") if not scene.world else scene.world
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.06, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.6


def add_light(name, kind, loc, energy, rot=None, size=None):
    d = bpy.data.lights.new(name, kind)
    d.energy = energy
    if size and kind == "AREA":
        d.size = size
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = loc
    if rot:
        o.rotation_euler = rot
    return o


add_light("key", "AREA", (-2.5, -3.0, 3.0), 220, size=2.5).rotation_euler = (math.radians(55), 0, math.radians(-40))
add_light("rim", "AREA", (2.5, 3.0, 2.5), 160, size=2.0).rotation_euler = (math.radians(-125), 0, math.radians(-35))

cam_d = bpy.data.cameras.new("cam")
cam_d.lens = 55
cam = bpy.data.objects.new("cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 640, 900
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"

if RENDER:
    center = Vector((0, 0, H * 0.5))
    for tag, ang in (("front", 0), ("side", 90), ("back", 180), ("q3", 40)):
        a = math.radians(ang)
        cam.location = center + Vector((math.sin(a) * -1.0, math.cos(a) * -1.0, 0)) * 4.2
        d = center - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_{tag}.png"
        bpy.ops.render.render(write_still=True)

# ---------------------------------------------------------------- export
if OUT:
    bpy.ops.object.select_all(action="DESELECT")
    for o_ in (body, pants, shirt, arm):
        o_.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_apply=False, export_yup=True)
    print("MUTANT: exportado", OUT)

if "--debug" in argv:
    for o in bpy.data.objects:
        print("DBG", o.name, o.type, tuple(round(x, 2) for x in o.location), tuple(round(x, 2) for x in o.dimensions), tuple(round(x, 3) for x in o.scale))
    print("DBG H", H, "cam", tuple(cam.location))
