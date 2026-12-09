"""Mutados "dermatológicos": anatomía humana reconocible + lesiones de piel por infección extrema.

Uso (rutas ABSOLUTAS en Windows/Git Bash):
  blender --background --python tools/blender/build_mutant_derm.py -- --build <constitución> --out <ruta.glb>
          [--render <prefijo>] [--seed 1] [--derm 1.0] [--tex 2048] [--tris 11500] [--mid-tris 2000]
          [--subdiv 3] [--no-bake]

Capa de lesiones (combinable con cualquier constitución `--build`):
  quistes subcutáneos grandes e irregulares (algunos con poro central), crecimientos carnosos lobulados,
  queloides en cordón con prolongaciones, venas superficiales oscuras ramificadas, placas de piel engrosada y
  agrietada, y manchas necróticas con costra y halo inflamado.
Las lesiones se agrupan alrededor de 3-4 focos de infección asimétricos (densidad irregular): hay zonas limpias.

Método: malla "alta" (subdivisión nivel `--subdiv`) esculpida con todo el detalle y pintada con máscaras por
vértice -> se hornea (selected-to-active, GPU si hay) albedo/normal/rugosidad sobre la malla de juego, que solo
lleva el volumen grande de las lesiones y se decima a `--tris`.
Exporta `MutantBody`, `MutantEyes`, `MutantTeeth`, `MutantPants` (taparrabos) con rig `mixamorig:*` y, además,
`<out>_mid.glb` (~`--mid-tris`, solo piel, mismas texturas) para el nivel MID.
Constituciones: thin | fat | long (lesiones dérmicas) y los "demacrados" crawler (acechador encorvado con garras),
ghoul (necrófago gris, ojos incandescentes `MutantEyesGlow`, sangre) y grinner (sonriente altísimo, dientes expuestos
procedurales); estos alargan cadenas de huesos (`stretch_chain`, sin adelgazar), alisan lo estirado (`relax_limbs`),
esculpen el volumen anatómico de cada segmento (`sculpt_limbs`: vientres musculares, pantorrilla, muñeca/tobillo finos)
y marcan costillas, cordones del cuello y articulaciones.
Convenciones: Z arriba, mira a -Y, izquierda del personaje = +X.
"""
import math
import os
import random
import re
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Quaternion, Vector, kdtree, noise
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

T0 = time.time()
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER = arg("--render")
BUILD = arg("--build", "thin")
SEED = int(arg("--seed", "1"))
DERM = float(arg("--derm", "1.0"))
TEX = int(arg("--tex", "2048"))
TRIS = int(arg("--tris", "11500"))
MID_TRIS = int(arg("--mid-tris", "2000"))
SUBDIV = int(arg("--subdiv", "3"))
DO_BAKE = "--no-bake" not in argv
TEX_DIR = None          # texturas empaquetadas en el GLB (PNG)
USE_JPEG = False
_BSEED = sum(ord(c) * (i + 1) for i, c in enumerate(BUILD))
rng = random.Random(SEED * 7919 + _BSEED)
nrng = np.random.default_rng(SEED * 7919 + _BSEED)


def log(*a):
    print(f"DERM [{time.time() - T0:6.1f}s]", *a, flush=True)


# ---- utilidades compartidas con el generador del héroe (se cargan por texto: no duplicar código)
HERO_SRC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_hero_base.py"), encoding="utf-8").read()


def grab(name):
    m = re.search(rf"^(?:def|class) {name}\b.*?(?=^\S|\Z)", HERO_SRC, re.S | re.M)
    if not m:
        raise RuntimeError("no se encontró " + name)
    return m.group(0)


for _n in ("new_mat", "NB", "ao_nodes", "vertex_color_material", "set_mat", "fix_unweighted"):
    exec(grab(_n), globals())
exec(grab("bake_set").replace('"CPU"', "DEVICE"), globals())

bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")
from bl_ext.blender_org.mpfb.services.humanservice import HumanService  # noqa: E402
from bl_ext.blender_org.mpfb.services.targetservice import TargetService  # noqa: E402


def setup_gpu():
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        for kind in ("OPTIX", "CUDA"):
            try:
                prefs.compute_device_type = kind
            except TypeError:
                continue
            prefs.get_devices()
            if any(d.type == kind for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == kind
                log("Cycles en GPU", kind)
                return "GPU"
    except Exception as e:  # noqa: BLE001
        log("sin GPU:", e)
    return "CPU"


DEVICE = setup_gpu()


def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def np_sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# ================================================================ 1. constitución (cuerpo base humano reconocible)
FACE = [  # rostro humano, cansado y levemente asimétrico (sin mandíbula descolgada: horror corporal, no monstruo)
    ("head-age-incr", 0.8), ("l-eye-bag-incr", 0.8), ("r-eye-bag-incr", 0.5), ("mouth-angles-down", 0.6),
    ("asym-jaw-1-l", 0.35), ("l-eye-trans-down", 0.35), ("r-cheek-volume-decr", 0.5), ("l-cheek-bones-decr", 0.4),
    ("nose-flaring-incr", 0.3), ("forehead-temple-decr", 0.5), ("neck-trans-forward", 0.5),
]
BUILDS = {
    "thin": dict(macro=dict(gender=1.0, age=0.62, muscle=0.15, weight=0.18, proportions=0.5, height=0.55), bend=14, scale=1.0,
                 targets=[("torso-scale-depth-decr", 0.3), ("l-upperleg-scale-horiz-decr", 0.3), ("r-upperleg-scale-horiz-decr", 0.3),
                          ("r-upperarm-scale-vert-incr", 0.3), ("neck-scale-vert-incr", 0.3)]),
    "fat": dict(macro=dict(gender=1.0, age=0.55, muscle=0.25, weight=1.0, proportions=0.5, height=0.50), bend=10, scale=1.25,
                targets=[("stomach-pregnant-incr", 0.9), ("torso-scale-depth-incr", 1.0), ("torso-scale-horiz-incr", 0.8), ("hip-scale-horiz-incr", 0.9),
                         ("hip-scale-depth-incr", 0.7), ("buttocks-volume-incr", 1.0), ("l-upperarm-fat-incr", 1.0), ("r-upperarm-fat-incr", 1.0),
                         ("l-lowerarm-fat-incr", 0.7), ("r-lowerarm-fat-incr", 0.8), ("l-upperleg-fat-incr", 1.0), ("r-upperleg-fat-incr", 1.0),
                         ("l-lowerleg-fat-incr", 0.7), ("r-lowerleg-fat-incr", 0.7), ("neck-double-incr", 1.0), ("head-fat-incr", 0.8),
                         ("neck-scale-horiz-incr", 0.7), ("chin-height-decr", 0.4)]),
    "long": dict(macro=dict(gender=1.0, age=0.66, muscle=0.0, weight=0.0, proportions=0.5, height=0.72), bend=18, scale=1.1,
                 targets=[("l-upperarm-scale-vert-incr", 1.0), ("r-upperarm-scale-vert-incr", 1.0), ("l-lowerarm-scale-vert-incr", 1.0),
                          ("r-lowerarm-scale-vert-incr", 1.0), ("measure-upperarm-length-incr", 1.0), ("measure-lowerarm-length-incr", 1.0),
                          ("l-upperarm-scale-depth-decr", 0.7), ("r-upperarm-scale-depth-decr", 0.7), ("l-lowerarm-scale-depth-decr", 0.6),
                          ("r-lowerarm-scale-depth-decr", 0.6), ("l-hand-scale-incr", 0.9), ("r-hand-scale-incr", 0.9),
                          ("l-hand-fingers-length-incr", 1.0), ("r-hand-fingers-length-incr", 1.0), ("torso-scale-vert-incr", 0.3),
                          ("neck-scale-vert-incr", 0.6), ("l-upperleg-scale-vert-incr", 0.3), ("r-upperleg-scale-vert-incr", 0.3),
                          ("l-lowerleg-scale-vert-incr", 0.3), ("r-lowerleg-scale-vert-incr", 0.3), ("torso-scale-horiz-decr", 0.5)]),
}
# ---- mutados "demacrados": rasgos de referencia (esqueléticos, extremidades larguísimas, rostros deformados)
LIMB_THIN = [("l-upperarm-scale-horiz-decr", 0.6), ("r-upperarm-scale-horiz-decr", 0.6), ("l-lowerarm-scale-horiz-decr", 0.55),
             ("r-lowerarm-scale-horiz-decr", 0.55), ("l-upperleg-scale-horiz-decr", 0.45), ("r-upperleg-scale-horiz-decr", 0.45),
             ("l-lowerleg-scale-horiz-decr", 0.5), ("r-lowerleg-scale-horiz-decr", 0.5), ("torso-scale-horiz-decr", 0.55),
             ("torso-scale-depth-decr", 0.6), ("hip-scale-horiz-decr", 0.9), ("stomach-pregnant-decr", 1.0),
             ("neck-scale-horiz-decr", 0.7), ("neck-scale-depth-decr", 0.5), ("head-fat-decr", 0.8)]
GAUNT_FACE = [("head-age-incr", 1.0), ("l-cheek-volume-decr", 1.0), ("r-cheek-volume-decr", 1.0), ("l-cheek-bones-incr", 0.8),
              ("r-cheek-bones-incr", 0.8), ("forehead-temple-decr", 1.0), ("mouth-upperlip-volume-decr", 1.0),
              ("mouth-lowerlip-volume-decr", 0.8), ("l-eye-bag-incr", 0.8), ("r-eye-bag-incr", 0.8)]
ARMS = [("LeftArm", "LeftHand", ("LeftArm", "LeftForeArm")), ("RightArm", "RightHand", ("RightArm", "RightForeArm"))]
LEGS = [("LeftUpLeg", "LeftFoot", ("LeftUpLeg", "LeftLeg")), ("RightUpLeg", "RightFoot", ("RightUpLeg", "RightLeg"))]
NECK = [("Neck", "Head", ("Neck",))]


def chains(spec, k):
    return [(r, e, k) for r, e, _t in spec]


BUILDS.update({
    # acechador encorvado: esquelético, brazos que casi tocan el suelo, cráneo marcado, cuencas vacías, boca desencajada
    "crawler": dict(macro=dict(gender=1.0, age=0.78, muscle=0.0, weight=0.0, proportions=0.3, height=0.62), bend=34, scale=1.0, derm=0.3,
                    face=GAUNT_FACE + [("nose-scale-vert-decr", 0.7), ("nose-hump-decr", 0.6), ("nose-scale-horiz-decr", 0.5),
                                       ("chin-prognathism-incr", 0.4), ("neck-trans-forward", 1.0)],
                    targets=LIMB_THIN + [("l-hand-scale-incr", 0.25), ("r-hand-scale-incr", 0.25), ("l-hand-fingers-length-incr", 0.35),
                                         ("r-hand-fingers-length-incr", 0.35), ("l-hand-fingers-diameter-decr", 0.35), ("r-hand-fingers-diameter-decr", 0.35),
                                         ("measure-upperarm-length-incr", 1.0), ("measure-lowerarm-length-incr", 1.0)],
                    chains=chains(ARMS, 1.32) + chains(LEGS, 1.12) + chains(NECK, 1.3), limb=0.9,
                    skin=((0.50, 0.45, 0.38), (0.58, 0.53, 0.45)), emac=1.0, knobs=1.0, claws=0.017, claw_thin=0.3, jaw=0.062, eyes="hollow", pants=False),
    # necrófago: delgado, encorvado, brazos largos y manos grandes, ojos incandescentes, boca y pecho manchados de sangre
    "ghoul": dict(macro=dict(gender=1.0, age=0.8, muscle=0.08, weight=0.05, proportions=0.4, height=0.5), bend=22, scale=1.0, derm=0.45,
                  face=GAUNT_FACE + [("chin-prognathism-incr", 0.5), ("neck-trans-forward", 0.8), ("l-eye-scale-decr", 0.3), ("r-eye-scale-decr", 0.3),
                                     ("nose-scale-vert-decr", 0.4)],
                  targets=LIMB_THIN + [("l-hand-scale-incr", 1.0), ("r-hand-scale-incr", 1.0), ("l-hand-fingers-length-incr", 0.8),
                                       ("r-hand-fingers-length-incr", 0.8), ("measure-upperarm-length-incr", 0.8), ("measure-lowerarm-length-incr", 0.8)],
                  chains=chains(ARMS, 1.16) + chains(NECK, 1.1), limb=0.95,
                  skin=((0.36, 0.35, 0.33), (0.44, 0.43, 0.40)), emac=0.75, knobs=0.8, claws=0.012, jaw=0.034, eyes="glow", blood=1.0, stains=1.0, pants=True),
    # sonriente: altísimo y filiforme, cuello largo, costillar marcado, piel amarillenta, sonrisa de dientes expuestos
    "grinner": dict(macro=dict(gender=1.0, age=0.55, muscle=0.0, weight=0.0, proportions=0.5, height=0.78), bend=6, scale=1.0, derm=0.25,
                    face=GAUNT_FACE + [("mouth-scale-horiz-incr", 1.0), ("mouth-angles-up", 1.0), ("l-eye-scale-decr", 0.9), ("r-eye-scale-decr", 0.9),
                                       ("l-eye-push1-in", 0.8), ("r-eye-push1-in", 0.8), ("nose-scale-horiz-decr", 0.6), ("nose-scale-vert-decr", 0.4)],
                    targets=LIMB_THIN + [("measure-upperarm-length-incr", 1.0), ("measure-lowerarm-length-incr", 1.0), ("l-hand-scale-incr", 0.25),
                                         ("r-hand-scale-incr", 0.25)],
                    chains=chains(ARMS, 1.42) + chains(LEGS, 1.16) + chains(NECK, 1.75), limb=0.88,
                    skin=((0.40, 0.33, 0.10), (0.47, 0.40, 0.15)), emac=0.9, knobs=0.7, claws=0.0, grin=True, eyes="small", pants=False),
})
B = BUILDS[BUILD]
DERM = float(arg("--derm", str(B.get("derm", 1.0))))
EMAC = B.get("emac", 0.0)
macro = TargetService.get_default_macro_info_dict()
macro.update(B["macro"])
body = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                 feet_on_ground=False, scale=0.1, macro_detail_dict=macro)
body.name = "MutantBody"
missing = []
for name, w in B.get("face", FACE) + B["targets"]:
    path = TargetService.target_full_path(name)
    if not path:
        missing.append(name)
        continue
    TargetService.load_target(body, path, weight=max(0.0, min(1.0, w * rng.uniform(0.85, 1.15))), name=name)
