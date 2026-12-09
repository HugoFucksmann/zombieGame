class_name BaseWallMeshBuilder
extends RefCounted

## Geometría física y visual de muros: `WallBody`, `HalfWallBody` y `HighWallBody` con plataforma trasera de andamio.


static func build_wall(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var body := StaticBody3D.new()
	body.name = "WallBody"
	BaseMeshAssets.tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var core_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.46, 0.43, 0.38, 1.0))
	var trim_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.55, 0.55)

	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs - 0.04, h - 0.06, thickness - 0.04))
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, body_mesh, core_mat)
	owner_node.add_child(body_mesh)

	var cap_mesh := MeshInstance3D.new()
	cap_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.08, thickness + 0.04))
	cap_mesh.position = Vector3(0.0, h - 0.04, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, cap_mesh, trim_mat)
	owner_node.add_child(cap_mesh)

	var post_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.16, h, thickness + 0.04))
	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = post_bm
		post.position = Vector3(sx * (cs * 0.5 - 0.08), h * 0.5, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, post, trim_mat)
		owner_node.add_child(post)


static func build_half_wall(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var body := StaticBody3D.new()
	body.name = "HalfWallBody"
	BaseMeshAssets.tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, false, true)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var wood_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.52, 0.42, 0.30, 1.0))
	var brace_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.30, 0.33, 0.36, 1.0), 0.50, 0.56)

	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs - 0.06, h - 0.06, thickness - 0.04))
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, body_mesh, wood_mat)
	owner_node.add_child(body_mesh)

	var rail_mesh := MeshInstance3D.new()
	rail_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.07, thickness + 0.04))
	rail_mesh.position = Vector3(0.0, h - 0.035, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, rail_mesh, brace_mat)
	owner_node.add_child(rail_mesh)


static func build_high_wall(
	owner_node: Node3D,
	structure_id: StringName,
	piece_data: BasePieceData,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var deck_y: float = piece_data.scaffold_deck_y if piece_data != null else 2.75
	var body := StaticBody3D.new()
	body.name = "HighWallBody"
	BaseMeshAssets.tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var stone_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.35, 0.37, 0.40, 1.0), 0.45, 0.62)
	var wood_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.48, 0.39, 0.28, 1.0))
	var trim_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.24, 0.27, 0.30, 1.0), 0.72, 0.46)

	var wall_mesh := MeshInstance3D.new()
	wall_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs - 0.02, h - 0.06, thickness - 0.02))
	wall_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, wall_mesh, stone_mat)
	owner_node.add_child(wall_mesh)

	var parapet := MeshInstance3D.new()
	parapet.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.12, thickness + 0.08))
	parapet.position = Vector3(0.0, h - 0.06, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, parapet, trim_mat)
	owner_node.add_child(parapet)

	var post_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.18, h, thickness + 0.08))
	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = post_bm
		post.position = Vector3(sx * (cs * 0.5 - 0.09), h * 0.5, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, post, trim_mat)
		owner_node.add_child(post)

	# Plataforma trasera de andamio (transitable y conectable lateralmente)
	var scaffold_body := StaticBody3D.new()
	scaffold_body.name = "ScaffoldBody"
	scaffold_body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	scaffold_body.collision_mask = 0
	scaffold_body.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	owner_node.add_child(scaffold_body)

	var deck_col := CollisionShape3D.new()
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(cs, 0.14, 1.32)
	deck_col.shape = deck_box
	deck_col.position = Vector3(0.0, deck_y - 0.07, 0.85)
	scaffold_body.add_child(deck_col)

	var deck_mesh := MeshInstance3D.new()
	deck_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.14, 1.30))
	deck_mesh.position = Vector3(0.0, deck_y - 0.07, 0.85)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, deck_mesh, wood_mat)
	owner_node.add_child(deck_mesh)

	# Guardapies trasero para evitar caídas accidentales manteniendo abiertos -X/+X
	var curb_mesh := MeshInstance3D.new()
	curb_mesh.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs, 0.12, 0.08))
	curb_mesh.position = Vector3(0.0, deck_y + 0.06, 1.46)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, curb_mesh, trim_mat)
	owner_node.add_child(curb_mesh)

	# Puntales diagonales y escalera visual trasera
	var strut_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.10, 1.25, 0.10))
	for sx: float in [-0.72, 0.72]:
		var strut := MeshInstance3D.new()
		strut.mesh = strut_bm
		strut.position = Vector3(sx, deck_y - 0.52, 0.65)
		strut.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, strut, trim_mat)
		owner_node.add_child(strut)

	var rail_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.06, deck_y, 0.06))
	for sx: float in [-0.24, 0.24]:
		var rail := MeshInstance3D.new()
		rail.mesh = rail_bm
		rail.position = Vector3(sx, deck_y * 0.5, 1.49)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, rail, trim_mat)
		owner_node.add_child(rail)
	var rung_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(0.46, 0.045, 0.045))
	for ri: int in range(6):
		var rung := MeshInstance3D.new()
		rung.mesh = rung_bm
		rung.position = Vector3(0.0, 0.38 + float(ri) * ((deck_y - 0.55) / 5.0), 1.49)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, rung, wood_mat)
		owner_node.add_child(rung)

	var prompt_lbl: Label3D = BaseMeshAssets.create_prompt_label("[E] Subir al andamio", Vector3(0.0, 2.05, 1.15))
	owner_node.add_child(prompt_lbl)
	ctx["prompt_label"] = prompt_lbl
