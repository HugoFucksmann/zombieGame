"""Mutado "pustuloso": humano mutado con granos gigantes (algunos ya reventados), tumores y rostro deformado.

Uso (desde la raíz del proyecto, con rutas ABSOLUTAS en Windows/Git Bash):
  blender --background --python tools/blender/build_mutant_pustule.py -- --out <ruta.glb> [--render <prefijo>]
          [--seed 1] [--pustules 14] [--tex-dir <dir>] [--no-bake]
          [--variant pustule|fat|long] [--nude] [--bumps pustule|dome|fungus|boil] [--rash] [--skin-ratio 1.0]

`--bumps boil` (forúnculos): cabeza de pus amarillo-verdosa (a veces punta negra), base inflamada roja/violácea,
racimos alrededor de los grandes, ~30% reventados (cráter de pus con coágulos y costra), nunca bajo el taparrabos;
activa `--rash` (sarpullido horneado: placas rojas con pápulas, puntos de pus, descamación y costras de rascado) y
decima la piel (`--skin-ratio` 0.55). Mutado "largo purulento": `--variant long --nude --bumps boil`.

Partes exportadas (todas con el rig Mixamo `mixamorig:*`):
  MutantBody (piel, texturas horneadas albedo/normal/roughness), MutantPants, MutantShirt (ropa rasgada),
  MutantPustules (granos, color por vértice, shape key `burst` en los intactos), MutantEyes, MutantTeeth.
Convenciones: Z arriba, mira a -Y, izquierda del personaje = +X (la derecha es -X).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, kdtree, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER = arg("--render")
SEED = int(arg("--seed", "1"))
BOIL = arg("--bumps", "pustule") == "boil"   # forúnculos: base inflamada + cabeza de pus, racimos, reventados con costra
FUNGUS = arg("--bumps", "pustule") == "fungus"   # hongos: sombrero + tallo, mismos conformado y pesos que los granos
NUDE = "--nude" in argv     # sin ropa: se exporta solo la piel (el AO se hornea sin tela)
DOME = arg("--bumps", "pustule") in ("dome", "fungus")   # granos como cúpulas bajas y suaves superpuestas a la piel (más finos, más cantidad)
RASH = BOIL or "--rash" in argv   # sarpullido horneado en la piel: placas rojas con pápulas, puntos de pus, descamación, costras
SKIN_RATIO = float(arg("--skin-ratio", "0.55" if BOIL else "1.0"))   # decimado de la piel (presupuesto de triángulos)
N_PUST = int(arg("--pustules", "34" if FUNGUS else "46" if BOIL else "70" if DOME else ("30" if "fat" == arg("--variant", "pustule") else "14")))
TEX_DIR = arg("--tex-dir") or (os.path.dirname(OUT) if OUT else None)
DO_BAKE = "--no-bake" not in argv
VARIANT = arg("--variant", "pustule")   # "pustule" (delgado, el original) | "fat" (obeso) | "long" (alto, brazos largos)
FAT = VARIANT == "fat"
LONG = VARIANT == "long"
HEAD_SRC = arg("--head")      # GLB de zombi cuya cabeza se injerta (reemplaza cabeza, ojos, dientes y boca)
LITE = "--lite" in argv      # variante liviana: texturas 512, piel decimada, granos simples
rng = random.Random(SEED)
# la escena de inicio trae un cubo de 2 m en el origen: si sigue ahí al hornear, el AO del material lo "ve"
# y deja un corte recto en la piel (pecho/muslos). Se borra antes de nada.
for _o in list(bpy.data.objects):
    if _o.type in {"MESH", "LIGHT", "CAMERA"}:
        bpy.data.objects.remove(_o)

bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
from bl_ext.blender_org.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.blender_org.mpfb.services.targetservice import TargetService  # noqa: E402


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def jit(w):
    return min(1.0, w * rng.uniform(0.85, 1.15))


# ================================================================ 1. cuerpo base + targets
macro = TargetService.get_default_macro_info_dict()
macro.update({"gender": 1.0, "age": 0.66, "muscle": 0.10, "weight": 0.22, "proportions": 0.5, "height": 0.56})
if FAT:
    macro.update({"age": 0.58, "muscle": 0.30, "weight": 1.0, "height": 0.50})
if LONG:
    macro.update({"age": 0.70, "muscle": 0.0, "weight": 0.0, "height": 1.0})
body = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                 feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
body.name = "MutantBody"

TARGETS = [
    # cuerpo
    ("neck-trans-forward", 0.9), ("neck-scale-vert-incr", 0.5), ("head-trans-forward", 0.5),
    ("torso-scale-depth-decr", 0.3), ("torso-vshape-incr", 0.5), ("stomach-pregnant-incr", 0.45),
    ("l-upperarm-scale-vert-incr", 0.8), ("r-upperarm-scale-vert-incr", 1.0),
    ("l-lowerarm-scale-vert-incr", 0.9), ("r-lowerarm-scale-vert-incr", 1.0),
    ("l-upperleg-scale-horiz-decr", 0.4), ("r-upperleg-scale-horiz-decr", 0.4),
    # rostro: asimétrico, mandíbula descolgada, ojos desiguales
    ("head-age-incr", 0.9), ("chin-jaw-drop-incr", 1.0), ("chin-prognathism-incr", 0.8),
    ("mouth-scale-horiz-incr", 0.9), ("mouth-lowerlip-volume-incr", 1.0), ("mouth-angles-down", 1.0),
    ("l-eye-scale-decr", 0.7), ("r-eye-scale-incr", 0.9), ("l-eye-trans-down", 0.8),
    ("l-eye-bag-incr", 0.6), ("r-eye-bag-incr", 0.6),
    ("r-cheek-volume-incr", 1.0), ("l-cheek-volume-decr", 0.9), ("l-cheek-bones-decr", 0.8),
    ("forehead-nubian-incr", 0.9), ("forehead-temple-incr", 0.7), ("nose-compression-compress", 0.7),
    ("nose-flaring-incr", 0.6), ("r-ear-scale-incr", 0.8), ("asym-jaw-1-l", 0.8),
]
if FAT:
    drop = {"l-cheek-volume-decr", "l-cheek-bones-decr", "torso-vshape-incr", "torso-scale-depth-decr", "l-upperleg-scale-horiz-decr", "r-upperleg-scale-horiz-decr", "stomach-pregnant-incr",
            "l-lowerarm-scale-vert-incr", "r-lowerarm-scale-vert-incr"}
    TARGETS = [t for t in TARGETS if t[0] not in drop] + [
        ("stomach-pregnant-incr", 1.0), ("torso-scale-depth-incr", 1.0), ("torso-scale-horiz-incr", 0.9), ("hip-scale-horiz-incr", 1.0), ("hip-scale-depth-incr", 0.8), ("buttocks-volume-incr", 1.0), ("l-upperleg-scale-horiz-incr", 0.7), ("r-upperleg-scale-horiz-incr", 0.7),
        ("l-upperarm-fat-incr", 1.0), ("r-upperarm-fat-incr", 1.0), ("l-lowerarm-fat-incr", 0.8), ("r-lowerarm-fat-incr", 0.8),
        ("l-upperleg-fat-incr", 1.0), ("r-upperleg-fat-incr", 1.0), ("l-lowerleg-fat-incr", 0.7), ("r-lowerleg-fat-incr", 0.7),
        ("neck-scale-horiz-incr", 0.8), ("head-fat-incr", 1.0), ("neck-double-incr", 1.0), ("l-cheek-volume-incr", 0.9), ("chin-height-decr", 0.4), ("l-lowerarm-scale-vert-incr", 0.5), ("r-lowerarm-scale-vert-incr", 0.6),
    ]
if LONG:   # alto, extremidades larguísimas, manos enormes de dedos largos
    drop = {"l-upperarm-scale-vert-incr", "r-upperarm-scale-vert-incr", "l-lowerarm-scale-vert-incr", "r-lowerarm-scale-vert-incr",
            "torso-scale-depth-decr", "l-upperleg-scale-horiz-decr", "r-upperleg-scale-horiz-decr", "stomach-pregnant-incr"}
    TARGETS = [t for t in TARGETS if t[0] not in drop] + [
        ("l-upperarm-scale-vert-incr", 1.0), ("r-upperarm-scale-vert-incr", 1.0), ("l-lowerarm-scale-vert-incr", 1.0), ("r-lowerarm-scale-vert-incr", 1.0),
        ("measure-upperarm-length-incr", 1.0), ("measure-lowerarm-length-incr", 1.0),
        ("l-upperarm-scale-depth-decr", 0.7), ("r-upperarm-scale-depth-decr", 0.7), ("l-lowerarm-scale-depth-decr", 0.6), ("r-lowerarm-scale-depth-decr", 0.6),
        ("l-hand-scale-incr", 1.0), ("r-hand-scale-incr", 1.0), ("l-hand-fingers-length-incr", 1.0), ("r-hand-fingers-length-incr", 1.0),
        ("torso-scale-vert-incr", 0.7), ("neck-scale-vert-incr", 0.6), ("l-upperleg-scale-vert-incr", 0.7), ("r-upperleg-scale-vert-incr", 0.7),
        ("l-lowerleg-scale-vert-incr", 0.7), ("r-lowerleg-scale-vert-incr", 0.7), ("torso-scale-horiz-decr", 0.5),
    ]
missing = []
for name, w in TARGETS:
    path = TargetService.target_full_path(name)
    if not path:
        missing.append(name)
        continue
    TargetService.load_target(body, path, weight=jit(w), name=name)
if missing:
    print("MUTANT: targets no encontrados:", missing)
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
mesh = body.data
vg = {g.name: g.index for g in body.vertex_groups}


def group_center(name):
    idx = vg[name]
    pts = [v.co for v in mesh.vertices if any(g.group == idx for g in v.groups)]
    return sum(pts, Vector()) / len(pts)


body_idx = vg["body"]
IS_BODY = [any(g.group == body_idx for g in v.groups) for v in mesh.vertices]
L_EYE, R_EYE = group_center("joint-l-eye"), group_center("joint-r-eye")
eye_c = (L_EYE + R_EYE) / 2
mouth_c = group_center("joint-mouth")
bb = [Vector(c) for c in body.bound_box]
z_min, z_max = min(v.z for v in bb), max(v.z for v in bb)
H = z_max - z_min

# ================================================================ 2. deformaciones geométricas
# 2a) boca abierta: separar la costura de los labios y bajar mandíbula, labio inferior y dientes inferiores
def gcenter(n):
    return group_center(n)


seam_z = (gcenter("helper-upper-teeth").z + gcenter("helper-lower-teeth").z) / 2 + 0.008
face_y = eye_c.y
bm = bmesh.new()
bm.from_mesh(mesh)
dlay = bm.verts.layers.deform.verify()
seam = [e for e in bm.edges
        if all(abs(v.co.z - seam_z) < 0.0045 and abs(v.co.x) < 0.027 and v.co.y < face_y - 0.015 and body_idx in v[dlay] for v in e.verts)]
bmesh.ops.split_edges(bm, edges=seam)
bm.to_mesh(mesh)
bm.free()
mesh.update()
print("MUTANT: costura de labios:", len(seam), "aristas")
IS_BODY = [any(g.group == body_idx for g in v.groups) for v in mesh.vertices]
vz = [[] for _ in mesh.vertices]
for poly in mesh.polygons:
    cz = sum(mesh.vertices[i].co.z for i in poly.vertices) / len(poly.vertices)
    for i in poly.vertices:
        vz[i].append(cz)
gl = {n: vg[n] for n in ("helper-upper-teeth", "helper-lower-teeth", "helper-tongue")}
JAW_DROP, JAW_FWD = 0.042, 0.010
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


def surf_pick(zf, mode, xr=(-9, 9)):
    """Vértice de la piel en la banda z=zf*H (relativo a z_min) con x en xr; mode: front/back/up/side_r/side_l."""
    best, bv = None, None
    for v in mesh.vertices:
        if not IS_BODY[v.index] or not (xr[0] <= v.co.x <= xr[1]) or abs((v.co.z - z_min) / H - zf) > 0.025:
            continue
        key = {"front": -v.co.y, "back": v.co.y, "side_r": -v.co.x, "side_l": v.co.x, "up": v.co.z}[mode]
        if best is None or key > best:
            best, bv = key, v
    return bv


# 2b) tumores: bultos suaves de piel (gaussiana a lo largo de la normal). (zfrac, modo, xr, radio, altura)
TUMORS = [
    (0.72, "back", (-0.10, 0.10), 0.17, 0.11),        # joroba dorsal
    (0.80, "side_r", (-0.40, -0.10), 0.085, 0.06),    # hombro derecho
    (0.52, "front", (-0.12, 0.12), 0.13, 0.055 if not FAT else 0.09),      # vientre
    (0.40, "side_l", (0.05, 0.25), 0.10, 0.05),       # muslo izquierdo
]
mesh.update()
tumor_src = []
for zf, mode, xr, rad, hgt in TUMORS:
    pv = surf_pick(zf, mode, xr)
    if pv is None:
        continue
    c0 = pv.co.copy()
    tumor_src.append((c0, rad))
    for v in mesh.vertices:
        if not IS_BODY[v.index]:
            continue
        d = (v.co - c0).length
        if d < rad * 2.2:
            w = math.exp(-(d / rad) ** 2 * 1.6)
            v.co = v.co + v.normal * (hgt * w)
mesh.update()

# 2b') FAT: pliegues horizontales bajo el vientre y bajo el pecho (surcos suaves sobre la normal)
if FAT:
    nrm_f = [v.normal.copy() for v in mesh.vertices]
    for zf_, depth_, wid_ in ((0.485, -0.016, 0.014), (0.435, -0.012, 0.012), (0.60, -0.008, 0.011)):
        zc_ = z_min + H * zf_
        for v in mesh.vertices:
            if IS_BODY[v.index] and abs(v.co.x) < 0.24 and v.co.y < eye_c.y - 0.02 and v.normal.y < -0.3:
                g_ = math.exp(-((v.co.z - zc_) / wid_) ** 2)
                if g_ > 0.01:
                    v.co += nrm_f[v.index] * (depth_ * g_ * (1 - sstep(0.12, 0.24, abs(v.co.x))))
    mesh.update()

# 2b'') FAT: inflado general por zonas (desplazamiento suave a lo largo de la normal): barriga, flancos, caderas, muslos, brazos y papada
if FAT:
    nrm_i = [v.normal.copy() for v in mesh.vertices]
    for v in mesh.vertices:
        if not IS_BODY[v.index]:
            continue
        zf_ = (v.co.z - z_min) / H
        k_ = 0.075 * math.exp(-((zf_ - 0.52) / 0.075) ** 2)                      # barriga / cintura
        side_ = 1 - sstep(0.17, 0.26, abs(v.co.x))                               # no inflar brazos/manos que cuelgan a los lados
        k_ += 0.050 * math.exp(-((zf_ - 0.60) / 0.06) ** 2)                      # pecho / flancos
        k_ += 0.040 * math.exp(-((zf_ - 0.44) / 0.07) ** 2)                      # caderas
        k_ += 0.030 * math.exp(-((zf_ - 0.33) / 0.09) ** 2) * (1 if abs(v.co.x) < 0.30 else 0)   # muslos
        k_ += 0.022 * math.exp(-((zf_ - 0.865) / 0.03) ** 2)                     # papada
        k_ *= 1.0
        if k_ > 0.002 and side_ > 0.01 and nrm_i[v.index].dot(Vector((0, 0, 1))) < 0.8:
            v.co += nrm_i[v.index] * k_ * side_
    mesh.update()

# 2c) encorvado general (antes del rig: el esqueleto se ajusta solo)
pivot_z = z_min + H * 0.52
BEND_MAX = math.radians(20 if FAT else (36 if LONG else 28))
for v in mesh.vertices:
    t = (v.co.z - pivot_z) / (z_max - pivot_z)
    if t <= 0:
        continue
    a = BEND_MAX * min(1.0, t) ** 1.3
    y, z = v.co.y, v.co.z - pivot_z
    v.co.y = y * math.cos(a) - z * math.sin(a)
    v.co.z = pivot_z + y * math.sin(a) + z * math.cos(a)
mesh.update()

# ================================================================ 3. rig Mixamo
arm = HumanService.add_builtin_rig(body, "mixamo", import_weights=True)
print("MUTANT: rig", arm.name, len(arm.data.bones), "huesos")
bpy.context.view_layer.update()
vg = {g.name: g.index for g in body.vertex_groups}


def weight_of(v, names):
    idx = [vg[n] for n in names if n in vg]
    return min(1.0, sum(g.weight for g in v.groups if g.group in idx))


# 3a) brazo derecho hipertrofiado (escala suavizada desde el codo)
SIDE = "Right"
elbow = arm.data.bones[f"mixamorig:{SIDE}ForeArm"].head_local.copy()
FORE = [n for n in vg if n.startswith(f"mixamorig:{SIDE}ForeArm") or n.startswith(f"mixamorig:{SIDE}Hand")]
UPPER = [n for n in vg if n.startswith(f"mixamorig:{SIDE}Arm")]
W = [min(1.0, weight_of(v, FORE) + (0.55 * weight_of(v, UPPER) if FAT else 0.0)) for v in mesh.vertices]
nbrs = [[] for _ in mesh.vertices]
for e in mesh.edges:
    a_, b_ = e.vertices
    nbrs[a_].append(b_)
    nbrs[b_].append(a_)
for _ in range(14):
    W = [(W[i] + sum(W[j] for j in nbrs[i])) / (1 + len(nbrs[i])) if nbrs[i] else W[i] for i in range(len(W))]
for v in mesh.vertices:
    w = min(1.0, W[v.index] * 1.35)
    if w > 0.01 and IS_BODY[v.index] and not LONG:
        # engrosar la sección transversal alrededor del eje hombro->muñeca (sin alargar el brazo):
        # la escala radial desde el codo desplazaba los dedos y los rasgaba al animar
        ax_a = arm.data.bones[f"mixamorig:{SIDE}Arm"].head_local
        ax_b = arm.data.bones[f"mixamorig:{SIDE}Hand"].head_local
        axis = (ax_b - ax_a).normalized()
        rel = v.co - ax_a
        along = axis * rel.dot(axis)
        v.co = ax_a + along + (rel - along) * (1 + (0.35 if FAT else 0.9) * w)
# 3b) vértebras salientes
sp_lo, sp_hi = z_min + H * 0.52, z_min + H * 0.80
sel = [v for v in mesh.vertices if IS_BODY[v.index] and sp_lo < v.co.z < sp_hi and abs(v.co.x) < 0.06]
spine_y = sum(v.co.y for v in sel) / max(1, len(sel)) - 0.01
for v in sel:
    if v.co.y > spine_y:
        phase = math.cos(2 * math.pi * (v.co.z - sp_lo) / 0.075)
        v.co.y += 0.07 * max(0.0, phase) ** 6 * (1 - abs(v.co.x) / 0.06) ** 1.5
mesh.update()

# ================================================================ 4. separar ojos / dientes y limpiar helpers


def extract(name, groups, smooth=False):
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
    if smooth and not LITE:
        sm = obj.modifiers.new("Smooth", "SUBSURF")
        sm.levels = 1
        sm.subdivision_type = "CATMULL_CLARK"
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=sm.name)
    return obj


eyes = extract("MutantEyes", ["helper-l-eye", "helper-r-eye"], smooth=True)
teeth = extract("MutantTeeth", ["helper-upper-teeth", "helper-lower-teeth", "helper-tongue"], smooth=True)

# cavidad oscura detrás de los labios + dientes irregulares (rotos)
t_c = sum((v.co for v in teeth.data.vertices), Vector()) / len(teeth.data.vertices)
for v in teeth.data.vertices:
    v.co += Vector((noise.noise(v.co * 170), noise.noise(v.co * 170 + Vector((7, 3, 1))), noise.noise(v.co * 170 + Vector((2, 9, 4))))) * 0.0018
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
for o in (eyes, teeth):
    if "MutantBody" not in o.name and not [m for m in o.modifiers if m.type == "ARMATURE"]:
        mod = o.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
print("MUTANT: piel", len(mesh.vertices), "verts,", sum(len(p.vertices) - 2 for p in mesh.polygons), "tris")

# ================================================================ 5. granos gigantes (superficies de revolución conformadas a la piel)
from mathutils.bvhtree import BVHTree  # noqa: E402

mesh.update()
tree = kdtree.KDTree(len(mesh.vertices))
for v in mesh.vertices:
    tree.insert(v.co, v.index)
tree.balance()
EXCL = [n for n in vg if any(k in n for k in ("ForeArm", "Hand", "Foot", "Toe", "Head", "Neck", "Shoulder", "Arm"))]
THIN = [n for n in vg if n.startswith(("mixamorig:LeftArm", "mixamorig:RightArm", "mixamorig:LeftLeg", "mixamorig:RightLeg"))]
e_pos = sum((v.co for v in eyes.data.vertices), Vector()) / len(eyes.data.vertices)
cands = [v for v in mesh.vertices
         if (v.co - e_pos).length > 0.30 and z_min + H * 0.17 < v.co.z < z_min + H * 0.84
         and weight_of(v, EXCL) < 0.15 and abs(v.co.x) < 0.30
         and not (NUDE and BOIL and z_min + H * 0.40 < v.co.z < z_min + H * 0.565 and abs(v.co.x) < 0.25)]
rng.shuffle(cands)
picked = []
for v in cands:
    z_f = (v.co.z - z_min) / H
    r = rng.uniform(0.038, 0.075) * (1.35 if 0.45 < z_f < 0.8 else 0.9)   # más grandes en torso/espalda
    if DOME:
        r = rng.uniform(0.016, 0.042) * (1.25 if 0.45 < z_f < 0.8 else 0.9)
    if BOIL:   # pocos forúnculos grandes y muchos medianos/pequeños
        r = (rng.uniform(0.032, 0.05) if rng.random() < 0.22 else rng.uniform(0.012, 0.026)) * (1.2 if 0.45 < z_f < 0.8 else 0.9)
    if weight_of(v, THIN) > 0.3:
        r = min(r, 0.034 if not (DOME or BOIL) else 0.022)                                                    # brazos y pantorrillas: granos pequeños
    if all((v.co - p[0].co).length > (r + p[1]) * 1.25 for p in picked):
        picked.append((v, r))
    if len(picked) >= N_PUST:
        break
for zf, mode, xr, r in (() if DOME else ((0.66, "back", (-0.12, 0.12), 0.115), (0.5, "side_l", (0.0, 0.3), 0.09))):
    pv = surf_pick(zf, mode, xr)
    if pv is not None and all((pv.co - p[0].co).length > (r + p[1]) * 1.1 for p in picked):
        picked.append((pv, r))
# racimos: granos pequeños alrededor de los grandes
for pv, r in list(picked):
    if r < (0.03 if BOIL else 0.034 if DOME else 0.055):
        continue
    near = [v for v in cands if 1.1 * r < (v.co - pv.co).length < (2.4 if BOIL else 1.8) * r and v.index != pv.index]
    rng.shuffle(near)
    for v in near[:rng.randint(3, 7) if BOIL else rng.randint(1, 3)]:
        r2 = r * (rng.uniform(0.2, 0.4) if BOIL else rng.uniform(0.28, 0.45))
        if all((v.co - p[0].co).length > (r2 + p[1]) * 1.1 for p in picked):
            picked.append((v, r2))

# 5a) la piel se hincha con una campana suave alrededor de cada grano (oculta la unión)
nrm0 = [v.normal.copy() for v in mesh.vertices]
SWELL = 0.06 if BOIL else 0.0 if DOME else 0.12   # forúnculo: la piel de alrededor se abulta (inflamación)
for pv, r in picked:
    reach = r * 2.7
    c0 = pv.co.copy()
    for v in mesh.vertices:
        d = (v.co - c0).length
        if d < reach:
            v.co += nrm0[v.index] * (SWELL * r * (1 - sstep(0.4 * r, reach, d)))
mesh.update()
tree = kdtree.KDTree(len(mesh.vertices))
for v in mesh.vertices:
    tree.insert(v.co, v.index)
tree.balance()
bvh = BVHTree.FromPolygons([v.co.copy() for v in mesh.vertices], [tuple(pl.vertices) for pl in mesh.polygons])

# 5b) perfil (rho, z) por splines de Hermite: ápice -> bulbo -> cuello -> pie tangente a la piel
K_SEG, S_ANG = (2, 14) if BOIL else (3, (16 if LITE else 32))          # 4 tramos x 3 muestras (+1) = 13 anillos; 24 segmentos angulares
N_SEG = 4
N_RING = N_SEG * K_SEG + 1
RIM_RING = 2 * K_SEG          # anillo del borde (cresta) en el perfil reventado


def hermite(p0, m0, p1, m1, t):
    h00, h10, h01, h11 = 2 * t ** 3 - 3 * t ** 2 + 1, t ** 3 - 2 * t ** 2 + t, -2 * t ** 3 + 3 * t ** 2, t ** 3 - t ** 2
    return (h00 * p0[0] + h10 * m0[0] + h01 * p1[0] + h11 * m1[0], h00 * p0[1] + h10 * m0[1] + h01 * p1[1] + h11 * m1[1])


def sample_profile(pts, tans):
    out = []
    for j in range(N_SEG):
        for k in range(K_SEG):
            out.append(hermite(pts[j], tans[j], pts[j + 1], tans[j + 1], k / K_SEG))
    out.append(pts[-1])
    return [(max(0.0, a), max(0.0, b)) for a, b in out]


def profile_intact(R, Hh, nr, F):
    rn = R * nr
    pts = [(0.0, Hh), (0.72 * R, 0.86 * Hh), (R, 0.50 * Hh), (rn, 0.20 * Hh), (F, 0.0)]
    tans = [(0.8 * R, 0.0), (0.5 * R, -0.3 * Hh), (0.0, -0.7 * Hh), (0.25 * (F - rn), -0.18 * Hh), (0.8 * (F - rn), 0.0)]
    return sample_profile(pts, tans)


def profile_dome(R, Hh, nr, F):
    """Cúpula baja: cima redondeada -> flanco que se aplana -> pie tangente a la piel (sin cuello ni borde duro)."""
    pts = [(0.0, Hh), (0.50 * R, 0.90 * Hh), (0.88 * R, 0.52 * Hh), (1.18 * R, 0.16 * Hh), (F, 0.0)]
    tans = [(0.55 * R, 0.0), (0.35 * R, -0.35 * Hh), (0.30 * R, -0.5 * Hh), (0.28 * R, -0.22 * Hh), (0.6 * (F - 1.18 * R) + 0.1 * R, 0.0)]
    return sample_profile(pts, tans)


def profile_boil(R, Hh, nr, F):
    """Forúnculo: cabeza de pus puntiaguda -> leve estrechamiento -> base inflamada ancha -> pie tangente a la piel."""
    pts = [(0.0, Hh), (0.36 * R, 0.86 * Hh), (0.55 * R, 0.62 * Hh), (1.0 * R, 0.30 * Hh), (F, 0.0)]
    tans = [(0.6 * R, 0.0), (0.3 * R, -0.45 * Hh), (0.35 * R, -0.25 * Hh), (0.45 * R, -0.3 * Hh), (0.6 * (F - 1.0 * R) + 0.1 * R, 0.0)]
    return sample_profile(pts, tans)


BOIL_V = [0.5, False]   # por grano: tono de la cabeza (0 amarillo cremoso -> 1 verdoso) y punta necrótica


def col_boil(s, nz, vein):
    t, black = BOIL_V
    head = lerp3((0.88, 0.80, 0.46), (0.66, 0.66, 0.24), t)     # pus cremoso -> verdoso
    rim = lerp3((0.74, 0.58, 0.26), (0.58, 0.52, 0.20), t)
    stops = [(0.0, head), (0.24, head), (0.34, rim), (0.46, (0.60, 0.26, 0.20)), (0.62, (0.52, 0.16, 0.14)),
             (0.85, (0.40, 0.17, 0.16)), (1.0, (0.33, 0.20, 0.18))]   # pie: se funde con la piel irritada
    for (s0, c0), (s1, c1) in zip(stops, stops[1:]):
        if s <= s1:
            c = lerp3(c0, c1, (s - s0) / (s1 - s0))
            break
    else:
        c = stops[-1][1]
    if s < 0.13 and black:
        c = lerp3(c, (0.10, 0.07, 0.03), 0.85)       # punta negra / necrótica
    elif s < 0.13:
        c = lerp3(c, (0.95, 0.90, 0.62), 0.5)        # pus blanco a punto de reventar
    if s > 0.4:                                      # piel moteada, no plástico liso
        c = lerp3(c, (0.30, 0.10, 0.12), max(0.0, 0.8 * nz))
    if vein and s > 0.35:
        c = lerp3(c, (0.30, 0.03, 0.10), 0.6)        # capilares violáceos
    k = 1 + 0.16 * nz
    return (c[0] * k, c[1] * k, c[2] * k, 1)


DOME_T = [0.5]   # variación de tinte por grano (0 = tono piel, 1 = rojizo inflamado)


def profile_fungus(R, Hh, nr, F):
    """Hongo: cima del sombrero -> borde -> cara inferior -> tallo -> base ensanchada."""
    pts = [(0.0, Hh), (0.78 * R, 0.92 * Hh), (R, 0.66 * Hh), (0.26 * R, 0.55 * Hh), (F, 0.0)]
    tans = [(0.5 * R, 0.0), (0.4 * R, -0.25 * Hh), (0.0, -0.3 * Hh), (-0.3 * R, -0.05 * Hh), (0.6 * (F - 0.26 * R), -0.1 * Hh)]
    return sample_profile(pts, tans)


def col_fungus(s, nz, vein):
    t = DOME_T[0]
    cap = lerp3((0.55, 0.40, 0.25), (0.70, 0.22, 0.14), t)      # sombrero pardo -> rojizo
    stalk = (0.72, 0.66, 0.52)
    if s < 0.55:
        c = lerp3(cap, (0.85, 0.75, 0.55), 0.35 * (1 - s / 0.55) * (1 if vein else 0.5))
    elif s < 0.62:
        c = lerp3((0.30, 0.20, 0.14), stalk, (s - 0.55) / 0.07)   # láminas oscuras bajo el sombrero
    else:
        c = lerp3(stalk, (0.45, 0.38, 0.32), (s - 0.62) / 0.38)
    k = 1 + 0.15 * nz
    return (c[0] * k, c[1] * k, c[2] * k, 1)


def col_dome(s, nz, vein):
    t = DOME_T[0]
    edge = lerp3((0.60, 0.52, 0.45), (0.62, 0.30, 0.26), t)       # base: casi piel -> inflamado
    mid = lerp3((0.70, 0.55, 0.42), (0.72, 0.38, 0.30), t)
    top = lerp3((0.82, 0.72, 0.50), (0.78, 0.56, 0.36), t)        # cima amarillenta (pus bajo la piel)
    stops = [(0.0, top), (0.3, mid), (0.7, edge), (1.0, (0.55, 0.50, 0.44))]
    for (s0, c0), (s1, c1) in zip(stops, stops[1:]):
        if s <= s1:
            c = lerp3(c0, c1, (s - s0) / (s1 - s0))
            break
    else:
        c = stops[-1][1]
    if s < 0.04:
        c = lerp3(c, (0.30, 0.18, 0.09), 0.7)       # punto oscuro en la cima
    if vein and s > 0.2:
        c = lerp3(c, (0.40, 0.10, 0.12), 0.35)
    k = 1 + 0.12 * nz
    return (c[0] * k, c[1] * k, c[2] * k, 1)


def profile_burst(R, Hh, nr, F):
    """Cráter: suelo plano -> pared interior -> labio redondeado -> pared exterior -> pie tangente a la piel."""
    rr = 0.98 * R
    ro = min(R * nr * 0.9 + 0.2 * R, F * 0.8)
    pts = [(0.0, 0.30 * Hh), (0.60 * rr, 0.36 * Hh), (rr, 0.66 * Hh), (ro, 0.28 * Hh), (F, 0.0)]
    tans = [(0.9 * R, 0.0), (0.35 * R, 0.35 * Hh), (0.35 * R, 0.0), (0.0, -0.5 * Hh), (0.8 * (F - ro), 0.0)]
    return sample_profile(pts, tans)


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def col_intact(s, nz, vein):
    stops = [(0.0, (0.90, 0.86, 0.58)), (0.18, (0.78, 0.72, 0.34)), (0.5, (0.62, 0.34, 0.16)), (0.8, (0.40, 0.10, 0.11)), (1.0, (0.44, 0.17, 0.15))]
    for (s0, c0), (s1, c1) in zip(stops, stops[1:]):
        if s <= s1:
            c = lerp3(c0, c1, (s - s0) / (s1 - s0))
            break
    else:
        c = stops[-1][1]
    k = 1 + 0.18 * nz
    if s < 0.04:
        c = (0.36, 0.20, 0.08)                      # poro oscuro en la cima
    if vein and s > 0.25:
        c = lerp3(c, (0.30, 0.04, 0.08), 0.55)      # capilares
    return (c[0] * k, c[1] * k, c[2] * k, 1)


def col_burst(s, nz, vein):
    stops = [(0.0, (0.16, 0.02, 0.03)), (0.2, (0.26, 0.04, 0.05)), (0.42, (0.68, 0.28, 0.24)), (0.62, (0.52, 0.18, 0.16)), (1.0, (0.44, 0.17, 0.15))]
    for (s0, c0), (s1, c1) in zip(stops, stops[1:]):
        if s <= s1:
            c = lerp3(c0, c1, (s - s0) / (s1 - s0))
            break
    else:
        c = stops[-1][1]
    if 0.12 < s < 0.3 and nz * min(1.0, (s - 0.12) / 0.1) > 0.1:
        c = lerp3(c, (0.72, 0.60, 0.22), 0.5)       # restos de pus
    if BOIL:
        if s < 0.2:                                  # fondo del cráter: pus espeso verdoso con coágulos
            c = lerp3((0.62, 0.56, 0.20), (0.22, 0.03, 0.04), max(0.0, min(1.0, 0.5 + 1.6 * nz)))
        elif 0.3 < s < 0.55:                         # labio con costra parda-amarillenta
            c = lerp3(c, (0.42, 0.28, 0.10), 0.55 + 0.4 * max(0.0, nz))
    k = 1 + 0.18 * nz
    return (c[0] * k, c[1] * k, c[2] * k, 1)


def ang_noise(phi, seed, freq):
    return noise.noise(Vector((math.cos(phi) * freq, math.sin(phi) * freq, seed)))


p_verts, p_faces, p_burst, p_cols = [], [], [], []
pust_info = []
irr_src = list(tumor_src)
for pv, r in picked:
    nsum = Vector()
    for co_, idx_, d_ in tree.find_range(pv.co, r * 1.6):
        nsum += mesh.vertices[idx_].normal
    n = nsum.normalized() if nsum.length > 0 else pv.normal.normalized()
    tvec = n.cross(Vector((0, 0, 1)))
    if tvec.length < 0.2:
        tvec = n.cross(Vector((1, 0, 0)))
    tvec.normalize()
    bvec = n.cross(tvec)
    DOME_T[0] = rng.random() ** 1.5
    BOIL_V[0], BOIL_V[1] = rng.random() ** 1.3, rng.random() < 0.22
    burst_static = rng.random() < (0.30 if BOIL else 0.10 if DOME else 0.28)
    R = r * rng.uniform(0.9, 1.0)
    Hh = R * (rng.uniform(0.42, 0.72) if DOME else rng.uniform(0.8, 1.15))
    if BOIL:
        Hh = R * rng.uniform(0.55, 0.95)
    nr = rng.uniform(0.62, 0.86)
    if FUNGUS:
        Hh = R * rng.uniform(1.1, 1.9)
    F = R * (rng.uniform(1.4, 1.6) if DOME else rng.uniform(1.55, 1.9))
    if BOIL:
        F = R * rng.uniform(1.6, 2.0)
    # el pie no puede salirse de la piel: probar 8 rayos y recortar F hasta donde todos aciertan cerca de la superficie
    def reach_ok(rho):
        for k_ in range(8):
            a_ = k_ * math.pi / 4
            pl_ = pv.co + tvec * (rho * math.cos(a_)) + bvec * (rho * math.sin(a_))
            h_ = bvh.ray_cast(pl_ + n * 0.1, -n, 0.3)
            if h_[0] is None or abs(h_[3] - 0.1) > rho * 0.45:
                return False
        return True
    while F > R * 1.12 and not reach_ok(F):
        F *= 0.92
    lean = rng.uniform(-0.12, 0.12)
    lean_dir = rng.uniform(0, 2 * math.pi)
    seedv = rng.random() * 40
    prof_i, prof_b = (profile_boil if BOIL else profile_fungus if FUNGUS else (profile_dome if DOME else profile_intact))(R, Hh, nr, F), profile_burst(R, Hh, nr, F)
    base_idx = len(p_verts)
    for key, prof, store in (("i", prof_i, p_verts), ("b", prof_b, p_burst)):
        for ri, (rho, z) in enumerate(prof):
            s = ri / (N_RING - 1)
            nsc = 1 if ri > 0 else 0
            for si in range(S_ANG if ri > 0 else 1):
                phi = 2 * math.pi * si / S_ANG
                rim_w = math.exp(-((ri - RIM_RING) / 1.6) ** 2) if key == "b" else 0.0
                amp = 0.07 + 0.14 * rim_w
                amp *= (1 - s ** 3)
                rr = rho * (1 + amp * ang_noise(phi, seedv, 2.6) * min(1.0, ri / 3.0)) if ri > 0 else 0.0
                zz = z * (1 + (0.06 + 0.22 * rim_w) * ang_noise(phi, seedv + 9, 2.4) * min(1.0, ri / 4.0)) if ri < N_RING - 1 else 0.0
                shift = lean * z * 1.0
                plane = pv.co + tvec * (rr * math.cos(phi) + shift * math.cos(lean_dir)) + bvec * (rr * math.sin(phi) + shift * math.sin(lean_dir))
                hit = bvh.ray_cast(plane + n * (Hh * 3), -n, Hh * 6)
                if hit[0] is not None and Hh * 1.2 < hit[3] < Hh * 5.0:      # descarta aciertos en otra parte del cuerpo
                    q = hit[0]
                else:
                    near_ = bvh.find_nearest(plane, Hh * 2)
                    q = near_[0] if near_[0] is not None else plane
                store.append(q + n * (zz - (0.0006 if ri == N_RING - 1 else 0.0)))
                if key == "i":
                    nz_ = noise.noise(Vector((phi * 1.3, s * 3, seedv))) * sstep(0.08, 0.4, s)
                    vein = abs(noise.noise(Vector((math.cos(phi) * 3, math.sin(phi) * 3, s * 6 + seedv))) ) < 0.06
                    _cc = col_burst(s, nz_, vein) if burst_static else (col_boil if BOIL else col_fungus if FUNGUS else (col_dome if DOME else col_intact))(s, nz_, vein)
                    _dk = 1 - 0.38 * sstep(0.68, 1.0, s)          # sombra de contacto: oscurece el pie y esconde la unión con la piel
                    p_cols.append((_cc[0] * _dk, _cc[1] * _dk * 0.92, _cc[2] * _dk * 0.9, 1))
    # topología
    ring_start = lambda i: 0 if i == 0 else 1 + (i - 1) * S_ANG  # noqa: E731
    for si in range(S_ANG):
        a, b = ring_start(1) + si, ring_start(1) + (si + 1) % S_ANG
        p_faces.append((base_idx, base_idx + b, base_idx + a))
        for ri in range(1, N_RING - 1):
            a0, b0 = ring_start(ri) + si, ring_start(ri) + (si + 1) % S_ANG
            a1, b1 = ring_start(ri + 1) + si, ring_start(ri + 1) + (si + 1) % S_ANG
            p_faces.append((base_idx + a0, base_idx + b0, base_idx + b1, base_idx + a1))
    pust_info.append((r, pv.co.copy(), n.copy(), burst_static))
    irr_src.append((pv.co.copy(), r * 2.3))

n_per = 1 + (N_RING - 1) * S_ANG
if p_verts:
    # los reventados estáticos usan directamente la malla reventada
    final = list(p_verts)
    for gi_, (_, _, _, bs) in enumerate(pust_info):
        if bs:
            final[gi_ * n_per:(gi_ + 1) * n_per] = p_burst[gi_ * n_per:(gi_ + 1) * n_per]
    pm = bpy.data.meshes.new("MutantPustules")
    pm.from_pydata([tuple(v) for v in final], [], p_faces)
    pm.update()
    # orientación: la normal del ápice debe apuntar hacia fuera de la piel
    f0 = pm.polygons[0]
    if f0.normal.dot(pust_info[0][2]) < 0:
        for pl in pm.polygons:
            pass
        bm_ = bmesh.new()
        bm_.from_mesh(pm)
        bmesh.ops.reverse_faces(bm_, faces=bm_.faces)
        bm_.to_mesh(pm)
        bm_.free()
    for pl in pm.polygons:
        pl.use_smooth = True
    pust = bpy.data.objects.new("MutantPustules", pm)
    bpy.context.scene.collection.objects.link(pust)
    pust.parent = arm
    ca = pm.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(p_cols):
        ca.data[i].color = c
    names = {i: n for n, i in vg.items()}
    for n_ in vg:
        if n_.startswith("mixamorig:"):
            pust.vertex_groups.new(name=n_)
    for i, pos in enumerate(final):
        src = picked[i // n_per][0].index       # adjunto rígido: todo el grano usa los pesos de su vértice central (evita cintas estiradas entre huesos)
        for g in mesh.vertices[src].groups:
            gn = names.get(g.group)
            if gn and gn in pust.vertex_groups:
                pust.vertex_groups[gn].add([i], g.weight, "REPLACE")
    mod = pust.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    pust.shape_key_add(name="Basis", from_mix=False)
    sk = pust.shape_key_add(name="burst", from_mix=False)
    for i in range(len(final)):
        gi_ = i // n_per
        sk.data[i].co = p_burst[i] if not pust_info[gi_][3] else final[i]
    sk.value = 0.0
    print("MUTANT: pustulas", len(picked), "-> shape key 'burst'")
else:
    pust = None

# ================================================================ 6. irritación (máscara en vértices de la piel)
irr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for v in mesh.vertices:
    val = 0.0
    for c0, rad in irr_src:
        d = (v.co - c0).length
        if d < rad * 1.4:
            val = max(val, 1 - sstep(rad * 0.35, rad * 1.4, d))
    irr.data[v.index].color = (val, val, val, 1)
if RASH:
    # placas de sarpullido: manchas grandes por ruido + halo amplio alrededor de cada grano; en la cara más leve
    rash = mesh.color_attributes.new("Rash", "FLOAT_COLOR", "POINT")
    pk = kdtree.KDTree(len(pust_info))
    for i_, t_ in enumerate(pust_info):
        pk.insert(t_[1], i_)
    pk.balance()
    for v in mesh.vertices:
        nv = noise.noise(v.co * 3.2 + Vector((11.0, 3.0, 7.0))) + 0.5 * noise.noise(v.co * 9.0 + Vector((2.0, 5.0, 1.0)))
        val = sstep(0.25, 0.6, nv)
        for co_, i_, d_ in pk.find_range(v.co, 0.16):
            val = max(val, 0.8 * (1 - sstep(pust_info[i_][0] * 1.2, pust_info[i_][0] * 3.0 + 0.02, d_)))
        if (v.co - e_pos).length < 0.16:
            val *= 0.55
        rash.data[v.index].color = (val, val, val, 1)

# ================================================================ 7. ropa rasgada (copia de la piel con offset)
Z0 = z_min


def make_cloth(name, keep, color, offset):
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = name
    bpy.context.scene.collection.objects.link(obj)
    for ca_ in list(obj.data.color_attributes):
        obj.data.color_attributes.remove(ca_)
    b2 = bmesh.new()
    b2.from_mesh(obj.data)
    if not LITE:   # más resolución para que el borde rasgado sea menos escalonado
        bmesh.ops.subdivide_edges(b2, edges=b2.edges[:], cuts=1, use_grid_fill=True)
    b2.normal_update()
    for v in b2.verts:
        v.co += v.normal * offset
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(b2, geom=[v for v in b2.verts if not v.link_faces], context="VERTS")
    b2.to_mesh(obj.data)
    b2.free()
    return obj


def ragged(x, y, base, amp):
    return base + amp * (0.6 * math.sin(x * 38 + 1.3) + 0.4 * math.sin(y * 52 + 0.4) * math.sin(x * 17))


if NUDE:   # taparrabos andrajoso: solo cadera e ingle
    pants = make_cloth("MutantPants", lambda c: H * (0.495 if FAT else 0.535) > c.z - Z0 > ragged(c.x, c.y, H * (0.385 if FAT else 0.435), 0.03) and abs(c.x) < (0.30 if FAT else 0.22), None, 0.022 if FAT else 0.008)
else:
    pants = make_cloth("MutantPants", lambda c: H * 0.575 > c.z - Z0 > ragged(c.x, c.y, H * 0.24, 0.045) and abs(c.x) < (0.34 if FAT else 0.26), None, 0.022 if FAT else 0.008)
shirt = make_cloth("MutantShirt", lambda c: H * 0.80 > c.z - Z0 > ragged(c.x, c.y, H * (0.665 if FAT else 0.54), 0.05) and abs(c.x) < (0.40 if FAT else 0.30) and not (abs(c.x) < 0.085 and c.z - Z0 > H * 0.745), None, 0.024 if FAT else 0.009)

if NUDE:
    bpy.data.objects.remove(shirt)
    shirt = None

# ================================================================ 8. materiales procedurales + horneado


def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m


class NB:
    """Ayudante mínimo para armar nodos."""

    def __init__(self, mat):
        self.N, self.L = mat.node_tree.nodes, mat.node_tree.links
        self.tc = self.N.new("ShaderNodeTexCoord")

    def node(self, kind, **props):
        n = self.N.new(kind)
        for k, val in props.items():
            setattr(n, k, val)
        return n

    def noise(self, scale, detail=6.0, rough=0.55, distort=0.0):
        n = self.node("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distort
        self.L.new(self.tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Fac"]

    def ramp(self, src, stops):
        r = self.node("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        while len(els) < len(stops):
            els.new(0.5)
        for e, (pos, col) in zip(els, stops):
            e.position, e.color = pos, col
        self.L.new(src, r.inputs["Fac"])
        return r.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        mx = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend)
        if isinstance(fac, (int, float)):
            mx.inputs["Factor"].default_value = fac
        else:
            self.L.new(fac, mx.inputs["Factor"])
        for i, s_ in ((6, a), (7, b)):
            if isinstance(s_, tuple):
                mx.inputs[i].default_value = s_
            else:
                self.L.new(s_, mx.inputs[i])
        return mx.outputs[2]

    def math(self, op, a, b=None):
        m = self.node("ShaderNodeMath", operation=op)
        self.L.new(a, m.inputs[0]) if not isinstance(a, (int, float)) else setattr(m.inputs[0], "default_value", a)
        if b is not None:
            self.L.new(b, m.inputs[1]) if not isinstance(b, (int, float)) else setattr(m.inputs[1], "default_value", b)
        return m.outputs[0]


def ao_nodes(b, dist):
    """Oclusión ambiental (Cycles) -> (ao: 1 abierto / 0 cerrado, cav: 1 en grietas / 0 abierto)."""
    n = b.node("ShaderNodeAmbientOcclusion")
    n.samples = 12
    n.inputs["Distance"].default_value = dist
    n.only_local = False
    ao = n.outputs["AO"]
    cav = b.ramp(ao, [(0.15, (1, 1, 1, 1)), (0.85, (0, 0, 0, 1))])
    return ao, cav


def dist_mask(b, center, radius, soft):
    """1 dentro de `radius` del punto (coords de objeto), cae a 0 en radius+soft."""
    vm = b.node("ShaderNodeVectorMath", operation="DISTANCE")
    vm.inputs[1].default_value = tuple(center)
    b.L.new(b.tc.outputs["Object"], vm.inputs[0])
    return b.ramp(vm.outputs["Value"], [(radius / (radius + soft), (1, 1, 1, 1)), (1.0, (0, 0, 0, 1))]) if False else \
        b.ramp(b.math("DIVIDE", vm.outputs["Value"], radius + soft), [(radius / (radius + soft), (1, 1, 1, 1)), (1.0, (0, 0, 0, 1))])


def skin_material():
    m = new_mat("MutantSkin")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    att = b.node("ShaderNodeAttribute", attribute_name="Col")
    irr_f = att.outputs["Fac"]
    ao, cav = ao_nodes(b, 0.10)
    # paleta apagada y variada: gris verdoso / pardo cetrino, con parches grandes más cálidos
    base = b.ramp(b.noise(3.0, 5), [(0.30, (0.13, 0.14, 0.115, 1)), (0.70, (0.27, 0.24, 0.20, 1))])
    warm = b.ramp(b.noise(1.3, 3), [(0.45, (0, 0, 0, 1)), (0.75, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", warm, 0.55), base, (0.27, 0.16, 0.12, 1))
    bruise = b.ramp(b.noise(2.2, 6), [(0.55, (0, 0, 0, 1)), (0.80, (1, 1, 1, 1))])
    col = b.mix(bruise, col, (0.18, 0.06, 0.11, 1))
    # venas
    vn = b.noise(13.0, 3, 0.5, 1.4)
    vab = b.math("ABSOLUTE", b.math("SUBTRACT", vn, 0.5))
    veins = b.ramp(vab, [(0.0, (1, 1, 1, 1)), (0.045, (0, 0, 0, 1))])
    vmask = b.ramp(b.noise(2.0, 2), [(0.40, (0, 0, 0, 1)), (0.62, (1, 1, 1, 1))])
    vm = b.math("MULTIPLY", b.math("MULTIPLY", veins, 0.7), b.math("ADD", vmask, b.math("MULTIPLY", irr_f, 1.5)))
    col = b.mix(vm, col, (0.12, 0.08, 0.20, 1))
    # irritación roja/violácea alrededor de granos y tumores
    red = b.mix(b.ramp(b.noise(18.0, 6), [(0.3, (0.2, 0.2, 0.2, 1)), (0.8, (1, 1, 1, 1))]), (0.30, 0.07, 0.09, 1), (0.46, 0.12, 0.12, 1))
    col = b.mix(b.math("MULTIPLY", irr_f, 0.85), col, red)
    papule = None
    if RASH:
        rash_f = b.node("ShaderNodeAttribute", attribute_name="Rash").outputs["Fac"]
        # eritema: enrojecimiento a manchas dentro de la placa
        blot = b.ramp(b.noise(11.0, 5), [(0.35, (0.3, 0.3, 0.3, 1)), (0.65, (1, 1, 1, 1))])
        col = b.mix(b.math("MULTIPLY", b.math("MULTIPLY", rash_f, blot), 0.55), col, (0.40, 0.10, 0.09, 1))
        # pápulas: celdas de Voronoi (solo algunas activas), rojas, con punto de pus en parte de ellas
        vor = b.node("ShaderNodeTexVoronoi")
        vor.inputs["Scale"].default_value = 150.0
        vor.inputs["Randomness"].default_value = 1.0
        b.L.new(b.tc.outputs["Object"], vor.inputs["Vector"])
        sepc = b.node("ShaderNodeSeparateColor")
        b.L.new(vor.outputs["Color"], sepc.inputs["Color"])
        dense = b.math("MULTIPLY", rash_f, 1.1)
        on = b.math("GREATER_THAN", dense, sepc.outputs["Red"])            # densidad de pápulas ~ intensidad del sarpullido
        dome = b.ramp(vor.outputs["Distance"], [(0.0, (1, 1, 1, 1)), (0.42, (0, 0, 0, 1))])
        papule = b.math("MULTIPLY", dome, on)
        col = b.mix(b.math("MULTIPLY", papule, 0.9), col, (0.50, 0.06, 0.07, 1))
        tip_on = b.math("MULTIPLY", on, b.math("GREATER_THAN", sepc.outputs["Green"], 0.55))
        tip = b.math("MULTIPLY", b.ramp(vor.outputs["Distance"], [(0.0, (1, 1, 1, 1)), (0.16, (0, 0, 0, 1))]), tip_on)
        col = b.mix(tip, col, (0.86, 0.80, 0.48, 1))
        # descamación seca (escamas claras) y costras de rascado (pardo oscuro, alargadas)
        flake = b.math("MULTIPLY", b.ramp(b.noise(70.0, 6, 0.7), [(0.6, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), rash_f)
        col = b.mix(b.math("MULTIPLY", flake, 0.6), col, (0.62, 0.56, 0.48, 1))
        scr = b.node("ShaderNodeTexWave")
        scr.inputs["Scale"].default_value = 9.0
        scr.inputs["Distortion"].default_value = 6.0
        scr.inputs["Detail"].default_value = 3.0
        b.L.new(b.tc.outputs["Object"], scr.inputs["Vector"])
        scratch = b.ramp(scr.outputs["Fac"], [(0.0, (1, 1, 1, 1)), (0.05, (0, 0, 0, 1))])
        smask = b.ramp(b.noise(5.0, 3), [(0.55, (0, 0, 0, 1)), (0.65, (1, 1, 1, 1))])
        crust = b.math("MULTIPLY", b.math("MULTIPLY", scratch, smask), rash_f)
        col = b.mix(crust, col, (0.20, 0.06, 0.04, 1))
        papule = b.math("ADD", papule, b.math("MULTIPLY", crust, 0.5))
    # mugre hacia los pies
    # (las rampas de color recortan sus posiciones a 0..1: la altura se normaliza antes, si no queda un escalón recto)
    zlo_ = min(v.co.z for v in mesh.vertices)
    dirt = b.ramp(b.math("DIVIDE", b.math("SUBTRACT", sep.outputs["Z"], zlo_ + 0.05 * H), 0.35 * H), [(0.0, (1, 1, 1, 1)), (1.0, (0, 0, 0, 1))])
    dn = b.ramp(b.noise(9.0, 8), [(0.35, (0.4, 0.4, 0.4, 1)), (0.7, (1, 1, 1, 1))])
    col = b.mix(b.mix(1.0, dirt, dn, "MULTIPLY"), col, (0.10, 0.08, 0.06, 1))
    # sangre seca en manchas
    blood = b.ramp(b.noise(5.0, 7), [(0.62, (0, 0, 0, 1)), (0.66, (1, 1, 1, 1))])
    col = b.mix(blood, col, (0.20, 0.03, 0.03, 1))
    # suciedad pardo-rojiza acumulada en grietas (cuencas, cuello, axilas, pliegues)
    gn = b.ramp(b.noise(14.0, 5), [(0.3, (0.55, 0.55, 0.55, 1)), (0.7, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", cav, gn), col, (0.16, 0.06, 0.04, 1))
    # baba/sangre en boca, mentón y cuello
    mc = mouth_center_local
    mouth_m = dist_mask(b, mc, 0.035, 0.07)
    drip_x = b.ramp(b.math("ABSOLUTE", sep.outputs["X"]), [(0.0, (1, 1, 1, 1)), (0.05, (0, 0, 0, 1))])
    drip_z = b.ramp(b.math("DIVIDE", b.math("SUBTRACT", sep.outputs["Z"], mc[2] - 0.30), 0.28), [(0.0, (0, 0, 0, 1)), (1.0, (1, 1, 1, 1))])
    drip = b.math("MULTIPLY", b.math("MULTIPLY", drip_x, drip_z), b.ramp(b.noise(22.0, 4), [(0.35, (0, 0, 0, 1)), (0.6, (1, 1, 1, 1))]))
    col = b.mix(b.math("MINIMUM", b.math("ADD", mouth_m, b.math("MULTIPLY", drip, 0.9)), 1.0), col, (0.20, 0.025, 0.03, 1))
    # AO horneado en el color (como los zombis de referencia): oscurece huecos
    ao_k = b.ramp(ao, [(0.0, (0.40, 0.40, 0.40, 1)), (0.7, (1, 1, 1, 1))])
    col = b.mix(1.0, col, ao_k, "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    # relieve: poros + arrugas
    h1 = b.noise(120.0, 3)
    h2 = b.noise(35.0, 6)
    height = b.math("ADD", b.math("MULTIPLY", h1, 0.6), b.math("MULTIPLY", h2, 0.4))
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    bump.inputs["Distance"].default_value = 0.01
    b.L.new(height, bump.inputs["Height"])
    if papule is not None:   # relieve del sarpullido sobre los poros
        bump2 = b.node("ShaderNodeBump")
        bump2.inputs["Strength"].default_value = 0.55
        bump2.inputs["Distance"].default_value = 0.003
        b.L.new(papule, bump2.inputs["Height"])
        b.L.new(bump.outputs["Normal"], bump2.inputs["Normal"])
        bump = bump2
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # rugosidad: seca en general, húmeda (brillante) en sangre y baba
    rough = b.ramp(b.noise(30.0, 4), [(0.3, (0.26, 0.26, 0.26, 1)), (0.7, (0.62, 0.62, 0.62, 1))])   # piel más pulida/húmeda
    wet = b.math("MULTIPLY", b.math("MAXIMUM", b.math("MULTIPLY", blood, 0.8), b.math("MULTIPLY", mouth_m, 1.0)), 0.7)
    rough = b.mix(wet, rough, (0.12, 0.12, 0.12, 1))
    b.L.new(rough, bsdf.inputs["Roughness"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.12
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def cloth_material(name, color):
    m = new_mat(name)
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    ao, cav = ao_nodes(b, 0.07)
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    dark = tuple(c * 0.30 for c in color)
    col = b.ramp(b.noise(18.0, 8), [(0.35, (*dark, 1)), (0.7, (*color, 1))])
    # trama: bandas finas de tejido
    weave = b.ramp(b.math("ABSOLUTE", b.math("SINE", b.math("MULTIPLY", sep.outputs["Z"], 900.0))), [(0.0, (0.85, 0.85, 0.85, 1)), (1.0, (1, 1, 1, 1))])
    col = b.mix(1.0, col, weave, "MULTIPLY")
    stain = b.ramp(b.noise(4.0, 6), [(0.5, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))])
    col = b.mix(stain, col, (0.15, 0.11, 0.08, 1))
    # desgaste: zonas claras desteñidas en relieve
    fade = b.ramp(b.noise(7.0, 5), [(0.62, (0, 0, 0, 1)), (0.80, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", fade, 0.45), col, tuple(min(1.0, c * 1.5 + 0.08) for c in color) + (1,))
    # mugre en pliegues, sangre, AO
    gn = b.ramp(b.noise(12.0, 5), [(0.3, (0.5, 0.5, 0.5, 1)), (0.7, (1, 1, 1, 1))])
    col = b.mix(b.math("MULTIPLY", cav, gn), col, (0.10, 0.06, 0.04, 1))
    blood = b.ramp(b.noise(6.0, 7), [(0.64, (0, 0, 0, 1)), (0.68, (1, 1, 1, 1))])
    col = b.mix(blood, col, (0.22, 0.03, 0.03, 1))
    col = b.mix(1.0, col, b.ramp(ao, [(0.0, (0.35, 0.35, 0.35, 1)), (0.7, (1, 1, 1, 1))]), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.45
    bump.inputs["Distance"].default_value = 0.004
    b.L.new(b.math("ADD", b.noise(55.0, 2, 0.4), b.math("MULTIPLY", weave, 0.5)), bump.inputs["Height"])
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.92
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def vertex_color_material(name, rough, sss=0.0, coat=0.0):
    m = new_mat(name)
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    vc = b.node("ShaderNodeVertexColor", layer_name="Col")
    b.L.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Subsurface Weight"].default_value = sss
    bsdf.inputs["Coat Weight"].default_value = coat
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def set_mat(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)


def bake_set(obj, mat, tag, sizes):
    """Hornea albedo / normal / roughness del material procedural y devuelve un material con imágenes."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 6
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 8
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    imgs = {}
    for kind, cs, sz in (("DIFFUSE", "sRGB", sizes[0]), ("NORMAL", "Non-Color", sizes[1]), ("ROUGHNESS", "Non-Color", sizes[2])):
        img = bpy.data.images.new(f"{tag}_{kind.lower()}", sz, sz)
        img.colorspace_settings.name = cs
        tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tn.image = img
        mat.node_tree.nodes.active = tn
        for n_ in mat.node_tree.nodes:
            n_.select = (n_.name == tn.name)
        kw = {"pass_filter": {"COLOR"}} if kind == "DIFFUSE" else {}
        bpy.ops.object.bake(type=kind, use_clear=True, **kw)
        mat.node_tree.nodes.remove(tn)
        if TEX_DIR:
            os.makedirs(TEX_DIR, exist_ok=True)
            ext = "png"
            img.filepath_raw = os.path.join(TEX_DIR, f"{tag}_{ {'DIFFUSE': 'albedo', 'NORMAL': 'normal', 'ROUGHNESS': 'roughness'}[kind] }.{ext}")
            img.file_format = "PNG"
            scene.render.image_settings.quality = 88
            img.save()
        img.pack() if not TEX_DIR else None
        imgs[kind] = img
    fm = new_mat(tag + "_baked")
    b = NB(fm)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    for kind, sock in (("DIFFUSE", "Base Color"), ("ROUGHNESS", "Roughness")):
        t = b.node("ShaderNodeTexImage")
        t.image = imgs[kind]
        b.L.new(t.outputs["Color"], bsdf.inputs[sock])
    tn_ = b.node("ShaderNodeTexImage")
    tn_.image = imgs["NORMAL"]
    nm = b.node("ShaderNodeNormalMap")
    b.L.new(tn_.outputs["Color"], nm.inputs["Color"])
    b.L.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.08
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return fm


