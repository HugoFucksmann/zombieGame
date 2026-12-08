class_name BaseStructureMeshFactory
extends RefCounted

## Fábrica estática de geometría y materiales compartidos para `BaseStructure3D`.
## Mantiene cachés de `BoxMesh`, `CylinderMesh` y `StandardMaterial3D`, y construye los
## nodos físicos/visuales de cada tipo de estructura conservando nombres y jerarquía exactos.

static var _shared_box_meshes: Dictionary = {} # Vector3i -> BoxMesh
static var _shared_cyl_meshes: Dictionary = {} # Vector4i -> CylinderMesh
static var _shared_materials: Dictionary = {} # String -> StandardMaterial3D


static func build_geometry(
	owner_node: Node3D,
	structure_id: StringName,
	piece_data: BasePieceData,
	config_data: BaseConfigData,
	pit_exhausted: bool
) -> Dictionary:
	var ctx: Dictionary = {
		"door_pivot": null,
		"door_leaf_body": null,
		"door_leaf_col": null,
		"pit_exhausted_mesh": null,
		"fire_flames": [] as Array[MeshInstance3D],
		"prompt_label": null,
		"tint_entries": [] as Array[Dictionary],
	}
	if owner_node == null or piece_data == null:
		return ctx

	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var lh: float = config_data.level_height_m if config_data != null else 2.0
	var h: float = piece_data.height_m if piece_data.height_m > 0.0 else lh

	if piece_data.is_chest:
		return ctx
	if piece_data.is_door:
		_build_door(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_fence:
		_build_fence(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_half_wall:
		_build_half_wall(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_pit:
		_build_pit(owner_node, cs, pit_exhausted, ctx)
	elif piece_data.is_fire_trap:
		_build_fire_trap(owner_node, structure_id, piece_data, cs, ctx)
	elif piece_data.is_trap:
		_build_spikes(owner_node, cs, ctx)
	elif piece_data.scaffold_enabled or h >= 3.2:
		_build_high_wall(owner_node, structure_id, piece_data, cs, h, ctx)
	else:
		_build_wall(owner_node, structure_id, cs, h, ctx)

	return ctx


static func tag_structure_body(
	body: StaticBody3D,
	structure_id: StringName,
	obstacle_kind: StringName = EntityTags.OBSTACLE_KIND_WALL,
	p_collision_layer: int = EntityTags.LAYER_WORLD_SOLID,
	is_high_obstacle: bool = true,
	is_climbable: bool = false
) -> void:
	body.collision_layer = p_collision_layer
	body.collision_mask = 0
	body.add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	if is_high_obstacle:
		body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
	if is_climbable:
		body.add_to_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
	body.set_meta(EntityTags.META_ENTITY_ID, structure_id)
	body.set_meta(EntityTags.META_OBSTACLE_KIND, obstacle_kind)


static func _assign_tinted_mesh_material(
	ctx: Dictionary,
	mesh_inst: MeshInstance3D,
	shared_mat: StandardMaterial3D
) -> void:
	mesh_inst.material_override = shared_mat
	var tint_entries: Array[Dictionary] = ctx["tint_entries"] as Array[Dictionary]
	tint_entries.append({
		"mesh": mesh_inst,
		"shared_mat": shared_mat,
		"unique_mat": null,
		"base_color": shared_mat.albedo_color,
	})


static func _get_box_mesh(size: Vector3) -> BoxMesh:
	var key := Vector3i(roundi(size.x * 1000.0), roundi(size.y * 1000.0), roundi(size.z * 1000.0))
	if _shared_box_meshes.has(key):
		return _shared_box_meshes[key] as BoxMesh
	var bm := BoxMesh.new()
	bm.size = size
	_shared_box_meshes[key] = bm
	return bm


static func _get_cylinder_mesh(top_r: float, bot_r: float, height: float, segs: int) -> CylinderMesh:
	var key := Vector4i(roundi(top_r * 1000.0), roundi(bot_r * 1000.0), roundi(height * 1000.0), segs)
	if _shared_cyl_meshes.has(key):
		return _shared_cyl_meshes[key] as CylinderMesh
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	_shared_cyl_meshes[key] = cm
	return cm


static func _make_wood_mat(tint: Color) -> StandardMaterial3D:
	var key: String = "wood|%d" % tint.to_rgba32()
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	m.albedo_color = tint
	m.roughness = 0.88
	_shared_materials[key] = m
	return m


static func _make_metal_mat(tint: Color, metallic: float = 0.65, roughness: float = 0.48) -> StandardMaterial3D:
	var key: String = "metal|%d|%d|%d" % [tint.to_rgba32(), roundi(metallic * 100.0), roundi(roughness * 100.0)]
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	m.albedo_color = tint
	m.metallic = metallic
	m.roughness = roughness
	_shared_materials[key] = m
	return m


static func _get_pit_void_mat() -> StandardMaterial3D:
	if _shared_materials.has("pit_void"):
		return _shared_materials["pit_void"] as StandardMaterial3D
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.03, 0.03, 0.035, 1.0)
	void_mat.roughness = 1.0
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_materials["pit_void"] = void_mat
	return void_mat


static func _get_fire_ember_mat() -> StandardMaterial3D:
	if _shared_materials.has("fire_ember"):
		return _shared_materials["fire_ember"] as StandardMaterial3D
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.95, 0.34, 0.08, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.08, 1.0)
	ember_mat.emission_energy_multiplier = 2.0
	_shared_materials["fire_ember"] = ember_mat
	return ember_mat


static func _get_fire_flame_mat() -> StandardMaterial3D:
	if _shared_materials.has("fire_flame"):
		return _shared_materials["fire_flame"] as StandardMaterial3D
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.56, 0.12, 0.78)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.48, 0.10, 1.0)
	flame_mat.emission_energy_multiplier = 2.4
	_shared_materials["fire_flame"] = flame_mat
	return flame_mat


