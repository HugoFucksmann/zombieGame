"""Mutados v2 (realistas oscuros): cuerpo MPFB + deformaciones grandes + heridas con geometría y piel PBR horneada + LODs.

Uso (rutas ABSOLUTAS):
  blender --background --python tools/blender/build_mutant_v2.py -- --type flayed|twisted|bloater|host
          --out <ruta.glb> [--render <prefijo>] [--tex-dir <dir>] [--tex 2048] [--jpeg] [--no-bake] [--lods] [--seed 1]

Tipos:
  flayed   desollado: media piel arrancada con músculo húmedo a la vista, mandíbula descolgada, brazos largos.
  twisted  retorcido: torso y cuello girados contra natural, extremidades larguísimas, ojos negros.
  bloater  hinchado: vientre/espalda enormes con sacos reventados, piel translúcida con venas, cabeza pequeña.
  host     portador: masa tumoral sobre hombro y cabeza, brazo derecho hipertrofiado e izquierdo atrofiado.
Malla de piel `MutantBody`, `MutantEyes`, `MutantTeeth`, `MutantMouth` (compatible con MutantSurfaceSetup).
`--lods` exporta además `<out>_lod1.glb` (~40 %) y `<out>_lod2.glb` (~8 %) reutilizando las mismas texturas.
Reutiliza NB / bake_set / fix_unweighted de build_hero_base.py (se cargan por texto: no duplicar código).
"""
import math
import os
import random
import re
import sys

import bmesh
import bpy
from mathutils import Vector, kdtree, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER = arg("--render")
TYPE = arg("--type", "flayed")
SEED = int(arg("--seed", "1"))
TEX = int(arg("--tex", "2048"))
TEX_DIR = arg("--tex-dir") or (os.path.dirname(OUT) if OUT else None)
DO_BAKE = "--no-bake" not in argv
USE_JPEG = "--jpeg" in argv
LODS = "--lods" in argv
rng = random.Random(SEED)

# ---- reutilizar utilidades del generador del héroe (NB, materiales, bake, pesos)
HERO_SRC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_hero_base.py"), encoding="utf-8").read()


def grab(name):
    m = re.search(rf"^(?:def|class) {name}\b.*?(?=^\S|\Z)", HERO_SRC, re.S | re.M)
    if not m:
        raise RuntimeError("no se encontró " + name)
    return m.group(0)


for _n in ("new_mat", "NB", "ao_nodes", "vertex_color_material", "set_mat", "bake_set", "fix_unweighted"):
    exec(grab(_n), globals())

bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
from bl_ext.blender_org.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.blender_org.mpfb.services.targetservice import TargetService  # noqa: E402


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# ================================================================ 0. definición de tipos
FACE = [  # cara descolgada y asimétrica (común)
    ("head-age-incr", 0.9), ("chin-jaw-drop-incr", 1.0), ("chin-prognathism-incr", 0.7), ("mouth-scale-horiz-incr", 0.9),
    ("mouth-lowerlip-volume-incr", 1.0), ("mouth-angles-down", 1.0), ("l-eye-bag-incr", 0.8), ("r-eye-bag-incr", 0.8),
    ("nose-compression-compress", 0.6), ("forehead-nubian-incr", 0.7), ("asym-jaw-1-l", 0.8), ("r-ear-scale-incr", 0.7),
]
TYPES = {
    "flayed": dict(
        macro=dict(gender=1.0, age=0.64, muscle=0.30, weight=0.10, proportions=0.5, height=0.64),
        targets=FACE + [("measure-upperarm-length-incr", 0.8), ("measure-lowerarm-length-incr", 0.8), ("l-hand-fingers-length-incr", 0.9), ("r-hand-fingers-length-incr", 0.9),
                        ("l-hand-scale-incr", 0.6), ("r-hand-scale-incr", 0.6), ("neck-scale-vert-incr", 0.6), ("neck-trans-forward", 0.8), ("torso-scale-horiz-decr", 0.3)],
        bend=30, jaw=0.058, skin=(0.50, 0.36, 0.30), flay=0.62, rot=0.12, bruise=0.25, veins=0.5, sss=0.1, eye="milky",
        wounds=[("cut", 0.66, "front", (-0.12, 0.12), 0.05, 0.012, "x"), ("cut", 0.60, "front", (-0.10, 0.10), 0.045, 0.010, "x"), ("bite", 0.74, "side_r", (-0.34, -0.12), 0.05, 0.014, "z"),
                ("hole", 0.50, "front", (0.0, 0.12), 0.035, 0.020, "z"), ("cut", 0.68, "back", (-0.1, 0.1), 0.06, 0.012, "z")],
    ),
    "twisted": dict(
        macro=dict(gender=0.8, age=0.70, muscle=0.0, weight=0.0, proportions=0.5, height=0.72),
        targets=FACE + [("measure-upperarm-length-incr", 1.0), ("measure-lowerarm-length-incr", 1.0), ("l-upperarm-scale-vert-incr", 1.0), ("r-upperarm-scale-vert-incr", 1.0),
                        ("l-hand-fingers-length-incr", 1.0), ("r-hand-fingers-length-incr", 1.0), ("l-hand-scale-incr", 1.0), ("r-hand-scale-incr", 1.0),
                        ("torso-scale-vert-incr", 0.8), ("l-upperleg-scale-vert-incr", 0.5), ("r-upperleg-scale-vert-incr", 0.5), ("l-lowerleg-scale-vert-incr", 0.5), ("r-lowerleg-scale-vert-incr", 0.5),
                        ("neck-scale-vert-incr", 0.9), ("torso-scale-horiz-decr", 0.6)],
        bend=22, jaw=0.04, skin=(0.40, 0.38, 0.40), flay=0.0, rot=0.35, bruise=0.55, veins=0.9, sss=0.1, eye="black",
        wounds=[("cut", 0.62, "side_l", (0.1, 0.3), 0.045, 0.010, "z"), ("bite", 0.50, "back", (-0.12, 0.1), 0.045, 0.012, "z"), ("cut", 0.30, "side_r", (-0.25, -0.05), 0.04, 0.008, "z"),
                ("hole", 0.80, "side_r", (-0.35, -0.12), 0.025, 0.012, "z")],
    ),
    "bloater": dict(
        macro=dict(gender=1.0, age=0.60, muscle=0.2, weight=1.0, proportions=0.4, height=0.42),
        targets=FACE + [("stomach-pregnant-incr", 1.0), ("torso-scale-depth-incr", 1.0), ("torso-scale-horiz-incr", 0.9), ("hip-scale-horiz-incr", 1.0), ("buttocks-volume-incr", 1.0),
                        ("l-upperarm-fat-incr", 1.0), ("r-upperarm-fat-incr", 1.0), ("l-upperleg-fat-incr", 1.0), ("r-upperleg-fat-incr", 1.0), ("neck-double-incr", 1.0),
                        ("head-scale-depth-decr", 0.6), ("head-scale-horiz-decr", 0.5), ("l-upperleg-scale-vert-decr", 0.6), ("r-upperleg-scale-vert-decr", 0.6)],
        bend=16, jaw=0.036, skin=(0.55, 0.50, 0.26), flay=0.0, rot=0.6, bruise=0.45, veins=1.0, sss=0.35, eye="yellow",
        wounds=[("burst", 0.56, "front", (-0.12, 0.12), 0.095, 0.05, "z"), ("burst", 0.66, "front", (0.04, 0.22), 0.05, 0.026, "z"), ("burst", 0.60, "back", (-0.14, 0.1), 0.085, 0.045, "z"),
                ("burst", 0.50, "side_l", (0.1, 0.3), 0.05, 0.024, "z"), ("bite", 0.36, "front", (-0.2, -0.04), 0.045, 0.016, "z")],
    ),
    "host": dict(
        macro=dict(gender=1.0, age=0.68, muscle=0.35, weight=0.35, proportions=0.45, height=0.5),
        targets=FACE + [("l-upperarm-scale-depth-decr", 0.9), ("l-lowerarm-scale-depth-decr", 0.9), ("l-upperarm-scale-horiz-decr", 0.8), ("r-upperarm-scale-vert-incr", 1.0),
                        ("r-lowerarm-scale-vert-incr", 1.0), ("r-hand-scale-incr", 1.0), ("l-eye-scale-decr", 0.9), ("r-eye-scale-incr", 1.0), ("l-eye-trans-down", 0.9),
                        ("neck-trans-forward", 0.7)],
        bend=26, jaw=0.05, skin=(0.50, 0.42, 0.36), flay=0.0, rot=0.55, bruise=0.3, veins=0.7, sss=0.12, eye="milky",
        wounds=[("burst", 0.80, "side_r", (-0.36, -0.14), 0.06, 0.03, "z"), ("hole", 0.62, "front", (-0.16, 0.0), 0.04, 0.02, "z"), ("cut", 0.70, "back", (-0.1, 0.12), 0.06, 0.012, "z"),
                ("bite", 0.36, "side_l", (0.08, 0.28), 0.05, 0.014, "z")],
    ),
}
T = TYPES[TYPE]

# ================================================================ 1. cuerpo base
macro = TargetService.get_default_macro_info_dict()
macro.update(T["macro"])
body = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                 feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
body.name = "MutantBody"
missing = []
for name, w in T["targets"]:
    path = TargetService.target_full_path(name)
    if not path:
        missing.append(name)
        continue
    TargetService.load_target(body, path, weight=max(0.0, min(1.0, w * (0.9 + 0.2 * rng.random()))), name=name)
if missing:
    print("MUT: targets no encontrados:", missing)
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
mesh = body.data
vg = {g.name: g.index for g in body.vertex_groups}
body_idx = vg["body"]