if LITE:   # decimar piel y ropa conservando bordes de UV
    for o_ in [x_ for x_ in (body, pants, shirt) if x_ is not None]:
        dm = o_.modifiers.new("Decimate", "DECIMATE")
        dm.decimate_type = "COLLAPSE"
        dm.ratio = 0.5
        dm.delimit = {"UV"}
        bpy.ops.object.select_all(action="DESELECT")
        o_.select_set(True)
        bpy.context.view_layer.objects.active = o_
        bpy.ops.object.modifier_move_to_index(modifier=dm.name, index=0)
        bpy.ops.object.modifier_apply(modifier=dm.name)
    print("MUTANT: lite -> piel", sum(len(p.vertices) - 2 for p in body.data.polygons), "tris")
if SKIN_RATIO < 1.0 and not LITE:   # presupuesto de triángulos: se decima la piel antes de hornear (normal procedural)
    dm = body.modifiers.new("Decimate", "DECIMATE")
    dm.decimate_type = "COLLAPSE"
    dm.ratio = SKIN_RATIO
    dm.delimit = {"UV"}
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_move_to_index(modifier=dm.name, index=0)
    bpy.ops.object.modifier_apply(modifier=dm.name)
    print("MUTANT: piel decimada ->", sum(len(p.vertices) - 2 for p in body.data.polygons), "tris")
