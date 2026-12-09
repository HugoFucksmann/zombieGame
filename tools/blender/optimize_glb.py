"""Reduce triángulos de los GLB de personajes SIN tocar los originales.

Se ejecuta en un Blender headless (no toca la sesión abierta):
    blender -b -P optimize_glb.py -- survivor_male_strong survivor_female_a ...

Por cada <name>.glb genera, en la misma carpeta:
    <name>_opt.glb  (LOD0 de juego, ~15-20k tris)
    <name>_mid.glb  (LOD1 MID, ~2k tris)
El original <name>.glb nunca se escribe.
"""
import bpy, os, sys

DIR = "C:/Users/hugof/Documents/zombie-game/assets/models_v3/characters"
DEFAULT = dict(
    names=[],
    # ratio por parte según el nombre del objeto (substring). Cuerpo protege la cabeza (vertex group Head).
    opt=dict(body=0.42, clothes=0.6, shirt=0.6, hair=0.6, eyes=0.5, teeth=0.4, brows=1.0, lashes=1.0),
    mid=dict(body=0.06, clothes=0.1, shirt=0.1, hair=0.1, eyes=0.1, teeth=0.0, brows=0.0, lashes=0.0),
)
O = dict(DEFAULT, names=sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])


def part_of(name):
    n = name.lower()
    for k in ("body", "clothes", "shirt", "hair", "eyes", "teeth", "brows", "lashes"):
        if k in n:
            return k
    return None


def tris(o):
    me = o.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


HEAD_INVERT = True
PROTECT_HEAD = True


def reduce_scene(ratios):
    """Aplica decimate a las mallas; ratio 0 = quitar la malla."""
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        k = part_of(o.name)
        r = ratios.get(k, 1.0) if k else 1.0
        if r <= 0:
            bpy.data.objects.remove(o, do_unlink=True)
            continue
        if r >= 1.0:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new("D", "DECIMATE")
        m.ratio = r
        m.use_collapse_triangulate = True
        if k == "body" and PROTECT_HEAD:
            vg = o.vertex_groups.get("mixamorig:Head")
            if vg:                      # cara conserva detalle
                m.vertex_group, m.vertex_group_factor = vg.name, 1.0
                m.invert_vertex_group = HEAD_INVERT
        # los modificadores con skin: el decimate va antes del armature
        bpy.ops.object.modifier_move_to_index(modifier=m.name, index=0)
        bpy.ops.object.modifier_apply(modifier=m.name)
        for pl in o.data.polygons:
            pl.use_smooth = True


def run(name, tag, ratios):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = f"{DIR}/{name}.glb"
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.name.startswith("Icosphere"):    # forma de hueso del importador
            bpy.data.objects.remove(o, do_unlink=True)
    before = {o.name: tris(o) for o in bpy.data.objects if o.type == "MESH"}
    global PROTECT_HEAD
    PROTECT_HEAD = tag == "opt"
    reduce_scene(ratios)
    after = {o.name: tris(o) for o in bpy.data.objects if o.type == "MESH"}
    if tag == "mid":                      # LOD lejano: texturas a 512
        for im in bpy.data.images:
            if im.size[0] > 512:
                im.scale(512, 512)
    out = f"{DIR}/{name}_{tag}.glb"
    bpy.ops.export_scene.gltf(filepath=out, export_apply=False, export_yup=True, export_image_format="AUTO")
    print(f"OPT {name}_{tag}: {sum(before.values())} -> {sum(after.values())} tris", after, round(os.path.getsize(out) / 1e6, 1), "MB")


for n in O["names"]:
    run(n, "opt", O["opt"])
    run(n, "mid", O["mid"])
