"""Reduce un GLB de mutado (generado por build_mutant_pustule.py) a un presupuesto de triángulos por parte.

Uso (Blender headless, rutas absolutas):
  blender -b -P tools/blender/decimate_mutant_glb.py -- --in <src.glb> --out <dst.glb> [--nude]

- Decima con COLLAPSE delimitado por UV (las texturas horneadas siguen encajando) y antes del armature,
  así los pesos de piel se conservan.
- Sin protección por grupo de vértices: concentraba todo el recorte fuera de la cara y se comía brazos y piernas.
- Los granos pierden la shape key `burst` (el juego no la usa y Blender no aplica modificadores con shape keys).
- Exporta con los mismos ajustes que build_mutant_pustule.py, para que el `.import` de Godot siga valiendo.
"""
import os
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


SRC = arg("--in")
DST = arg("--out")
NUDE = "--nude" in argv

# Presupuesto por parte (triángulos). Suma ~16k, en línea con los mutados "derm" (13-15k).
BUDGET = {
    "MutantBody": 7000,
    "MutantShirt": 2500,
    "MutantPants": 1500 if NUDE else 2500,
    "MutantPustules": 2500,
    "MutantTeeth": 800,
    "MutantEyes": 600,
}


def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def decimate(o, target):
    cur = tris(o)
    if cur <= target:
        return cur, cur
    if o.data.shape_keys is not None:
        o.shape_key_clear()
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("Budget", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = max(0.01, target / cur)
    m.use_collapse_triangulate = True
    m.delimit = {"UV"}
    bpy.ops.object.modifier_move_to_index(modifier=m.name, index=0)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return cur, tris(o)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.data.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):   # forma de hueso del importador
        bpy.data.objects.remove(o, do_unlink=True)

total_before = 0
total_after = 0
for o in [x for x in bpy.data.objects if x.type == "MESH"]:
    key = next((k for k in BUDGET if o.name.startswith(k)), None)
    if key is None:
        n = tris(o)
        total_before += n
        total_after += n
        continue
    before, after = decimate(o, BUDGET[key])
    total_before += before
    total_after += after
    print(f"DECIMATE {o.name}: {before} -> {after}")

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=DST, use_selection=True, export_apply=False, export_yup=True,
                          export_morph=True, export_image_format="AUTO")
print(f"DECIMATE total {os.path.basename(DST)}: {total_before} -> {total_after} tris, "
      f"{round(os.path.getsize(DST) / 1e6, 1)} MB")