mouth_center_local = tuple(sum((v.co for v in mouth_obj.data.vertices), Vector()) / max(1, len(mouth_obj.data.vertices)))
skin_m = skin_material()
set_mat(body, skin_m)
set_mat(pants, cloth_material("PantsProc", (0.16, 0.19, 0.24)))
if shirt is not None:
    set_mat(shirt, cloth_material("ShirtProc", (0.34, 0.30, 0.22)))
if DO_BAKE:
    final = {}
    if LITE:
        SZ = {"mutant_skin": (512, 512, 256), "mutant_pants": (256, 256, 128), "mutant_shirt": (256, 256, 128)}
    else:
        SZ = {"mutant_skin": (2048, 2048 if RASH else 1024, 512), "mutant_pants": (1024, 512, 256), "mutant_shirt": (1024, 512, 256)}
    for obj, tag in ((body, "mutant_skin"), (pants, "mutant_pants")) + (() if NUDE else ((shirt, "mutant_shirt"),)):
        final[obj] = bake_set(obj, obj.data.materials[0], tag, SZ[tag])
        print("MUTANT: horneado", tag)
    for obj, fm in final.items():
        set_mat(obj, fm)
if not LITE:   # grosor de tela en los bordes rasgados
    for o_ in [x_ for x_ in (pants, shirt) if x_ is not None]:
        so = o_.modifiers.new("Solidify", "SOLIDIFY")
        so.thickness = 0.004
        so.offset = -1.0
        bpy.ops.object.select_all(action="DESELECT")
        o_.select_set(True)
        bpy.context.view_layer.objects.active = o_
        bpy.ops.object.modifier_move_to_index(modifier=so.name, index=0)
        bpy.ops.object.modifier_apply(modifier=so.name)