if missing:
    log("targets no encontrados:", missing)
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
mesh = body.data
vg = {g.name: g.index for g in body.vertex_groups}
body_idx = vg["body"]


def group_center(name):
    idx = vg[name]
    pts = [v.co for v in mesh.vertices if any(g.group == idx for g in v.groups)]
    return sum(pts, Vector()) / len(pts)


def body_extent():
    zs = [v.co.z for v in mesh.vertices if any(g.group == body_idx for g in v.groups)]
    return min(zs), max(zs)


z_min, z_max = body_extent()
H = z_max - z_min


def bend_point(co, deg, pivot_f=0.52):
    """Encorvamiento del tronco superior (postura enferma)."""
    pz = z_min + H * pivot_f
    t = (co.z - pz) / (z_max - pz)
    if t <= 0:
        return co
    a = math.radians(deg) * min(1.0, t) ** 1.3
    y, z = co.y, co.z - pz
    return Vector((co.x, y * math.cos(a) - z * math.sin(a), pz + y * math.sin(a) + z * math.cos(a)))


def bend(deg):
    for v in mesh.vertices:
        v.co = bend_point(v.co, deg)


L_EYE, R_EYE = group_center("joint-l-eye"), group_center("joint-r-eye")
eye_c = (L_EYE + R_EYE) / 2
mouth_c = group_center("joint-mouth")
nose_tip = min((v.co for v in mesh.vertices if abs(v.co.x) < 0.012 and mouth_c.z + 0.01 < v.co.z < eye_c.z), key=lambda c: c.y).copy()
_ear_band = [v.co for v in mesh.vertices if eye_c.z - 0.055 < v.co.z < eye_c.z + 0.02 and abs(v.co.y - eye_c.y) < 0.06]
ear_l, ear_r = max(_ear_band, key=lambda c: c.x).copy(), min(_ear_band, key=lambda c: c.x).copy()


def is_body_list():
    return [any(g.group == body_idx for g in v.groups) for v in mesh.vertices]


SEAM_Z = (group_center("helper-upper-teeth").z + group_center("helper-lower-teeth").z) / 2 + 0.008
FACE_Y = eye_c.y
MOUTH_OPEN = B.get("jaw", 0.0) > 0 or B.get("grin")


def split_lips():
    bm_ = bmesh.new()
    bm_.from_mesh(mesh)
    dl_ = bm_.verts.layers.deform.verify()
    half = 0.034 if B.get("grin") else 0.027
    seam = [e for e in bm_.edges if all(abs(v.co.z - SEAM_Z) < 0.0045 and abs(v.co.x) < half and v.co.y < FACE_Y - 0.015 and body_idx in v[dl_] for v in e.verts)]
    bmesh.ops.split_edges(bm_, edges=seam)
    # caras finas que estaban enteras sobre la línea del labio quedan sueltas: islas diminutas flotando en la abertura
    seen, kill = set(), []
    for f0 in bm_.faces:
        if f0 in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        if len(isl) < 40:
            c_ = sum((f.calc_center_median() for f in isl), Vector()) / len(isl)
            if abs(c_.x) < 0.06 and abs(c_.z - SEAM_Z) < 0.03 and c_.y < FACE_Y and body_idx in isl[0].verts[0][dl_]:
                kill += isl
    bmesh.ops.delete(bm_, geom=kill, context="FACES_ONLY")
    log("labios: islas sueltas quitadas", len(kill), "caras")
    bm_.to_mesh(mesh)
    bm_.free()
    mesh.update()


def lower_side():
    isb = is_body_list()
    vz = [[] for _ in mesh.vertices]
    for poly in mesh.polygons:
        cz = sum(mesh.vertices[i].co.z for i in poly.vertices) / len(poly.vertices)
        for i in poly.vertices:
            vz[i].append(cz)
    return isb, [bool(vz[i]) and sum(vz[i]) / len(vz[i]) < SEAM_Z - 0.0005 for i in range(len(mesh.vertices))]


def smooth_mouth(radius=0.075, it=3):
    bm_ = bmesh.new()
    bm_.from_mesh(mesh)
    nearv = [v for v in bm_.verts if (v.co - Vector((0, FACE_Y - 0.02, SEAM_Z - 0.02))).length < radius]
    for _ in range(it):
        bmesh.ops.smooth_vert(bm_, verts=nearv, factor=0.35, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm_.to_mesh(mesh)
    bm_.free()
    mesh.update()


def open_jaw(drop, fwd=0.010):
    """Mandíbula descolgada: baja labio inferior, mentón, dientes inferiores y lengua."""
    isb, below = lower_side()
    gl = {n: vg[n] for n in ("helper-upper-teeth", "helper-lower-teeth", "helper-tongue")}
    for v in mesh.vertices:
        c = v.co
        gs = {g.group for g in v.groups}
        if gl["helper-upper-teeth"] in gs:
            continue
        lower = gl["helper-lower-teeth"] in gs or gl["helper-tongue"] in gs or (isb[v.index] and below[v.index])
        if not lower or c.y > FACE_Y + 0.02 or c.z > SEAM_Z + 0.01 or c.z < SEAM_Z - 0.14:
            continue
        w = (1 - sstep(SEAM_Z - 0.065, SEAM_Z - 0.125, c.z)) * (1 - sstep(0.028, 0.115, abs(c.x))) ** 1.3
        v.co = c + Vector((0, -fwd * w, -drop * w))
    mesh.update()
    smooth_mouth()


def grin_lips():
    """Labios retraídos y comisuras estiradas hacia arriba: deja ver los dientes apretados."""
    isb, below = lower_side()
    for v in mesh.vertices:
        c = v.co
        if not isb[v.index] or c.y > FACE_Y - 0.004 or abs(c.x) > 0.075 or abs(c.z - SEAM_Z) > 0.045:
            continue
        ax = abs(c.x)
        side = -1.0 if below[v.index] else 1.0
        dz = abs(c.z - SEAM_Z)
        wl = (1 - sstep(0.004, 0.022, dz)) * max(0.0, 1 - (ax / 0.034) ** 2)     # solo los labios, se cierra en la comisura
        wf = (1 - sstep(0.03, 0.07, ax)) * (1 - sstep(0.01, 0.045, dz))           # zona de la sonrisa (ambos labios igual)
        lift = 0.010 * sstep(0.0, 0.05, ax) ** 1.8 * wf
        v.co = c + Vector((math.copysign(0.004 * sstep(0.01, 0.045, ax) * wf, c.x), 0.005 * wl, side * 0.008 * wl + lift))
    mesh.update()
    smooth_mouth(0.06, 2)


def push_lining():
    """Sonrisa: el forro interior del labio (vértices dentro de la abertura que no miran al frente) se empuja hacia
    dentro de la boca para que no cruce por delante de dientes y encías. Topología intacta (pesos de MPFB)."""
    isb = is_body_list()
    n_ = 0
    for v in mesh.vertices:
        c = v.co
        if not isb[v.index] or c.y > FACE_Y or v.normal.y < -0.4:
            continue
        zc_ = SEAM_Z + 0.010 * sstep(0.0, 0.05, abs(c.x)) ** 1.8
        e = (c.x / 0.045) ** 2 + ((c.z - zc_) / 0.02) ** 2
        if e < 1:
            v.co = c + Vector((0, 0.010 * (1 - sstep(0.5, 1.0, e)), 0))
            n_ += 1
    mesh.update()
    log("forro del labio empujado:", n_, "vértices")


if MOUTH_OPEN:
    split_lips()
    if B.get("jaw", 0.0) > 0:
        open_jaw(B["jaw"])
    if B.get("grin"):
        grin_lips()
        push_lining()

# encorvar al final (los puntos de referencia del rostro se transforman igual)
L_EYE, R_EYE, mouth_c, nose_tip, ear_l, ear_r = (bend_point(p_, B["bend"]) for p_ in (L_EYE, R_EYE, mouth_c, nose_tip, ear_l, ear_r))
eye_c = (L_EYE + R_EYE) / 2
bend(B["bend"])
mesh.update()
z_min, z_max = body_extent()
H = z_max - z_min

# ================================================================ 2. rig, ojos, dientes y limpieza de helpers
arm = HumanService.add_builtin_rig(body, "mixamo", import_weights=True)
bpy.context.view_layer.update()
vg = {g.name: g.index for g in body.vertex_groups}
log("rig", len(arm.data.bones), "huesos")
_bm = bmesh.new()
_bm.from_mesh(mesh)
_loose = [v for v in _bm.verts if not v.link_faces]
bmesh.ops.delete(_bm, geom=_loose, context="VERTS")
_bm.to_mesh(mesh)
_bm.free()
mesh.update()
log("vértices sin peso tras el rig (costura de labios):", fix_unweighted(body))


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
    obj.vertex_groups.new(name="mixamorig:Head").add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    if subdiv:
        sm = obj.modifiers.new("Smooth", "SUBSURF")
        sm.levels = subdiv
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=sm.name)
    for pl in obj.data.polygons:
        pl.use_smooth = True
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    return obj


eyes = extract("MutantEyes", ["helper-l-eye", "helper-r-eye"], subdiv=1)
teeth = extract("MutantTeeth", ["helper-upper-teeth", "helper-lower-teeth"] + ([] if B.get("grin") else ["helper-tongue"]))
bm = bmesh.new()
bm.from_mesh(mesh)
dl = bm.verts.layers.deform.verify()
bmesh.ops.delete(bm, geom=[v for v in bm.verts if body_idx not in v[dl]], context="VERTS")
bm.to_mesh(mesh)
bm.free()
mesh.update()
for pl in mesh.polygons:
    pl.use_smooth = True
log("piel base", len(mesh.vertices), "verts", sum(len(p.vertices) - 2 for p in mesh.polygons), "tris")

T_C = sum((v.co for v in teeth.data.vertices), Vector()) / len(teeth.data.vertices)
TEETH_COL = None


def build_grin_teeth(obj, c):
    """Sonrisa: sustituye los dientes de MPFB por dos hileras de piezas individuales apretadas sobre un arco
    (incisivos, caninos, premolares), amarillentas, con encía oscura y alguna pieza ausente o torcida."""
    global TEETH_COL
    yf = min(v.co.y for v in obj.data.vertices) + 0.0025     # frente del arco (detrás del forro del labio)
    zc = c.z + 0.001
    W, D, A = 0.028, 0.020, 1.1
    trng = random.Random(SEED + 17)
    bm_t = bmesh.new()
    cmap = {}
    for row in (1, -1):    # 1 = superior, -1 = inferior
        n = 12
        missing = trng.randrange(2, n - 2) if row < 0 else -1
        for i in range(n):
            u = (i + 0.5) / n * 2 - 1
            a_ = u * A
            x = W * math.sin(a_) / math.sin(A)
            y = yf + D * (1 - math.cos(a_)) / (1 - math.cos(A))
            ax = abs(x)
            z0 = zc + 0.006 * sstep(0.0, 0.05, ax) ** 1.8 + row * 0.0004
            slot = 2 * W / n * (1.05 + 0.25 * abs(u))
            rank = abs(i - (n - 1) / 2)
            hgt = (0.0082 if row > 0 else 0.0068) * (1.0 if rank < 1 else 0.93 if rank < 2 else 1.02 if rank < 3 else 0.82)
            wid = slot * (0.86 if rank < 1 else 0.8)
            dep = 0.0055 + 0.002 * abs(u)
            yaw = -a_ + trng.uniform(-0.12, 0.12)
            tilt = trng.uniform(-0.08, 0.08)
            stain = trng.uniform(0.0, 0.85) ** 1.4
            # encía (bloque continuo y oscuro detrás de la base)
            parts = [("gum", wid / 0.86 * 1.04, dep * 1.2, 0.0025 if row > 0 else 0.002, row * (hgt + 0.0011), 0.0006)]
            if i != missing:
                parts.append(("tooth", wid, dep, hgt + 0.0012, row * (hgt * 0.5 + 0.0006), 0.0))   # raíz metida en la encía
            for kind, sx, sy, sz, oz, oy in parts:
                res = bmesh.ops.create_cube(bm_t, size=1.0)
                vs = res["verts"]
                for v in vs:
                    lx, ly, lz = v.co.x * sx, v.co.y * sy, v.co.z * sz
                    if kind == "tooth":   # borde incisal más fino y algo más estrecho
                        tip = 0.5 - row * v.co.z          # 1 en el borde libre
                        lx *= 1 - 0.18 * tip
                        ly *= 1 - 0.45 * tip
                    p_ = Quaternion((0, 0, 1), yaw) @ (Quaternion((1, 0, 0), tilt) @ Vector((lx, ly, lz)))
                    v.co = Vector((c.x + x, y + oy, z0 + oz)) + p_
                    if kind == "gum":
                        cmap[v] = (0.075, 0.018, 0.018, 1)
                    else:
                        tip = 0.5 - row * (v.co.z - z0 - oz) / sz
                        base = lerp3((0.13, 0.08, 0.04), (0.34, 0.28, 0.16), min(1.0, tip * 1.2))
                        cmap[v] = (*lerp3(base, (0.12, 0.075, 0.035), stain), 1)
    cols = [cmap[v] for v in bm_t.verts]
    bm_t.to_mesh(obj.data)
    bm_t.free()
    obj.data.update()
    for g in list(obj.vertex_groups):
        obj.vertex_groups.remove(g)
    obj.vertex_groups.new(name="mixamorig:Head").add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    for pl in obj.data.polygons:
        pl.use_smooth = False
    TEETH_COL = cols
    # la piel trae geometría de encía/alvéolos justo donde va el arco: empujarla detrás de los dientes
    n_ = 0
    for v in mesh.vertices:
        p_ = v.co
        if abs(p_.x - c.x) < W + 0.008 and abs(p_.z - zc - 0.004 * sstep(0.0, 0.05, abs(p_.x - c.x))) < 0.016 and yf - 0.002 < p_.y < yf + D + 0.02:
            v.co = p_ + Vector((0, 0.014, 0))
            n_ += 1
    mesh.update()
    log("piel bajo el arco dental empujada:", n_)