def is_body_list():
    return [any(g.group == body_idx for g in v.groups) for v in mesh.vertices]


IS_BODY = is_body_list()


def group_center(name):
    idx = vg[name]
    pts = [v.co for v in mesh.vertices if any(g.group == idx for g in v.groups)]
    return sum(pts, Vector()) / len(pts)


def refs():
    global L_EYE, R_EYE, eye_c, mouth_c, z_min, z_max, H
    L_EYE, R_EYE = group_center("joint-l-eye"), group_center("joint-r-eye")
    eye_c = (L_EYE + R_EYE) / 2
    mouth_c = group_center("joint-mouth")
    zs = [v.co.z for v in mesh.vertices if IS_BODY[v.index]]
    z_min, z_max = min(zs), max(zs)
    H = z_max - z_min


refs()
Z_EYE_FRAC = (eye_c.z - z_min) / H

# ================================================================ 2. boca abierta (costura de labios + mandíbula descolgada)
seam_z = (group_center("helper-upper-teeth").z + group_center("helper-lower-teeth").z) / 2 + 0.008
face_y = eye_c.y
bm = bmesh.new()
bm.from_mesh(mesh)
dlay = bm.verts.layers.deform.verify()
seam = [e for e in bm.edges if all(abs(v.co.z - seam_z) < 0.0045 and abs(v.co.x) < 0.027 and v.co.y < face_y - 0.015 and body_idx in v[dlay] for v in e.verts)]
bmesh.ops.split_edges(bm, edges=seam)
bm.to_mesh(mesh)
bm.free()
mesh.update()
IS_BODY = is_body_list()
vz = [[] for _ in mesh.vertices]
for poly in mesh.polygons:
    cz = sum(mesh.vertices[i].co.z for i in poly.vertices) / len(poly.vertices)
    for i in poly.vertices:
        vz[i].append(cz)
gl = {n: vg[n] for n in ("helper-upper-teeth", "helper-lower-teeth", "helper-tongue")}
JAW_DROP, JAW_FWD = T["jaw"], 0.010
for v in mesh.vertices:
    c = v.co
    gs = {g.group for g in v.groups}
    if gl["helper-upper-teeth"] in gs:
        continue
    lower = gl["helper-lower-teeth"] in gs or gl["helper-tongue"] in gs or (IS_BODY[v.index] and vz[v.index] and sum(vz[v.index]) / len(vz[v.index]) < seam_z - 0.0005)
    if not lower or c.y > face_y + 0.02 or c.z > seam_z + 0.01 or c.z < seam_z - 0.14:
        continue
    w = (1 - sstep(seam_z - 0.065, seam_z - 0.125, c.z)) * (1 - sstep(0.028, 0.115, abs(c.x))) ** 1.3
    v.co = c + Vector((0, -JAW_FWD * w, -JAW_DROP * w))
mesh.update()
bm = bmesh.new()
bm.from_mesh(mesh)
near = [v for v in bm.verts if (v.co - Vector((0, face_y - 0.02, seam_z - 0.02))).length < 0.075]
for _ in range(3):
    bmesh.ops.smooth_vert(bm, verts=near, factor=0.35, use_axis_x=True, use_axis_y=True, use_axis_z=True)
bm.to_mesh(mesh)
bm.free()
mesh.update()


# ================================================================ 3. deformaciones globales por tipo
def surf_pick(zf, mode, xr=(-9, 9)):
    best, bv = None, None
    for v in mesh.vertices:
        if not IS_BODY[v.index] or not (xr[0] <= v.co.x <= xr[1]) or abs((v.co.z - z_min) / H - zf) > 0.025:
            continue
        key = {"front": -v.co.y, "back": v.co.y, "side_r": -v.co.x, "side_l": v.co.x, "up": v.co.z}[mode]
        if best is None or key > best:
            best, bv = key, v
    return bv


ARM_EXCL = []   # nombres de grupos de brazo (se rellena tras el rig): los bultos no deben arrastrar los brazos


def grow(c0, rad, hgt, direction=None):
    """Bulto suave: desplaza la piel a lo largo de `direction` (fija: evita arrugas) con falloff gaussiano."""
    for v in mesh.vertices:
        if not IS_BODY[v.index]:
            continue
        if ARM_EXCL and weight_of(v, ARM_EXCL) > 0.6:
            continue
        d = (v.co - c0).length
        if d < rad * 2.2:
            v.co = v.co + (direction if direction is not None else v.normal) * (hgt * math.exp(-(d / rad) ** 2 * 1.6))


def inflate(zf, width, amount, xmax=0.26):
    nrm = [v.normal.copy() for v in mesh.vertices]
    for v in mesh.vertices:
        if not IS_BODY[v.index]:
            continue
        zf_ = (v.co.z - z_min) / H
        k = amount * math.exp(-((zf_ - zf) / width) ** 2) * (1 - sstep(xmax - 0.08, xmax, abs(v.co.x)))
        if k > 0.002 and nrm[v.index].z < 0.8:
            v.co += nrm[v.index] * k


