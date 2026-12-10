"""Normaliza modelos de armas al estándar del juego y añade sockets (empties) Grip / OffHand / Muzzle.

Estándar de salida (espacio del .glb tal como lo ve Godot):
  - origen = Grip: centro de la palma de la mano dominante;
  - boca / punta hacia -Z (Blender +Y), arriba +Y (Blender +Z), derecha +X;
  - escala real: el largo del arma en metros lo fija `length_m` del manifiesto;
  - empties `Grip` (origen), `OffHand` (centro de la palma de apoyo) y `Muzzle` (boca o punta).

Uso (sin interfaz):
  blender -b --python tools/blender/normalize_weapon.py -- <manifest.json> <carpeta_salida> [<carpeta_previews>] [id ...]

Manifiesto: ver tools/blender/weapon_manifest.json. Los puntos se dan como fracciones del tamaño ya orientado:
  t = a lo largo del arma (0 = culata/extremo del mango, 1 = boca/punta), h = altura (0 = abajo, 1 = arriba),
  side = desplazamiento lateral en metros (+ = derecha del arma).
"""
import json
import os
import sys

import bpy
import mathutils
import numpy as np

AXES = {
    "+X": (1, 0, 0), "-X": (-1, 0, 0),
    "+Y": (0, 1, 0), "-Y": (0, -1, 0),
    "+Z": (0, 0, 1), "-Z": (0, 0, -1),
}


def _gather_vertices(meshes):
    pts = []
    for obj in meshes:
        mw = np.array(obj.matrix_world)
        co = np.array([v.co[:] for v in obj.data.vertices], dtype=np.float64)
        pts.append((co @ mw[:3, :3].T) + mw[:3, 3])
    return np.vstack(pts)


def _bake_world_transforms(meshes):
    """Aplica la transformación de mundo a las mallas y las deja sin padre (los glb traen jerarquías con rotaciones)."""
    for obj in meshes:
        obj.data = obj.data.copy()  # por si hay datos compartidos entre objetos
        mw = obj.matrix_world.copy()
        obj.parent = None
        obj.data.transform(mw)
        obj.matrix_world = mathutils.Matrix.Identity(4)


def _auto_axes(points, head_forward, flip_forward, flip_up):
    """Ejes por PCA: el largo es el eje del arma; el siguiente en extensión, arriba."""
    centered = points - points.mean(axis=0)
    _, _, vt = np.linalg.svd(centered, full_matrices=False)
    long_axis = vt[0]
    proj = centered @ long_axis
    lo, hi = proj.min(), proj.max()
    mean = proj.mean()
    heavy_positive = mean > (lo + hi) / 2.0
    # melee: la cabeza pesada va adelante; arma de fuego: la boca está del lado liviano
    forward_positive = heavy_positive if head_forward else not heavy_positive
    forward = long_axis if forward_positive else -long_axis
    if flip_forward:
        forward = -forward
    up = vt[1] - forward * np.dot(vt[1], forward)
    up /= np.linalg.norm(up)
    if up[2] < 0:
        up = -up  # preferimos "arriba" cerca del +Z de origen salvo override
    if flip_up:
        up = -up
    return forward, up