mouth_obj = None
if MOUTH_OPEN:
    for v in teeth.data.vertices:   # dientes irregulares
        v.co += Vector((noise.noise(v.co * 170), noise.noise(v.co * 170 + Vector((7, 3, 1))), noise.noise(v.co * 170 + Vector((2, 9, 4))))) * 0.0018
    if B.get("grin"):
        build_grin_teeth(teeth, T_C)
    cav_m = bpy.data.meshes.new("MutantMouth")
    bm_c = bmesh.new()
    bmesh.ops.create_uvsphere(bm_c, u_segments=16, v_segments=10, radius=1.0)
    for v in bm_c.verts:
        v.co = Vector((v.co.x * (0.045 if B.get("grin") else 0.036), v.co.y * 0.040, v.co.z * 0.042)) + T_C + Vector((0, 0.022, -0.004))
    bm_c.to_mesh(cav_m)
    bm_c.free()
    mouth_obj = bpy.data.objects.new("MutantMouth", cav_m)
    bpy.context.scene.collection.objects.link(mouth_obj)
    mouth_obj.parent = arm
    mouth_obj.vertex_groups.new(name="mixamorig:Head").add(list(range(len(cav_m.vertices))), 1.0, "REPLACE")
    mouth_obj.modifiers.new("Armature", "ARMATURE").object = arm
    for pl in cav_m.polygons:
        pl.use_smooth = True
HEAD_OBJS = [o for o in (eyes, teeth, mouth_obj) if o is not None]


def stretch_chain(root, end, k):
    """Alarga cada hueso de la cadena root..end (sin incluir `end`) a lo largo de SU PROPIO eje (factor k) y mezcla con
    los pesos mixamo, igual que hará el skinning: el codo/rodilla conserva su ángulo y no se cizalla el antebrazo.
    Lo que pesa a `end` y sus hijos (mano/pie/cabeza) solo se traslada (no se deforma). Sin adelgazar: el volumen lo
    esculpe `sculpt_limbs`. Mueve también el rig."""
    eb_ = arm.data.bones["mixamorig:" + end]
    seg = []
    b_ = eb_.parent
    while b_ is not None:
        seg.insert(0, b_)
        if b_.name == "mixamorig:" + root:
            break
        b_ = b_.parent
    T = {}   # nombre -> (cabeza original, eje, largo, desplazamiento de la cabeza)
    shift = Vector()
    for bb in seg:
        h = bb.head_local.copy()
        nxt = bb.tail_local.copy()
        ax = nxt - h
        L = ax.length
        ax.normalize()
        T[bb.name] = (h, ax, L, shift.copy())
        shift = shift + ax * (L * (k - 1))
    rigid_n = {eb_.name} | {c.name for c in eb_.children_recursive}
    end_shift = shift

    def tf(name, p):
        if name in rigid_n:
            return p + end_shift
        h, ax, L, sh = T[name]
        t = max(0.0, min(L, (p - h).dot(ax)))
        return p + sh + ax * (t * (k - 1))

    moved = set(T) | rigid_n
    for o in [body] + HEAD_OBJS:
        gn = {g.index: g.name for g in o.vertex_groups}
        for v in o.data.vertices:
            ws = [(gn.get(g.group, ""), g.weight) for g in v.groups]
            tot = sum(w_ for n_, w_ in ws if n_.startswith("mixamorig:"))
            if tot <= 0 or not any(n_ in moved for n_, _w in ws):
                continue
            p = v.co.copy()
            acc = Vector()
            for n_, w_ in ws:
                if n_.startswith("mixamorig:"):
                    acc += (tf(n_, p) if n_ in moved else p) * (w_ / tot)
            v.co = acc
        o.data.update()
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        if eb.name in moved:
            eb.head, eb.tail = tf(eb.name, eb.head.copy()), tf(eb.name, eb.tail.copy())
    bpy.ops.object.mode_set(mode="OBJECT")
    return lambda p: p + end_shift


for root, end, k in B.get("chains", []):
    f = stretch_chain(root, end, k)
    if root == "Neck":   # referencias de la cabeza
        L_EYE, R_EYE, mouth_c, nose_tip, ear_l, ear_r = (f(p) for p in (L_EYE, R_EYE, mouth_c, nose_tip, ear_l, ear_r))
        eye_c = (L_EYE + R_EYE) / 2
        T_C = f(T_C)
if B.get("chains"):
    log("cadenas estiradas:", [(c[0], c[2]) for c in B["chains"]])

# ---- volumen anatómico de las extremidades: perfil radial por segmento (vientre muscular, tobillo/muñeca finos,
# articulaciones con hueso) en lugar de un tubo uniforme. Escala respecto del centro de la sección (no del hueso).
# perfil: (t a lo largo del hueso, factor); extra: (t0, sigma, amplitud, dirección local) para pantorrilla/cuádriceps
LIMB_PROFILES = {
    "Arm": ([(0, 1.0), (0.2, 1.0), (0.42, 0.98), (0.7, 0.87), (0.88, 0.92), (1.0, 1.0)], None),
    "ForeArm": ([(0, 1.0), (0.14, 1.06), (0.35, 1.0), (0.65, 0.88), (0.86, 0.87), (1.0, 1.0)], None),
    "UpLeg": ([(0, 1.0), (0.2, 1.0), (0.5, 0.94), (0.8, 0.85), (0.95, 0.97), (1.0, 1.03)], (0.5, 0.2, 0.07, (0, -1, 0))),
    "Leg": ([(0, 1.04), (0.12, 1.04), (0.4, 0.95), (0.7, 0.8), (0.88, 0.74), (1.0, 0.9)], (0.27, 0.14, 0.24, (0, 1, 0))),
    "Neck": ([(0, 1.0), (0.4, 0.95), (0.75, 0.96), (1.0, 1.0)], None),
}
LIMB_CHILD = {"Arm": "ForeArm", "ForeArm": "Hand", "UpLeg": "Leg", "Leg": "Foot", "Neck": "Head"}


def mixamo_weights(o, bones):
    """Pesos normalizados (sobre el total mixamorig) de `bones` por vértice -> {hueso: array}."""
    gn = {g.index: g.name for g in o.vertex_groups}
    out = {b_: np.zeros(len(o.data.vertices)) for b_ in bones}
    for v in o.data.vertices:
        ws = [(gn.get(g.group, ""), g.weight) for g in v.groups]
        tot = sum(w_ for n_, w_ in ws if n_.startswith("mixamorig:"))
        if tot <= 0:
            continue
        for n_, w_ in ws:
            if n_ in out:
                out[n_][v.index] += w_ / tot
    return out


def sculpt_limbs():
    base = B.get("limb", 1.0)
    segs = [(sd + n if n != "Neck" else n) for n in LIMB_PROFILES for sd in (("Left", "Right") if n != "Neck" else ("",))]
    W = mixamo_weights(body, ["mixamorig:" + s_ for s_ in segs])
    co = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3).astype(np.float64)
    new = co.copy()
    for s_ in segs:
        kind = s_.replace("Left", "").replace("Right", "")
        side = s_[: len(s_) - len(kind)]
        h = np.array(arm.data.bones["mixamorig:" + s_].head_local)
        e = np.array(arm.data.bones["mixamorig:" + side + LIMB_CHILD[kind]].head_local)
        a = e - h
        L = np.linalg.norm(a)
        a /= L
        w = W["mixamorig:" + s_]
        sel = np.nonzero(w > 0.02)[0]
        rel = co[sel] - h
        t = rel @ a / L
        perp = rel - np.outer(rel @ a, a)
        # centro de la sección: media de los vértices dominados por el hueso, por tramos de t
        core = w[sel] > 0.6
        nb = 14
        tb = np.linspace(0, 1, nb)
        offs = np.zeros((nb, 3))
        have = np.zeros(nb, dtype=bool)
        for i_ in range(nb):
            m_ = core & (np.abs(t - tb[i_]) < 0.5 / (nb - 1) + 0.02)
            if m_.sum() >= 6:
                offs[i_] = perp[m_].mean(0)
                have[i_] = True
        if have.sum() < 2:
            continue
        off = np.stack([np.interp(t, tb[have], offs[have, j]) for j in range(3)], 1)
        r = perp - off
        rn = np.linalg.norm(r, axis=1)
        pts, extra = LIMB_PROFILES[kind]
        sc = np.interp(t, [p_[0] for p_ in pts], [p_[1] for p_ in pts])
        mid = np_sstep(0.0, 0.25, t) * (1 - np_sstep(0.75, 1.0, t))
        sc = sc * (1 + (base - 1) * mid)
        if extra:
            t0, sg, amp, dv = extra
            dv = np.array(dv, np.float64)
            dirn = r / np.maximum(rn, 1e-6)[:, None]
            sc = sc + amp * np.exp(-((t - t0) / sg) ** 2) * np.maximum(0.0, dirn @ dv) ** 1.5
        new[sel] += r * ((sc - 1) * w[sel])[:, None]
    mesh.vertices.foreach_set("co", new.astype(np.float32).ravel())
    mesh.update()


def relax_limbs(it=3):
    """Alisa (conservando volumen) las zonas estiradas: quita pliegues y escalones del estirado por tramos."""
    bones = ["mixamorig:" + n for n in ("LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg",
                                        "LeftLeg", "RightLeg", "Neck")]
    ends = ["mixamorig:" + n for n in ("LeftHand", "RightHand", "LeftFoot", "RightFoot", "Head", "LeftShoulder",
                                       "RightShoulder", "Hips")]
    W = mixamo_weights(body, bones + ends)
    lw = sum(W[b_] for b_ in bones)
    ew = sum(W[b_] for b_ in ends)
    ok = (lw > 0.5) & (ew < 0.02)
    bm_ = bmesh.new()
    bm_.from_mesh(mesh)
    bm_.verts.ensure_lookup_table()
    vs = [bm_.verts[i] for i in np.nonzero(ok)[0]]
    for _ in range(it):
        bmesh.ops.smooth_laplacian_vert(bm_, verts=vs, lambda_factor=0.25, lambda_border=0.0,
                                        use_x=True, use_y=True, use_z=True, preserve_volume=True)
    bm_.to_mesh(mesh)
    bm_.free()
    mesh.update()
    return len(vs)


if B.get("chains"):
    log("extremidades alisadas:", relax_limbs(), "vértices")
    sculpt_limbs()
    log("volumen de extremidades esculpido (limb =", B.get("limb", 1.0), ")")

# uñas / garras: falange distal alargada y afilada (en la propia piel) + máscara de uña
CLAW = np.zeros(len(mesh.vertices))
_vg = {g.name: g.index for g in body.vertex_groups}
for bone in arm.data.bones:
    if not (("Hand" in bone.name) and bone.name.endswith("3")):
        continue
    gi = _vg.get(bone.name)
    if gi is None:
        continue
    h0, dirv = bone.head_local.copy(), (bone.tail_local - bone.head_local)
    ln = dirv.length
    dirv.normalize()
    L = B.get("claws", 0.0) * (0.7 if "Thumb" in bone.name else 1.0)
    for v in mesh.vertices:
        w = sum(g.weight for g in v.groups if g.group == gi)
        if w < 0.2:
            continue
        rel = v.co - h0
        t = rel.dot(dirv) / ln
        CLAW[v.index] = max(CLAW[v.index], sstep(0.45, 0.85, t) * w)
        if L > 0:
            al = dirv * rel.dot(dirv)
            tp = sstep(0.4, 1.05, t)
            v.co = h0 + al + (rel - al) * (1 - B.get("claw_thin", 0.5) * tp * w) + dirv * (L * tp ** 2 * w) + Vector((0, 0, -0.35 * L * tp ** 3 * w))
mesh.update()
_cl = mesh.color_attributes.new("Claw", "FLOAT_COLOR", "POINT")
_cl.data.foreach_set("color", np.repeat(CLAW[:, None], 4, 1).astype(np.float32).ravel())
z_min, z_max = body_extent()
H = z_max - z_min

# ---- huesos dominantes y vecindad (impide que una lesión salte del brazo al torso, etc.)
G = len(body.vertex_groups)
GNAME = [g.name for g in body.vertex_groups]
DEFORM = np.array([n.startswith("mixamorig:") for n in GNAME])
ADJM = np.zeros((G, G), dtype=bool)
for bone in arm.data.bones:
    if bone.name not in vg:
        continue
    near_b = {bone}
    if bone.parent:
        near_b |= {bone.parent} | ({bone.parent.parent} if bone.parent.parent else set())
    for ch in bone.children:
        near_b |= {ch} | set(ch.children)
    for o in near_b:
        if o.name in vg:
            ADJM[vg[bone.name], vg[o.name]] = ADJM[vg[o.name], vg[bone.name]] = True


def dominant_bones(me):
    dom = np.zeros(len(me.vertices), dtype=np.int32)
    for v in me.vertices:
        best, bw = 0, -1.0
        for g in v.groups:
            if DEFORM[g.group] and g.weight > bw:
                best, bw = g.group, g.weight
        dom[v.index] = best
    return dom


def np_coords(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3).astype(np.float64)