def bend(deg, pivot_f=0.52):
    pz = z_min + H * pivot_f
    for v in mesh.vertices:
        t = (v.co.z - pz) / (z_max - pz)
        if t <= 0:
            continue
        a = math.radians(deg) * min(1.0, t) ** 1.3
        y, z = v.co.y, v.co.z - pz
        v.co.y = y * math.cos(a) - z * math.sin(a)
        v.co.z = pz + y * math.sin(a) + z * math.cos(a)


def twist(f0, f1, deg, axis_y, xlim=9.0):
    """Gira alrededor de la vertical (x=0, y=axis_y): 0 bajo f0, `deg` sobre f1. xlim<9 reduce el giro de las extremidades."""
    for v in mesh.vertices:
        t = sstep(z_min + H * f0, z_min + H * f1, v.co.z)
        t *= 1.0 - 0.7 * sstep(0.17, xlim, abs(v.co.x)) if xlim < 9 else 1.0
        if t <= 0:
            continue
        a = math.radians(deg) * t
        x, y = v.co.x, v.co.y - axis_y
        v.co.x = x * math.cos(a) - y * math.sin(a)
        v.co.y = axis_y + x * math.sin(a) + y * math.cos(a)


def spine_ridge(f0=0.52, f1=0.82, amp=0.06):
    sp_lo, sp_hi = z_min + H * f0, z_min + H * f1
    sel = [v for v in mesh.vertices if IS_BODY[v.index] and sp_lo < v.co.z < sp_hi and abs(v.co.x) < 0.06]
    spine_y = sum(v.co.y for v in sel) / max(1, len(sel)) - 0.01
    for v in sel:
        if v.co.y > spine_y:
            v.co.y += amp * max(0.0, math.cos(2 * math.pi * (v.co.z - sp_lo) / 0.075)) ** 6 * (1 - abs(v.co.x) / 0.06) ** 1.5


if TYPE == "flayed":
    bend(T["bend"])
    spine_ridge(amp=0.08)
    # costillas marcadas: surcos horizontales en pecho y flancos
    nrm = [v.normal.copy() for v in mesh.vertices]
    for v in mesh.vertices:
        if IS_BODY[v.index] and abs(v.co.x) < 0.2 and v.normal.y < -0.2 and 0.58 < (v.co.z - z_min) / H < 0.76:
            v.co += nrm[v.index] * (-0.007 * max(0.0, math.cos(2 * math.pi * (v.co.z - z_min) / (H * 0.035))) ** 3)
elif TYPE == "twisted":
    neck_y = sum(v.co.y for v in mesh.vertices if IS_BODY[v.index] and abs((v.co.z - z_min) / H - (Z_EYE_FRAC - 0.06)) < 0.01 and abs(v.co.x) < 0.05) / max(1, len([1 for v in mesh.vertices if IS_BODY[v.index] and abs((v.co.z - z_min) / H - (Z_EYE_FRAC - 0.06)) < 0.01 and abs(v.co.x) < 0.05]))
    bend(T["bend"])
    twist(0.50, 0.74, 62, neck_y + 0.02, xlim=0.45)          # torso superior girado
    twist(Z_EYE_FRAC - 0.22, Z_EYE_FRAC - 0.03, 80, neck_y)  # cuello/cabeza girados contra natural
    spine_ridge(amp=0.06)
elif TYPE == "bloater":
    bend(T["bend"])
    inflate(0.52, 0.075, 0.12)
    inflate(0.62, 0.07, 0.07)
    inflate(0.44, 0.07, 0.05)
elif TYPE == "host":
    bend(T["bend"])
    spine_ridge(amp=0.05)
mesh.update()
refs()

# ================================================================ 4. rig Mixamo
arm = HumanService.add_builtin_rig(body, "mixamo", import_weights=True)
print("MUT: rig", arm.name, len(arm.data.bones), "huesos")
bpy.context.view_layer.update()
vg = {g.name: g.index for g in body.vertex_groups}


def weight_of(v, names):
    idx = [vg[n] for n in names if n in vg]
    return min(1.0, sum(g.weight for g in v.groups if g.group in idx))


if TYPE == "host":   # brazo derecho hipertrofiado (sección transversal)
    ax_a = arm.data.bones["mixamorig:RightArm"].head_local
    ax_b = arm.data.bones["mixamorig:RightHand"].head_local
    axis = (ax_b - ax_a).normalized()
    names = [n for n in vg if n.startswith("mixamorig:RightArm") or n.startswith("mixamorig:RightForeArm") or n.startswith("mixamorig:RightHand")]
    for v in mesh.vertices:
        w = weight_of(v, names)
        if w > 0.01 and IS_BODY[v.index]:
            fall = 1.0 if "Hand" not in "".join(n for n in names if any(g.group == vg[n] and g.weight > 0.5 for g in v.groups)) else 0.7
            rel = v.co - ax_a
            along = axis * rel.dot(axis)
            v.co = ax_a + along + (rel - along) * (1 + 0.85 * w * fall)