if pust:
    set_mat(pust, vertex_color_material("PustuleMat", 0.42 if DOME else 0.38 if BOIL else 0.22, sss=0.35, coat=0.45 if DOME else 0.35 if BOIL else 0.6))
set_mat(teeth, vertex_color_material("TeethMat", 0.45))
set_mat(eyes, vertex_color_material("EyeMat", 0.12, coat=0.8))
set_mat(mouth_obj, vertex_color_material("MouthMat", 0.35))
ca_m = mouth_obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
for i_ in range(len(mouth_obj.data.vertices)):
    ca_m.data[i_].color = (0.045, 0.004, 0.008, 1)
# color por vértice de dientes y ojos
for o_, fn in ((teeth, lambda co, i: (0.52 + 0.08 * noise.noise(co * 60), 0.46 + 0.06 * noise.noise(co * 60), 0.30, 1)),
               (eyes, None)):
    ca = o_.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(o_.data.vertices):
        if fn:
            ca.data[i].color = fn(v.co, i)
        else:
            c = L_EYE if v.co.x > 0 else R_EYE
            d = (v.co - c)
            d = d.normalized() if d.length > 0 else Vector((0, -1, 0))
            front = max(0.0, -d.y)
            col = (0.78, 0.70, 0.30, 1)           # esclerótica amarillenta
            if front > 0.93:
                col = (0.02, 0.01, 0.01, 1)       # pupila
            elif front > 0.80:
                col = (0.70, 0.30, 0.05, 1)       # iris naranja
            ca.data[i].color = col