def np_normals(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertex_normals.foreach_get("vector", a)
    return a.reshape(-1, 3).astype(np.float64)


def noise_arr(co, scale, off):
    o = Vector(off)
    return np.array([noise.noise(Vector(c) * scale + o) for c in co.tolist()], np.float64)


# ================================================================ 3. campo de infección: focos asimétricos
class MeshField:
    """Coordenadas, normales, hueso dominante y acumuladores de lesiones de una malla (sin desplazar)."""
    CH = ("cyst_h", "growth_h", "keloid_h", "crack_h", "necro_h", "vein_h",
          "cyst", "growth", "keloid", "punct", "necro", "crack", "vein", "veinh", "inflam", "dens", "nail", "gtint", "emac_h", "knob_h")

    def __init__(self, me, dom, full=True):
        self.co = np_coords(me)
        self.nrm = np_normals(me)
        self.dom = dom
        self.N = len(self.co)
        self.n1 = noise_arr(self.co, 9.0, (3.1, 7.7, 1.3))
        self.n2 = noise_arr(self.co, 25.0, (9.4, 2.2, 5.8)) if full else np.zeros(self.N)
        self.n3 = noise_arr(self.co, 4.0, (1.7, 4.4, 8.1))
        for c in self.CH:
            setattr(self, c, np.zeros(self.N))


FL = MeshField(mesh, dominant_bones(mesh), full=False)
log("campo bajo listo")


def zf(c):
    return (c[2] - z_min) / H


def bone_of(i):
    return GNAME[FL.dom[i]]


CLOTH_BAND = ((0.37, 0.53) if BUILD == "fat" else (0.40, 0.555)) if B.get("pants", True) else (9.0, 9.0)


def excluded(i, kind):
    c = FL.co[i]
    name = bone_of(i)
    vc = Vector(c)
    if (vc - L_EYE).length < 0.034 or (vc - R_EYE).length < 0.034 or (vc - mouth_c).length < 0.032:
        return kind not in ("vein",)
    if (vc - (eye_c + Vector((0, -0.02, -0.03)))).length < 0.026:   # nariz
        return True
    if CLOTH_BAND[0] < zf(c) < CLOTH_BAND[1] and abs(c[0]) < 0.32:   # bajo el taparrabos
        return True
    if any(k in name for k in ("Hand", "Foot", "Toe")):
        return kind not in ("crack", "vein", "necro_small")
    return False


# focos: 3 (+1 menor en cuello/cabeza a veces), sin pares simétricos -> asimetría marcada
FOCUS_BONES = [("Spine2", 0.20), ("Spine1", 0.20), ("Spine", 0.18), ("LeftShoulder", 0.15), ("RightShoulder", 0.15),
               ("LeftArm", 0.13), ("RightArm", 0.13), ("LeftForeArm", 0.11), ("RightForeArm", 0.11),
               ("LeftUpLeg", 0.15), ("RightUpLeg", 0.15), ("LeftLeg", 0.12), ("RightLeg", 0.12)]
rng.shuffle(FOCUS_BONES)
FOCI = []
used_sides = set()
for bname, rad in FOCUS_BONES:
    if len(FOCI) >= 4:
        break
    base = bname.replace("Left", "").replace("Right", "")
    if base in used_sides:
        continue
    gi = vg.get("mixamorig:" + bname)
    cand = [i for i in np.nonzero(FL.dom == gi)[0] if not excluded(i, "focus")] if gi is not None else []
    front = [i for i in cand if FL.nrm[i][1] < -0.25]
    if len(FOCI) < 2 and front:      # al menos dos focos visibles de frente (lo que más ve el jugador)
        cand = front
    if not cand:
        continue
    i = int(rng.choice(cand))
    FOCI.append((FL.co[i].copy(), rad * 1.3 * B["scale"] ** 0.5 * rng.uniform(0.9, 1.2), rng.uniform(0.85, 1.0), bname))
    used_sides.add(base)
if rng.random() < 0.6:
    gi = vg["mixamorig:Neck"] if rng.random() < 0.6 else vg["mixamorig:Head"]
    side = rng.choice((-1, 1))
    cand = [i for i in np.nonzero(FL.dom == gi)[0] if FL.co[i][0] * side > 0.02 and not excluded(i, "focus")]
    if cand:
        i = int(rng.choice(cand))
        FOCI.append((FL.co[i].copy(), 0.075, 0.7, GNAME[gi]))
log("focos:", [(f[3], round(f[1], 3)) for f in FOCI])


def density(F):
    d = np.zeros(F.N)
    for c, R, I, _ in FOCI:
        r2 = ((F.co - c) ** 2).sum(1) / (R * R)
        d = np.maximum(d, I * np.exp(-r2))
    d = d * (0.6 + 0.55 * F.n3) + 0.06 * (F.n1 + 1)   # bordes irregulares + algo de fondo
    return np.clip(d, 0.0, 1.0)


FL.dens = density(FL)

# área por vértice: muestreo uniforme sobre la superficie
area = np.zeros(FL.N)
for p in mesh.polygons:
    for vi in p.vertices:
        area[vi] += p.area / len(p.vertices)
AREA_P = area / area.sum()
_CAND = iter(nrng.choice(FL.N, size=400000, p=AREA_P).tolist())


def pick(kind, k_pow, base, min_sep, existing, ok=None):
    for _ in range(20000):
        i = next(_CAND)
        if excluded(i, kind) or (ok and not ok(i)):
            continue
        if rng.random() > base + (1 - base) * FL.dens[i] ** k_pow:
            continue
        if any(np.linalg.norm(FL.co[i] - e) < min_sep for e in existing):
            continue
        return i
    return None


class Site:
    def __init__(self, i):
        self.i = i
        self.c = FL.co[i].copy()
        n = Vector(FL.nrm[i]).normalized()
        ref = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))
        t1 = n.cross(ref).normalized()
        t2 = n.cross(t1)
        a = rng.uniform(0, 2 * math.pi)
        t1, t2 = t1 * math.cos(a) + t2 * math.sin(a), t2 * math.cos(a) - t1 * math.sin(a)
        self.nv, self.t1v = n, t1
        self.n, self.t1, self.t2 = np.array(n), np.array(t1), np.array(t2)
        self.d = FL.dens[i]
        self.dom = FL.dom[i]
        self.head = "Head" in bone_of(i) or "Neck" in bone_of(i)


def near(F, S, rb):
    d = F.co - S.c
    idx = np.nonzero(np.einsum("ij,ij->i", d, d) < rb * rb)[0]
    dd = d[idx]
    u, v, w = dd @ S.t1, dd @ S.t2, dd @ S.n
    nd = F.nrm[idx] @ S.n
    ok = (nd > -0.15) & ADJM[S.dom, F.dom[idx]] & (np.abs(w) < max(0.45 * rb, 0.03))
    return idx[ok], u[ok], v[ok], w[ok], np_sstep(-0.15, 0.35, nd[ok])


def union(a, b):
    return np.maximum(a, b) + 0.3 * np.minimum(a, b)


# ================================================================ 4. lesiones
SC = B["scale"] * DERM
LES = dict(cyst=[], growth=[], keloid=[], necro=[], crack=[])


def place(kind, n, k_pow, base, sep, ok=None):
    out = []
    for _ in range(n):
        i = pick(kind, k_pow, base, sep, [s.c for s in out], ok)
        if i is not None:
            out.append(Site(i))
    return out


# quistes: grandes cerca de los focos, satélites pequeños alrededor
for S in place("cyst", round(11 * SC), 1.2, 0.05, 0.1):
    R = (0.02 + 0.062 * S.d * rng.uniform(0.55, 1.15)) * (0.6 if S.head else 1.0)
    R = min(R, 0.028) if S.head else R
    S.R, S.Hc = R, R * rng.uniform(0.4, 0.66)
    S.aniso = rng.uniform(0.75, 1.3)
    S.ph = [rng.uniform(0, 6.3) for _ in range(3)]
    S.punct = rng.random() < 0.45
    LES["cyst"].append(S)
    for _ in range(rng.randint(0, 2) if R > 0.03 else 0):   # satélites
        a = rng.uniform(0, 2 * math.pi)
        p = S.c + (S.t1 * math.cos(a) + S.t2 * math.sin(a)) * R * rng.uniform(0.9, 1.35)
        j = int(np.argmin(((FL.co - p) ** 2).sum(1)))
        if excluded(j, "cyst"):
            continue
        s2 = Site(j)
        s2.R = R * rng.uniform(0.32, 0.55)
        s2.Hc = s2.R * rng.uniform(0.4, 0.6)
        s2.aniso, s2.ph, s2.punct = rng.uniform(0.8, 1.2), [rng.uniform(0, 6.3) for _ in range(3)], False
        LES["cyst"].append(s2)

# crecimientos carnosos lobulados (adheridos, sin tallo largo)
for S in place("growth", round(5 * SC), 1.8, 0.02, 0.14):
    S.R = (0.024 + 0.04 * S.d * rng.uniform(0.6, 1.1)) * (0.6 if S.head else 1.0)
    S.tint = rng.random()
    S.lobes = []
    for _ in range(rng.randint(6, 13)):
        rr_, a = S.R * 0.75 * math.sqrt(rng.random()), rng.uniform(0, 2 * math.pi)
        lr = S.R * rng.uniform(0.22, 0.45)
        S.lobes.append((rr_ * math.cos(a), rr_ * math.sin(a), lr, lr * rng.uniform(0.45, 0.85)))
    LES["growth"].append(S)

# queloides: cordones elevados (cicatrices) con prolongaciones en garra
for S in place("keloid", round(4 * SC), 1.0, 0.15, 0.12):
    S.L = rng.uniform(0.06, 0.15) * (0.5 if S.head else 1.0)
    S.W = rng.uniform(0.006, 0.013)
    S.Hk = S.W * rng.uniform(0.45, 0.7)
    LES["keloid"].append(S)

# necrosis: manchas irregulares; a veces en la punta de un quiste o crecimiento
for S in place("necro", round(8 * SC), 1.0, 0.05, 0.08):
    S.R = 0.016 + 0.045 * S.d * rng.uniform(0.6, 1.2)
    LES["necro"].append(S)
for S in rng.sample(LES["cyst"] + LES["growth"], k=min(3, len(LES["cyst"] + LES["growth"]))):
    s2 = Site(S.i)
    s2.R = S.R * rng.uniform(0.35, 0.6)
    LES["necro"].append(s2)

# piel engrosada y agrietada: una placa en mano/antebrazo o pie/pierna + otras según densidad
EXTREM = [vg[n] for n in vg if any(k in n for k in ("LeftForeArm", "RightForeArm", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "LeftHand", "RightHand"))
          and not any(c.isdigit() for c in n)]
cr = place("crack", 1, 0.0, 1.0, 0.0, ok=lambda i: FL.dom[i] in EXTREM)
cr += place("crack", round(2 * SC), 1.0, 0.1, 0.2)
for S in cr:
    S.R = rng.uniform(0.06, 0.12)
    LES["crack"].append(S)
log("lesiones:", {k: len(v) for k, v in LES.items()})


LOW_MIN_R = 0.028   # en la malla de juego solo entra el volumen de lesiones bastante mayores que su arista


def local_noise(F, idx, scale, off):
    o = Vector(off)
    return np.array([noise.noise(Vector(c) * scale + o) for c in F.co[idx].tolist()], np.float64)


def add_cyst(F, S, low=False):
    if low and S.R < LOW_MIN_R:
        return
    idx, u, v, w, fade = near(F, S, S.R * 1.9)
    if not len(idx):
        return
    th = np.arctan2(v, u)
    Rt = S.R * (1 + 0.16 * np.sin(2 * th + S.ph[0]) + 0.09 * np.sin(3 * th + S.ph[1]) + 0.05 * np.sin(5 * th + S.ph[2]))
    rr = np.sqrt((u / S.aniso) ** 2 + (v * S.aniso) ** 2) / Rt * (1 + 0.05 * F.n2[idx])
    prof = np.clip(1 - rr * rr, 0, 1) ** 1.6
    F.cyst_h[idx] = union(F.cyst_h[idx], S.Hc * prof * fade)
    if low:
        return
    F.cyst[idx] = np.maximum(F.cyst[idx], prof * fade)
    F.inflam[idx] = np.maximum(F.inflam[idx], 0.65 * np.exp(-((rr - 1.0) / 0.32) ** 2) * fade)
    if S.punct:
        F.punct[idx] = np.maximum(F.punct[idx], np.exp(-(rr / 0.075) ** 2) * fade)


def add_growth(F, S, low=False):
    if low and S.R < LOW_MIN_R:
        return
    idx, u, v, w, fade = near(F, S, S.R * 1.8)
    if not len(idx):
        return
    rr = np.sqrt(u * u + v * v) / S.R * (1 + 0.1 * F.n1[idx])
    h = 0.22 * S.R * np.clip(1 - rr * rr, 0, 1) ** 1.4
    if low:   # envolvente suave de los lóbulos (el detalle va en el mapa de normales)
        top = max(lh for _, _, _, lh in S.lobes)
        F.growth_h[idx] = union(F.growth_h[idx], (h + 0.75 * top * np.clip(1 - (rr / 0.95) ** 2, 0, 1) ** 1.2) * fade)
        return
    lob = np.zeros(len(idx))
    for lu, lv, lr, lh in S.lobes:
        q = np.sqrt((u - lu) ** 2 + (v - lv) ** 2) / lr
        lob = np.maximum(lob, lh * np.clip(1 - q * q, 0, 1) ** (0.9 if low else 0.6))
    h = (h + lob) * fade
    F.growth_h[idx] = union(F.growth_h[idx], h * (0.85 if low else 1.0))
    if low:
        return
    F.growth[idx] = np.maximum(F.growth[idx], np.clip(h / (0.22 * S.R), 0, 1))
    F.gtint[idx] = np.where(h > 0.002, S.tint, F.gtint[idx])
    F.inflam[idx] = np.maximum(F.inflam[idx], 0.75 * np.exp(-((rr - 1.0) / 0.35) ** 2) * fade)