def normalize(entry, out_path, preview_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=entry["src"])
    for name in entry.get("drop_objects", []):  # piezas sueltas del modelo (cartuchos, soportes...) que no deben salir
        obj = bpy.data.objects.get(name)
        if obj is not None:
            bpy.data.objects.remove(obj, do_unlink=True)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("sin mallas: " + entry["src"])
    _bake_world_transforms(meshes)
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    pts = _gather_vertices(meshes)

    if entry.get("forward", "auto") == "auto":
        forward, up = _auto_axes(pts, entry.get("head_forward", False), entry.get("flip_forward", False), entry.get("flip_up", False))
    else:
        forward = np.array(AXES[entry["forward"]], dtype=np.float64)
        up = np.array(AXES[entry["up"]], dtype=np.float64)
    right = np.cross(forward, up)
    rot = np.vstack([right, forward, up])  # filas = ejes nuevos X, Y, Z

    p = pts @ rot.T
    size_y = p[:, 1].max() - p[:, 1].min()
    scale = entry["length_m"] / size_y
    p *= scale
    mn, mx = p.min(axis=0), p.max(axis=0)

    def point(spec):
        t, h = spec["t"], spec["h"]
        return np.array([
            (mn[0] + mx[0]) / 2.0 + spec.get("side", 0.0),
            mn[1] + t * (mx[1] - mn[1]),
            mn[2] + h * (mx[2] - mn[2]),
        ])

    grip = point(entry["grip"])
    offhand = point(entry["offhand"]) if "offhand" in entry else None
    muzzle = point(entry["muzzle"])

    xf = np.eye(4)
    xf[:3, :3] = rot * scale
    xf[:3, 3] = -grip
    mat = mathutils.Matrix(xf.tolist())
    for obj in meshes:
        obj.data.transform(mat)
        obj.data.update()

    def add_empty(name, pos):
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = 0.02
        e.location = tuple(pos - grip)
        bpy.context.scene.collection.objects.link(e)
        return e

    add_empty("Grip", grip)
    if offhand is not None:
        add_empty("OffHand", offhand)
    add_empty("Muzzle", muzzle)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", export_yup=True, export_apply=True)
    print("NORMALIZED", entry["id"], "size_xyz=", tuple(round(float(v), 3) for v in (mx - mn)), "forward=", forward.round(3), "up=", up.round(3))
    if preview_path:
        _render_preview(entry, preview_path, grip, offhand, muzzle, (mn + mx) / 2.0 - grip)


def _render_preview(entry, preview_path, grip, offhand, muzzle, center):
    """Vistas lateral y superior con cubos de colores en los sockets (rojo = Grip, verde = OffHand, azul = Muzzle)."""
    scene = bpy.context.scene
    for name, pos, color in (("Grip", grip, (1, 0, 0, 1)), ("OffHand", offhand, (0, 1, 0, 1)), ("Muzzle", muzzle, (0, 0.4, 1, 1))):
        if pos is None:
            continue
        bpy.ops.mesh.primitive_cube_add(size=0.02, location=tuple(pos - grip))
        cube = bpy.context.active_object
        mat = bpy.data.materials.new(name + "_m")
        mat.diffuse_color = color
        cube.data.materials.append(mat)
        cube.color = color
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "OBJECT"
    scene.display.shading.show_xray = True
    scene.display.shading.xray_alpha = 0.45
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 500
    size = entry["length_m"] * 1.15
    for suffix, cam_loc, cam_rot in (("side", (center[0] + 2.0, center[1], center[2]), (1.5708, 0, 1.5708)),
                                     ("top", (center[0], center[1], center[2] + 2.0), (0, 0, 0))):
        cam = bpy.data.cameras.new("c" + suffix)
        cam.type = "ORTHO"
        cam.ortho_scale = size
        co = bpy.data.objects.new("c" + suffix, cam)
        scene.collection.objects.link(co)
        co.location = cam_loc
        co.rotation_euler = cam_rot
        scene.camera = co
        scene.render.filepath = preview_path.replace(".png", "_%s.png" % suffix)
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    manifest = json.load(open(args[0], encoding="utf-8"))
    out_dir = args[1]
    preview_dir = args[2] if len(args) > 2 and args[2] != "-" else None
    only = set(args[3:])
    root = os.path.dirname(os.path.dirname(os.path.abspath(args[0])))
    root = os.path.dirname(root)  # raíz del proyecto (el manifiesto vive en tools/blender/)
    for wid, entry in manifest["weapons"].items():
        if only and wid not in only:
            continue
        entry = dict(entry)
        entry["id"] = wid
        entry["src"] = os.path.join(root, entry["src"])
        preview = os.path.join(preview_dir, wid + ".png") if preview_dir else None
        if preview_dir:
            os.makedirs(preview_dir, exist_ok=True)
        normalize(entry, os.path.join(out_dir, wid + ".glb"), preview)


main()