static func _create_prompt_label(text: String, pos: Vector3) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.outline_size = 8
	lbl.modulate = Color(0.94, 0.86, 0.58, 1.0)
	lbl.visible = false
	return lbl


static func _build_wall(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var body := StaticBody3D.new()
	body.name = "WallBody"
	tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var core_mat: StandardMaterial3D = _make_wood_mat(Color(0.46, 0.43, 0.38, 1.0))
	var trim_mat: StandardMaterial3D = _make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.55, 0.55)

	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = _get_box_mesh(Vector3(cs - 0.04, h - 0.06, thickness - 0.04))
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	_assign_tinted_mesh_material(ctx, body_mesh, core_mat)
	owner_node.add_child(body_mesh)

	var cap_mesh := MeshInstance3D.new()
	cap_mesh.mesh = _get_box_mesh(Vector3(cs, 0.08, thickness + 0.04))
	cap_mesh.position = Vector3(0.0, h - 0.04, 0.0)
	_assign_tinted_mesh_material(ctx, cap_mesh, trim_mat)
	owner_node.add_child(cap_mesh)

	var post_bm: BoxMesh = _get_box_mesh(Vector3(0.16, h, thickness + 0.04))
	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = post_bm
		post.position = Vector3(sx * (cs * 0.5 - 0.08), h * 0.5, 0.0)
		_assign_tinted_mesh_material(ctx, post, trim_mat)
		owner_node.add_child(post)


static func _build_half_wall(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var body := StaticBody3D.new()
	body.name = "HalfWallBody"
	tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, false, true)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var wood_mat: StandardMaterial3D = _make_wood_mat(Color(0.52, 0.42, 0.30, 1.0))
	var brace_mat: StandardMaterial3D = _make_metal_mat(Color(0.30, 0.33, 0.36, 1.0), 0.50, 0.56)

	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = _get_box_mesh(Vector3(cs - 0.06, h - 0.06, thickness - 0.04))
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	_assign_tinted_mesh_material(ctx, body_mesh, wood_mat)
	owner_node.add_child(body_mesh)

	var rail_mesh := MeshInstance3D.new()
	rail_mesh.mesh = _get_box_mesh(Vector3(cs, 0.07, thickness + 0.04))
	rail_mesh.position = Vector3(0.0, h - 0.035, 0.0)
	_assign_tinted_mesh_material(ctx, rail_mesh, brace_mat)
	owner_node.add_child(rail_mesh)


