"""(rig_auto) Variante de rig_character.py para GLB crudos de Trellis: normaliza (altura, pies en z=0, centrado en X) y ajusta
la tabla de articulaciones a las medidas del modelo (ancho de brazos y piernas). Args extra: --height 1.8.

Pone un esqueleto humanoide (nombres del perfil humanoide de Godot) a un cuerpo v2 ya escalado (1.8 m, mira a -Y).

Uso:
  blender --background --python tools/blender/rig_character.py -- --in <modelo.glb> --out <rigged.glb> [--render <prefijo>]

Coordenadas de articulaciones medidas sobre `breacher` (izquierda del personaje = +X). Otros cuerpos v2 comparten
proporciones (mismo generador), pero conviene revisar los renders de prueba.
"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


SRC, OUT, RENDER = arg("--in"), arg("--out"), arg("--render")
REF_ARM, REF_LEG = float(arg("--ref-arm", "0.528")), float(arg("--ref-leg", "0.1207"))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene
mesh = [o for o in scene.objects if o.type == "MESH"][0]
for o in list(scene.objects):
    if o.type == "EMPTY":
        o.parent = None
mesh.name = "Body"

# ---------------------------------------------------------------- normalización
HEIGHT = float(arg("--height", "1.8"))
_mw = mesh.matrix_world.copy()
mesh.parent = None
mesh.matrix_world = _mw
bpy.context.view_layer.objects.active = mesh
mesh.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
zs = [v.co.z for v in mesh.data.vertices]
f = HEIGHT / (max(zs) - min(zs))
mesh.scale = (f, f, f)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
mesh.location.z = -min(v.co.z for v in mesh.data.vertices)
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
# centra en X/Y usando el torso (z 0.9..1.4)
tor = [v.co for v in mesh.data.vertices if 0.9 < v.co.z < 1.4]
mesh.location.x = -sum(c.x for c in tor) / len(tor)
mesh.location.y = -sum(c.y for c in tor) / len(tor) + 0.0
bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)

# medidas laterales (referencia breacher: arm_x=%ARM%, leg_x=%LEG%)
arm_x = max(abs(v.co.x) for v in mesh.data.vertices if 0.75 < v.co.z < 1.5)
legs = [v.co.x for v in mesh.data.vertices if 0.25 < v.co.z < 0.75 and v.co.x > 0]
leg_x = sum(legs) / len(legs)
print("MEASURE arm_x", arm_x, "leg_x", leg_x)
KARM = arm_x / REF_ARM
KLEG = leg_x / REF_LEG

# ---------------------------------------------------------------- articulaciones
# nombre: (head, tail, parent)
B = {
    "Hips": ((0, 0.01, 0.92), (0, 0.01, 1.05), None),
    "Spine": ((0, 0.01, 1.05), (0, 0.0, 1.22), "Hips"),
    "Chest": ((0, 0.0, 1.22), (0, -0.005, 1.40), "Spine"),
    "Neck": ((0, -0.01, 1.46), (0, -0.02, 1.55), "Chest"),
    "Head": ((0, -0.02, 1.55), (0, -0.02, 1.80), "Neck"),
}
for side, s in (("Left", 1), ("Right", -1)):
    B[f"{side}Shoulder"] = ((s * 0.03, 0.0, 1.45), (s * 0.19, 0.0, 1.44), "Chest")
    B[f"{side}UpperArm"] = ((s * 0.19, 0.0, 1.44), (s * 0.345, 0.0, 1.19), f"{side}Shoulder")
    B[f"{side}LowerArm"] = ((s * 0.345, 0.0, 1.19), (s * 0.455, 0.0, 1.00), f"{side}UpperArm")
    B[f"{side}Hand"] = ((s * 0.455, 0.0, 1.00), (s * 0.52, 0.0, 0.82), f"{side}LowerArm")
    B[f"{side}UpperLeg"] = ((s * 0.10, 0.01, 0.92), (s * 0.105, 0.06, 0.50), "Hips")
    B[f"{side}LowerLeg"] = ((s * 0.105, 0.06, 0.50), (s * 0.105, 0.10, 0.10), f"{side}UpperLeg")
    B[f"{side}Foot"] = ((s * 0.105, 0.10, 0.10), (s * 0.105, -0.04, 0.035), f"{side}LowerLeg")
    B[f"{side}Toes"] = ((s * 0.105, -0.04, 0.035), (s * 0.105, -0.12, 0.03), f"{side}Foot")

for _n, (_h, _t, _p) in list(B.items()):
    _k = KARM if ("Arm" in _n or "Hand" in _n or "Shoulder" in _n) else (KLEG if ("Leg" in _n or "Foot" in _n or "Toes" in _n) else 1.0)
    _kx = lambda p, k=_k: (p[0] * k, p[1], p[2])
    B[_n] = (_kx(_h), _kx(_t), _p)
# conserva continuidad de cadenas tras escalar (cola del padre == cabeza del hijo)
for _n, (_h, _t, _p) in B.items():
    if _p and (Vector(B[_p][1]) - Vector(_h)).length < 0.12:
        B[_n] = (B[_p][1], _t, _p)

# Piernas y pies medidos sobre la malla. El reposo del pie imita al de Mixamo (X Bot: pie ~39° hacia abajo, dedos planos; aun así en Godot 39°/20° dejan las puntas hacia arriba y ~5° se ve natural),
# porque las animaciones retargeteadas parten de ese reposo; con otro ángulo los pies quedan apuntando hacia arriba.
_PITCH = math.radians(float(arg("--foot-pitch", "5")))
_FOOT_Z, _TOE_Z = 0.10, 0.015


def _mean_y(z0, z1, side):
    ys = [v.co.y for v in mesh.data.vertices if z0 <= v.co.z < z1 and 0.4 * leg_x < v.co.x * side < 1.8 * leg_x]
    return sum(ys) / len(ys) if ys else None


for _side, _s in (("Left", 1), ("Right", -1)):
    _hip_y, _knee_y, _ank_y = _mean_y(0.85, 0.95, _s), _mean_y(0.45, 0.55, _s), _mean_y(0.14, 0.25, _s)
    _toe_y = min(v.co.y for v in mesh.data.vertices if v.co.z < 0.06 and 0.4 * leg_x < v.co.x * _s < 1.8 * leg_x)
    if None in (_hip_y, _knee_y, _ank_y):
        continue
    _x = B[f"{_side}UpperLeg"][0][0]
    _ball_y = _ank_y - 0.105
    _ball_z = max(_TOE_Z, _FOOT_Z - 0.105 * math.tan(_PITCH))
    _toe_tail_y = min(_toe_y, _ball_y - 0.06)
    B[f"{_side}UpperLeg"] = ((_x, _hip_y, 0.92), (_x, _knee_y, 0.50), "Hips")
    B[f"{_side}LowerLeg"] = ((_x, _knee_y, 0.50), (_x, _ank_y, _FOOT_Z), f"{_side}UpperLeg")
    B[f"{_side}Foot"] = ((_x, _ank_y, _FOOT_Z), (_x, _ball_y, _ball_z), f"{_side}LowerLeg")
    B[f"{_side}Toes"] = ((_x, _ball_y, _ball_z), (_x, _toe_tail_y, _ball_z), f"{_side}Foot")
    print("LEG", _side, "hip_y", round(_hip_y, 3), "knee_y", round(_knee_y, 3), "ank_y", round(_ank_y, 3), "ball_y", round(_ball_y, 3), "toe_y", round(_toe_y, 3))

arm_data = bpy.data.armatures.new("Skeleton")
arm = bpy.data.objects.new("Skeleton", arm_data)
scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = {}
for name, (h, t, p) in B.items():
    b = arm_data.edit_bones.new(name)
    b.head, b.tail = Vector(h), Vector(t)
    eb[name] = b
for name, (h, t, p) in B.items():
    if p:
        eb[name].parent = eb[p]
        # conecta cadenas continuas (cabeza del hijo == cola del padre)
        if (eb[p].tail - eb[name].head).length < 1e-4:
            eb[name].use_connect = True
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- pesos automáticos
bpy.ops.object.select_all(action="DESELECT")
mesh.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
unweighted = sum(1 for v in mesh.data.vertices if not any(g.weight > 0.01 for g in v.groups))
print("UNWEIGHTED", unweighted, "of", len(mesh.data.vertices))

# vértices sin peso (malla no manifold -> falla el auto-peso): pesos por distancia a los segmentos de hueso
def _seg_dist(p, a, b):
    ab = b - a
    k = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * k)).length


for name in B:
    if name not in mesh.vertex_groups:
        mesh.vertex_groups.new(name=name)
FALLBACK = 0
all_missing = unweighted > 0.2 * len(mesh.data.vertices)
for v in mesh.data.vertices:
    if all_missing or not any(g.weight > 0.01 for g in v.groups):
        FALLBACK += 1
        for g in list(v.groups):
            mesh.vertex_groups[g.group].remove([v.index])
        ds = sorted((_seg_dist(v.co, Vector(h), Vector(tl)), n) for n, (h, tl, _p) in B.items())[:3]
        ws = [(1.0 / (d + 0.02) ** 3, n) for d, n in ds]
        tot = sum(w for w, _ in ws)
        for w, n in ws:
            mesh.vertex_groups[n].add([v.index], w / tot, "REPLACE")
print("FALLBACK_WEIGHTS", FALLBACK)

# Vértices coincidentes (costuras UV/normales del GLB importado) reciben pesos independientes y se abren al animar:
# se copian los pesos del primero de cada grupo a todos sus gemelos.
_groups = {}
for v in mesh.data.vertices:
    _groups.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
_welded = 0
for _idxs in _groups.values():
    if len(_idxs) < 2:
        continue
    _ref = {mesh.vertex_groups[g.group].name: g.weight for g in mesh.data.vertices[_idxs[0]].groups}
    for _i in _idxs[1:]:
        for g in list(mesh.data.vertices[_i].groups):
            mesh.vertex_groups[g.group].remove([_i])
        for _n, _w in _ref.items():
            mesh.vertex_groups[_n].add([_i], _w, "REPLACE")
    _welded += len(_idxs) - 1
print("WELDED_WEIGHTS", _welded)

# normaliza y limita a 4 influencias (glTF)
bpy.context.view_layer.objects.active = mesh
bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
bpy.ops.object.mode_set(mode="OBJECT")


# ---------------------------------------------------------------- poses de prueba
def rot_world(name, axis, deg):
    pb = arm.pose.bones[name]
    head = pb.head.copy()
    R = Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-head)
    pb.matrix = R @ pb.matrix
    bpy.context.view_layer.update()


def clear_pose():
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.context.view_layer.update()


POSES = {
    "rest": [],
    "stride": [("LeftUpperLeg", "X", -35), ("LeftLowerLeg", "X", 10), ("RightUpperLeg", "X", 30), ("RightLowerLeg", "X", 55),
               ("LeftUpperArm", "X", 25), ("RightUpperArm", "X", -25), ("Spine", "Z", 8), ("Head", "Z", -10)],
    "aim": [("LeftUpperArm", "Y", -70), ("RightUpperArm", "Y", 70), ("LeftUpperArm", "X", -70), ("RightUpperArm", "X", -80),
            ("LeftLowerArm", "X", -30), ("Chest", "Z", 25), ("Head", "Z", 30)],
    "crouch": [("Hips", "X", 0), ("LeftUpperLeg", "X", -75), ("RightUpperLeg", "X", -75), ("LeftLowerLeg", "X", 110),
               ("RightLowerLeg", "X", 110), ("Spine", "X", -25), ("Chest", "X", -15)],
}

if RENDER:
    import os
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 600, 800
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.12, 0.12, 0.13, 1)
    scene.world = w
    for rot, e in (((55, 0, 150), 4), ((60, 0, -40), 2)):
        l = bpy.data.lights.new("s", "SUN")
        l.energy = e
        lo = bpy.data.objects.new("s", l)
        lo.rotation_euler = [math.radians(r) for r in rot]
        scene.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cd.lens = 55
    cam = bpy.data.objects.new("c", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0, 0.9))
    for pname, ops in POSES.items():
        clear_pose()
        for (bn, ax, dg) in ops:
            rot_world(bn, ax, dg)
        for vname, (cx, cy) in {"front": (0, -4.6), "side": (4.6, 0), "three_q": (3.3, -3.3)}.items():
            cam.location = (cx, cy, 1.1)
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(RENDER, f"{pname}_{vname}.png")
            bpy.ops.render.render(write_still=True)
    clear_pose()

if OUT:
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_skins=True,
                              export_animations=False, export_apply=False)
    print("EXPORTED", OUT)