DIRS = {"front": Vector((0, -1, 0)), "back": Vector((0, 1, 0)), "side_r": Vector((-1, 0.0, 0.25)), "side_l": Vector((1, 0.0, 0.25))}
GROWTHS = {"bloater": ((0.70, "back", (-0.12, 0.12), 0.16, 0.13), (0.58, "back", (0.05, 0.25), 0.11, 0.09), (0.62, "front", (-0.22, -0.05), 0.09, 0.07), (0.50, "side_l", (0.1, 0.3), 0.10, 0.07)),
           "host": ((0.80, "side_r", (-0.40, -0.10), 0.14, 0.17), (0.90, "side_r", (-0.2, -0.04), 0.08, 0.10), (0.70, "back", (-0.12, 0.12), 0.13, 0.11), (0.66, "side_r", (-0.34, -0.12), 0.07, 0.07))}
ARM_EXCL.extend([n for n in vg if any(k in n for k in ("Arm", "Hand")) and "Shoulder" not in n] if TYPE in GROWTHS else [])
for zf, mode, xr, rad, hgt in GROWTHS.get(TYPE, ()):
    pv = surf_pick(zf, mode, xr)
    if pv:
        grow(pv.co.copy(), rad, hgt, DIRS[mode])
mesh.update()

# ================================================================ 5. heridas: subdivisión local + cráteres/cortes
WOUNDS = []   # (kind, centro, normal, L, W, depth, axis, mode)
for kind, zf, mode, xr, rad, depth, axis_ in T["wounds"]:
    pv = surf_pick(zf, mode, xr)
    if pv is None:
        continue
    L = rad * (2.4 if kind == "cut" else 1.0)
    W_ = rad * (0.38 if kind == "cut" else 1.0)
    WOUNDS.append((kind, pv.co.copy(), pv.normal.copy(), L, W_, depth, axis_, mode))

bm = bmesh.new()
bm.from_mesh(mesh)
for _ in range(1):
    bm.edges.ensure_lookup_table()
    sel = []
    for e in bm.edges:
        mid = (e.verts[0].co + e.verts[1].co) / 2
        if any((mid - w[1]).length < max(w[3], w[4]) * 1.9 for w in WOUNDS):
            sel.append(e)
    bmesh.ops.subdivide_edges(bm, edges=sel, cuts=1, use_grid_fill=True)
bm.to_mesh(mesh)
bm.free()
mesh.update()
IS_BODY = is_body_list()
for kind, c0, n0, L, W_, depth, axis_, mode in WOUNDS:
    ia = {"x": 0, "z": 2}[axis_]
    inn = 0 if mode.startswith("side") else 1
    it = ({0, 1, 2} - {ia, inn}).pop()
    for v in mesh.vertices:
        if not IS_BODY[v.index]:
            continue
        d = v.co - c0
        if d.length > max(L, W_) * 2.6:
            continue
        r2 = (d[ia] / L) ** 2 + (d[it] / W_) ** 2
        r = math.sqrt(r2)
        crater = math.exp(-r2 * 1.6)
        rim = math.exp(-((r - 1.2) / 0.38) ** 2)
        lip = 0.55 if kind == "burst" else 0.3
        v.co = v.co + n0 * (-depth * crater + depth * lip * rim)
mesh.update()
print("MUT: heridas", len(WOUNDS), "piel:", len(mesh.vertices), "verts")

# ================================================================ 6. ojos, dientes, cavidad y limpieza de helpers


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
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


eyes = extract("MutantEyes", ["helper-l-eye", "helper-r-eye"], subdiv=2)
teeth = extract("MutantTeeth", ["helper-upper-teeth", "helper-lower-teeth", "helper-tongue"], subdiv=1)
t_c = sum((v.co for v in teeth.data.vertices), Vector()) / len(teeth.data.vertices)
for v in teeth.data.vertices:   # dientes irregulares
    v.co += Vector((noise.noise(v.co * 170), noise.noise(v.co * 170 + Vector((7, 3, 1))), noise.noise(v.co * 170 + Vector((2, 9, 4))))) * 0.0022
cav_m = bpy.data.meshes.new("MutantMouth")
bm_c = bmesh.new()
bmesh.ops.create_uvsphere(bm_c, u_segments=16, v_segments=10, radius=1.0)
for v in bm_c.verts:
    v.co = Vector((v.co.x * 0.036, v.co.y * 0.040, v.co.z * 0.040)) + t_c + Vector((0, 0.022, 0.0))