static func _build_fence(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var thickness: float = 0.28
	var body := StaticBody3D.new()
	body.name = "FenceBody"
	tag_structure_body(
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

	var metal_mat: StandardMaterial3D = _make_metal_mat(Color(0.42, 0.46, 0.50, 1.0), 0.78, 0.42)
	var curb_mat: StandardMaterial3D = _make_wood_mat(Color(0.32, 0.30, 0.28, 1.0))

	var curb := MeshInstance3D.new()
	curb.mesh = _get_box_mesh(Vector3(cs, 0.14, thickness))
	curb.position = Vector3(0.0, 0.07, 0.0)
	_assign_tinted_mesh_material(ctx, curb, curb_mat)
	owner_node.add_child(curb)

	var top_rail := MeshInstance3D.new()
	top_rail.mesh = _get_box_mesh(Vector3(cs, 0.09, thickness * 0.75))
	top_rail.position = Vector3(0.0, h - 0.045, 0.0)
	_assign_tinted_mesh_material(ctx, top_rail, metal_mat)
	owner_node.add_child(top_rail)

	var mid_rail := MeshInstance3D.new()
	mid_rail.mesh = _get_box_mesh(Vector3(cs, 0.06, thickness * 0.55))
	mid_rail.position = Vector3(0.0, h * 0.5, 0.0)
	_assign_tinted_mesh_material(ctx, mid_rail, metal_mat)
	owner_node.add_child(mid_rail)

	var post_x: float = cs * 0.5 - 0.06
	var post_bm: BoxMesh = _get_box_mesh(Vector3(0.12, h, thickness * 0.85))
	for sx: float in [-1.0, 1.0]:
		var side_post := MeshInstance3D.new()
		side_post.mesh = post_bm
		side_post.position = Vector3(sx * post_x, h * 0.5, 0.0)
		_assign_tinted_mesh_material(ctx, side_post, metal_mat)
		owner_node.add_child(side_post)

	var bar_count: int = 5
	var inner_span: float = cs - 0.34
	var bar_bm: BoxMesh = _get_box_mesh(Vector3(0.055, h - 0.22, 0.055))
	for bi: int in bar_count:
		var t: float = float(bi) / float(bar_count - 1) if bar_count > 1 else 0.5
		var bx: float = lerpf(-inner_span * 0.5, inner_span * 0.5, t)
		var bar := MeshInstance3D.new()
		bar.mesh = bar_bm
		bar.position = Vector3(bx, h * 0.5 + 0.02, 0.0)
		_assign_tinted_mesh_material(ctx, bar, metal_mat)
		owner_node.add_child(bar)


static func _build_door(
	owner_node: Node3D,
	structure_id: StringName,
	cs: float,
	h: float,
	ctx: Dictionary
) -> void:
	var frame_mat: StandardMaterial3D = _make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.60, 0.50)
	var leaf_mat: StandardMaterial3D = _make_wood_mat(Color(0.56, 0.44, 0.30, 1.0))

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
	var pillar_bm: BoxMesh = _get_box_mesh(Vector3(pillar_w, h, pillar_d))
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
		_assign_tinted_mesh_material(ctx, p_mesh, frame_mat)
		owner_node.add_child(p_mesh)

	var lintel_mesh := MeshInstance3D.new()
	lintel_mesh.mesh = _get_box_mesh(Vector3(cs, 0.14, pillar_d))
	lintel_mesh.position = Vector3(0.0, h - 0.07, 0.0)
	_assign_tinted_mesh_material(ctx, lintel_mesh, frame_mat)
	owner_node.add_child(lintel_mesh)

	var opening_w: float = cs - pillar_w * 2.0 - 0.04
	var door_pivot := Node3D.new()
	door_pivot.name = "DoorHinge"
	door_pivot.position = Vector3(-opening_w * 0.5, 0.0, 0.0)
	owner_node.add_child(door_pivot)
	ctx["door_pivot"] = door_pivot

	var door_leaf_body := StaticBody3D.new()
	door_leaf_body.name = "DoorLeafBody"
	tag_structure_body(door_leaf_body, structure_id, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, true, false)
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
	leaf_mesh.mesh = _get_box_mesh(Vector3(opening_w, h - 0.16, 0.14))
	leaf_mesh.position = Vector3(opening_w * 0.5, (h - 0.16) * 0.5, 0.0)
	_assign_tinted_mesh_material(ctx, leaf_mesh, leaf_mat)
	door_pivot.add_child(leaf_mesh)

	var prompt_lbl: Label3D = _create_prompt_label("[E] Abrir puerta", Vector3(0.0, h + 0.38, 0.0))
	owner_node.add_child(prompt_lbl)
	ctx["prompt_label"] = prompt_lbl


static func _build_high_wall(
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
	tag_structure_body(body, structure_id, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	owner_node.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)

	var stone_mat: StandardMaterial3D = _make_metal_mat(Color(0.35, 0.37, 0.40, 1.0), 0.45, 0.62)
	var wood_mat: StandardMaterial3D = _make_wood_mat(Color(0.48, 0.39, 0.28, 1.0))
	var trim_mat: StandardMaterial3D = _make_metal_mat(Color(0.24, 0.27, 0.30, 1.0), 0.72, 0.46)

	var wall_mesh := MeshInstance3D.new()
	wall_mesh.mesh = _get_box_mesh(Vector3(cs - 0.02, h - 0.06, thickness - 0.02))
	wall_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	_assign_tinted_mesh_material(ctx, wall_mesh, stone_mat)
	owner_node.add_child(wall_mesh)

	var parapet := MeshInstance3D.new()
	parapet.mesh = _get_box_mesh(Vector3(cs, 0.12, thickness + 0.08))
	parapet.position = Vector3(0.0, h - 0.06, 0.0)
	_assign_tinted_mesh_material(ctx, parapet, trim_mat)
	owner_node.add_child(parapet)

	var post_bm: BoxMesh = _get_box_mesh(Vector3(0.18, h, thickness + 0.08))
	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		post.mesh = post_bm
		post.position = Vector3(sx * (cs * 0.5 - 0.09), h * 0.5, 0.0)
		_assign_tinted_mesh_material(ctx, post, trim_mat)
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
	deck_mesh.mesh = _get_box_mesh(Vector3(cs, 0.14, 1.30))
	deck_mesh.position = Vector3(0.0, deck_y - 0.07, 0.85)
	_assign_tinted_mesh_material(ctx, deck_mesh, wood_mat)
	owner_node.add_child(deck_mesh)

	# Guardapies trasero para evitar caídas accidentales manteniendo abiertos -X/+X
	var curb_mesh := MeshInstance3D.new()
	curb_mesh.mesh = _get_box_mesh(Vector3(cs, 0.12, 0.08))
	curb_mesh.position = Vector3(0.0, deck_y + 0.06, 1.46)
	_assign_tinted_mesh_material(ctx, curb_mesh, trim_mat)
	owner_node.add_child(curb_mesh)

	# Puntales diagonales y escalera visual trasera
	var strut_bm: BoxMesh = _get_box_mesh(Vector3(0.10, 1.25, 0.10))
	for sx: float in [-0.72, 0.72]:
		var strut := MeshInstance3D.new()
		strut.mesh = strut_bm
		strut.position = Vector3(sx, deck_y - 0.52, 0.65)
		strut.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		_assign_tinted_mesh_material(ctx, strut, trim_mat)
		owner_node.add_child(strut)

	var rail_bm: BoxMesh = _get_box_mesh(Vector3(0.06, deck_y, 0.06))
	for sx: float in [-0.24, 0.24]:
		var rail := MeshInstance3D.new()
		rail.mesh = rail_bm
		rail.position = Vector3(sx, deck_y * 0.5, 1.49)
		_assign_tinted_mesh_material(ctx, rail, trim_mat)
		owner_node.add_child(rail)
	var rung_bm: BoxMesh = _get_box_mesh(Vector3(0.46, 0.045, 0.045))
	for ri: int in range(6):
		var rung := MeshInstance3D.new()
		rung.mesh = rung_bm
		rung.position = Vector3(0.0, 0.38 + float(ri) * ((deck_y - 0.55) / 5.0), 1.49)
		_assign_tinted_mesh_material(ctx, rung, wood_mat)
		owner_node.add_child(rung)

	var prompt_lbl: Label3D = _create_prompt_label("[E] Subir al andamio", Vector3(0.0, 2.05, 1.15))
	owner_node.add_child(prompt_lbl)
	ctx["prompt_label"] = prompt_lbl


static func _build_pit(
	owner_node: Node3D,
	cs: float,
	pit_exhausted: bool,
	ctx: Dictionary
) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)

	var rim_mat: StandardMaterial3D = _make_wood_mat(Color(0.38, 0.30, 0.22, 1.0))
	var void_mat: StandardMaterial3D = _get_pit_void_mat()
	var inner_wall_mat: StandardMaterial3D = _make_wood_mat(Color(0.16, 0.13, 0.11, 1.0))
	var rim_w: float = 0.16
	var outer: float = cs * 0.94
	var half_span: float = outer * 0.5 - rim_w * 0.5

	var z_beam_bm: BoxMesh = _get_box_mesh(Vector3(outer, 0.09, rim_w))
	for side_z: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		beam.mesh = z_beam_bm
		beam.position = Vector3(0.0, 0.045, side_z * half_span)
		_assign_tinted_mesh_material(ctx, beam, rim_mat)
		owner_node.add_child(beam)
	var x_beam_bm: BoxMesh = _get_box_mesh(Vector3(rim_w, 0.09, outer - rim_w * 2.0))
	for side_x: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		beam.mesh = x_beam_bm
		beam.position = Vector3(side_x * half_span, 0.045, 0.0)
		_assign_tinted_mesh_material(ctx, beam, rim_mat)
		owner_node.add_child(beam)

	var hole_span: float = outer - rim_w * 2.0
	var dark_floor := MeshInstance3D.new()
	dark_floor.mesh = _get_box_mesh(Vector3(hole_span, 0.02, hole_span))
	dark_floor.position = Vector3(0.0, 0.015, 0.0)
	dark_floor.material_override = void_mat
	owner_node.add_child(dark_floor)

	# Paredes internas bajas sobre la ilusión oscura para dar lectura de profundidad -2 m
	var iw_bm: BoxMesh = _get_box_mesh(Vector3(hole_span, 0.05, 0.06))
	for side_z: float in [-1.0, 1.0]:
		var iw := MeshInstance3D.new()
		iw.mesh = iw_bm
		iw.position = Vector3(0.0, 0.035, side_z * (hole_span * 0.5 - 0.03))
		_assign_tinted_mesh_material(ctx, iw, inner_wall_mat)
		owner_node.add_child(iw)

	# Tablones de colmatado visibles cuando el foso alcanza las 8 caídas
	var exhausted_mesh := Node3D.new()
	exhausted_mesh.name = "PitExhaustedBridge"
	exhausted_mesh.visible = pit_exhausted
	owner_node.add_child(exhausted_mesh)
	ctx["pit_exhausted_mesh"] = exhausted_mesh

	var fill_mat: StandardMaterial3D = _make_wood_mat(Color(0.32, 0.28, 0.24, 1.0))
	var plank_bm: BoxMesh = _get_box_mesh(Vector3(hole_span + 0.08, 0.06, 0.24))
	for pz: float in [-0.42, 0.0, 0.42]:
		var plank := MeshInstance3D.new()
		plank.mesh = plank_bm
		plank.position = Vector3(0.0, 0.055, pz)
		plank.rotation_degrees = Vector3(0.0, pz * 14.0, 0.0)
		_assign_tinted_mesh_material(ctx, plank, fill_mat)
		exhausted_mesh.add_child(plank)


static func _build_fire_trap(
	owner_node: Node3D,
	structure_id: StringName,
	piece_data: BasePieceData,
	cs: float,
	ctx: Dictionary
) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	var aoe_r: float = piece_data.fire_aoe_radius if piece_data != null else 1.65
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.48)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, aoe_r)

	var pick_area := Area3D.new()
	pick_area.name = "FireTrapPickArea"
	pick_area.collision_layer = EntityTags.LAYER_BALLISTIC_TRANSPARENT
	pick_area.collision_mask = 0
	pick_area.monitoring = false
	pick_area.monitorable = true
	pick_area.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	owner_node.add_child(pick_area)

	var pick_col := CollisionShape3D.new()
	var pick_cyl := CylinderShape3D.new()
	pick_cyl.radius = cs * 0.43
	pick_cyl.height = 0.36
	pick_col.shape = pick_cyl
	pick_col.position = Vector3(0.0, 0.18, 0.0)
	pick_area.add_child(pick_col)

	var iron_mat: StandardMaterial3D = _make_metal_mat(Color(0.22, 0.20, 0.20, 1.0), 0.78, 0.52)
	var ember_mat: StandardMaterial3D = _get_fire_ember_mat()
	var flame_mat: StandardMaterial3D = _get_fire_flame_mat()

	var ring := MeshInstance3D.new()
	ring.mesh = _get_cylinder_mesh(cs * 0.36, cs * 0.42, 0.14, 12)
	ring.position = Vector3(0.0, 0.07, 0.0)
	_assign_tinted_mesh_material(ctx, ring, iron_mat)
	owner_node.add_child(ring)

	var ember_bed := MeshInstance3D.new()
	ember_bed.mesh = _get_cylinder_mesh(cs * 0.31, cs * 0.31, 0.06, 12)
	ember_bed.position = Vector3(0.0, 0.13, 0.0)
	ember_bed.material_override = ember_mat
	owner_node.add_child(ember_bed)

	var flame_mesh: CylinderMesh = _get_cylinder_mesh(0.02, 0.14, 0.34, 6)
	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.28, 0.0),
		Vector3(-0.24, 0.24, -0.18),
		Vector3(0.24, 0.24, -0.16),
		Vector3(0.0, 0.24, 0.25),
	]
	var flames: Array[MeshInstance3D] = ctx["fire_flames"] as Array[MeshInstance3D]
	for off: Vector3 in offsets:
		var fl := MeshInstance3D.new()
		fl.mesh = flame_mesh
		fl.position = off
		fl.material_override = flame_mat
		owner_node.add_child(fl)
		flames.append(fl)