def add_patch(F, S, kind):
    idx, u, v, w, fade = near(F, S, S.R * 1.8)
    if not len(idx):
        return
    rr = np.sqrt(u * u + v * v) / S.R
    off = (S.i * 0.37 % 50, 3.3, 1.1)   # ruido a escala de la propia lesión: contorno geográfico, no circular
    val = 1 - rr + 0.55 * local_noise(F, idx, 1.1 / S.R, off) + 0.22 * local_noise(F, idx, 3.2 / S.R, off)
    halo = np_sstep(-0.6, -0.02, val) * (1 - np_sstep(-0.02, 0.2, val)) * fade
    if kind == "necro":
        m = np_sstep(0.0, 0.8, val) * fade
        F.necro[idx] = np.maximum(F.necro[idx], m)
        rim = np.exp(-((val - 0.08) / 0.07) ** 2)   # costra levantada en el borde, centro hundido
        F.necro_h[idx] = np.minimum(F.necro_h[idx], (-0.0026 * np_sstep(0.3, 0.8, val) + 0.0008 * rim) * fade)
        F.inflam[idx] = np.maximum(F.inflam[idx], 0.8 * halo * (0.6 + 0.4 * local_noise(F, idx, 5.0 / S.R, off)))
    else:
        m = np_sstep(-0.05, 0.45, val) * fade
        F.crack[idx] = np.maximum(F.crack[idx], m)
        F.crack_h[idx] = np.maximum(F.crack_h[idx], 0.0016 * m)
        F.inflam[idx] = np.maximum(F.inflam[idx], 0.3 * halo)


# ---- caminos sobre la superficie (venas y queloides) sobre la malla alta
def surface_walk(kd, F, p, t, length, step, wander, curv, origin, out, w0, depth, branch_p, on_branch):
    p, t = Vector(p), Vector(t)
    s, prev = 0.0, None
    while s < length:
        co, j, dist = kd.find(p)
        if dist > 0.012:
            break
        n = Vector(F.nrm[j])
        dj = int(F.dom[j])
        if prev is not None and not ADJM[prev, dj]:
            break
        if (co - L_EYE).length < 0.04 or (co - R_EYE).length < 0.04 or (co - mouth_c).length < 0.04 or (co - nose_tip).length < 0.035:
            break
        prev = dj
        p = p - n * (p - co).dot(n)
        t = t - n * t.dot(n)
        if t.length < 1e-6:
            break
        t.normalize()
        if origin is not None:
            o = p - origin
            o = o - n * o.dot(n)
            if o.length > 1e-6:
                t = (t + o.normalized() * 0.04).normalized()
        t = Quaternion(n, rng.gauss(curv * step, wander)) @ t
        frac = s / length
        out.append((p.copy(), w0(frac), n.copy(), dj))
        if depth < 2 and s > 0.015 and rng.random() < branch_p:
            on_branch(p.copy(), Quaternion(n, rng.choice((-1, 1)) * rng.uniform(0.45, 0.95)) @ t, frac, depth)
        p = p + t * step
        s += step


def path_field(F, pts, kind):
    """Rellena el canal `kind` ('vein'|'keloid') con la distancia al camino más cercano."""
    if not pts:
        return
    kd = kdtree.KDTree(len(pts))
    for k, pt in enumerate(pts):
        kd.insert(pt[0], k)
    kd.balance()
    PW = np.array([p[1] for p in pts])
    PN = np.array([tuple(p[2]) for p in pts])
    PD = np.array([p[3] for p in pts])
    PH = np.array([p[4] for p in pts]) if len(pts[0]) > 4 else None
    lo, hi = np.min([tuple(p[0]) for p in pts], 0) - 0.03, np.max([tuple(p[0]) for p in pts], 0) + 0.03
    cand = np.nonzero(np.all((F.co > lo) & (F.co < hi), 1))[0]
    res = [kd.find(c) for c in F.co[cand].tolist()]
    j = np.array([r[1] for r in res], dtype=np.int64)
    dist = np.array([r[2] for r in res])
    reach = 3.5 if kind == "vein" else 1.0
    ok = (dist < PW[j] * reach) & (np.einsum("ij,ij->i", F.nrm[cand], PN[j]) > 0.3) & ADJM[PD[j], F.dom[cand]]
    cand, j, dist = cand[ok], j[ok], dist[ok]
    q = dist / PW[j]
    prof = np.clip(1 - q * q, 0, 1) ** 0.5
    if kind == "vein":
        F.vein[cand] = np.maximum(F.vein[cand], prof)
        F.veinh[cand] = np.maximum(F.veinh[cand], np.clip(1 - q / reach, 0, 1) ** 1.5)
        F.vein_h[cand] = np.maximum(F.vein_h[cand], 0.0011 * prof * np.clip(PW[j] / 0.0022, 0.5, 1.3))
    else:
        F.keloid[cand] = np.maximum(F.keloid[cand], prof)
        F.keloid_h[cand] = np.maximum(F.keloid_h[cand], PH[j] * prof)


# ================================================================ 5. malla alta (escultura) + máscaras por vértice
hi = body.copy()
hi.data = body.data.copy()
hi.name = "DermHigh"
bpy.context.scene.collection.objects.link(hi)
for m in list(hi.modifiers):
    hi.modifiers.remove(m)
hi.vertex_groups.clear()
bpy.ops.object.select_all(action="DESELECT")
hi.select_set(True)
bpy.context.view_layer.objects.active = hi
sm = hi.modifiers.new("Sub", "SUBSURF")
sm.levels = sm.render_levels = SUBDIV
sm.uv_smooth = "NONE"   # UV lineal: coincide con la UV de la malla de juego (la máscara de venas se pinta en UV)
bpy.ops.object.modifier_apply(modifier=sm.name)
hme = hi.data
log("malla alta", len(hme.vertices), "verts")

kd_lo = kdtree.KDTree(FL.N)
for i, c in enumerate(FL.co.tolist()):
    kd_lo.insert(c, i)
kd_lo.balance()
co_hi0 = np_coords(hme)
dom_hi = np.array([FL.dom[kd_lo.find(c)[1]] for c in co_hi0.tolist()], dtype=np.int32)
FH = MeshField(hme, dom_hi)
FH.dens = density(FH)
kd_hi = kdtree.KDTree(FH.N)
for i, c in enumerate(FH.co.tolist()):
    kd_hi.insert(c, i)
kd_hi.balance()
log("campo alto listo")

# venas: árboles desde los focos, desde el borde de los quistes grandes y en cuello/sien si hay foco cerca
VEINS = []


def vein_tree(p, t, length, w, origin, depth=0):
    def w0(frac):
        return w * (1 - 0.55 * frac)

    def on_branch(pb, tb, frac, d):
        vein_tree(pb, tb, length * (1 - frac) * rng.uniform(0.35, 0.75), w0(frac) * 0.68, origin, d + 1)

    surface_walk(kd_hi, FH, p, t, length, 0.0015, 0.11, rng.uniform(-6, 6), origin, VEINS, w0, depth, 0.014, on_branch)


def rand_tangent(n):
    n = Vector(n)
    ref = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))
    t = n.cross(ref).normalized()
    return Quaternion(n, rng.uniform(0, 2 * math.pi)) @ t


for c, R, I, bname in FOCI:
    big = "Neck" not in bname and "Head" not in bname
    for _ in range(rng.randint(7, 10) if big else 4):
        off = Vector(c) + Vector((rng.gauss(0, R * 0.35), rng.gauss(0, R * 0.35), rng.gauss(0, R * 0.35)))
        _, j, _ = kd_hi.find(off)
        vein_tree(FH.co[j], rand_tangent(FH.nrm[j]), rng.uniform(0.16, 0.36) * (1 if big else 0.6), rng.uniform(0.0024, 0.0034), Vector(c))
for S in LES["cyst"]:
    if S.R < 0.03:
        continue
    for _ in range(rng.randint(2, 3)):
        a = rng.uniform(0, 2 * math.pi)
        dvec = Vector(S.t1 * math.cos(a) + S.t2 * math.sin(a))
        vein_tree(Vector(S.c) + dvec * S.R * 0.85, dvec, rng.uniform(0.06, 0.14), rng.uniform(0.0016, 0.0024), Vector(S.c))
log("venas:", len(VEINS), "puntos")


# ---- venas rasterizadas en el espacio UV (nítidas a resolución de textura, no de vértice)
def raster_paths(pts, res, reach):
    """Imagen (res, res, 2): R = trazo (perfil redondeado), G = halo. Proyecta cada punto sobre la malla base (UV)."""
    uvl = mesh.uv_layers.active.data
    pv = [list(p_.vertices) for p_ in mesh.polygons]
    pl_ = [list(p_.loop_indices) for p_ in mesh.polygons]
    bvh = BVHTree.FromPolygons(FL.co.tolist(), pv)
    scale = np.zeros(len(pv))
    for fi, p_ in enumerate(mesh.polygons):
        uv = [uvl[li].uv for li in pl_[fi]]
        a = 0.5 * abs(sum(uv[k].x * uv[k - 1].y - uv[k - 1].x * uv[k].y for k in range(len(uv))))
        scale[fi] = math.sqrt(a / max(p_.area, 1e-10))
    img = np.zeros((res, res, 2), np.float32)
    for p_, w, n, d in pts:
        loc, _, fi, _ = bvh.find_nearest(p_)
        if fi is None:
            continue
        wts = poly_3d_calc([Vector(FL.co[k]) for k in pv[fi]], loc)
        u = sum(uvl[li].uv.x * wk for li, wk in zip(pl_[fi], wts)) * res
        v = sum(uvl[li].uv.y * wk for li, wk in zip(pl_[fi], wts)) * res
        rpx = max(w * scale[fi] * res, 0.6)
        R = rpx * reach
        x0, x1 = max(0, int(u - R)), min(res, int(u + R) + 2)
        y0, y1 = max(0, int(v - R)), min(res, int(v + R) + 2)
        if x1 <= x0 or y1 <= y0:
            continue
        q = np.sqrt((np.arange(x0, x1)[None, :] + 0.5 - u) ** 2 + (np.arange(y0, y1)[:, None] + 0.5 - v) ** 2) / rpx
        img[y0:y1, x0:x1, 0] = np.maximum(img[y0:y1, x0:x1, 0], np.clip(1 - q * q, 0, 1))
        img[y0:y1, x0:x1, 1] = np.maximum(img[y0:y1, x0:x1, 1], np.clip(1 - q / reach, 0, 1) ** 1.5)
    bimg = bpy.data.images.new("derm_vein_mask", res, res)
    bimg.colorspace_settings.name = "Non-Color"
    rgba = np.concatenate([img, np.zeros((res, res, 1), np.float32), np.ones((res, res, 1), np.float32)], 2)
    bimg.pixels.foreach_set(rgba.ravel())
    bimg.pack()
    return bimg


VEIN_IMG = raster_paths(VEINS, TEX, 4.0)
log("máscara UV de venas lista")

KELOIDS = []
for S in LES["keloid"]:
    curv = rng.uniform(-9, 9)
    Hk = S.Hk
    W = S.W
    phase = rng.uniform(0, 6.3)

    def kw(frac, W=W, phase=phase):
        return W * (0.35 + 0.65 * math.sin(math.pi * min(1.0, max(0.0, frac))) ** 0.6) * (1 + 0.22 * math.sin(frac * 17 + phase))

    pts = []

    def claw(pb, tb, frac, d, W=W, Hk=Hk, pts=pts):
        sub = []
        surface_walk(kd_hi, FH, pb, tb, rng.uniform(0.006, 0.016), 0.0015, 0.05, 0, None, sub,
                     lambda f: kw(frac) * 0.7 * (1 - 0.45 * f), 3, 0, None)
        pts.extend(sub)

    surface_walk(kd_hi, FH, S.c, S.t1v, S.L, 0.0015, 0.03, curv, None, pts, kw, 0, 0.012, claw)
    KELOIDS.extend([(p, w, n, d, Hk * (w / W)) for p, w, n, d in pts])
log("queloides:", len(KELOIDS), "puntos")

for S in LES["cyst"]:
    add_cyst(FH, S)
for S in LES["growth"]:
    add_growth(FH, S)
for S in LES["necro"]:
    add_patch(FH, S, "necro")
for S in LES["crack"]:
    add_patch(FH, S, "crack")
path_field(FH, [(p, w, n, d) for p, w, n, d in VEINS], "vein")
path_field(FH, KELOIDS, "keloid")
# uñas (falanges distales) para tinte amarillento
_ca = hme.color_attributes.get("Claw")
if _ca is not None:
    _buf = np.empty(len(hme.vertices) * 4, np.float32)
    _ca.data.foreach_get("color", _buf)
    FH.nail = _buf[0::4].astype(np.float64)
FL.nail = CLAW.copy()


# ---- demacración: costillas, vientre hundido, clavículas, columna; protuberancias óseas en articulaciones
def bone_head(n):
    return np.array(arm.data.bones["mixamorig:" + n].head_local)


TORSO_G = np.array([vg[n] for n in ("mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2", "mixamorig:Hips") if n in vg])