# ================================================================ 9. pies en z=0, escena, render
bpy.context.view_layer.update()
zmin_w = min(v.co.z for v in mesh.vertices)
arm.location.z -= zmin_w
bpy.context.view_layer.update()
HW = max(v.co.z for v in mesh.vertices) - zmin_w
eye_w = sum((v.co for v in eyes.data.vertices), Vector()) / len(eyes.data.vertices)
HEAD_Z = eye_w.z - zmin_w


# ================================================================ 9b. injerto de cabeza (opcional)
def graft_head(src):
    """Importa un GLB donante, conserva cabeza + un poco de cuello, la ajusta al hueso Head del mutado y borra la cabeza propia."""
    global eyes, teeth, mouth_obj
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=src)
    new = [o for o in bpy.data.objects if o not in before]
    dm = next(o for o in new if o.type == "MESH")
    da = next(o for o in new if o.type == "ARMATURE")
    dm.data.transform(dm.matrix_world)
    dm.parent = None
    dm.matrix_world.identity()
    for m_ in list(dm.modifiers):
        dm.modifiers.remove(m_)
    dh = da.matrix_world @ da.data.bones["Head"].head_local
    dt = da.matrix_world @ da.data.bones["Head"].tail_local
    d_axis = (dt - dh).normalized()
    oh = arm.data.bones["mixamorig:Head"].head_local.copy()
    ot = arm.data.bones["mixamorig:Head"].tail_local.copy()
    o_axis = (ot - oh).normalized()
    # altura de cráneo a lo largo del eje del hueso: la cabeza donante se escala a la del mutado
    our_h = max((v.co - oh).dot(o_axis) for v in mesh.vertices if weight_of(v, ["mixamorig:Head"]) > 0.5)
    don_h = max((v.co - dh).dot(d_axis) for v in dm.data.vertices)
    sc = our_h / don_h
    rot = d_axis.rotation_difference(o_axis)
    NECK_KEEP = 0.004 / sc
    for v in dm.data.vertices:
        v.co = oh + (rot @ (v.co - dh)) * sc
    # cortar el cuello donante por debajo de NECK_KEEP (medido sobre el eje) y borrar la cabeza propia
    bm_ = bmesh.new()
    bm_.from_mesh(dm.data)
    proj_d = lambda co: (co - oh).dot(o_axis)  # noqa: E731
    bmesh.ops.delete(bm_, geom=[v for v in bm_.verts if proj_d(v.co) < -NECK_KEEP * sc], context="VERTS")
    bm_.to_mesh(dm.data)
    bm_.free()
    dm.name = "MutantHead"
    dm.data.name = "MutantHead"
    pmin = min(proj_d(v.co) for v in dm.data.vertices)
    for g_ in list(dm.vertex_groups):
        dm.vertex_groups.remove(g_)
    gh = dm.vertex_groups.new(name="mixamorig:Head")
    gn = dm.vertex_groups.new(name="mixamorig:Neck")
    for v in dm.data.vertices:
        t = max(0.0, min(1.0, (proj_d(v.co) - pmin) / 0.03))
        gh.add([v.index], t, "REPLACE")
        gn.add([v.index], 1.0 - t, "REPLACE")
    for pl in dm.data.polygons:
        pl.use_smooth = True
    dm.parent = arm
    mod = dm.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    # quitar de la piel todo lo que está por encima del cuello, y las piezas de cara propias
    bm2 = bmesh.new()
    bm2.from_mesh(mesh)
    bmesh.ops.delete(bm2, geom=[v for v in bm2.verts if (v.co - oh).dot(o_axis) > 0.0], context="VERTS")
    bm2.to_mesh(mesh)
    bm2.free()
    mesh.update()
    junk = [o_.name for o_ in new if o_ is not dm] + [eyes.name, teeth.name, mouth_obj.name]
    eyes = teeth = mouth_obj = None
    for nm_ in junk:
        if nm_ in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[nm_])
    print("MUTANT: cabeza injertada de", os.path.basename(src), "escala", round(sc, 3))
    return dm


