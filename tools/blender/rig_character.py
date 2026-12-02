"""Pone un esqueleto humanoide (nombres del perfil humanoide de Godot) a un cuerpo v2 ya escalado (1.8 m, mira a -Y).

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

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
scene = bpy.context.scene
mesh = [o for o in scene.objects if o.type == "MESH"][0]
for o in list(scene.objects):
    if o.type == "EMPTY":
        o.parent = None
mesh.name = "Body"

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
