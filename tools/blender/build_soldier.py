"""Genera el personaje `soldier` (estilo oscuro, low-poly estilizado) con rig humanoide.

Uso (desde la raíz del proyecto):
  blender --background --python tools/blender/build_soldier.py -- --out <ruta.glb> [--render <dir>] [--engine EEVEE|CYCLES]

Convenciones: Z arriba en Blender, el personaje mira hacia -Y (se exporta como +Z glTF).
Izquierda del personaje = +X. Huesos con nombres compatibles con el perfil humanoide de Godot.
"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- args
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = arg("--out")
RENDER_DIR = arg("--render")
ENGINE = arg("--engine", "EEVEE")

# ---------------------------------------------------------------- scene reset
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = scene.collection

# ---------------------------------------------------------------- materials
MATS = {}


def mat(name, color, rough=0.85, metal=0.0, wear=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = b

    def mix(a, bb, fac=1.0, blend="MULTIPLY"):
        n = N.new("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = blend
        n.clamp_result = True
        if isinstance(fac, (int, float)):
            n.inputs[0].default_value = fac
        else:
            L.new(fac, n.inputs[0])
        for sock, v in ((6, a), (7, bb)):
            if isinstance(v, tuple):
                n.inputs[sock].default_value = (*v, 1.0) if len(v) == 3 else v
            else:
                L.new(v, n.inputs[sock])
        return n.outputs[2]

    def rng(src, a0, a1, b0, b1):
        r = N.new("ShaderNodeMapRange")
        r.clamp = True
        r.inputs[1].default_value, r.inputs[2].default_value = a0, a1
        r.inputs[3].default_value, r.inputs[4].default_value = b0, b1
        L.new(src, r.inputs[0])
        return r.outputs[0]

    tc = N.new("ShaderNodeTexCoord")
    big = N.new("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value, big.inputs["Detail"].default_value = 9.0, 6.0
    fine = N.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value, fine.inputs["Detail"].default_value = 160.0, 3.0
    for nz in (big, fine):
        L.new(tc.outputs["Object"], nz.inputs["Vector"])
    vc = N.new("ShaderNodeVertexColor")
    vc.layer_name = "Dirt"
    col = mix(color, vc.outputs["Color"])
    col = mix(col, rng(big.outputs["Fac"], 0.3, 0.7, 0.45, 1.1))           # manchas de mugre
    col = mix(col, rng(fine.outputs["Fac"], 0.2, 0.8, 0.82, 1.12))         # grano de tela
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    low = rng(sep.outputs["Z"], 0.0, 0.55, 1.0, 0.0)                       # barro hacia los pies
    mud = rng(big.outputs["Fac"], 0.35, 0.6, 0.0, 1.0)
    mudm = N.new("ShaderNodeMath")
    mudm.operation = "MULTIPLY"
    L.new(low, mudm.inputs[0])
    L.new(mud, mudm.inputs[1])
    col = mix(col, (0.05, 0.034, 0.02), mudm.outputs[0], "MIX")
    bev = N.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = 0.012
    geo = N.new("ShaderNodeNewGeometry")
    dot = N.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    L.new(bev.outputs["Normal"], dot.inputs[0])
    L.new(geo.outputs["Normal"], dot.inputs[1])
    edge = rng(dot.outputs["Value"], 0.995, 0.88, 0.0, 1.0)                # bordes
    flake = rng(big.outputs["Fac"], 0.42, 0.58, 0.0, 1.0)
    wm = N.new("ShaderNodeMath")
    wm.operation = "MULTIPLY"
    L.new(edge, wm.inputs[0])
    L.new(flake, wm.inputs[1])
    bright = mix(col, (2.4, 2.4, 2.4), 1.0)
    col = mix(col, bright, wm.outputs[0] if wear else 0.0, "MIX")
    L.new(col, bsdf.inputs["Base Color"])
    MATS[name] = m
    return m


mat("skin", (0.30, 0.17, 0.13), 0.75, wear=False)
mat("shirt", (0.075, 0.082, 0.09))
mat("pants", (0.07, 0.074, 0.07))
mat("vest", (0.085, 0.10, 0.05))
mat("vest_dark", (0.05, 0.06, 0.03))
mat("pouch", (0.11, 0.09, 0.055))
mat("leather", (0.10, 0.045, 0.025), 0.6)
mat("boots", (0.05, 0.038, 0.028), 0.7)
mat("beanie", (0.06, 0.07, 0.035))
mat("black", (0.015, 0.015, 0.017))
mat("metal", (0.12, 0.12, 0.13), 0.45, 0.8)
mat("hair", (0.06, 0.04, 0.03))
mat("skin_dark", (0.17, 0.09, 0.07), 0.8, wear=False)
mat("eye", (0.55, 0.52, 0.45), 0.3, wear=False)
mat("scar", (0.36, 0.18, 0.16), 0.7, wear=False)
mat("lace", (0.2, 0.17, 0.11))
mat("stubble", (0.16, 0.10, 0.08), 0.9)

# ---------------------------------------------------------------- mesh helpers
PARTS = []  # (object, bone)


def _finish(bm, name, mat_name, bone):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob.data.materials.append(MATS[mat_name])
    PARTS.append((ob, bone))
    return ob


def box(name, center, size, mat_name, bone, bevel=0.012, rot=(0, 0, 0)):
    bm = bmesh.new()
    M = Matrix.Translation(center) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
    S = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=M @ S)
    if bevel > 0:
        m = min(size)
        off = min(max(bevel * 2.2, m * 0.20), m * 0.42)
        segs = 3 if m >= 0.06 else (2 if m >= 0.025 else 1)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=off, segments=segs, affect="EDGES")
    return _finish(bm, name, mat_name, bone)


def limb(name, p0, p1, r0, r1, mat_name, bone, seg=10):
    """Cono truncado entre dos puntos (r0 en p0, r1 en p1)."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    M = Matrix.Translation((p0 + p1) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=d.length, matrix=M)
    return _finish(bm, name, mat_name, bone)


