"""Repinta ojos, cejas y boca sobre la textura de un cuerpo v2 (modelo de IA) y lo deja listo para el juego.

Uso:
  blender --background --python tools/blender/fix_face_v2.py -- --in <v2.glb> --out <salida.glb> [--render <prefijo>] [--tex 2048]

Pasos: proyecta un calcomanía de cara (dibujada con numpy) sobre el frente de la cabeza, la hornea en el UV
original (textura 2048), escala el modelo a 1.8 m con los pies en Y=0 y exporta.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


SRC, OUT, RENDER = arg("--in"), arg("--out"), arg("--render")
TEX = int(arg("--tex", "2048"))
HEIGHT_M = float(arg("--height", "1.8"))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene
ob = [o for o in scene.objects if o.type == "MESH"][0]

# ------------------------------------------------------------ landmarks (unidades originales del glb)
vs = [v.co.copy() for v in ob.data.vertices]
zmax = max(v.z for v in vs)
zmin = min(v.z for v in vs)
head = [v for v in vs if v.z > zmax - 0.26]
nose = min(head, key=lambda v: v.y if abs(v.x) < 0.03 else 9)
S = (zmax - zmin) / 0.98  # escala relativa al modelo de referencia (0.98 de alto)
NZ = nose.z                  # punta de la nariz
print("LANDMARK nose", nose, "headtop", zmax)

# ------------------------------------------------------------ decal de cara
N = 1024
BOX = 0.14 * S
ZC = NZ + 0.020 * S  # centro de la caja en Z
xs = (np.arange(N) / N - 0.5) * BOX
zs = ZC + (np.arange(N) / N - 0.5) * BOX
X, Z = np.meshgrid(xs, zs)  # [fila=z (abajo->arriba), col=x]
canvas = np.zeros((N, N, 4), dtype=np.float32)
rng = np.random.default_rng(7)
noise = rng.random((N, N)).astype(np.float32)


def ell(cx, cz, rx, rz, feather=0.25):
    d = np.sqrt(((X - cx) / rx) ** 2 + ((Z - cz) / rz) ** 2)
    return np.clip((1.0 - d) / feather, 0.0, 1.0)


def paint(mask, color, alpha=1.0):
    a = (mask * alpha)[..., None]
    canvas[..., :3] = canvas[..., :3] * (1 - a) + np.asarray(color, dtype=np.float32) * a
    canvas[..., 3:] = canvas[..., 3:] + a * (1 - canvas[..., 3:])


u = S  # factor de escala para medidas en "unidades de modelo"
EYE_Z = NZ + 0.0215 * u
for sx in (-1, 1):
    ex = sx * 0.0205 * u
    # sombra de la cuenca
    paint(ell(ex, EYE_Z + 0.0004 * u, 0.0120 * u, 0.0052 * u, 0.9), (0.10, 0.06, 0.05), 0.5)
    sclera = ell(ex, EYE_Z, 0.0088 * u, 0.0023 * u, 0.2)
    paint(sclera, (0.50, 0.45, 0.39))
    iris = ell(ex + sx * 0.0004 * u, EYE_Z + 0.0004 * u, 0.0027 * u, 0.0027 * u, 0.2) * (sclera > 0.5)
    paint(iris, (0.17, 0.13, 0.09))
    paint(ell(ex + sx * 0.0004 * u, EYE_Z, 0.0013 * u, 0.0013 * u, 0.3) * (sclera > 0.5), (0.01, 0.01, 0.01))
    # párpado superior (línea oscura) e inferior (suave)
    ring = np.clip(1.0 - np.abs(np.sqrt(((X - ex) / (0.0094 * u)) ** 2 + ((Z - EYE_Z) / (0.0029 * u)) ** 2) - 1.0) / 0.16, 0, 1)
    paint(ring * (Z >= EYE_Z - 0.0006 * u), (0.05, 0.03, 0.025), 0.95)
    paint(ring * (Z < EYE_Z - 0.0006 * u), (0.12, 0.07, 0.06), 0.45)
    # ceja
    bx = sx * np.abs(X)  # simetría por lado
    t = np.clip((np.abs(X) - 0.0075 * u) / (0.0330 * u), 0, 1)
    brow_z = EYE_Z + 0.0068 * u + 0.0030 * u * np.sin(math.pi * t * 0.85) - 0.0016 * u * t
    thick = (0.0068 - 0.0030 * t) * u
    inside = ((X * sx) > 0.0075 * u) & ((X * sx) < 0.0405 * u)
    brow = np.clip(1.0 - np.abs(Z - brow_z) / (thick * 0.5), 0, 1) * inside
    brow *= 0.55 + 0.45 * noise
    paint(np.clip(brow * 1.6, 0, 1), (0.05, 0.035, 0.027), 0.95)

# barba / bigote (tapa el hueco de textura del mentón)
MZ = NZ - 0.0190 * u
beard = ell(0, MZ - 0.012 * u, 0.037 * u, 0.024 * u, 0.30) * (1 - ell(0, MZ, 0.0170 * u, 0.0050 * u, 0.5))
must = ell(0, MZ + 0.0085 * u, 0.0210 * u, 0.0066 * u, 0.5) * (1 - ell(0, MZ, 0.0170 * u, 0.0050 * u, 0.5))
hair = (0.80 + 0.20 * noise)
paint(np.clip(beard * 2.2, 0, 1), (0.07, 0.05, 0.04) * hair[..., None], 1.0)
paint(np.clip(must * 2.2, 0, 1), (0.07, 0.05, 0.04) * hair[..., None], 1.0)
# boca cerrada
MZ = NZ - 0.0190 * u
MW = 0.0155 * u
curve = -0.0009 * u * (X / MW) ** 2
inw = np.clip(1.0 - np.abs(X) / MW, 0, 1) ** 0.5
upper = np.clip(1.0 - np.abs(Z - (MZ + 0.0030 * u + curve)) / (0.0030 * u), 0, 1) * inw
lower = np.clip(1.0 - np.abs(Z - (MZ - 0.0042 * u + curve)) / (0.0042 * u), 0, 1) * inw
paint(np.clip(upper * 1.5, 0, 1), (0.30, 0.15, 0.13), 0.55)
paint(np.clip(lower * 1.5, 0, 1), (0.34, 0.17, 0.15), 0.5)
line = np.clip(1.0 - np.abs(Z - (MZ + curve)) / (0.0009 * u), 0, 1) * inw
paint(np.clip(line * 1.6, 0, 1), (0.05, 0.02, 0.02), 0.95)

canvas[..., :3] /= np.maximum(canvas[..., 3:], 1e-4)  # premultiplicado -> alfa recto
decal = bpy.data.images.new("FaceDecal", N, N, alpha=True)
decal.alpha_mode = "STRAIGHT"
decal.pixels.foreach_set(canvas.reshape(-1))
decal.update()
decal.pack()
if arg("--save-decal"):
    decal.filepath_raw = arg("--save-decal")
    decal.file_format = "PNG"
    decal.save()

# ------------------------------------------------------------ material: base * decal proyectado -> bake 2048
mat = ob.data.materials[0]
nt = mat.node_tree
N_, L_ = nt.nodes, nt.links
bsdf = next(n for n in N_ if n.type == "BSDF_PRINCIPLED")
base_tex = next(n for n in N_ if n.type == "TEX_IMAGE" and n.image and n.image.name == "Image_0")
base_img = base_tex.image
base_tex.interpolation = "Cubic"

tc = N_.new("ShaderNodeTexCoord")
sep = N_.new("ShaderNodeSeparateXYZ")
L_.new(tc.outputs["Object"], sep.inputs[0])


def math_node(op, a, b=None, c=None):
    m = N_.new("ShaderNodeMath")
    m.operation = op
    for i, v in enumerate((a, b, c)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            L_.new(v, m.inputs[i])
    return m.outputs[0]


uu = math_node("MULTIPLY_ADD", sep.outputs["X"], 1.0 / BOX, 0.5)
vv = math_node("MULTIPLY_ADD", math_node("SUBTRACT", sep.outputs["Z"], ZC), 1.0 / BOX, 0.5)
comb = N_.new("ShaderNodeCombineXYZ")
L_.new(uu, comb.inputs["X"])
L_.new(vv, comb.inputs["Y"])
dtex = N_.new("ShaderNodeTexImage")
dtex.image = decal
dtex.extension = "CLIP"
L_.new(comb.outputs[0], dtex.inputs["Vector"])
geo = N_.new("ShaderNodeNewGeometry")
nsep = N_.new("ShaderNodeSeparateXYZ")
L_.new(geo.outputs["Normal"], nsep.inputs[0])
facing = math_node("MULTIPLY", nsep.outputs["Y"], -1.0)
mask = N_.new("ShaderNodeMapRange")
mask.clamp = True
mask.inputs[1].default_value, mask.inputs[2].default_value = 0.15, 0.5
L_.new(facing, mask.inputs[0])
fac = math_node("MULTIPLY", dtex.outputs["Alpha"], mask.outputs[0])
mixn = N_.new("ShaderNodeMix")
mixn.data_type = "RGBA"
L_.new(fac, mixn.inputs[0])
L_.new(base_tex.outputs["Color"], mixn.inputs[6])
L_.new(dtex.outputs["Color"], mixn.inputs[7])
L_.new(mixn.outputs[2], bsdf.inputs["Base Color"])

baked = bpy.data.images.new("Breacher_Albedo", TEX, TEX, alpha=False)
tnode = N_.new("ShaderNodeTexImage")
tnode.image = baked
nt.nodes.active = tnode
tnode.select = True
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 8
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=8)
baked.pack()

# restaurar: textura base = bakeada
for n in (tc, sep, comb, dtex, geo, nsep, mask, mixn, tnode):
    N_.remove(n)
base_tex.image = baked
L_.new(base_tex.outputs["Color"], bsdf.inputs["Base Color"])

# ------------------------------------------------------------ escala a metros, pies en 0
bpy.ops.object.mode_set(mode="OBJECT") if bpy.context.mode != "OBJECT" else None
f = HEIGHT_M / (zmax - zmin)
ob.scale = (f, f, f)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
ob.location.z = -min((ob.matrix_world @ v.co).z for v in ob.data.vertices)
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

if OUT:
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_yup=True)
    print("EXPORTED", OUT)

# ------------------------------------------------------------ previews
if RENDER:
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = 800
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.11, 0.12, 1)
    scene.world = w
    for rot, e in (((50, 0, -35), 4), ((60, 0, 150), 2)):
        l = bpy.data.lights.new("s", "SUN")
        l.energy = e
        lo = bpy.data.objects.new("s", l)
        lo.rotation_euler = [math.radians(r) for r in rot]
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cd.lens = 85
    cam = bpy.data.objects.new("c", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    hz = HEIGHT_M - 0.20
    for name, pos in (("front", (0, -1.0)), ("three_q", (0.7, -0.8)), ("side", (1.0, -0.15))):
        cam.location = (pos[0], pos[1], hz)
        cam.rotation_euler = (Vector((0, 0, hz)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = RENDER + name + ".png"
        bpy.ops.render.render(write_still=True)