head_obj = graft_head(HEAD_SRC) if HEAD_SRC else None


def export_objs():
    return [o_ for o_ in [body, pants, shirt, eyes, teeth, mouth_obj, head_obj, arm, pust] if o_ is not None]


scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in {"LIGHT", "CAMERA"} or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)
world = bpy.data.worlds.new("W") if not scene.world else scene.world
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.06, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
for nm_, loc, en, rot, sz in (("key", (-2.5, -3.0, 3.0), 220, (55, 0, -40), 2.5), ("rim", (2.5, 3.0, 2.5), 160, (-125, 0, -35), 2.0)):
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
for attr_, val_ in (('taa_render_samples', 48), ('use_raytracing', True), ('use_shadows', True)):
    try:
        setattr(scene.eevee, attr_, val_)
    except Exception:
        pass
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"

if RENDER:
    shots = [("front", 0, 4.2, 50, HW * 0.5), ("q3", 40, 4.2, 50, HW * 0.5), ("back", 180, 4.2, 50, HW * 0.5),
             ("side", 90, 4.2, 50, HW * 0.5), ("face", 25, 1.1, 70, HEAD_Z - 0.03), ("neck", 90, 1.0, 70, HEAD_Z - 0.08), ("mouth", 0, 0.7, 70, HEAD_Z - 0.09)]
    for tag, ang, dist, lens, zc in shots:
        cam_d.lens = lens
        a = math.radians(ang)
        center = Vector((0, eye_w.y if tag == "face" else 0, zc))
        cam.location = center + Vector((-math.sin(a), -math.cos(a), 0)) * dist
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_{tag}.png"
        bpy.ops.render.render(write_still=True)
    # primeros planos de los dos granos mayores (uno intacto, otro reventado si existe)
    shown = set()
    for r_, pc, pn, bs in sorted([t_ for t_ in pust_info if abs(t_[1].x) < 0.16 and t_[2].y < -0.5], key=lambda t: -t[0]):
        if bs in shown or len(shown) >= 2:
            continue
        shown.add(bs)
        cam_d.lens = 70
        pcw = pc + Vector((0, 0, -zmin_w))
        side = pn.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 0.2 else Vector((1, 0, 0))
        cam.location = pcw + side * (r_ * 2.5) + pn * (r_ * 7.0)
        cam.rotation_euler = ((pcw + pn * (r_ * 0.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{RENDER}_pust_{'burst' if bs else 'intact'}.png"
        bpy.ops.render.render(write_still=True)

# ================================================================ 10. export
def fix_unweighted(obj):
    """Vértices sin peso en huesos mixamorig:* (costura de labios, restos de helpers) -> el exportador crea
    `neutral_bone` y Godot los estira. Copia los pesos del vértice ponderado más cercano."""
    deform = {g.index for g in obj.vertex_groups if g.name.startswith("mixamorig:")}
    if not deform:
        return 0
    me = obj.data
    wsum = [sum(g.weight for g in v.groups if g.group in deform) for v in me.vertices]
    good = [i for i, s in enumerate(wsum) if s > 0.001]
    bad = [i for i, s in enumerate(wsum) if s <= 0.001]
    if not bad or not good:
        return 0
    kd = kdtree.KDTree(len(good))
    for n_, i in enumerate(good):
        kd.insert(me.vertices[i].co, n_)
    kd.balance()
    for i in bad:
        _, n_, _ = kd.find(me.vertices[i].co)
        src = me.vertices[good[n_]]
        for g in src.groups:
            if g.group in deform:
                obj.vertex_groups[g.group].add([i], g.weight, "REPLACE")
    return len(bad)


for o_ in export_objs():
    nfix = fix_unweighted(o_)
    if nfix:
        print("MUTANT: pesos reparados", o_.name, nfix)

if OUT:
    bpy.ops.object.select_all(action="DESELECT")
    for o_ in export_objs():
        o_.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_apply=False, export_yup=True,
                              export_morph=True, export_image_format="AUTO")
    print("MUTANT: exportado", OUT)