def emaciate(F, low=False):
    if EMAC <= 0:
        return
    x, y, z = F.co[:, 0], F.co[:, 1], F.co[:, 2]
    ny = F.nrm[:, 1]
    torso = np.isin(F.dom, TORSO_G)
    zb = bone_head("Spine1")[2] - 0.035
    zt = bone_head("Neck")[2] - 0.05
    h = np.zeros(F.N)
    if not low:   # costillas: surcos intercostales inclinados hacia los costados, con esternón liso
        zz = z + 0.85 * np.abs(x) - 2.4 * x * x + 0.004 * F.n1
        u_ = np.clip((zz - zb) / (zt - zb), 0, 1.2)
        q = 7.0 * (u_ ** 1.25)      # costillas más separadas abajo
        cq = np.cos(2 * np.pi * q)
        g = np.maximum(0.0, cq) ** 4 - 0.45 * np.maximum(0.0, -cq) ** 1.5   # surco estrecho + costilla redondeada
        zone = np_sstep(zb - 0.02, zb + 0.03, zz) * (1 - np_sstep(zt - 0.13, zt - 0.02, z) * np_sstep(-0.2, -0.6, ny) * np_sstep(0.03, 0.08, np.abs(x)))
        zone *= 1 - np_sstep(zt - 0.05, zt, z)
        face = np.where(ny < 0.25, 1.0, 0.35)
        h -= 0.006 * EMAC * g * zone * np_sstep(0.022, 0.055, np.abs(x)) * face * torso * (0.75 + 0.5 * (F.n2 * 0.5 + 0.5))
    # vientre hundido bajo el arco costal y cintura pellizcada
    zc = zb - 0.075
    front = np_sstep(-0.1, -0.45, ny)
    h -= 0.015 * EMAC * np.exp(-((x / 0.1) ** 2 + ((z - zc) / 0.075) ** 2)) * front * torso
    # flancos: rellena la cintura de reloj de arena (pelvis ancha + talle pellizcado) para una transición continua
    zw = bone_head("Spine")[2] + 0.01
    h += 0.011 * EMAC * np.exp(-((z - zw) / 0.075) ** 2) * np.abs(F.nrm[:, 0]) ** 1.5 * torso
    # esternocleidomastoideos: cordones del cuello desde detrás de la oreja hasta la escotadura del esternón
    zs_ = bone_head("Neck")[2] - 0.035
    for ear_, sd in ((ear_l, 1), (ear_r, -1)):
        A_ = np.array([sd * 0.016, bone_head("Neck")[1] - 0.06, zs_])
        B_ = np.array(ear_) + np.array([-sd * 0.012, 0.02, -0.03])
        ab = B_ - A_
        tt = np.clip((F.co - A_) @ ab / (ab @ ab), 0, 1)
        d = np.linalg.norm(F.co - (A_ + np.outer(tt, ab)), axis=1)
        prof = np.sin(np.pi * np.clip(tt * 1.05, 0, 1)) ** 0.6
        h += 0.0045 * EMAC * np.exp(-(d / 0.011) ** 2) * prof * (F.co[:, 0] * sd > 0) * np_sstep(0.3, -0.2, ny)
    # clavículas (cresta) con fosa por encima
    zn = bone_head("Neck")[2] - 0.03
    for side in (1, -1):
        ax_, az_ = side * 0.02, zn
        bx_, bz_ = side * abs(bone_head("LeftArm")[0]) * 0.85, bone_head("LeftArm")[2] + 0.01
        ab = np.array([bx_ - ax_, bz_ - az_])
        t = np.clip(((x - ax_) * ab[0] + (z - az_) * ab[1]) / (ab @ ab), 0, 1)
        d = np.hypot(x - (ax_ + t * ab[0]), z - (az_ + t * ab[1]))
        fr = np_sstep(-0.05, -0.35, ny) * (x * side > 0)
        above = (z > az_ + t * ab[1]).astype(np.float64)
        h += (0.0045 * EMAC * np.exp(-(d / 0.009) ** 2) - 0.008 * EMAC * np.exp(-((d - 0.024) / 0.012) ** 2) * above) * fr
    # columna: apófisis espinosas
    back = np_sstep(0.25, 0.6, ny) * np_sstep(0.035, 0.0, np.abs(x))
    zone = np_sstep(bone_head("Hips")[2] + 0.05, bone_head("Hips")[2] + 0.1, z) * (1 - np_sstep(bone_head("Neck")[2], bone_head("Neck")[2] + 0.03, z))
    h += 0.0065 * EMAC * back * zone * np.maximum(0.0, np.cos(2 * np.pi * z / 0.027)) ** 4 * (0.6 if low else 1.0)
    F.emac_h += h


def knobs():
    """Articulaciones nudosas: codos, rodillas, muñecas, tobillos, hombros (y crestas ilíacas sin ropa)."""
    kf = B.get("knobs", 0.0)
    out = []
    if kf <= 0:
        return out
    spec = []
    for s_, sd in (("Left", 1), ("Right", -1)):
        spec += [(s_ + "ForeArm", (0.3 * sd, 1, 0), 0.022, 0.0045), (s_ + "Leg", (0, -1, 0), 0.03, 0.006), (s_ + "Arm", (0.4 * sd, 0, 1), 0.026, 0.005)]
    for bn, hint, R, Hh in spec:
        jp = bone_head(bn)
        hv = np.array(hint, np.float64)
        hv /= np.linalg.norm(hv)
        d = np.linalg.norm(FL.co - jp, axis=1)
        cand = np.nonzero(d < 0.08)[0]
        if not len(cand):
            continue
        sc = FL.nrm[cand] @ hv - 8.0 * d[cand]
        S = Site(int(cand[np.argmax(sc)]))
        S.R, S.Hk = R * rng.uniform(0.85, 1.15), Hh * kf * rng.uniform(0.8, 1.2)
        out.append(S)
    if not B.get("pants", True):
        hp = bone_head("Hips")
        for sd in (1, -1):
            d = np.linalg.norm(FL.co - (hp + np.array([sd * 0.1, -0.08, 0.04])), axis=1)
            S = Site(int(np.argmin(d)))
            S.R, S.Hk = 0.04, 0.0035 * kf
            out.append(S)
    return out


KNOBS = knobs()


def add_knobs(F):
    for S in KNOBS:
        idx, u, v, w, fade = near(F, S, S.R * 2.2)
        if len(idx):
            r2 = (u * u + v * v) / (S.R * S.R)
            F.knob_h[idx] = np.maximum(F.knob_h[idx], S.Hk * np.exp(-1.6 * r2) * fade)


def hollow_eyes(F):
    if B.get("eyes") != "hollow":
        return
    for c in (L_EYE, R_EYE):
        d = np.linalg.norm(F.co - np.array(c), axis=1)
        F.emac_h -= 0.009 * np.exp(-(d / 0.024) ** 2) * (F.co[:, 1] < c.y + 0.01)


for _F, _low in ((FH, False),):
    emaciate(_F, _low)
    add_knobs(_F)
    hollow_eyes(_F)

disp_hi = FH.cyst_h + FH.growth_h + FH.keloid_h + FH.crack_h + FH.necro_h + FH.vein_h + FH.emac_h + FH.knob_h
hme.vertices.foreach_set("co", (FH.co + FH.nrm * disp_hi[:, None]).astype(np.float32).ravel())
hme.update()


def put_color(me, name, chans):
    ca = me.color_attributes.new(name, "FLOAT_COLOR", "POINT")
    ca.data.foreach_set("color", np.stack(chans, 1).astype(np.float32).ravel())


put_color(hme, "DermA", (FH.cyst, FH.growth, FH.keloid, FH.punct))
put_color(hme, "DermB", (FH.necro, FH.crack, FH.nail, FH.veinh))
put_color(hme, "DermC", (FH.inflam, FH.dens, FH.nail, FH.gtint))
for pl in hme.polygons:
    pl.use_smooth = True
log("escultura alta lista; desplaz. máx", round(float(disp_hi.max()), 4), "m")

# ================================================================ 6. malla de juego: volumen grande de las lesiones + decimado
for S in LES["cyst"]:
    add_cyst(FL, S, low=True)
for S in LES["growth"]:
    add_growth(FL, S, low=True)
path_field(FL, KELOIDS, "keloid")
FL.keloid_h *= 0.6
emaciate(FL, True)
add_knobs(FL)
hollow_eyes(FL)
disp_lo = FL.cyst_h + FL.growth_h + FL.keloid_h + FL.emac_h + FL.knob_h

# taparrabos andrajoso (copia de la piel sin desplazar)
Z0 = z_min


def ragged(x, y, base, amp):
    return base + amp * (0.6 * math.sin(x * 38 + 1.3) + 0.4 * math.sin(y * 52 + 0.4) * math.sin(x * 17))


pants = body.copy()
pants.data = body.data.copy()
pants.name = "MutantPants"
bpy.context.scene.collection.objects.link(pants)
b2 = bmesh.new()
b2.from_mesh(pants.data)
off_c = 0.016 if BUILD == "fat" else 0.007
top, bot = H * (0.505 if BUILD == "fat" else 0.540), H * (0.385 if BUILD == "fat" else 0.43)
b2.normal_update()
for v in b2.verts:
    v.co += v.normal * off_c
bmesh.ops.delete(b2, geom=[f for f in b2.faces if not (top > f.calc_center_median().z - Z0 > ragged(f.calc_center_median().x, f.calc_center_median().y, bot, 0.03)
                                                     and abs(f.calc_center_median().x) < 0.32)], context="FACES")
bmesh.ops.delete(b2, geom=[v for v in b2.verts if not v.link_faces], context="VERTS")
for v in b2.verts:   # bordes limpios: cintura recta, bajo desgarrado
    if any(e.is_boundary for e in v.link_edges):
        zt = top + z_min - 0.004
        zb = ragged(v.co.x, v.co.y, bot, 0.022) + z_min
        if abs(v.co.z - zt) < abs(v.co.z - zb):
            v.co.z = zt
        else:
            v.co.z = zb + 0.02 * (noise.noise(v.co * 60) * 0.5)
b2.to_mesh(pants.data)
b2.free()
bpy.ops.object.select_all(action="DESELECT")
pants.select_set(True)
bpy.context.view_layer.objects.active = pants
so = pants.modifiers.new("Solidify", "SOLIDIFY")
so.thickness, so.offset = 0.003, -1.0
bpy.ops.object.modifier_apply(modifier=so.name)
if not B.get("pants", True):
    bpy.data.objects.remove(pants)
    pants = None

mesh.vertices.foreach_set("co", (FL.co + FL.nrm * disp_lo[:, None]).astype(np.float32).ravel())
mesh.update()


def decimate(obj, target):
    full = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if full <= target:
        return
    arm_mods = [(m.name, m.object) for m in obj.modifiers if m.type == "ARMATURE"]
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    dm = obj.modifiers.new("Decimate", "DECIMATE")
    dm.ratio = target / full
    bpy.ops.object.modifier_apply(modifier=dm.name)
    for n_, o_ in arm_mods:
        obj.modifiers.new(n_, "ARMATURE").object = o_


extra_tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in (eyes, teeth, pants, mouth_obj) if o is not None}
decimate(body, TRIS)
log("malla de juego:", sum(len(p.vertices) - 2 for p in mesh.polygons), "tris piel +", extra_tris, "ojos/dientes/taparrabos")


