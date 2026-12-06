import math
import sys
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def make_palette_image():
    img = bpy.data.images.new("human_math_palette", width=8, height=2, alpha=False)
    swatches = [
        (0.76, 0.57, 0.45, 1.0),  # 0: Human Skin
        (0.56, 0.39, 0.30, 1.0),  # 1: Brow / Subtle Shadow
        (0.09, 0.08, 0.09, 1.0),  # 2: Eyes
        (0.13, 0.14, 0.17, 1.0),  # 3: Tactical Shorts
        (0.16, 0.12, 0.10, 1.0),  # 4: Hair Dark
        (0.24, 0.28, 0.33, 1.0),  # 5: Shirt Muted
        (0.10, 0.09, 0.09, 1.0),  # 6: Boots
        (0.68, 0.20, 0.18, 1.0),  # 7: Accent
    ] * 2
    flat = []
    for c in swatches:
        flat.extend(c)
    img.pixels = flat
    img.pack()
    return img


def swatch_uv(idx):
    return ((idx + 0.5) / 8.0, 0.25)


def get_meshes_bbox(meshes):
    min_v = Vector((float("inf"), float("inf"), float("inf")))
    max_v = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in meshes:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def align_pose_bone_world_dir(arm_obj, bone_name, target_dir):
    pb = arm_obj.pose.bones.get(bone_name)
    if pb is None:
        return
    bpy.context.view_layer.update()
    mat_world = arm_obj.matrix_world @ pb.matrix
    cur_dir = (mat_world.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    tgt_dir = target_dir.normalized()
    rot_world = cur_dir.rotation_difference(tgt_dir).to_matrix()
    new_world_3x3 = rot_world @ mat_world.to_3x3()
    new_local_3x3 = arm_obj.matrix_world.to_3x3().inverted() @ new_world_3x3
    pb_mat = pb.matrix.copy()
    new_mat = new_local_3x3.to_4x4()
    new_mat.translation = pb_mat.translation
    pb.matrix = new_mat
    bpy.context.view_layer.update()


def build_bvh_from_filtered_mesh(src_obj, keep_fn):
    bm = bmesh.new()
    bm.from_mesh(src_obj.data)
    bm.verts.ensure_lookup_table()
    to_del = [f for f in bm.faces if not keep_fn(f.calc_center_median())]
    if to_del:
        bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    return bvh


def ray_ring_point(bvh, origin, direction, fallback_r):
    far_origin = origin + direction * 0.55
    hit, _, _, _ = bvh.ray_cast(far_origin, -direction, 0.55)
    if hit is not None:
        return hit
    hit2, _, _, _ = bvh.ray_cast(origin, direction, 0.35)
    if hit2 is not None:
        return hit2
    return origin + direction * fallback_r


def add_quad_tube(bm, rings_pts, cap_start=True, cap_end=True):
    n_seg = len(rings_pts[0])
    ring_verts = []
    for pts in rings_pts:
        rv = [bm.verts.new(p) for p in pts]
        ring_verts.append(rv)

    for r_idx in range(len(ring_verts) - 1):
        r0 = ring_verts[r_idx]
        r1 = ring_verts[r_idx + 1]
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            except ValueError:
                pass

    if cap_start:
        c0 = sum((v.co for v in ring_verts[0]), Vector((0, 0, 0))) / n_seg
        vc0 = bm.verts.new(c0)
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((ring_verts[0][j], ring_verts[0][i], vc0))
            except ValueError:
                pass

    if cap_end:
        c1 = sum((v.co for v in ring_verts[-1]), Vector((0, 0, 0))) / n_seg
        vc1 = bm.verts.new(c1)
        for i in range(n_seg):
            j = (i + 1) % n_seg
            try:
                bm.faces.new((ring_verts[-1][i], ring_verts[-1][j], vc1))
            except ValueError:
                pass
    return ring_verts


def sample_bone_chain_xy(bones_pts, z):
    # Linearly interpolate (x, y) center along a Z-ordered bone chain
    pts = sorted(bones_pts, key=lambda p: p.z)
    if z <= pts[0].z:
        return pts[0].x, pts[0].y
    if z >= pts[-1].z:
        return pts[-1].x, pts[-1].y
    for i in range(len(pts) - 1):
        p0, p1 = pts[i], pts[i + 1]
        if p0.z <= z <= p1.z:
            dz = max(1e-5, p1.z - p0.z)
            t = (z - p0.z) / dz
            return p0.x + (p1.x - p0.x) * t, p0.y + (p1.y - p0.y) * t
    return 0.0, 0.0


def build_math_human(ref_glb, target_glb, out_glb):
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Import reference Skeleton
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    ref_body = bpy.data.objects.get("Body") or next((o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"), None)
    ref_min, ref_max = get_meshes_bbox([ref_body])
    ref_height = ref_max.z - ref_min.z
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # 2. Import original low-poly T-pose zombie, weld, symmetrize healthy side
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=target_glb)
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    src_obj = next(o for o in new_objs if o.type == "MESH")

    bpy.ops.object.select_all(action="DESELECT")
    src_obj.select_set(True)
    bpy.context.view_layer.objects.active = src_obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new_objs:
        if o != src_obj and o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)

    t_min, t_max = get_meshes_bbox([src_obj])
    t_height = t_max.z - t_min.z
    cx = (t_min.x + t_max.x) * 0.5
    cy = (t_min.y + t_max.y) * 0.5
    src_obj.location = Vector((-cx, -cy, -t_min.z))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.mesh.symmetrize(direction="NEGATIVE_X")
    bpy.ops.object.mode_set(mode="OBJECT")

    # Scale reference Skeleton early so we can read exact world bone coordinates!
    ratio = t_height / ref_height if ref_height > 0.001 else 1.0
    if abs(ratio - 1.0) > 0.002:
        arm_obj.scale = (ratio, ratio, ratio)
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    def bone_head(name):
        b = arm_obj.data.bones.get(name)
        return (arm_obj.matrix_world @ b.head_local) if b else Vector((0, 0, 0))

    spine_chain = [bone_head("Hips"), bone_head("Spine"), bone_head("Chest"), bone_head("Neck"), bone_head("Head")]
    leg_l_chain = [bone_head("LeftUpperLeg"), bone_head("LeftLowerLeg"), bone_head("LeftFoot")]
    leg_r_chain = [bone_head("RightUpperLeg"), bone_head("RightLowerLeg"), bone_head("RightFoot")]

    # Build region-filtered BVHTrees with clean medial leg separation
    bvh_torso_head = build_bvh_from_filtered_mesh(
        src_obj,
        lambda c: (c.z >= 0.88 and (abs(c.x) <= 0.215 or c.z >= 1.47))
    )
    bvh_arm_l = build_bvh_from_filtered_mesh(
        src_obj,
        lambda c: (c.z >= 1.20 and c.x >= 0.16)
    )
    bvh_arm_r = build_bvh_from_filtered_mesh(
        src_obj,
        lambda c: (c.z >= 1.20 and c.x <= -0.16)
    )
    bvh_leg_l = build_bvh_from_filtered_mesh(
        src_obj,
        lambda c: (c.z <= 0.92 and c.x >= 0.020)
    )
    bvh_leg_r = build_bvh_from_filtered_mesh(
        src_obj,
        lambda c: (c.z <= 0.92 and c.x <= -0.020)
    )

    bm = bmesh.new()

    # A. Torso + Waist + Pelvis + Neck + Head (20 radial segments so i=5 is +Y back, i=15 is -Y front, i=0 is +X, i=10 is -X)
    torso_z_levels = [
        0.90, 0.95, 1.00, 1.05, 1.11, 1.18, 1.25, 1.32, 1.38, 1.43,
        1.47, 1.51, 1.55, 1.58, 1.61, 1.64, 1.67, 1.70, 1.725
    ]
    n_torso = 20
    torso_rings = []
    for z in torso_z_levels:
        bx, by = sample_bone_chain_xy(spine_chain, z)
        origin = Vector((0.0, by * 0.5, z))
        pts = []
        for i in range(n_torso):
            ang = (2.0 * math.pi * i) / n_torso
            d = Vector((math.cos(ang), math.sin(ang), 0.0))
            pts.append(ray_ring_point(bvh_torso_head, origin, d, 0.11))
        torso_rings.append(pts)
    torso_verts = add_quad_tube(bm, torso_rings, cap_start=False, cap_end=True)

    # B. True Topological Pelvis-to-Legs Bifurcation!
    # Bottom torso ring is torso_verts[0] (20 verts, Z=0.90):
    # i=0..4 (+X), i=5 (+Y back center), i=6..14 (-X), i=15 (-Y front center), i=16..19 (+X)
    # Create a clean crotch bridge between front (15) and back (5) at Z=0.835
    pelvis_ring = torso_verts[0]
    p_back = pelvis_ring[5].co
    p_front = pelvis_ring[15].co
    crotch_mid_co = Vector((0.0, (p_back.y + p_front.y) * 0.5, 0.835))
    v_crotch = bm.verts.new(crotch_mid_co)

    # Left pelvis loop (12 verts): [0,1,2,3,4, 5, v_crotch, 15, 16,17,18,19]
    left_top_loop = [pelvis_ring[i] for i in [0, 1, 2, 3, 4, 5]] + [v_crotch] + [pelvis_ring[i] for i in [15, 16, 17, 18, 19]]
    # Right pelvis loop (12 verts): [10,11,12,13,14, 15, v_crotch, 5, 6,7,8,9]
    right_top_loop = [pelvis_ring[i] for i in [10, 11, 12, 13, 14, 15]] + [v_crotch] + [pelvis_ring[i] for i in [5, 6, 7, 8, 9]]

    # Build both legs with 12 radial segments starting from Z=0.82 down to 0.04, with strict medial clearance
    leg_z_levels = [0.82, 0.74, 0.63, 0.52, 0.48, 0.44, 0.34, 0.23, 0.13, 0.09, 0.04]
    n_leg = 12
    for sign, bvh_leg, leg_chain, top_loop in [
        (1.0, bvh_leg_l, leg_l_chain, left_top_loop),
        (-1.0, bvh_leg_r, leg_r_chain, right_top_loop),
    ]:
        leg_rings = []
        for z in leg_z_levels:
            bx, by = sample_bone_chain_xy(leg_chain, z)
            origin = Vector((bx, by * 0.5, z))
            pts = []
            for i in range(n_leg):
                # Align i=0 outward (+X for left, -X for right) so indices match top_loop!
                ang = (2.0 * math.pi * i) / n_leg if sign > 0 else (math.pi - (2.0 * math.pi * i) / n_leg)
                d = Vector((math.cos(ang), math.sin(ang), 0.0))
                pt = ray_ring_point(bvh_leg, origin, d, 0.06)
                # Enforce strict medial thigh clearance (never touch X=0!)
                if sign > 0 and pt.x < 0.018:
                    pt.x = 0.018
                elif sign < 0 and pt.x > -0.018:
                    pt.x = -0.018
                pts.append(pt)
            leg_rings.append(pts)

        leg_verts = add_quad_tube(bm, leg_rings, cap_start=False, cap_end=True)

        # Bridge top_loop (12 verts on pelvis) to leg_verts[0] (12 verts at Z=0.82)
        first_leg_ring = leg_verts[0]
        for i in range(n_leg):
            j = (i + 1) % n_leg
            try:
                if sign > 0:
                    bm.faces.new((top_loop[j], top_loop[i], first_leg_ring[i], first_leg_ring[j]))
                else:
                    bm.faces.new((top_loop[i], top_loop[j], first_leg_ring[j], first_leg_ring[i]))
            except ValueError:
                pass

    # C. True Topological Shoulder-to-Arms Bifurcation (zero hollow shoulders!)
    # Torso indices: r7=1.32, r8=1.38, r9=1.43.
    # Delete 4x2=8 faces on +X side (cols 18,19,0,1) and -X side (cols 8,9,10,11)
    # to open exact 12-vertex shoulder sockets matching n_limb=12.
    def open_shoulder_socket(cols, r_bot=7, r_top=9):
        ring_verts_set = set()
        for r_i in range(r_bot, r_top + 1):
            for c_i in cols + [(cols[-1] + 1) % n_torso]:
                ring_verts_set.add(torso_verts[r_i][c_i])
        # Delete the 8 interior faces whose 4 verts are all in this 5x3 patch
        to_del = []
        for f in bm.faces:
            if len(f.verts) == 4 and all(v in ring_verts_set for v in f.verts):
                # Exclude faces outside the 4 column spans
                c_coords = [torso_verts[r_i].index(v) if v in torso_verts[r_i] else -1 for v in f.verts for r_i in range(r_bot, r_top + 1)]
                to_del.append(f)
        # More exact: collect faces formed by (cols[k], cols[k]+1) for r in [r_bot, r_bot+1]
        to_del_exact = []
        for r_i in [r_bot, r_bot + 1]:
            for c_i in cols:
                c_next = (c_i + 1) % n_torso
                quad_set = {torso_verts[r_i][c_i], torso_verts[r_i][c_next], torso_verts[r_i + 1][c_next], torso_verts[r_i + 1][c_i]}
                for f in bm.faces:
                    if set(f.verts) == quad_set:
                        to_del_exact.append(f)
        if to_del_exact:
            bmesh.ops.delete(bm, geom=to_del_exact, context="FACES")

        c_end = (cols[-1] + 1) % n_torso
        loop = [
            torso_verts[r_top][c_end],
            torso_verts[r_top][cols[3]],
            torso_verts[r_top][cols[2]],
            torso_verts[r_top][cols[1]],
            torso_verts[r_top][cols[0]],
            torso_verts[r_bot + 1][cols[0]],
            torso_verts[r_bot][cols[0]],
            torso_verts[r_bot][cols[1]],
            torso_verts[r_bot][cols[2]],
            torso_verts[r_bot][cols[3]],
            torso_verts[r_bot][c_end],
            torso_verts[r_bot + 1][c_end],
        ]
        return loop

    left_shoulder_loop = open_shoulder_socket([18, 19, 0, 1])
    right_shoulder_loop = open_shoulder_socket([8, 9, 10, 11])

    # Arms (12 radial segments along X, 3-loop rings at elbow ~0.44 and wrist ~0.68)
    arm_x_levels = [0.22, 0.27, 0.34, 0.41, 0.44, 0.47, 0.54, 0.61, 0.66, 0.69, 0.75, 0.82]
    n_limb = 12
    for sign, bvh_arm, sh_loop in [
        (1.0, bvh_arm_l, left_shoulder_loop),
        (-1.0, bvh_arm_r, right_shoulder_loop),
    ]:
        # Compute center and angular order of the 12-vertex shoulder socket so arm rings align with 0 twist
        sh_center = sum((v.co for v in sh_loop), Vector((0, 0, 0))) / len(sh_loop)
        sh_angles = [math.atan2(v.co.z - sh_center.z, v.co.y - sh_center.y) for v in sh_loop]

        arm_rings = []
        for ax in arm_x_levels:
            x = sign * ax
            z_c = 1.385 - (ax - 0.16) * 0.075
            y_c = 0.045 - max(0.0, ax - 0.55) * 0.12
            origin = Vector((x, y_c, z_c))
            pts = []
            for ang in sh_angles:
                d = Vector((0.0, math.cos(ang), math.sin(ang)))
                pts.append(ray_ring_point(bvh_arm, origin, d, 0.045))
            arm_rings.append(pts)
        arm_verts = add_quad_tube(bm, arm_rings, cap_start=False, cap_end=True)

        # Bridge shoulder socket loop directly to first arm ring
        first_arm_ring = arm_verts[0]
        for i in range(n_limb):
            j = (i + 1) % n_limb
            try:
                bm.faces.new((sh_loop[i], sh_loop[j], first_arm_ring[j], first_arm_ring[i]))
            except ValueError:
                pass

    bpy.data.objects.remove(src_obj, do_unlink=True)

    new_mesh = bpy.data.meshes.new("HumanMath")
    bm.to_mesh(new_mesh)
    bm.free()

    math_obj = bpy.data.objects.new("HumanMath", new_mesh)
    bpy.context.scene.collection.objects.link(math_obj)
    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    bpy.context.view_layer.objects.active = math_obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    human_img = make_palette_image()
    mat = bpy.data.materials.new(name="HumanMathPalette")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.84
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = human_img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    new_mesh.materials.append(mat)
    uv_layer = new_mesh.uv_layers.new(name="UVMap").data
    for poly in new_mesh.polygons:
        poly.use_smooth = True
        c = poly.center
        ax = abs(c.x)
        sw = 3 if (0.78 < c.z < 1.05 and ax < 0.24) else 0
        u, v = swatch_uv(sw)
        for li in poly.loop_indices:
            uv_layer[li].uv = (u, v)

    print(f"Math raycast bifurcated result: {len(new_mesh.vertices)} verts, {len(new_mesh.polygons)} polys")

    # Rig to 21-bone Skeleton (T-pose -> A-pose)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    arm_bones = ["LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"]
    orig_dirs = {}
    for bname in arm_bones:
        pb = arm_obj.pose.bones.get(bname)
        if pb:
            mat_w = arm_obj.matrix_world @ pb.matrix
            orig_dirs[bname] = (mat_w.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()

    align_pose_bone_world_dir(arm_obj, "LeftUpperArm", Vector((1.0, 0.0, 0.0)))
    align_pose_bone_world_dir(arm_obj, "LeftLowerArm", Vector((1.0, 0.0, 0.0)))
    align_pose_bone_world_dir(arm_obj, "LeftHand", Vector((1.0, 0.0, 0.0)))
    align_pose_bone_world_dir(arm_obj, "RightUpperArm", Vector((-1.0, 0.0, 0.0)))
    align_pose_bone_world_dir(arm_obj, "RightLowerArm", Vector((-1.0, 0.0, 0.0)))
    align_pose_bone_world_dir(arm_obj, "RightHand", Vector((-1.0, 0.0, 0.0)))
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Enforce strict L/R leg weight isolation so left thigh never pulls right thigh
    left_leg_vgs = [math_obj.vertex_groups.get(n) for n in ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"]]
    right_leg_vgs = [math_obj.vertex_groups.get(n) for n in ["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]]
    for v in new_mesh.vertices:
        if v.co.z < 0.90:
            if v.co.x < -0.005:
                for vg in left_leg_vgs:
                    if vg:
                        vg.remove([v.index])
            elif v.co.x > 0.005:
                for vg in right_leg_vgs:
                    if vg:
                        vg.remove([v.index])

    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    bpy.context.view_layer.objects.active = math_obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.35, repeat=2)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)

    # Pose back to A-pose and bake
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for bname in arm_bones:
        if bname in orig_dirs:
            align_pose_bone_world_dir(arm_obj, bname, orig_dirs[bname])
    bpy.ops.object.mode_set(mode="OBJECT")

    bpy.ops.object.select_all(action="DESELECT")
    math_obj.select_set(True)
    bpy.context.view_layer.objects.active = math_obj
    for mod in list(math_obj.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    mod = math_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    print(f"Exported mathematical bifurcated human base to: {out_glb}")


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python make_human_math_raycast.py -- <ref.glb> <target.glb> <out.glb>")
    args = argv[argv.index("--") + 1 :]
    build_math_human(args[0], args[1], args[2])