def loft(name, rings, mat_name, bone, n=24, p=2.0, cy=0.0):
    """Superelipse variable a lo largo de Z. rings = [(z, rx, ry), ...]; p>2 = más cuadrada."""
    bm = bmesh.new()
    rows = []
    for z, rx, ry in rings:
        row = []
        for i in range(n):
            t = 2 * math.pi * i / n
            c, sn = math.cos(t), math.sin(t)
            x = rx * math.copysign(abs(c) ** (2 / p), c)
            y = ry * math.copysign(abs(sn) ** (2 / p), sn) + cy
            row.append(bm.verts.new((x, y, z)))
        rows.append(row)
    for r in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((rows[r][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(bm, name, mat_name, bone)


def ellipsoid(name, center, radii, mat_name, bone, seg=12, rings=8):
    bm = bmesh.new()
    S = Matrix.Diagonal((radii[0], radii[1], radii[2], 1.0))
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0, matrix=Matrix.Translation(center) @ S)
    return _finish(bm, name, mat_name, bone)


# ---------------------------------------------------------------- skeleton layout
HIP_Z = 0.95
J = {
    "Hips": ((0, 0, HIP_Z), (0, 0, 1.12)),
    "Spine": ((0, 0, 1.12), (0, 0, 1.30)),
    "Chest": ((0, 0, 1.30), (0, 0, 1.47)),
    "Neck": ((0, 0, 1.47), (0, 0, 1.56)),
    "Head": ((0, 0, 1.56), (0, 0, 1.80)),
}
PARENT = {"Spine": "Hips", "Chest": "Spine", "Neck": "Chest", "Head": "Neck"}

SH = (0.245, 0.0, 1.42)
EL = (0.45, 0.0, 1.19)
WR = (0.59, 0.0, 0.97)
HD = (0.63, 0.0, 0.88)
HIP = (0.115, 0.0, 0.93)
KN = (0.12, -0.01, 0.50)
AN = (0.12, 0.0, 0.11)
TOE = (0.12, -0.17, 0.04)


def mirror(p, s):
    return (p[0] * s, p[1], p[2])


for side, s in (("Left", 1), ("Right", -1)):
    J[f"{side}UpperArm"] = (mirror(SH, s), mirror(EL, s))
    J[f"{side}LowerArm"] = (mirror(EL, s), mirror(WR, s))
    J[f"{side}Hand"] = (mirror(WR, s), mirror(HD, s))
    J[f"{side}UpperLeg"] = (mirror(HIP, s), mirror(KN, s))
    J[f"{side}LowerLeg"] = (mirror(KN, s), mirror(AN, s))
    J[f"{side}Foot"] = (mirror(AN, s), mirror(TOE, s))
    PARENT[f"{side}UpperArm"] = "Chest"
    PARENT[f"{side}LowerArm"] = f"{side}UpperArm"
    PARENT[f"{side}Hand"] = f"{side}LowerArm"
    PARENT[f"{side}UpperLeg"] = "Hips"
    PARENT[f"{side}LowerLeg"] = f"{side}UpperLeg"
    PARENT[f"{side}Foot"] = f"{side}LowerLeg"

# ---------------------------------------------------------------- body
for side, s in (("Left", 1), ("Right", -1)):
    # --- piernas
    hip, kn, an = mirror(HIP, s), mirror(KN, s), mirror(AN, s)
    limb(f"{side}Thigh", hip, kn, 0.125, 0.092, "pants", f"{side}UpperLeg", 12)
    ellipsoid(f"{side}HipJoint", hip, (0.12, 0.12, 0.12), "pants", f"{side}UpperLeg")
    limb(f"{side}Shin", kn, (an[0], an[1], 0.28), 0.090, 0.075, "pants", f"{side}LowerLeg", 12)
    ellipsoid(f"{side}KneeJoint", kn, (0.094, 0.094, 0.094), "pants", f"{side}LowerLeg")
    # rodillera
    box(f"{side}KneePad", (kn[0], kn[1] - 0.085, kn[2] + 0.01), (0.12, 0.05, 0.15), "vest_dark", f"{side}LowerLeg", 0.02)
    # bolsillo cargo
    box(f"{side}CargoPocket", (hip[0] + s * 0.105, -0.01, 0.72), (0.055, 0.14, 0.19), "pants", f"{side}UpperLeg", 0.015)
    box(f"{side}CargoFlap", (hip[0] + s * 0.112, -0.01, 0.80), (0.06, 0.15, 0.06), "pouch", f"{side}UpperLeg", 0.012)
    # bota (caña alta + puntera redondeada)
    limb(f"{side}BootShaft", (an[0], an[1], 0.31), (an[0], an[1], 0.07), 0.088, 0.098, "boots", f"{side}LowerLeg", 12)
    ellipsoid(f"{side}BootFoot", (an[0], -0.07, 0.075), (0.092, 0.20, 0.075), "boots", f"{side}Foot", 12, 8)
    box(f"{side}BootSole", (an[0], -0.07, 0.022), (0.17, 0.40, 0.045), "black", f"{side}Foot", 0.018)
    box(f"{side}EyeletPlate", (an[0], -0.093, 0.20), (0.035, 0.014, 0.22), "boots", f"{side}LowerLeg", 0.004)
    for li in range(6):
        box(f"{side}Lace{li}", (an[0], -0.101, 0.115 + li * 0.036), (0.07, 0.012, 0.012), "lace", f"{side}LowerLeg", 0.003)
    box(f"{side}Heel", (an[0], 0.095, 0.06), (0.15, 0.07, 0.07), "black", f"{side}Foot", 0.012)
    limb(f"{side}BootStrap", (an[0], an[1], 0.325), (an[0], an[1], 0.350), 0.092, 0.092, "black", f"{side}LowerLeg", 12)
    limb(f"{side}BootCuff", (an[0], an[1], 0.31), (an[0], an[1], 0.285), 0.098, 0.098, "black", f"{side}LowerLeg", 12)

    # --- brazos
    sh, el, wr, hd = mirror(SH, s), mirror(EL, s), mirror(WR, s), mirror(HD, s)
    ellipsoid(f"{side}Shoulder", sh, (0.09, 0.095, 0.095), "shirt", f"{side}UpperArm")
    limb(f"{side}UpperArmMesh", sh, el, 0.078, 0.063, "shirt", f"{side}UpperArm", 12)
    ellipsoid(f"{side}Elbow", el, (0.065, 0.065, 0.065), "shirt", f"{side}LowerArm")
    mid = tuple(el[i] + (wr[i] - el[i]) * 0.42 for i in range(3))
    limb(f"{side}Sleeve", el, mid, 0.064, 0.074, "shirt", f"{side}LowerArm", 12)  # manga arremangada
    limb(f"{side}Forearm", mid, wr, 0.056, 0.042, "skin", f"{side}LowerArm", 10)
    hc = tuple(wr[i] + (hd[i] - wr[i]) * 0.35 for i in range(3))
    ellipsoid(f"{side}Hand", hc, (0.04, 0.058, 0.075), "skin", f"{side}Hand", 10, 8)
    u = (Vector(hd) - Vector(wr)).normalized()
    ellipsoid(f"{side}Fingers", Vector(hc) + u * 0.075, (0.032, 0.048, 0.058), "skin", f"{side}Hand", 10, 8)
    ellipsoid(f"{side}Thumb", Vector(hc) + Vector((-s * 0.03, -0.04, 0.0)), (0.014, 0.03, 0.028), "skin", f"{side}Hand", 8, 6)
    limb(f"{side}Wrap", Vector(wr) - u * 0.045, Vector(wr) + u * 0.005, 0.047, 0.046, "black", f"{side}LowerArm", 10)
    # parche de hombro
    box(f"{side}ShoulderPad", (sh[0] + s * 0.045, 0, sh[2] + 0.075), (0.11, 0.11, 0.04), "vest_dark", f"{side}UpperArm", 0.012, rot=(0, s * 0.5, 0))

# --- pelvis / torso
loft("Pelvis", [(0.86, 0.19, 0.115), (0.92, 0.215, 0.13), (0.99, 0.218, 0.13), (1.06, 0.20, 0.122)], "pants", "Hips", 28, 2.4)
loft("TorsoLow", [(1.06, 0.20, 0.122), (1.14, 0.19, 0.12), (1.22, 0.20, 0.126), (1.30, 0.215, 0.134)], "shirt", "Spine", 28, 2.4)
loft("TorsoUp", [(1.30, 0.215, 0.134), (1.38, 0.232, 0.138), (1.43, 0.225, 0.13), (1.48, 0.17, 0.11), (1.52, 0.085, 0.08)], "shirt", "Chest", 28, 2.4)

# --- cinturón
box("Belt", (0, 0, 1.03), (0.44, 0.27, 0.055), "leather", "Hips", 0.012)
box("Buckle", (0, -0.14, 1.03), (0.07, 0.02, 0.055), "metal", "Hips", 0.006)
for s in (1, -1):
    box(f"BeltPouchA{s}", (s * 0.22, 0.03, 1.0), (0.08, 0.11, 0.12), "pouch", "Hips", 0.015)
    box(f"BeltPouchB{s}", (s * 0.22, -0.07, 1.0), (0.07, 0.08, 0.11), "pouch", "Hips", 0.015)
# funda de pistola (muslo derecho del personaje)
box("HolsterBelt", (-0.255, -0.03, 0.97), (0.045, 0.08, 0.11), "leather", "Hips", 0.012)
box("Holster", (-0.265, -0.04, 0.84), (0.06, 0.10, 0.24), "leather", "RightUpperLeg", 0.02)
box("HolsterStrap", (-0.265, -0.04, 0.74), (0.066, 0.105, 0.03), "black", "RightUpperLeg", 0.008)

# --- chaleco táctico (plate carrier)
loft("Vest", [(1.17, 0.228, 0.150), (1.22, 0.234, 0.154), (1.32, 0.250, 0.160), (1.42, 0.254, 0.154), (1.465, 0.225, 0.135)], "vest", "Chest", 28, 3.0)
loft("VestWaist", [(1.14, 0.230, 0.152), (1.20, 0.238, 0.157)], "vest_dark", "Spine", 28, 3.0)
for s in (1, -1):
    box(f"VestStrap{s}", (s * 0.14, 0.0, 1.49), (0.09, 0.30, 0.05), "vest", "Chest", 0.012)
    box(f"VestStrapDrop{s}", (s * 0.14, -0.12, 1.46), (0.09, 0.03, 0.12), "vest", "Chest", 0.01)
# cargadores frontales
for i, x in enumerate((-0.115, 0.0, 0.115)):
    box(f"MagPouch{i}", (x, -0.16, 1.27), (0.10, 0.06, 0.15), "pouch", "Chest", 0.012)
    box(f"MagFlap{i}", (x, -0.185, 1.335), (0.104, 0.025, 0.045), "vest_dark", "Chest", 0.006)
box("VestPatch", (0, -0.145, 1.44), (0.10, 0.015, 0.065), "pouch", "Chest", 0.005)
for s in (1, -1):
    box(f"SidePouch{s}", (s * 0.25, -0.02, 1.2), (0.06, 0.13, 0.14), "pouch", "Chest", 0.012)
box("Radio", (-0.19, -0.14, 1.44), (0.045, 0.045, 0.13), "black", "Chest", 0.008)

# --- mochila
box("Backpack", (0, 0.21, 1.31), (0.34, 0.19, 0.38), "vest_dark", "Chest", 0.04)
box("BackpackTop", (0, 0.21, 1.51), (0.32, 0.18, 0.07), "vest", "Chest", 0.03)
box("BackpackPocket", (0, 0.315, 1.25), (0.24, 0.06, 0.20), "vest", "Chest", 0.02)
for s in (1, -1):
    box(f"BackpackStrap{s}", (s * 0.14, 0.14, 1.40), (0.06, 0.03, 0.24), "black", "Chest", 0.006)

# --- detalles extra (chaleco MOLLE, hebillas, linterna, granada)
for s in (1, -1):
    for ri in range(6):
        box(f"Molle{s}_{ri}", (s * 0.195, -0.122, 1.17 + ri * 0.05), (0.075, 0.02, 0.016), "vest_dark", "Chest", 0.003)
    box(f"StrapBuckle{s}", (s * 0.14, -0.137, 1.43), (0.045, 0.016, 0.034), "metal", "Chest", 0.004)
    box(f"ShoulderSeam{s}", (s * 0.235, 0.0, 1.455), (0.012, 0.25, 0.012), "black", "Chest", 0.002)
limb("Flashlight", (0.155, -0.145, 1.35), (0.155, -0.145, 1.48), 0.018, 0.021, "metal", "Chest", 8)
limb("FlashlightHead", (0.155, -0.145, 1.48), (0.155, -0.145, 1.50), 0.021, 0.026, "black", "Chest", 8)
ellipsoid("Grenade", (-0.205, -0.125, 1.2), (0.033, 0.033, 0.05), "vest_dark", "Chest", 8, 6)
limb("GrenadePin", (-0.205, -0.125, 1.245), (-0.205, -0.125, 1.262), 0.01, 0.01, "metal", "Chest", 6)
# mochila: manta enrollada, cantimplora, correas
limb("RolledMat", (-0.16, 0.22, 1.09), (0.16, 0.22, 1.09), 0.058, 0.058, "pouch", "Chest", 12)
for sx in (-0.10, 0.10):
    box(f"MatStrap{sx}", (sx, 0.22, 1.09), (0.02, 0.125, 0.125), "black", "Chest", 0.004)
limb("Canteen", (0.21, 0.27, 1.12), (0.21, 0.27, 1.32), 0.048, 0.048, "metal", "Chest", 10)
limb("CanteenCap", (0.21, 0.27, 1.32), (0.21, 0.27, 1.345), 0.026, 0.026, "black", "Chest", 8)
for zz in (1.19, 1.31):
    box(f"PackStrap{zz}", (0, 0.349, zz), (0.27, 0.012, 0.028), "black", "Chest", 0.004)
    box(f"PackBuckle{zz}", (0.0, 0.357, zz), (0.04, 0.01, 0.034), "metal", "Chest", 0.003)
# cinturón: cuchillo, enganches
box("KnifeSheath", (0.20, -0.145, 0.93), (0.05, 0.035, 0.19), "black", "Hips", 0.008)
box("KnifeHandle", (0.20, -0.145, 1.045), (0.04, 0.04, 0.07), "leather", "Hips", 0.008)
box("KnifeGuard", (0.20, -0.145, 1.01), (0.06, 0.045, 0.014), "metal", "Hips", 0.003)
for s in (1, -1):
    box(f"CargoButton{s}", (s * 0.234, -0.01, 0.775), (0.012, 0.02, 0.02), "metal", "Hips", 0.003)
    sd = "Left" if s == 1 else "Right"
    limb(f"ThighStrap{s}", (s * 0.118, -0.008, 0.61), (s * 0.118, -0.008, 0.635), 0.106, 0.106, "black", f"{sd}UpperLeg", 12)
    limb(f"ShinStrap{s}", (s * 0.12, -0.005, 0.37), (s * 0.12, -0.005, 0.395), 0.084, 0.084, "black", f"{sd}LowerLeg", 12)

# --- cuello, cabeza (cabeza algo grande: lectura estilizada a distancia)
limb("Neck", (0, 0, 1.46), (0, 0, 1.60), 0.070, 0.064, "skin", "Neck", 12)
limb("Gaiter", (0, 0, 1.46), (0, 0, 1.57), 0.098, 0.086, "black", "Neck", 14)
HZ = 1.68
ellipsoid("Skull", (0, 0.01, HZ), (0.104, 0.12, 0.130), "skin", "Head", 28, 18)
ellipsoid("Jaw", (0, -0.035, HZ - 0.075), (0.092, 0.095, 0.075), "skin", "Head", 16, 10)
ellipsoid("Stubble", (0, -0.036, HZ - 0.095), (0.094, 0.095, 0.055), "stubble", "Head", 16, 10)
ellipsoid("Nose", (0, -0.118, HZ - 0.022), (0.018, 0.03, 0.04), "skin", "Head", 10, 8)
ellipsoid("Brow", (0, -0.095, HZ + 0.04), (0.098, 0.03, 0.016), "skin", "Head", 16, 6)
for s in (1, -1):
    box(f"EyeSocket{s}", (s * 0.042, -0.108, HZ + 0.012), (0.034, 0.02, 0.018), "skin_dark", "Head", 0.006)
    ellipsoid(f"Ear{s}", (s * 0.103, 0.01, HZ - 0.01), (0.016, 0.028, 0.040), "skin", "Head", 8, 6)
# rasgos faciales
for s in (1, -1):
    ellipsoid(f"Eyeball{s}", (s * 0.042, -0.112, HZ + 0.012), (0.017, 0.010, 0.010), "eye", "Head", 8, 6)
    ellipsoid(f"Pupil{s}", (s * 0.042, -0.121, HZ + 0.012), (0.007, 0.004, 0.007), "black", "Head", 6, 4)
    box(f"Eyebrow{s}", (s * 0.044, -0.116, HZ + 0.036), (0.05, 0.014, 0.012), "hair", "Head", 0.004, rot=(0, 0, s * -0.12))
box("Mouth", (0, -0.128, HZ - 0.078), (0.05, 0.012, 0.009), "black", "Head", 0.002)
ellipsoid("Chin", (0, -0.085, HZ - 0.122), (0.035, 0.03, 0.028), "stubble", "Head", 8, 6)
box("Scar", (0.058, -0.116, HZ - 0.03), (0.01, 0.01, 0.06), "scar", "Head", 0.002, rot=(0, 0, 0.5))
# gorro (beanie)
ellipsoid("Beanie", (0, 0.02, HZ + 0.055), (0.112, 0.132, 0.095), "beanie", "Head", 20, 12)
ellipsoid("BeanieCuff", (0, 0.015, HZ + 0.052), (0.116, 0.136, 0.034), "vest_dark", "Head", 20, 8)
ellipsoid("HairSide", (0, 0.085, HZ - 0.01), (0.10, 0.055, 0.07), "hair", "Head", 10, 6)

# ---------------------------------------------------------------- armature
arm_data = bpy.data.armatures.new("SoldierRig")
arm_obj = bpy.data.objects.new("SoldierRig", arm_data)
coll.objects.link(arm_obj)
bpy.context.view_layer.objects.active = arm_obj
bpy.ops.object.mode_set(mode="EDIT")
ebones = {}
for name, (h, t) in J.items():
    b = arm_data.edit_bones.new(name)
    b.head, b.tail = Vector(h), Vector(t)
    ebones[name] = b
for name, parent in PARENT.items():
    ebones[name].parent = ebones[parent]
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- unir + skin
bpy.ops.object.select_all(action="DESELECT")
for ob, bone in PARTS:
    vg = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
    vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    ob.select_set(True)
bpy.context.view_layer.objects.active = PARTS[0][0]
bpy.ops.object.join()
body = bpy.context.view_layer.objects.active
body.name = "Soldier"
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
# suciedad / desgaste en color de vértice (multiplica el albedo): más sucio abajo y en zonas de ruido
from mathutils import noise
dirt = body.data.color_attributes.new("Dirt", "FLOAT_COLOR", "POINT")
for v in body.data.vertices:
    x, y, z = v.co
    n = noise.fractal(Vector((x * 9, y * 9, z * 9)), 0.5, 2.0, 3)  # ~[-1,1]
    low = max(0.0, 1.0 - z / 0.75)  # barro hacia los pies
    k = 0.78 + 0.22 * n - 0.38 * low
    k = max(0.25, min(1.15, k))
    dirt.data[v.index].color = (k, k * 0.97, k * 0.93, 1.0)
body.parent = arm_obj
mod = body.modifiers.new("Armature", "ARMATURE")
mod.object = arm_obj
arm_obj.name = "Skeleton"

# ---------------------------------------------------------------- UV + bake
if "--nobake" not in argv:
    import numpy as np
    TEX = int(arg("--tex", "2048"))
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    albedo = bpy.data.images.new("SoldierAlbedo", TEX, TEX, alpha=False)
    ao_img = bpy.data.images.new("SoldierAO", TEX, TEX, alpha=False)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    img_nodes = []
    for m in body.data.materials:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        img_nodes.append(n)
    def bake(kind, image, **kw):
        for n, m in zip(img_nodes, body.data.materials):
            n.image = image
            m.node_tree.nodes.active = n
            n.select = True
        bpy.ops.object.bake(type=kind, margin=6, **kw)
    bake("DIFFUSE", albedo, pass_filter={"COLOR"})
    scene.cycles.samples = 48
    bake("AO", ao_img)
    a = np.empty(TEX * TEX * 4, dtype=np.float32)
    o = np.empty_like(a)
    albedo.pixels.foreach_get(a)
    ao_img.pixels.foreach_get(o)
    a = a.reshape(-1, 4)
    o = o.reshape(-1, 4)[:, :1]
    a[:, :3] *= 0.30 + 0.70 * o
    a[:, 3] = 1.0
    albedo.pixels.foreach_set(a.reshape(-1))
    albedo.update()
    albedo.pack()
    final = bpy.data.materials.new("Soldier")
    final.use_nodes = True
    fb = final.node_tree.nodes["Principled BSDF"]
    fb.inputs["Roughness"].default_value = 0.82
    ti = final.node_tree.nodes.new("ShaderNodeTexImage")
    ti.image = albedo
    final.node_tree.links.new(ti.outputs["Color"], fb.inputs["Base Color"])
    body.data.materials.clear()
    body.data.materials.append(final)
    for poly in body.data.polygons:
        poly.material_index = 0
    body.data.color_attributes.remove(body.data.color_attributes["Dirt"])
    if arg("--save-tex"):
        albedo.filepath_raw = arg("--save-tex")
        albedo.file_format = "PNG"
        albedo.save()

# ---------------------------------------------------------------- export
if OUT:
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    body.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_skins=True, export_apply=False, export_vertex_color="NONE")
    print("EXPORTED", OUT)

# ---------------------------------------------------------------- previews
if RENDER_DIR:
    import os
    os.makedirs(RENDER_DIR, exist_ok=True)
    scene.render.engine = "BLENDER_EEVEE" if ENGINE == "EEVEE" else "CYCLES"
    if ENGINE == "CYCLES":
        scene.cycles.samples = 32
        scene.cycles.device = "CPU"
    scene.render.resolution_x, scene.render.resolution_y = 800, 1100
    scene.render.image_settings.file_format = "PNG"
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.09, 0.10, 0.115, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scene.world = world

    def light(kind, loc, energy, color=(1, 1, 1), rot=None):
        ld = bpy.data.lights.new(kind, kind)
        ld.energy = energy
        ld.color = color
        lo = bpy.data.objects.new(kind, ld)
        lo.location = loc
        if rot:
            lo.rotation_euler = rot
        coll.objects.link(lo)

    light("SUN", (0, 0, 5), 4.0, (1.0, 0.92, 0.8), (math.radians(50), 0, math.radians(-35)))
    light("SUN", (0, 0, 5), 2.2, (0.5, 0.65, 1.0), (math.radians(60), 0, math.radians(150)))

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 60
    cam = bpy.data.objects.new("Cam", cam_d)
    coll.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0, 0.92))
    views = {"front": (0, -4.6), "side": (4.6, 0), "back": (0, 4.6), "three_q": (3.3, -3.3)}
    for vn, (cx, cy) in views.items():
        cam.location = (cx, cy, 1.15)
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(RENDER_DIR, f"{vn}.png")
        bpy.ops.render.render(write_still=True)
    print("RENDERED", RENDER_DIR)