# ================================================================ 7. material de la piel (alta) + horneado sobre la de juego
def derm_material():
    m = new_mat("MutantDermHigh")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")

    def attr(name):
        a = b.node("ShaderNodeAttribute", attribute_name=name)
        s = b.node("ShaderNodeSeparateColor")
        b.L.new(a.outputs["Color"], s.inputs["Color"])
        return s.outputs["Red"], s.outputs["Green"], s.outputs["Blue"], a.outputs["Alpha"]

    cyst, growth, keloid, punct = attr("DermA")
    necro, crack, _, _ = attr("DermB")
    inflam, dens, nail, gtint = attr("DermC")
    vt = b.node("ShaderNodeTexImage")
    vt.image = VEIN_IMG
    vt.interpolation = "Cubic"
    b.L.new(b.tc.outputs["UV"], vt.inputs["Vector"])
    vs = b.node("ShaderNodeSeparateColor")
    b.L.new(vt.outputs["Color"], vs.inputs["Color"])
    vein, veinh = vs.outputs["Red"], vs.outputs["Green"]
    sep = b.node("ShaderNodeSeparateXYZ")
    b.L.new(b.tc.outputs["Object"], sep.inputs[0])
    ao, cav = ao_nodes(b, 0.045)
    ex, ey, ez = L_EYE.x, eye_c.y, eye_c.z

    def mask(src, a, b_):
        return b.ramp(src, [(a, (0, 0, 0, 1)), (b_, (1, 1, 1, 1))])

    def lin(src, a, b_):
        """0 en `a`, 1 en `b_` (valores fuera de 0..1: el ColorRamp recorta sus posiciones, Map Range no)."""
        mr = b.node("ShaderNodeMapRange", clamp=True)
        b.L.new(src, mr.inputs["Value"])
        mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = a, b_
        return mr.outputs["Result"]

    def mul(a, k):
        return b.math("MULTIPLY", a, k)

    def ridge(scale, detail, distort, width):   # líneas finas tipo red (venillas, capilares, livedo)
        return b.ramp(b.math("ABSOLUTE", b.math("SUBTRACT", b.noise(scale, detail, 0.5, distort), 0.5)), [(0.0, (1, 1, 1, 1)), (width, (0, 0, 0, 1))])

    def warped_voronoi(scale, warp):
        nz = b.node("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 30.0
        nz.inputs["Detail"].default_value = 3.0
        b.L.new(b.tc.outputs["Object"], nz.inputs["Vector"])
        cen = b.node("ShaderNodeVectorMath", operation="SUBTRACT")
        b.L.new(nz.outputs["Color"], cen.inputs[0])
        cen.inputs[1].default_value = (0.5, 0.5, 0.5)
        sc = b.node("ShaderNodeVectorMath", operation="SCALE")
        b.L.new(cen.outputs[0], sc.inputs[0])
        sc.inputs["Scale"].default_value = warp
        add = b.node("ShaderNodeVectorMath", operation="ADD")
        b.L.new(b.tc.outputs["Object"], add.inputs[0])
        b.L.new(sc.outputs[0], add.inputs[1])
        vo = b.node("ShaderNodeTexVoronoi")
        vo.feature = "DISTANCE_TO_EDGE"
        vo.inputs["Scale"].default_value = scale
        b.L.new(add.outputs[0], vo.inputs["Vector"])
        return vo.outputs["Distance"]

    def grooves(direction, freq):   # surcos paralelos (liquenificación: piel engrosada con líneas exageradas)
        dp = b.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        b.L.new(b.tc.outputs["Object"], dp.inputs[0])
        dp.inputs[1].default_value = direction
        ph = b.math("ADD", mul(dp.outputs["Value"], freq), mul(b.noise(11.0, 4), 22.0))
        return b.ramp(b.math("ABSOLUTE", b.math("SINE", ph)), [(0.0, (1, 1, 1, 1)), (0.3, (0, 0, 0, 1))])

    # ---- piel base: cetrina, gris-amarillenta, desigual; enfermedad difusa alrededor de los focos
    sk1, sk2 = B.get("skin", ((0.31, 0.23, 0.18), (0.37, 0.28, 0.20)))
    col = b.mix(b.ramp(b.noise(2.0, 4), [(0.3, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), (*sk1, 1), (*sk2, 1))
    col = b.mix(mul(mask(b.noise(8.0, 5), 0.45, 0.72), 0.45), col, (0.36, 0.19, 0.16, 1))
    col = b.mix(mul(mask(b.noise(5.0, 4, 0.6, 0.4), 0.5, 0.68), 0.4), col, (0.33, 0.30, 0.19, 1))      # manchas amarillentas
    col = b.mix(mul(mask(b.noise(16.0, 6), 0.55, 0.75), 0.3), col, (0.25, 0.17, 0.14, 1))            # piel sucia/desigual
    col = b.mix(mul(mask(b.noise(3.0, 3, 0.55, 0.6), 0.56, 0.72), 0.35), col, (0.24, 0.14, 0.17, 1))   # moratones viejos
    col = b.mix(mul(dens, 0.5), col, (0.33, 0.31, 0.24, 1))                                              # palidez cérea
    col = b.mix(mul(b.math("MULTIPLY", ridge(9.0, 4, 1.6, 0.1), dens), 0.6), col, (0.24, 0.13, 0.19, 1))  # livedo violáceo
    col = b.mix(mul(b.math("MULTIPLY", ridge(42.0, 4, 1.2, 0.02), b.math("ADD", mul(dens, 0.8), 0.15)), 0.55), col, (0.33, 0.09, 0.12, 1))
    col = b.mix(mul(inflam, 0.65), col, (0.36, 0.10, 0.10, 1))
    # ---- rostro: ojeras hundidas, párpados enrojecidos, labios lívidos y agrietados, nariz/orejas rojizas, barba rala
    for sx in (1, -1):
        col = b.mix(mul(b.blob((sx * ex, ey - 0.006, ez - 0.014), (0.027, 0.03, 0.017)), 0.6), col, (0.17, 0.10, 0.11, 1))
        col = b.mix(mul(b.blob((sx * ex, ey - 0.008, ez), (0.021, 0.03, 0.012), 0.5), 0.15), col, (0.32, 0.12, 0.11, 1))
    lips = b.blob((0, mouth_c.y - 0.004, mouth_c.z + 0.004), (0.027, 0.02, 0.0105), 0.4)
    col = b.mix(mul(lips, 0.8), col, b.mix(mask(b.noise(300.0, 3), 0.5, 0.7), (0.26, 0.13, 0.15, 1), (0.36, 0.26, 0.24, 1)))
    for c, r in (((nose_tip.x, nose_tip.y + 0.004, nose_tip.z), (0.016, 0.016, 0.015)), (tuple(ear_l), (0.018, 0.03, 0.035)), (tuple(ear_r), (0.018, 0.03, 0.035))):
        col = b.mix(mul(b.blob(c, r), 0.4), col, (0.38, 0.13, 0.12, 1))
    pts = b.ramp(b.voronoi(1100.0), [(0.0, (1, 1, 1, 1)), (0.35, (0, 0, 0, 1))])
    patchy = mask(b.noise(7.0, 3), 0.42, 0.55)
    scalp = lin(b.math("ADD", sep.outputs["Z"], mul(b.math("SUBTRACT", b.noise(60.0, 3), 0.5), 0.016)), ez + 0.038, ez + 0.062)
    beard = b.math("MULTIPLY", b.blob((0, ey - 0.01, mouth_c.z - 0.02), (0.088, 0.13, 0.062), 0.6), b.ramp(lips, [(0.0, (1, 1, 1, 1)), (0.6, (0, 0, 0, 1))]))
    hair = b.math("MULTIPLY", b.math("MAXIMUM", scalp, mul(beard, 0.8)), b.math("MULTIPLY", patchy, mul(pts, 0.85)))
    col = b.mix(hair, col, (0.05, 0.04, 0.032, 1))
    # ---- venas: sombra azulada amplia + trazo casi negro (algunos tramos verdosos)
    no_les = b.math("SUBTRACT", 1.0, b.math("MINIMUM", b.math("ADD", mul(cyst, 1.3), growth), 0.75))
    col = b.mix(mul(b.math("MULTIPLY", veinh, no_les), 0.5), col, (0.19, 0.15, 0.21, 1))
    vcol = b.mix(mask(b.noise(14.0, 2), 0.45, 0.7), (0.07, 0.05, 0.10, 1), (0.06, 0.07, 0.06, 1))
    col = b.mix(mul(b.math("MULTIPLY", mask(vein, 0.0, 0.75), no_les), 0.88), col, vcol)
    # ---- quistes: piel estirada cérea-amarillenta, base violácea, capilares finos, poro oscuro
    ccol = b.ramp(cyst, [(0.0, (0.30, 0.15, 0.16, 1)), (0.35, (0.38, 0.27, 0.22, 1)), (0.85, (0.43, 0.36, 0.25, 1))])
    col = b.mix(mul(mask(cyst, 0.02, 0.3), 0.9), col, ccol)
    tel = b.math("MULTIPLY", ridge(70.0, 3, 1.0, 0.014), b.math("MULTIPLY", mask(cyst, 0.08, 0.3), b.ramp(cyst, [(0.6, (1, 1, 1, 1)), (0.9, (0, 0, 0, 1))])))
    col = b.mix(mul(tel, 0.75), col, (0.40, 0.05, 0.07, 1))
    col = b.mix(mask(punct, 0.3, 0.7), col, (0.025, 0.02, 0.015, 1))
    # ---- crecimientos carnosos: de piel en la base a carne parda/rojiza o violácea en los lóbulos, surcos oscuros
    gcol = b.mix(mask(gtint, 0.4, 0.6), (0.30, 0.11, 0.09, 1), (0.22, 0.10, 0.13, 1))
    gcol = b.mix(mask(b.noise(45.0, 5), 0.4, 0.75), gcol, (0.42, 0.22, 0.17, 1))
    gcol = b.mix(mul(cav, 0.95), gcol, (0.05, 0.012, 0.012, 1))
    col = b.mix(mask(growth, 0.03, 0.45), col, gcol)
    # ---- queloides: cordón liso rosado-pardo, borde violáceo
    kcol = b.ramp(keloid, [(0.0, (0.24, 0.09, 0.12, 1)), (0.5, (0.38, 0.17, 0.17, 1)), (1.0, (0.45, 0.25, 0.22, 1))])
    col = b.mix(mask(keloid, 0.02, 0.25), col, kcol)
    # ---- piel engrosada: cuero gris-amarillento con surcos cruzados, fisuras profundas irregulares, escamas sueltas
    lich = b.math("MULTIPLY", b.math("MAXIMUM", grooves((0.7, 0.2, 0.7), 380.0), grooves((-0.6, 0.3, 0.75), 330.0)), mask(b.noise(14.0, 3), 0.35, 0.6))
    fis = b.math("MULTIPLY", b.ramp(warped_voronoi(24.0, 0.035), [(0.0, (1, 1, 1, 1)), (0.035, (0, 0, 0, 1))]), mask(b.noise(9.0, 3), 0.42, 0.5))
    flakes = mask(b.noise(85.0, 6), 0.67, 0.72)
    plate = b.mix(mask(b.noise(30.0, 5), 0.3, 0.7), (0.20, 0.15, 0.11, 1), (0.30, 0.24, 0.17, 1))
    plate = b.mix(mul(lich, 0.2), plate, (0.12, 0.08, 0.06, 1))
    plate = b.mix(mul(flakes, 0.6), plate, (0.48, 0.44, 0.36, 1))
    plate = b.mix(fis, plate, (0.11, 0.025, 0.02, 1))
    col = b.mix(mask(crack, 0.05, 0.45), col, plate)
    # ---- necrosis: halo violáceo, costra amarillenta, pardo y núcleo negro; zonas húmedas rojo oscuro
    ncol = b.ramp(necro, [(0.0, (0.25, 0.18, 0.08, 1)), (0.25, (0.14, 0.07, 0.04, 1)), (0.6, (0.025, 0.018, 0.014, 1))])
    ncol = b.mix(mul(mask(b.noise(40.0, 4), 0.58, 0.68), 0.7), ncol, (0.09, 0.012, 0.01, 1))
    col = b.mix(mask(necro, 0.03, 0.2), col, ncol)
    # ---- mugre oscura cuarteada (grietas finas y manchas), sangre en boca/mentón/pecho/manos, cuencas oscuras
    if B.get("stains"):
        grime = b.math("MULTIPLY", ridge(5.0, 6, 2.4, 0.05), mask(b.noise(2.6, 4), 0.42, 0.62))
        grime = b.math("MAXIMUM", grime, mul(b.math("MULTIPLY", mask(b.noise(7.0, 6, 0.65), 0.58, 0.72), cav), 1.0))
        col = b.mix(mul(grime, 0.8 * B["stains"]), col, (0.06, 0.045, 0.035, 1))
    blood = None
    if B.get("blood"):
        nsep = b.node("ShaderNodeSeparateXYZ")
        b.L.new(b.tc.outputs["Normal"], nsep.inputs[0])
        frontal = lin(nsep.outputs["Y"], 0.1, -0.5)
        mp = b.node("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (70.0, 70.0, 5.0)
        b.L.new(b.tc.outputs["Object"], mp.inputs["Vector"])
        nz = b.node("ShaderNodeTexNoise")
        nz.inputs["Detail"].default_value = 4.0
        b.L.new(mp.outputs["Vector"], nz.inputs["Vector"])
        streak = b.ramp(nz.outputs["Fac"], [(0.45, (0, 0, 0, 1)), (0.55, (1, 1, 1, 1))])
        mzone = b.math("MULTIPLY", b.blob((0, mouth_c.y - 0.03, mouth_c.z - 0.03), (0.05, 0.08, 0.065), 0.5), mask(b.noise(20.0, 4), 0.25, 0.42))
        drip = b.math("MULTIPLY", b.math("MULTIPLY", b.blob((0, mouth_c.y - 0.02, mouth_c.z - 0.22), (0.09, 0.2, 0.25), 0.9), streak), frontal)
        hands = b.math("MULTIPLY", b.math("MINIMUM", mul(nail, 3.0), 1.0), mask(b.noise(25.0, 3), 0.35, 0.5))
        blood = b.math("MINIMUM", b.math("ADD", b.math("ADD", mzone, mul(drip, 0.9)), hands), 1.0)
        bcol = b.mix(mask(b.noise(30.0, 4), 0.4, 0.65), (0.11, 0.01, 0.008, 1), (0.03, 0.005, 0.004, 1))
        col = b.mix(mul(blood, B["blood"]), col, bcol)
    if B.get("eyes") == "hollow":
        for sx in (1, -1):
            col = b.mix(mul(b.blob((sx * ex, ey - 0.004, ez - 0.004), (0.026, 0.03, 0.022), 0.6), 0.85), col, (0.035, 0.022, 0.02, 1))
    # ---- uñas (garras córneas oscuras si las hay), suciedad (pies, manos, pliegues) y oclusión
    col = b.mix(mul(nail, 0.85), col, (0.09, 0.07, 0.045, 1) if B.get("claws", 0) > 0 else (0.26, 0.20, 0.09, 1))
    dirt = lin(sep.outputs["Z"], z_min + 0.18, z_min + 0.02)
    col = b.mix(mul(b.math("MAXIMUM", dirt, mul(mask(b.noise(4.0, 4), 0.6, 0.8), 0.5)), 0.55), col, (0.09, 0.07, 0.05, 1))
    col = b.mix(mul(cav, 0.45), col, (0.10, 0.045, 0.04, 1))
    col = b.mix(1.0, col, b.ramp(ao, [(0.0, (0.55, 0.55, 0.55, 1)), (0.85, (1, 1, 1, 1))]), "MULTIPLY")
    b.L.new(col, bsdf.inputs["Base Color"])
    # ---- relieve fino (el volumen grande ya es geometría)
    smooth_sk = b.math("SUBTRACT", 1.0, b.math("MINIMUM", b.math("ADD", cyst, keloid), 1.0))
    pores = mul(b.ramp(b.voronoi(480.0), [(0.0, (0, 0, 0, 1)), (0.25, (1, 1, 1, 1))]), smooth_sk)
    h1 = b.math("ADD", mul(pores, 0.45), mul(b.noise(40.0, 6), 0.3))
    h1 = b.math("ADD", h1, mul(vein, 0.5))
    bump1 = b.node("ShaderNodeBump")
    bump1.inputs["Strength"].default_value = 0.28
    bump1.inputs["Distance"].default_value = 0.003
    b.L.new(h1, bump1.inputs["Height"])
    crk = mask(crack, 0.05, 0.45)
    h2 = b.math("MULTIPLY", b.math("SUBTRACT", b.math("SUBTRACT", b.math("ADD", 1.0, mul(b.noise(40.0, 6), 0.5)), mul(lich, 0.25)), fis), crk)
    h2 = b.math("ADD", h2, mul(b.math("MULTIPLY", flakes, crk), 0.3))
    h2 = b.math("ADD", h2, mul(b.math("MULTIPLY", b.noise(110.0, 6), mask(necro, 0.05, 0.3)), 0.9))
    h2 = b.math("ADD", h2, mul(b.math("MULTIPLY", b.noise(75.0, 5), mask(growth, 0.05, 0.3)), 0.7))
    h2 = b.math("ADD", h2, mul(b.math("MULTIPLY", b.noise(250.0, 4), lips), 0.5))
    bump2 = b.node("ShaderNodeBump")
    bump2.inputs["Strength"].default_value = 0.6
    bump2.inputs["Distance"].default_value = 0.004
    b.L.new(h2, bump2.inputs["Height"])
    b.L.new(bump1.outputs["Normal"], bump2.inputs["Normal"])
    b.L.new(bump2.outputs["Normal"], bsdf.inputs["Normal"])
    # ---- rugosidad: piel seca; quistes/queloides tensos y brillantes; carne húmeda; placas/costra muy mates
    rough = b.ramp(b.noise(22.0, 4), [(0.3, (0.52, 0.52, 0.52, 1)), (0.7, (0.66, 0.66, 0.66, 1))])
    rough = b.mix(mask(cyst, 0.05, 0.4), rough, (0.30, 0.30, 0.30, 1))
    rough = b.mix(mask(keloid, 0.05, 0.4), rough, (0.34, 0.34, 0.34, 1))
    rough = b.mix(mask(growth, 0.05, 0.35), rough, (0.33, 0.33, 0.33, 1))
    rough = b.mix(crk, rough, (0.86, 0.86, 0.86, 1))
    wet = mask(b.noise(40.0, 4), 0.58, 0.68)
    rough = b.mix(mask(necro, 0.1, 0.4), rough, b.mix(wet, (0.82, 0.82, 0.82, 1), (0.25, 0.25, 0.25, 1)))
    rough = b.mix(mul(nail, 0.8), rough, (0.32, 0.32, 0.32, 1))
    if blood is not None:
        rough = b.mix(mul(blood, 0.85), rough, (0.22, 0.22, 0.22, 1))
    b.L.new(rough, bsdf.inputs["Roughness"])
    bsdf.inputs["Subsurface Weight"].default_value = 0.12
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def bake_high_to_low(high, low, tag, size):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = DEVICE
    scene.render.bake.margin = 16
    bpy.ops.object.select_all(action="DESELECT")
    high.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    tgt = new_mat(tag + "_target")
    set_mat(low, tgt)
    # máscara UV "cerca de la boca": ahí se usa un horneado con extrusión fina (labios separados ~1-2 cm,
    # con 4.5 cm los rayos de un labio arrancan dentro del otro y salen puntos/manchas)
    mm = new_mat(tag + "_mmask")
    nt = mm.node_tree
    nt.nodes.clear()
    tc_ = nt.nodes.new("ShaderNodeTexCoord")
    dist = nt.nodes.new("ShaderNodeVectorMath")
    dist.operation = "DISTANCE"
    dist.inputs[1].default_value = mouth_c
    nt.links.new(tc_.outputs["Object"], dist.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 0.035, 0.065
    mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 1.0, 0.0
    nt.links.new(dist.outputs["Value"], mr.inputs["Value"])
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(mr.outputs["Result"], em.inputs["Color"])
    mo = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs["Emission"], mo.inputs["Surface"])
    set_mat(low, mm)
    masks = {}
    for sz in sorted({size, max(512, size // 2)}):
        mimg = bpy.data.images.new(f"{tag}_mmask{sz}", sz, sz, float_buffer=True)
        mimg.colorspace_settings.name = "Non-Color"
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = mimg
        nt.nodes.active = tn
        scene.cycles.samples = 1
        bpy.ops.object.bake(type="EMIT", use_selected_to_active=False, use_clear=True)
        masks[sz] = np.array(mimg.pixels[:], dtype=np.float32).reshape(-1, 4)[:, :1]
        bpy.data.images.remove(mimg)
    set_mat(low, tgt)
    bpy.data.materials.remove(mm)
    imgs = {}
    for kind, cs, sz, spp in (("DIFFUSE", "sRGB", size, 48), ("NORMAL", "Non-Color", size, 4), ("ROUGHNESS", "Non-Color", max(512, size // 2), 4)):
        scene.cycles.samples = spp
        px = []
        for ext in (0.045, 0.006):
            img = bpy.data.images.new(f"{tag}_{kind.lower()}", sz, sz)
            img.colorspace_settings.name = cs
            tn = tgt.node_tree.nodes.new("ShaderNodeTexImage")
            tn.image = img
            tgt.node_tree.nodes.active = tn
            kw = {"pass_filter": {"COLOR"}} if kind == "DIFFUSE" else {}
            bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=ext, max_ray_distance=0.1, use_clear=True, **kw)
            tgt.node_tree.nodes.remove(tn)
            px.append((img, np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)))
        (img, a_), (img2, b_) = px
        m_ = masks[sz]
        img.pixels.foreach_set((a_ * (1 - m_) + b_ * m_).ravel())
        bpy.data.images.remove(img2)
        img.pack()
        imgs[kind] = img
        log("horneado", kind)
    fm = new_mat(tag)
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
    bsdf.inputs["Subsurface Weight"].default_value = 0.1
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    set_mat(low, fm)
    bpy.data.materials.remove(tgt)


def cloth_material():
    m = new_mat("MutantRag")
    b = NB(m)
    out, bsdf = b.node("ShaderNodeOutputMaterial"), b.node("ShaderNodeBsdfPrincipled")
    ao, cav = ao_nodes(b, 0.03)
    col = b.ramp(b.noise(18.0, 6), [(0.3, (0.07, 0.06, 0.045, 1)), (0.7, (0.17, 0.14, 0.10, 1))])
    col = b.mix(b.math("MULTIPLY", b.ramp(b.noise(5.0, 4), [(0.55, (0, 0, 0, 1)), (0.7, (1, 1, 1, 1))]), 0.8), col, (0.10, 0.03, 0.02, 1))
    col = b.mix(b.math("MULTIPLY", cav, 0.6), col, (0.03, 0.025, 0.02, 1))
    b.L.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    bump = b.node("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.4
    b.L.new(b.noise(160.0, 3), bump.inputs["Height"])
    b.L.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    b.L.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


EYE_SIDES = {}
milky_side = rng.choice((1, -1))


EYE_STYLE = B.get("eyes", "milky")


def eye_color(co):
    side = 1 if co.x > eye_c.x else -1
    if EYE_STYLE in ("hollow", "glow", "small"):
        c = L_EYE if side > 0 else R_EYE
        d = (co - c).normalized() if (co - c).length > 0 else Vector((0, -1, 0))
        ang = math.acos(min(1.0, max(0.0, -d.y)))
        if EYE_STYLE == "hollow":     # globo hundido, casi negro y húmedo
            return (0.012, 0.009, 0.008, 1)
        if EYE_STYLE == "glow":       # iris incandescente sobre esclerótica oscura
            if ang < math.radians(26):
                return (*lerp3((1.0, 0.85, 0.45), (1.0, 0.38, 0.04), sstep(0.0, math.radians(26), ang)), 1)
            return (0.12, 0.02, 0.012, 1)
        if ang < math.radians(38):    # ojillos pequeños: iris oscuro enorme
            return (0.02, 0.012, 0.008, 1)
        return (0.42, 0.36, 0.18, 1)
    c = L_EYE if side > 0 else R_EYE
    d = co - c
    d = d.normalized() if d.length > 0 else Vector((0, -1, 0))
    ang = math.acos(min(1.0, max(0.0, -d.y)))
    vein_ = max(0.0, noise.noise(d * 9.0 + Vector((side, 0, 0)))) ** 1.4 * (0.4 + 0.6 * sstep(0.2, 1.0, abs(d.x)))
    scl = lerp3((0.50, 0.42, 0.25), (0.50, 0.05, 0.04), min(1.0, vein_ * 2.4))   # esclerótica amarillenta e inyectada
    milky = side == milky_side
    if ang < math.radians(30):
        iris = (0.40, 0.40, 0.37) if milky else (0.09, 0.06, 0.035)
        col = iris
        if ang < math.radians(9 if not milky else 6):
            col = (0.30, 0.31, 0.30) if milky else (0.006, 0.005, 0.005)   # catarata en un ojo
        return (*col, 1)
    return (*scl, 1)


def paint(obj, fn):
    ca = obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(obj.data.vertices):
        ca.data[i].color = fn(v.co)


paint(eyes, eye_color)
paint(teeth, lambda co: lerp3((0.40, 0.32, 0.17), (0.25, 0.15, 0.10), min(1.0, max(0.0, 0.5 + noise.noise(co * 220)))) + (1,))
set_mat(eyes, vertex_color_material("EyeMat", 0.05, coat=1.0))
if EYE_STYLE == "glow":   # el nombre activa la emisión en Godot (MutantSurfaceSetup)
    eyes.name = "MutantEyesGlow"
    _em = eyes.data.materials[0].node_tree
    _bs = [n for n in _em.nodes if n.type == "BSDF_PRINCIPLED"][0]
    _em.links.new([n for n in _em.nodes if n.type == "ATTRIBUTE"][0].outputs["Color"], _bs.inputs["Emission Color"])
    _bs.inputs["Emission Strength"].default_value = 6.0
if EYE_STYLE == "small":
    for v in eyes.data.vertices:
        c = L_EYE if v.co.x > eye_c.x else R_EYE
        v.co = c + (v.co - c) * 0.85 + Vector((0, 0.004, 0))
if TEETH_COL is not None:   # sonrisa: colores por pieza (encía oscura, dientes amarillentos manchados)
    _tc = teeth.data.color_attributes["Col"]
    for i in range(len(teeth.data.vertices)):
        _tc.data[i].color = TEETH_COL[i]
set_mat(teeth, vertex_color_material("TeethMat", 0.4))
if mouth_obj is not None:
    set_mat(mouth_obj, vertex_color_material("MouthMat", 0.5))
    _mc = mouth_obj.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i in range(len(mouth_obj.data.vertices)):
        _mc.data[i].color = (0.05, 0.005, 0.008, 1)
set_mat(hi, derm_material())
if pants:
    set_mat(pants, cloth_material())
NAME = os.path.splitext(os.path.basename(OUT))[0] if OUT else f"mutant_derm_{BUILD}"
if DO_BAKE:
    bake_high_to_low(hi, body, NAME + "_skin", TEX)
    if pants:
        set_mat(pants, bake_set(pants, pants.data.materials[0], NAME + "_rag", 512))
else:
    body.data.materials.clear()
    body.data.materials.append(hi.data.materials[0])
if "--render-high" in argv:   # depuración: renderiza la escultura alta en lugar de la malla de juego
    body.hide_render = True
else:
    hi.hide_render = True
    hi.hide_set(True)

# ================================================================ 8. pies en z=0, escena y renders de revisión
bpy.context.view_layer.update()
zmin_w = min(v.co.z for v in mesh.vertices)
arm.location.z -= zmin_w
bpy.context.view_layer.update()
HW = max(v.co.z for v in mesh.vertices) - zmin_w
HEAD_Z = eye_c.z - zmin_w
log("altura", round(HW, 3), "m")

scene = bpy.context.scene
for o in list(bpy.data.objects):
    if o.type in {"LIGHT", "CAMERA"} or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)
world = scene.world or bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.06, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
for nm_, loc, en, rot, sz in (("key", (-2.5, -3.0, 3.0), 260, (55, 0, -40), 2.5), ("fill", (3.0, -2.5, 1.5), 80, (75, 0, 50), 3.0), ("rim", (2.5, 3.0, 2.5), 220, (-125, 0, -35), 2.0)):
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
for attr_, val_ in (("taa_render_samples", 48), ("use_raytracing", True), ("use_shadows", True)):
    try:
        setattr(scene.eevee, attr_, val_)
    except Exception:  # noqa: BLE001
        pass
try:
    scene.render.engine = "BLENDER_EEVEE"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE_NEXT"


def shoot(tag, center, cam_pos, lens):
    cam_d.lens = lens
    cam.location = cam_pos
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = f"{RENDER}_{tag}.png"
    bpy.ops.render.render(write_still=True)


if RENDER:
    DD = 3.6 * max(1.0, HW / 1.8)
    for tag, ang, dist, lens, zc in (("front", 0, DD, 50, HW * 0.5), ("q3", 40, DD, 50, HW * 0.5), ("back", 180, DD, 50, HW * 0.5),
                                     ("side", 90, DD, 50, HW * 0.5), ("face", 25, 0.85, 70, HEAD_Z - 0.03), ("torso", 30, 1.5, 60, HW * 0.62)):
        a = math.radians(ang)
        center = Vector((0, eye_c.y if tag == "face" else 0, zc))
        shoot(tag, center, center + Vector((-math.sin(a), -math.cos(a), 0)) * dist, lens)
    close = sorted(LES["cyst"], key=lambda s: -s.R)[:1] + LES["growth"][:1] + LES["crack"][-1:] + LES["necro"][:1] + LES["keloid"][:1]
    for k, S in enumerate(close):
        wc = Vector(S.c) + Vector((0, 0, -zmin_w))
        shoot(f"detail{k}", wc, wc + (S.nv * 0.9 + Vector((0, 0, 0.15))).normalized() * 0.42, 70)

# ================================================================ 9. export (+ MID)
ALL = [o for o in (body, eyes, teeth, pants, mouth_obj) if o is not None]
for o_ in ALL:
    n = fix_unweighted(o_)
    if n:
        log("pesos reparados", o_.name, n)


def export(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o_ in objs + [arm]:
        o_.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=False, export_yup=True, export_image_format="AUTO")
    log("exportado", path)


if OUT:
    export(OUT, ALL)
    mid = body.copy()
    mid.data = body.data.copy()
    mid.name = "MutantBody_mid"
    scene.collection.objects.link(mid)
    decimate(mid, MID_TRIS)
    fix_unweighted(mid)
    log("MID", sum(len(p.vertices) - 2 for p in mid.data.polygons), "tris")
    export(OUT[:-4] + "_mid.glb", [mid])
log("fin")
