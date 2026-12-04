import sys
import bpy
from mathutils import Vector


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_meshes_bbox(meshes):
    min_v = Vector((float("inf"), float("inf"), float("inf")))
    max_v = Vector((float("-inf"), float("-inf"), float("-inf")))
    for obj in meshes:
        for corner in obj.bound_box:
            world_c = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, world_c.x)
            min_v.y = min(min_v.y, world_c.y)
            min_v.z = min(min_v.z, world_c.z)
            max_v.x = max(max_v.x, world_c.x)
            max_v.y = max(max_v.y, world_c.y)
            max_v.z = max(max_v.z, world_c.z)
    return min_v, max_v


def rig_character(ref_glb, target_glb, out_glb):
    clear_scene()

    # 1. Import reference rigged character (keep Armature + Body mesh for weight transfer)
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    ref_armature = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if ref_armature is None:
        raise RuntimeError(f"No armature found in reference: {ref_glb}")

    ref_body = bpy.data.objects.get("Body")
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o != ref_body:
            bpy.data.objects.remove(o, do_unlink=True)
    if ref_body is None:
        raise RuntimeError("Reference Body mesh not found")

    ref_min, ref_max = get_meshes_bbox([ref_body])
    ref_height = ref_max.z - ref_min.z

    # 2. Import target character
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

    # 3. Center target at X=0, Y=0, feet at Z=0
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

    # Merge split/duplicate vertices and decimate dense sculpt meshes to ~22-27k verts for clean joint bending
    for m in target_meshes:
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0001)
        bpy.ops.object.mode_set(mode="OBJECT")
        if len(m.data.vertices) > 35000:
            dec = m.modifiers.new(name="DecimateClean", type="DECIMATE")
            dec.decimate_type = "COLLAPSE"
            dec.ratio = 0.18
            bpy.ops.object.modifier_apply(modifier=dec.name)
            print(f"Decimated {m.name} to {len(m.data.vertices)} vertices")

    # Scale reference armature + body to match target height so bones fit proportions
    ratio = t_height / ref_height if ref_height > 0.001 else 1.0
    if abs(ratio - 1.0) > 0.005:
        ref_armature.scale = (ratio, ratio, ratio)
        bpy.ops.object.select_all(action="DESELECT")
        ref_armature.select_set(True)
        ref_body.select_set(True)
        bpy.context.view_layer.objects.active = ref_armature
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # 4. Parent target meshes to armature with empty bone groups, then transfer weights from ref_body
    bpy.ops.object.select_all(action="DESELECT")
    for m in target_meshes:
        m.select_set(True)
    ref_armature.select_set(True)
    bpy.context.view_layer.objects.active = ref_armature
    bpy.ops.object.parent_set(type="ARMATURE_NAME")

    for m in target_meshes:
        mod = m.modifiers.new(name="WeightTransfer", type="DATA_TRANSFER")
        mod.object = ref_body
        mod.use_vert_data = True
        mod.data_types_verts = {"VGROUP_WEIGHTS"}
        mod.vert_mapping = "POLYINTERP_NEAREST"
        bpy.ops.object.select_all(action="DESELECT")
        m.select_set(True)
        bpy.context.view_layer.objects.active = m
        bpy.ops.object.datalayout_transfer(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=6)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.vertex_group_normalize_all(lock_active=False)

        weighted = sum(1 for v in m.data.vertices if len(v.groups) > 0)
        print(f"Mesh {m.name}: {weighted}/{len(m.data.vertices)} vertices weighted")

    # 5. Remove reference Body mesh before export
    bpy.data.objects.remove(ref_body, do_unlink=True)

    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=False,
        export_apply=False,
    )
    print(f"Exported rigged character to: {out_glb}")


if __name__ == "__main__":
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Usage: blender --background --python rig_character_from_ref.py -- <ref.glb> <target.glb> <out.glb>")
    args = argv[argv.index("--") + 1 :]
    if len(args) != 3:
        raise SystemExit("Expected 3 arguments: <ref.glb> <target.glb> <out.glb>")
    rig_character(args[0], args[1], args[2])