bm_c.to_mesh(cav_m)
bm_c.free()
mouth_obj = bpy.data.objects.new("MutantMouth", cav_m)
bpy.context.scene.collection.objects.link(mouth_obj)
mouth_obj.parent = arm
hg = mouth_obj.vertex_groups.new(name="mixamorig:Head")
hg.add(list(range(len(cav_m.vertices))), 1.0, "REPLACE")
amod = mouth_obj.modifiers.new("Armature", "ARMATURE")
amod.object = arm
for pl in cav_m.polygons:
    pl.use_smooth = True

bm = bmesh.new()
bm.from_mesh(mesh)
dl = bm.verts.layers.deform.verify()
bmesh.ops.delete(bm, geom=[v for v in bm.verts if body_idx not in v[dl]], context="VERTS")
bm.to_mesh(mesh)
bm.free()
mesh.update()
for pl in mesh.polygons:
    pl.use_smooth = True
print("MUT: piel final", len(mesh.vertices), "verts,", sum(len(p.vertices) - 2 for p in mesh.polygons), "tris")


def paint(obj, fn):
    ca = obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(obj.data.vertices):
        ca.data[i].color = fn(v.co)


EYE = {"milky": dict(scl=(0.46, 0.43, 0.30), iris=(0.30, 0.34, 0.36), pup=(0.01, 0.01, 0.01), vein=0.55, ri=34, rp=7),
       "black": dict(scl=(0.012, 0.01, 0.012), iris=(0.02, 0.0, 0.0), pup=(0.0, 0.0, 0.0), vein=0.0, ri=34, rp=0),
       "yellow": dict(scl=(0.55, 0.45, 0.10), iris=(0.55, 0.18, 0.02), pup=(0.0, 0.0, 0.0), vein=0.35, ri=28, rp=9)}[T["eye"]]


def eye_color(co):
    c = L_EYE if co.x > eye_c.x else R_EYE
    d = co - c
    d = d.normalized() if d.length > 0 else Vector((0, -1, 0))
    ang = math.acos(min(1.0, max(0.0, -d.y)))
    vein = max(0.0, noise.noise(d * 9.0)) ** 1.5 * EYE["vein"] * (0.4 + 0.6 * sstep(0.2, 1.0, abs(d.x)))
    scl = lerp3(EYE["scl"], (0.5, 0.05, 0.04), min(1.0, vein * 2.2))
    if ang < math.radians(EYE["ri"]):
        col = EYE["iris"]
        if ang < math.radians(EYE["rp"]):
            col = EYE["pup"]
        return (*col, 1)
    return (*scl, 1)


paint(eyes, eye_color)
paint(teeth, lambda co: lerp3((0.42, 0.34, 0.18), (0.30, 0.17, 0.12), min(1.0, max(0.0, 0.5 + noise.noise(co * 220)))) + (1,))
for o in (eyes, teeth):
    if not [m for m in o.modifiers if m.type == "ARMATURE"]:
        o.modifiers.new("Armature", "ARMATURE").object = arm


