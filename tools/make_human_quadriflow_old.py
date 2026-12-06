import sys
import bpy
import bmesh
from mathutils import Vector


def make_palette_image():
    img = bpy.data.images.new("human_quad_palette", width=8, height=2, alpha=False)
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


def build_quadriflow_human(ref_glb, target_glb, out_glb, target_faces=3200):
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Import reference Skeleton (keep only Armature)
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm_obj is None:
        raise RuntimeError(f"No armature found in reference: {ref_glb}")
    ref_body = bpy.data.objects.get("Body") or next((o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"), None)
    ref_min, ref_max = get_meshes_bbox([ref_body])
    ref_height = ref_max.z - ref_min.z
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # 2. Import original low-poly T-pose zombie
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=target_glb)
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    target_meshes = [o for o in new_objs if o.type == "MESH"]
    mesh_obj = target_meshes[0]

    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new_objs:
        if o != mesh_obj and o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)

    # Center at X=0, Y=0, Z_min=0
    t_min, t_max = get_meshes_bbox([mesh_obj])
    t_height = t_max.z - t_min.z
    cx = (t_min.x + t_max.x) * 0.5
    cy = (t_min.y + t_max.y) * 0.5
    mesh_obj.location = Vector((-cx, -cy, -t_min.z))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh_obj.name = "HumanQuad"

    # Weld duplicate vertices
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0001)

    # Symmetrize healthier side (-X is right side of body without chest wound)
    # Check wound count by side using original image
    bpy.ops.object.mode_set(mode="OBJECT")
    sym_dir = "NEGATIVE_X"
    orig_mat = mesh_obj.data.materials[0] if mesh_obj.data.materials else None
    if orig_mat and orig_mat.node_tree:
        img = next((n.image for n in orig_mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
        if img:
            w, h = img.size[0], img.size[1]
            px = list(img.pixels)
            uv_layer = mesh_obj.data.uv_layers.active.data
            neg_wounds = 0
            pos_wounds = 0
            for poly in mesh_obj.data.polygons:
                us = [uv_layer[li].uv.x for li in poly.loop_indices]
                vs = [uv_layer[li].uv.y for li in poly.loop_indices]
                cu, cv = sum(us) / len(us), sum(vs) / len(vs)
                x = max(0, min(w - 1, int((cu % 1.0) * w)))
                y = max(0, min(h - 1, int((cv % 1.0) * h)))
                idx = (y * w + x) * 4
                if px[idx] > px[idx + 1] + 0.10:
                    if poly.center.x < 0:
                        neg_wounds += 1
                    else:
                        pos_wounds += 1
            sym_dir = "NEGATIVE_X" if neg_wounds <= pos_wounds else "POSITIVE_X"
            print(f"Wound count neg_x={neg_wounds}, pos_x={pos_wounds} -> symmetrize from {sym_dir}")

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.symmetrize(direction=sym_dir)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Enforce medial thigh gap below crotch (Z < 0.84) so Voxel Remesh never fuses the legs together
    for v in mesh_obj.data.vertices:
        if v.co.z < 0.84:
            if 0.0 <= v.co.x < 0.024:
                v.co.x = 0.024
            elif -0.024 < v.co.x < 0.0:
                v.co.x = -0.024

    # 3. Make watertight manifold via fine Voxel Remesh (8mm keeps thigh gap open), then QuadriFlow Remesh
    vox = mesh_obj.modifiers.new(name="VoxelClean", type="REMESH")
    vox.mode = "VOXEL"
    vox.voxel_size = 0.008
    vox.use_smooth_shade = False
    bpy.ops.object.modifier_apply(modifier=vox.name)

    # Light smooth to remove voxel staircase before QuadriFlow
    sm = mesh_obj.modifiers.new(name="PreSmooth", type="SMOOTH")
    sm.factor = 0.45
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier=sm.name)

    bpy.ops.object.quadriflow_remesh(
        use_mesh_symmetry=True,
        use_preserve_sharp=False,
        use_preserve_boundary=False,
        smooth_normals=False,
        mode="FACES",
        target_faces=target_faces,
    )
    print(f"QuadriFlow result: {len(mesh_obj.data.vertices)} verts, {len(mesh_obj.data.polygons)} polys")

    # 4. Assign clean Human Palette material and UVs
    human_img = make_palette_image()
    mat = bpy.data.materials.new(name="HumanQuadPalette")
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

    mesh = mesh_obj.data
    mesh.materials.clear()
    mesh.materials.append(mat)
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data

    for poly in mesh.polygons:
        poly.use_smooth = True
        c = poly.center
        ax = abs(c.x)
        # Keep face clean skin (no blocky eye rectangles); only tactical shorts on lower hip
        if 0.85 < c.z < 1.07 and ax < 0.24:
            sw = 3  # Tactical shorts
        else:
            sw = 0  # Clean human skin
        u, v = swatch_uv(sw)
        for li in poly.loop_indices:
            uv_layer[li].uv = (u, v)

    # 5. Scale reference Skeleton and rig T-pose -> A-pose
    ratio = t_height / ref_height if ref_height > 0.001 else 1.0
    if abs(ratio - 1.0) > 0.002:
        arm_obj.scale = (ratio, ratio, ratio)
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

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
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # Enforce strict L/R leg weight isolation so thighs never pull each other
    left_leg_vgs = [mesh_obj.vertex_groups.get(n) for n in ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"]]
    right_leg_vgs = [mesh_obj.vertex_groups.get(n) for n in ["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]]
    for v in mesh_obj.data.vertices:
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
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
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
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    for mod in list(mesh_obj.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    print(f"Exported QuadriFlow human base to: {out_glb}")


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python make_human_quadriflow.py -- <ref.glb> <target.glb> <out.glb> [target_faces]")
    args = argv[argv.index("--") + 1 :]
    faces = int(args[3]) if len(args) >= 4 else 3200
    build_quadriflow_human(args[0], args[1], args[2], faces)
