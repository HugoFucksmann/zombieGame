"""Proyecta el color de un modelo humanoide (--src) sobre el UV de otro (--dst) horneando selected-to-active en Cycles.
Ambos se normalizan igual que rig_auto.py (altura, pies en z=0, centrados). Solo cambia el albedo del destino:
normal y rugosidad originales se conservan. Sale un GLB estatico para pasar luego por rig_auto.py.

Uso:
  blender -b -P tools/blender/transfer_texture.py -- --src <fuente.glb> --dst <destino.glb> --out <salida.glb>
         [--height 1.85] [--size 2048] [--ray 0.6]
"""
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


SRC, DST, OUT = arg("--src"), arg("--dst"), arg("--out")
HEIGHT, SIZE, RAY = float(arg("--height", "1.85")), int(arg("--size", "2048")), float(arg("--ray", "0.6"))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def load(path: str) -> bpy.types.Object:
    before = set(scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in scene.objects if o not in before]
    mesh = [o for o in new if o.type == "MESH"][0]
    mw = mesh.matrix_world.copy()
    mesh.parent = None
    mesh.matrix_world = mw
    for o in new:
        if o.type == "EMPTY":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = mesh
    mesh.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    zs = [v.co.z for v in mesh.data.vertices]
    f = HEIGHT / (max(zs) - min(zs))
    mesh.scale = (f, f, f)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mesh.location.z = -min(v.co.z for v in mesh.data.vertices)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    tor = [v.co for v in mesh.data.vertices if 0.9 < v.co.z < 1.4]
    mesh.location.x = -sum(c.x for c in tor) / len(tor)
    mesh.location.y = -sum(c.y for c in tor) / len(tor)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return mesh


src = load(SRC)
dst = load(DST)
src.name, dst.name = "Src", "Dst"

mat = dst.data.materials[0]
mat.use_nodes = True
nt = mat.node_tree
img = bpy.data.images.new("transfer_albedo", SIZE, SIZE)
node = nt.nodes.new("ShaderNodeTexImage")
node.image = img
nt.nodes.active = node

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 4
bpy.ops.object.select_all(action="DESELECT")
src.select_set(True)
dst.select_set(True)
bpy.context.view_layer.objects.active = dst
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                    cage_extrusion=RAY * 0.5, max_ray_distance=RAY, margin=12, margin_type="EXTEND")
print("BAKED", SIZE)

# conecta la textura horneada al color base y deja el resto del material como estaba
bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
for l in list(bsdf.inputs["Base Color"].links):
    nt.links.remove(l)
nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
img.pack()

bpy.data.objects.remove(src, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
dst.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True)
print("EXPORTED", OUT)