# ================================================================ 7. materiales procedurales + horneado
def skin_material():
    m = new_mat("MutantSkin")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    ao, cav = ao_nodes(b, 0.06)
    T["skin"] = tuple(c * 0.72 for c in T["skin"])
    base = (*T["skin"], 1)
    col = b.mix(b.ramp(b.noise(2.4, 4), [(0.3, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), base, tuple(min(1.0, c * 1.12) for c in T["skin"]) + (1,))
    col = b.mix(b.math("MULTIPLY", b.ramp(b.noise(9.0, 5), [(0.4, (0, 0, 0, 1)), (0.75, (1, 1, 1, 1))]), 0.4), col, (0.42, 0.26, 0.22, 1))
    # hematomas
    bru = b.ramp(b.noise(3.1, 3, 0.55, 0.6), [(0.54 - 0.1 * T["bruise"], (0, 0, 0, 1)), (0.66, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", bru, 0.8), col, (0.26, 0.13, 0.24, 1))
    # putrefacción / moho
    rot = b.ramp(b.noise(6.5, 5, 0.6, 0.4), [(0.60 - 0.2 * T["rot"], (0, 0, 0, 1)), (0.70, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", rot, 0.85), col, (0.22, 0.26, 0.16, 1))
    necro = b.ramp(b.voronoi(38.0), [(0.0, (1, 1, 1, 1)), (0.12, (0, 0, 0, 1))])
    col = b.mix(b.math("MULTIPLY", b.math("MULTIPLY", necro, rot), 0.7), col, (0.06, 0.05, 0.04, 1))
    # venas: red fina y azulada, muy marcada en el hinchado
    vn = b.math("ABSOLUTE", b.math("SUBTRACT", b.noise(34.0, 5, 0.55, 2.2), 0.5))
    veins = b.ramp(vn, [(0.0, (1, 1, 1, 1)), (0.012 + 0.020 * T["veins"], (0, 0, 0, 1))])
    col = b.mix(b.math("MULTIPLY", veins, 0.12 + 0.35 * T["veins"]), col, (0.20, 0.07, 0.14, 1))
    # suciedad en extremidades y cavidades
    zf_n = b.math("DIVIDE", b.math("SUBTRACT", sep.outputs["Z"], z_min), H)
    dirt = b.ramp(zf_n, [(0.02, (1, 1, 1, 1)), (0.30, (0, 0, 0, 1))])
    col = b.mix(b.math("MULTIPLY", dirt, 0.6), col, (0.09, 0.07, 0.05, 1))
    col = b.mix(b.math("MULTIPLY", cav, 0.5), col, (0.10, 0.03, 0.03, 1))
    # piel arrancada: músculo húmedo con fibras verticales
    flay_mask = None
    rough_in = None
    if T["flay"] > 0:
        f0 = b.noise(1.9, 4, 0.55, 0.9)
        thr = 0.72 - 0.4 * T["flay"]
        outer = b.ramp(f0, [(thr - 0.03, (0, 0, 0, 1)), (thr + 0.01, (1, 1, 1, 1))])
        inner = b.ramp(f0, [(thr + 0.012, (0, 0, 0, 1)), (thr + 0.05, (1, 1, 1, 1))])
        edge = b.math("MULTIPLY", outer, b.math("SUBTRACT", 1.0, inner))
        mp = b.node("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (46.0, 46.0, 2.2)
        b.L.new(b.tc.outputs["Object"], mp.inputs["Vector"])
        fn = b.node("ShaderNodeTexNoise")
        fn.inputs["Scale"].default_value = 1.0
        fn.inputs["Detail"].default_value = 5.0
        b.L.new(mp.outputs["Vector"], fn.inputs["Vector"])
        fib = fn.outputs["Fac"]
        muscle = b.ramp(fib, [(0.3, (0.07, 0.004, 0.006, 1)), (0.55, (0.24, 0.02, 0.02, 1)), (0.8, (0.40, 0.09, 0.07, 1))])
        tendon = b.ramp(b.noise(7.0, 3, 0.5, 0.3), [(0.62, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))])
        muscle = b.mix(b.math("MULTIPLY", tendon, 0.65), muscle, (0.62, 0.45, 0.36, 1))
        muscle = b.mix(b.math("MULTIPLY", edge, 0.8), muscle, (0.30, 0.20, 0.08, 1))     # borde de piel/grasa
        flay_mask = inner if False else b.math("MULTIPLY", inner, 1.0)
        col = b.mix(b.math("MAXIMUM", flay_mask, b.math("MULTIPLY", edge, 0.7)), col, muscle)
        rough_in = flay_mask
    # heridas: núcleo oscuro, anillo inflamado y regueros
    wound_core = None
    for kind, c0, n0, L, W_, depth, axis_, mode in WOUNDS:
        ia = {"x": 0, "z": 2}[axis_]
        inn = 0 if mode.startswith("side") else 1
        it = ({0, 1, 2} - {ia, inn}).pop()
        rad = [0.05, 0.05, 0.05]
        rad[ia], rad[it], rad[inn] = L, W_, 0.05
        core = b.blob(c0, [r_ * 0.9 for r_ in rad], 0.55)
        ring = b.blob(c0, [r_ * 2.6 for r_ in rad], 0.8)
        col = b.mix(b.math("MULTIPLY", ring, 0.75), col, (0.22, 0.03, 0.035, 1))
        col = b.mix(b.math("MULTIPLY", core, 0.97), col, (0.045, 0.002, 0.003, 1))
        drip_r = [0.012, 0.05, max(L, W_) * 3.4]
        dc = c0 + Vector((0, 0, -max(L, W_) * 2.0))
        dr = b.ramp(b.noise(90.0, 2), [(0.35, (0.2, 0.2, 0.2, 1)), (0.6, (1, 1, 1, 1))])
        drip = b.math("MULTIPLY", b.blob(dc, drip_r, 0.8), dr)
        col = b.mix(b.math("MULTIPLY", drip, 0.8), col, (0.11, 0.005, 0.006, 1))
        wound_core = core if wound_core is None else b.math("MAXIMUM", wound_core, core)
    col = b.mix(1.0, col, b.ramp(ao, [(0.0, (0.7, 0.7, 0.7, 1)), (0.8, (1, 1, 1, 1))]), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    # relieve
    pores = b.ramp(b.voronoi(480.0), [(0.0, (0, 0, 0, 1)), (0.25, (1, 1, 1, 1))])
    height = b.math("ADD", b.math("MULTIPLY", pores, 0.45), b.math("MULTIPLY", b.noise(36.0, 6), 0.45))
    if flay_mask is not None:
        height = b.math("ADD", height, b.math("MULTIPLY", b.math("MULTIPLY", flay_mask, fib), 0.9))
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.005
    b.L.new(height, bump.inputs["Height"])
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # rugosidad: piel mate; músculo y heridas húmedos
    rough = b.ramp(b.noise(22.0, 4), [(0.3, (0.5, 0.5, 0.5, 1)), (0.7, (0.72, 0.72, 0.72, 1))])
    if rough_in is not None:
        rough = b.mix(rough_in, rough, (0.32, 0.32, 0.32, 1))
    if wound_core is not None:
        rough = b.mix(wound_core, rough, (0.22, 0.22, 0.22, 1))
    b.L.new(rough, bsdf.inputs["Roughness"])
    bsdf.inputs["Subsurface Weight"].default_value = T["sss"]
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


set_mat(body, skin_material())
set_mat(eyes, vertex_color_material("EyeMat", 0.03, coat=1.0))
set_mat(teeth, vertex_color_material("TeethMat", 0.4))
set_mat(mouth_obj, vertex_color_material("MouthMat", 0.5))
mc = mouth_obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for i in range(len(mouth_obj.data.vertices)):
    mc.data[i].color = (0.05, 0.005, 0.008, 1)
if DO_BAKE:
    set_mat(body, bake_set(body, body.data.materials[0], f"mut_{TYPE}", TEX))
    print("MUT: horneado")

# ================================================================ 8. pies en z=0, escena y renders
bpy.context.view_layer.update()
zmin_w = min(v.co.z for v in mesh.vertices)
arm.location.z -= zmin_w
bpy.context.view_layer.update()
HW = max(v.co.z for v in mesh.vertices) - zmin_w
HEAD_Z = eye_c.z - zmin_w
print("MUT: altura", round(HW, 3), "m")

scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in {"LIGHT", "CAMERA"} or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)
world = scene.world or bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.06, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
for nm_, loc, en, rot, sz in (("key", (-2.5, -3.0, 3.0), 260, (55, 0, -40), 2.5), ("fill", (3.0, -2.5, 1.5), 70, (75, 0, 50), 3.0), ("rim", (2.5, 3.0, 2.5), 220, (-125, 0, -35), 2.0)):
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
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"

if RENDER:
    shots = [("front", 0, 3.6, 50, HW * 0.5), ("q3", 40, 3.6, 50, HW * 0.5), ("back", 180, 3.6, 50, HW * 0.5), ("side", 90, 3.6, 50, HW * 0.5),
             ("face", 20, 0.9, 70, HEAD_Z - 0.02), ("torso", 25, 1.5, 60, HW * 0.62)]
    for tag, ang, dist, lens, zc in shots:
        cam_d.lens = lens
        a = math.radians(ang)
        center = Vector((0, eye_c.y if tag == "face" else 0, zc))
        cam.location = center + Vector((-math.sin(a), -math.cos(a), 0)) * dist
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_{tag}.png"
        bpy.ops.render.render(write_still=True)
    for k, (kind, c0, n0, L, W_, depth, axis_, mode) in enumerate(WOUNDS[:2]):
        cam_d.lens = 70
        wc = c0 + Vector((0, 0, -zmin_w))
        cam.location = wc + n0.normalized() * 0.65
        cam.rotation_euler = (wc - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_wound{k}.png"
        bpy.ops.render.render(write_still=True)

# ================================================================ 9. export (+ LODs)
ALL = [body, eyes, teeth, mouth_obj]
for o_ in ALL:
    n = fix_unweighted(o_)
    if n:
        print("MUT: pesos reparados", o_.name, n)


def export(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o_ in objs + [arm]:
        o_.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=False, export_yup=True, export_image_format="AUTO")
    print("MUT: exportado", path)


def lod_copy(target_tris, tag):
    full = sum(len(p.vertices) - 2 for p in body.data.polygons)
    ratio = min(1.0, target_tris / full)
    cp = body.copy()
    cp.data = body.data.copy()
    cp.name = f"MutantBody_{tag}"
    scene.collection.objects.link(cp)
    for m in list(cp.modifiers):
        cp.modifiers.remove(m)
    bpy.ops.object.select_all(action="DESELECT")
    cp.select_set(True)
    bpy.context.view_layer.objects.active = cp
    dm = cp.modifiers.new("Decimate", "DECIMATE")
    dm.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=dm.name)
    cp.modifiers.new("Armature", "ARMATURE").object = arm
    print("MUT: LOD", tag, sum(len(p.vertices) - 2 for p in cp.data.polygons), "tris")
    return cp


if OUT:
    export(OUT, ALL)
    if LODS:
        base = OUT[:-4]
        l1 = lod_copy(12000, "lod1")
        export(base + "_lod1.glb", [l1, eyes, teeth, mouth_obj])
        l2 = lod_copy(2500, "lod2")
        export(base + "_lod2.glb", [l2, eyes, teeth, mouth_obj])
