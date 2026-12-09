class_name BaseOpeningMeshBuilder
extends RefCounted

## Geometría física y visual de cercos y accesos: `FenceBody` (transparente a balas) y puerta abatible con marco.


static func build_fence(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = 0.28
	var body := StaticBody3D.new()
	body.name = "FenceBody"
	BaseMeshAssets.tag_structure_body(
		body,
		structure_id,
		EntityTags.OBSTACLE_KIND_FENCE,
		EntityTags.LAYER_BALLISTIC_TRANSPARENT,
		true,
		false
	)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var metal_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.42, 0.46, 0.50, 1.0), 0.78, 0.42)
	var curb_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.32, 0.30, 0.28, 1.0))

	var curb := MeshInstance3D.new()
	curb.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.14, thickness))
	curb.position = Vector3(0.0, 0.07, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, curb, curb_mat)
	owner_node.add_child(curb)

	var top_rail := MeshInstance3D.new()
	top_rail.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.09, thickness * 0.75))
	top_rail.position = Vector3(0.0, h - 0.045, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, top_rail, metal_mat)
	owner_node.add_child(top_rail)

	var mid_rail := MeshInstance3D.new()
	mid_rail.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.06, thickness * 0.55))
	mid_rail.position = Vector3(0.0, h * 0.5, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, mid_rail, metal_mat)
	owner_node.add_child(mid_rail)

	var post_x: float = cs * 0.5 - 0.06
	var post_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.12, h, thickness * 0.85))
	for sx: float in [-1.0, 1.0]:
		var side_post := MeshInstance3D.new()
		side_post.mesh = post_bm
		side_post.position = Vector3(sx * post_x, h * 0.5, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, side_post, metal_mat)
		owner_node.add_child(side_post)

	var bar_count: int = 5
	var inner_span: float = cs - 0.34
	var bar_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.055, h - 0.22, 0.055))
	for bi: int in bar_count:
		var t: float = float(bi) / float(bar_count - 1) if bar_count > 1 else 0.5
		var bx: float = lerpf(-inner_span * 0.5, inner_span * 0.5, t)
		var bar := MeshInstance3D.new()
		bar.mesh = bar_bm
		bar.position = Vector3(bx, h * 0.5 + 0.02, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, bar, metal_mat)
		owner_node.add_child(bar)


static func build_door(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var frame_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.60, 0.50)
	var leaf_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.56, 0.44, 0.30, 1.0))

	var frame_body := StaticBody3D.new()
	frame_body.name = "DoorFrameBody"
	frame_body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	frame_body.collision_mask = 0
	frame_body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
	frame_body.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	owner_node.add_child(frame_body)

	var pillar_w: float = 0.20
	var pillar_d: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var half_x: float = cs * 0.5 - pillar_w * 0.5
	var pillar_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(pillar_w, h, pillar_d))
	for side: float in [-1.0, 1.0]:
		var p_col := CollisionShape3D.new()
		var p_box := BoxShape3D.new()
		p_box.size = Vector3(pillar_w, h, pillar_d)
		p_col.shape = p_box
		p_col.position = Vector3(side * half_x, h * 0.5, 0.0)
		frame_body.add_child(p_col)

		var p_mesh := MeshInstance3D.new()
		p_mesh.mesh = pillar_bm
		p_mesh.position = Vector3(side * half_x, h * 0.5, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, p_mesh, frame_mat)
		owner_node.add_child(p_mesh)

	var lintel_mesh := MeshInstance3D.new()
	lintel_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.14, pillar_d))
	lintel_mesh.position = Vector3(0.0, h - 0.07, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, lintel_mesh, frame_mat)
	owner_node.add_child(lintel_mesh)

	var opening_w: float = cs - pillar_w * 2.0 - 0.04
	var door_pivot := Node3D.new()
	door_pivot.name = "DoorHinge"
	door_pivot.position = Vector3(-opening_w * 0.5, 0.0, 0.0)
	owner_node.add_child(door_pivot)
	ctx["door_pivot"] = door_pivot

	var door_leaf_body := StaticBody3D.new()
	door_leaf_body.name = "DoorLeafBody"
	BaseMeshAssets.tag_structure_body(door_leaf_body, structure_id, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, true, false)
	door_pivot.add_child(door_leaf_body)
	ctx["door_leaf_body"] = door_leaf_body

	var door_leaf_col := CollisionShape3D.new()
	var leaf_box := BoxShape3D.new()
	leaf_box.size = Vector3(opening_w, h - 0.16, 0.16)
	door_leaf_col.shape = leaf_box
	door_leaf_col.position = Vector3(opening_w * 0.5, (h - 0.16) * 0.5, 0.0)
	door_leaf_body.add_child(door_leaf_col)
	ctx["door_leaf_col"] = door_leaf_col

	var leaf_mesh := MeshInstance3D.new()
	leaf_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(opening_w, h - 0.16, 0.14))
	leaf_mesh.position = Vector3(opening_w * 0.5, (h - 0.16) * 0.5, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, leaf_mesh, leaf_mat)
	door_pivot.add_child(leaf_mesh)

	var prompt_lbl: Label3D = BaseMeshAssets.create_prompt_label("[E] Abrir puerta", Vector3(0.0, h + 0.38, 0.0))
	owner_node.add_child(prompt_lbl)
	ctx["prompt_label"] = prompt_lbl
