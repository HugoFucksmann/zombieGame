"""Render rápido (Workbench, headless) de un GLB: blender -b -P preview_glb.py -- <archivo.glb> <salida.png> [cara|retrato]"""
import bpy, sys, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a[0])
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o, do_unlink=True)
portrait = len(a) > 2 and a[2] == "portrait"
face = len(a) > 2
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light, sc.display.shading.color_type = "STUDIO", "TEXTURE"
sc.render.resolution_x, sc.render.resolution_y = (256, 256) if portrait else ((700, 500) if face else (500, 800))
sc.world = bpy.data.worlds.new("w"); sc.world.color = (0.05, 0.06, 0.07) if portrait else (0.25, 0.25, 0.25)
zs = [(o.matrix_world @ Vector(c)).z for o in bpy.data.objects if o.type == "MESH" for c in o.bound_box]
top = max(zs)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
if face:
    cam.data.lens = 85
    cam.location = (0.0, -0.95 if portrait else -1.1, top - (0.11 if portrait else 0.1)); cam.rotation_euler = (math.radians(90), 0, 0)
else:
    cam.data.lens = 50
    cam.location = (0.0, -4.3, top / 2); cam.rotation_euler = (math.radians(90), 0, 0)
sc.render.filepath = a[1]
bpy.ops.render.render(write_still=True)
