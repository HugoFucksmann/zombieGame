import sys
import bpy
from mathutils import Vector, Quaternion


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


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
    # In Blender pose bone space, +Y is along the bone (head -> tail)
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


def rig_lowpoly_tpose(ref_glb, target_glb, out_glb, test_render_png=None):
    clear_scene()

    # 1. Import reference rigged character (keep only Skeleton)
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm_obj is None:
        raise RuntimeError(f"No armature found in reference: {ref_glb}")

    ref_body = bpy.data.objects.get("Body") or next((o for o in bpy.data.objects if o.type == "MESH" and o.name != "Icosphere"), None)
    if ref_body is None:
        raise RuntimeError("Reference body mesh not found")
    ref_min, ref_max = get_meshes_bbox([ref_body])
    ref_height = ref_max.z - ref_min.z

    for o in list(bpy.data.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    # 2. Import target low-poly T-pose mesh
    before_objs = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=target_glb)
    new_objs = [o for o in bpy.data.objects if o not in before_objs]
    target_meshes = [o for o in new_objs if o.type == "MESH"]
    if not target_meshes:
        raise RuntimeError(f"No meshes found in target: {target_glb}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in target_meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = target_meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    for o in new_objs:
        if o.type != "MESH" and o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)

    # Center target at X=0, Y=0, feet at Z=0
    t_min, t_max = get_meshes_bbox(target_meshes)
    t_height = t_max.z - t_min.z
    center_x = (t_min.x + t_max.x) * 0.5
    center_y = (t_min.y + t_max.y) * 0.5

    for m in target_meshes:
        m.location.x -= center_x
        m.location.y -= center_y
        m.location.z -= t_min.z

    bpy.ops.object.select_all(action="DESELECT")
    for m in target_meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = target_meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # 3. Weld split vertices so joints never crack, while preserving flat shading
    for m in target_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0001)
        bpy.ops.object.mode_set(mode="OBJECT")
        for poly in m.data.polygons:
            poly.use_smooth = False
        print(f"Welded {m.name}: {len(m.data.vertices)} verts, {len(m.data.polygons)} polys (flat shaded)")

    # Scale reference armature to match target height
    ratio = t_height / ref_height if ref_height > 0.001 else 1.0
    if abs(ratio - 1.0) > 0.002:
        arm_obj.scale = (ratio, ratio, ratio)
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # 4. Record original A-pose bone directions, then pose Skeleton into T-pose and apply as temporary Rest Pose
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

    # 5. Bind target meshes to T-pose Skeleton using Automatic Weights
    bpy.ops.object.select_all(action="DESELECT")
    for m in target_meshes:
        m.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    for m in target_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.35, repeat=2)
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)

        unweighted = sum(1 for v in m.data.vertices if len(v.groups) == 0)
        print(f"Mesh {m.name}: {len(m.data.vertices) - unweighted}/{len(m.data.vertices)} weighted (unweighted={unweighted})")

    # 6. Pose Skeleton back to original A-pose so the mesh bends into A-pose, bake mesh & rest pose, and re-bind
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for bname in arm_bones:
        if bname in orig_dirs:
            align_pose_bone_world_dir(arm_obj, bname, orig_dirs[bname])
    bpy.ops.object.mode_set(mode="OBJECT")

    for m in target_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        for mod in list(m.modifiers):
            if mod.type == "ARMATURE":
                bpy.ops.object.modifier_apply(modifier=mod.name)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    for m in target_meshes:
        mod = m.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj

    # 7. Export GLB in clean A-pose matching Godot animations
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    print(f"Exported rigged low-poly character to: {out_glb}")

    # Optional test pose render to verify joint bending with zero cracks
    if test_render_png:
        bpy.ops.object.select_all(action="DESELECT")
        arm_obj.select_set(True)
        bpy.context.view_layer.objects.active = arm_obj
        bpy.ops.object.mode_set(mode="POSE")
        align_pose_bone_world_dir(arm_obj, "LeftUpperArm", Vector((0.15, -0.98, 0.08)))
        align_pose_bone_world_dir(arm_obj, "LeftLowerArm", Vector((0.05, -0.95, 0.25)))
        align_pose_bone_world_dir(arm_obj, "RightUpperArm", Vector((-0.15, -0.98, 0.05)))
        align_pose_bone_world_dir(arm_obj, "RightLowerArm", Vector((-0.05, -0.95, 0.22)))
        align_pose_bone_world_dir(arm_obj, "LeftUpperLeg", Vector((0.05, -0.38, -0.92)))
        align_pose_bone_world_dir(arm_obj, "LeftLowerLeg", Vector((0.05, 0.32, -0.95)))
        bpy.ops.object.mode_set(mode="OBJECT")

        scene = bpy.context.scene
        scene.render.engine = "BLENDER_WORKBENCH"
        scene.display.shading.light = "STUDIO"
        scene.display.shading.color_type = "TEXTURE"
        scene.render.resolution_x = 900
        scene.render.resolution_y = 700
        scene.render.image_settings.file_format = "PNG"
        scene.render.filepath = test_render_png
        if scene.world is None:
            scene.world = bpy.data.worlds.new("World")
        scene.world.color = (0.08, 0.09, 0.11)
        cam_data = bpy.data.cameras.new("Cam")
        cam_obj = bpy.data.objects.new("Cam", cam_data)
        scene.collection.objects.link(cam_obj)
        scene.camera = cam_obj
        center = Vector((0.0, 0.0, 0.9))
        cam_pos = Vector((1.6, -2.4, 1.35))
        cam_obj.location = cam_pos
        cam_obj.rotation_euler = (center - cam_pos).normalized().to_track_quat("-Z", "Y").to_euler()
        bpy.ops.render.render(write_still=True)
        print("TEST_RENDER_SAVED:", test_render_png)


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python rig_lowpoly_tpose_from_ref.py -- <ref.glb> <target.glb> <out.glb> [test_render.png]")
    args = argv[argv.index("--") + 1 :]
    if len(args) < 3:
        raise SystemExit("Expected at least 3 arguments: <ref.glb> <target.glb> <out.glb> [test_render.png]")
    test_png = args[3] if len(args) >= 4 else None
    rig_lowpoly_tpose(args[0], args[1], args[2], test_png)