static func _build_spikes(owner_node: Node3D, cs: float, ctx: Dictionary) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)
	var base_mat: StandardMaterial3D = _make_wood_mat(Color(0.36, 0.28, 0.22, 1.0))
	var spike_mat: StandardMaterial3D = _make_metal_mat(Color(0.58, 0.60, 0.62, 1.0), 0.80, 0.36)

	var base_plate := MeshInstance3D.new()
	base_plate.mesh = _get_box_mesh(Vector3(cs * 0.90, 0.08, cs * 0.90))
	base_plate.position = Vector3(0.0, 0.04, 0.0)
	_assign_tinted_mesh_material(ctx, base_plate, base_mat)
	owner_node.add_child(base_plate)

	var spike_mesh: CylinderMesh = _get_cylinder_mesh(0.012, 0.050, 0.38, 6)
	var span: float = cs * 0.28
	var offsets: Array[float] = [-span, 0.0, span]
	for ox: float in offsets:
		for oz: float in offsets:
			var sp := MeshInstance3D.new()
			sp.mesh = spike_mesh
			sp.position = Vector3(ox, 0.22, oz)
			sp.rotation_degrees = Vector3(12.0 if oz < 0.0 else -12.0, 0.0, 10.0 if ox > 0.0 else -10.0)
			_assign_tinted_mesh_material(ctx, sp, spike_mat)
			owner_node.add_child(sp)
