class_name BaseStructure3D
extends Node3D

## Representación 3D física y visual de una estructura de base sobre grilla de 2.0 m:
## - Borde (EDGE): Muro (2.0m), Medio muro (1.0m, escalable), Reja (2.0m, capa 16 pasante a tiros/LOS), Puerta [E], Muro alto (4.0m + andamio).
## - Celda (CELL): Pinchos, Foso (-2m visual), Trampa de fuego (AoE).

var structure_id: StringName = &""
var piece_data: BasePieceData
var config_data: BaseConfigData
var is_open: bool = false
var pit_exhausted: bool = false
var hp_ratio: float = 1.0

var _primary_body: StaticBody3D
var _door_pivot: Node3D
var _door_leaf_body: StaticBody3D
var _door_leaf_col: CollisionShape3D
var _pit_exhausted_mesh: Node3D
var _fire_flames: Array[MeshInstance3D] = []
var _fire_anim_time: float = 0.0
var _prompt_label: Label3D
var _tint_materials: Array[StandardMaterial3D] = []
var _base_colors: Array[Color] = []
var _target_door_angle: float = 0.0
var _trap_cooldowns: Dictionary = {} # actor_id -> float remaining_sec


func configure(
	p_record: Dictionary,
	p_piece: BasePieceData,
	p_config: BaseConfigData
) -> void:
	structure_id = p_record.get("id", &"") as StringName
	piece_data = p_piece
	config_data = p_config
	is_open = bool(p_record.get("is_open", false))
	var pit_max: int = int(p_record.get("pit_max_falls", p_piece.pit_max_falls if p_piece != null else 8))
	var pit_falls: int = int(p_record.get("pit_falls", 0))
	pit_exhausted = p_piece != null and p_piece.is_pit and pit_max > 0 and pit_falls >= pit_max
	var max_hp: float = maxf(1.0, float(p_record.get("max_hp", p_piece.max_hp if p_piece != null else 100.0)))
	var cur_hp: float = float(p_record.get("hp", max_hp))
	hp_ratio = clampf(cur_hp / max_hp, 0.0, 1.0)
	_target_door_angle = -PI * 0.48 if is_open else 0.0

	var cell: Vector2i = p_record.get("cell", Vector2i.ZERO) as Vector2i
	var level: int = int(p_record.get("level", 0))
	var rot_steps: int = int(p_record.get("rot_steps", 0))
	var edge_axis: int = int(p_record.get("edge_axis", -1))

	if edge_axis >= 0:
		position = BasePlacementRulesLogic.edge_to_world(cell, edge_axis, level, Vector3.ZERO, config_data)
	elif p_piece != null and p_piece.is_edge_piece():
		var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
		position = BasePlacementRulesLogic.edge_to_world(
			norm["canon_cell"] as Vector2i, int(norm["edge_axis"]), level, Vector3.ZERO, config_data
		)
	else:
		position = BasePlacementRulesLogic.cell_to_world(cell, level, Vector3.ZERO, config_data)
	rotation.y = BasePlacementRulesLogic.rot_steps_to_yaw(rot_steps)

	if is_inside_tree() or _tint_materials.size() > 0:
		_apply_door_state(true)
		_apply_pit_state()
		_apply_damage_tint()


func _ready() -> void:
	name = String(structure_id) if structure_id != &"" else "BaseStructure"
	add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	set_meta(EntityTags.META_ENTITY_ID, structure_id)
	_build_piece_geometry()
	_apply_door_state(true)
	_apply_pit_state()
	_apply_damage_tint()


func _process(delta: float) -> void:
	if _door_pivot != null:
		_door_pivot.rotation.y = MathUtils.damp_angle(_door_pivot.rotation.y, _target_door_angle, 12.0, delta)
	if not _fire_flames.is_empty():
		_fire_anim_time += delta * 6.5
		for i: int in _fire_flames.size():
			var fl: MeshInstance3D = _fire_flames[i]
			if fl != null and is_instance_valid(fl):
				var pulse: float = 0.86 + 0.22 * sin(_fire_anim_time + float(i) * 1.4)
				fl.scale = Vector3(1.0, pulse, 1.0)


func set_door_open(open_state: bool, instant: bool = false) -> void:
	is_open = open_state
	_target_door_angle = -PI * 0.48 if is_open else 0.0
	_apply_door_state(instant)


func set_pit_exhausted(exhausted_state: bool) -> void:
	pit_exhausted = exhausted_state
	_apply_pit_state()


func set_hp_ratio(ratio: float) -> void:
	hp_ratio = clampf(ratio, 0.0, 1.0)
	_apply_damage_tint()


func set_prompt_visible(show_prompt: bool, prompt_text: String = "") -> void:
	if _prompt_label == null:
		return
	_prompt_label.visible = show_prompt
	if show_prompt and not prompt_text.is_empty():
		_prompt_label.text = prompt_text


func get_scaffold_deck_world_pos() -> Vector3:
	var deck_y: float = piece_data.scaffold_deck_y if piece_data != null else 2.75
	var local_pt := Vector3(0.0, deck_y + 0.06, 0.85)
	return position + local_pt.rotated(Vector3.UP, rotation.y)


func get_scaffold_ground_exit_world_pos() -> Vector3:
	var local_pt := Vector3(0.0, 0.05, 1.85)
	return position + local_pt.rotated(Vector3.UP, rotation.y)


func is_world_pos_on_scaffold(world_pos: Vector3) -> bool:
	if piece_data == null or not piece_data.scaffold_enabled:
		return false
	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var deck_y: float = piece_data.scaffold_deck_y
	var rel: Vector3 = (world_pos - position).rotated(Vector3.UP, -rotation.y)
	return (
		absf(rel.x) <= cs * 0.54
		and rel.z >= 0.05
		and rel.z <= 1.65
		and absf(rel.y - deck_y) <= 0.85
	)


func step_trap(delta: float, target_nodes: Array[Node]) -> Dictionary:
	if piece_data == null or not piece_data.is_trap:
		return {"hits": 0, "total_wear": 0.0}

	var expired: Array[StringName] = []
	for key_var: Variant in _trap_cooldowns.keys():
		var rem: float = float(_trap_cooldowns[key_var]) - delta
		if rem <= 0.0:
			expired.append(key_var as StringName)
		else:
			_trap_cooldowns[key_var] = rem
	for ek: StringName in expired:
		_trap_cooldowns.erase(ek)

	var cell_size: float = config_data.cell_size_m if config_data != null else 2.0
	var half_xz: float = cell_size * 0.47
	var center: Vector3 = global_position if is_inside_tree() else position
	var hits: int = 0
	var total_wear: float = 0.0

	for node: Node in target_nodes:
		var n3 := node as Node3D
		if n3 == null or not is_instance_valid(n3) or not n3.visible:
			continue
		if EntityTags.is_actor_dead(n3) or EntityTags.is_actor_invulnerable(n3):
			continue
		var actor_id: StringName = n3.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		if actor_id == &"" or _trap_cooldowns.has(actor_id):
			continue
		var actor_pos: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
		if absf(actor_pos.y - center.y) > 0.75:
			continue
		if piece_data.is_fire_trap:
			var aoe_r: float = maxf(0.4, piece_data.fire_aoe_radius)
			if SimLod.flat_distance_sq(actor_pos, center) > aoe_r * aoe_r:
				continue
		else:
			if absf(actor_pos.x - center.x) > half_xz or absf(actor_pos.z - center.z) > half_xz:
				continue

		_trap_cooldowns[actor_id] = maxf(0.1, piece_data.trap_tick_interval_sec)
		hits += 1
		total_wear += maxf(0.0, piece_data.trap_wear_per_hit)
		EventBus.damage_requested.emit(
			actor_id,
			piece_data.trap_damage,
			&"",
			actor_pos + Vector3(0.0, 0.55, 0.0),
			true,
			&""
		)
		if piece_data.trap_slow_factor < 1.0 and piece_data.trap_slow_duration_sec > 0.0:
			EventBus.entity_slow_requested.emit(
				actor_id,
				piece_data.trap_slow_factor,
				piece_data.trap_slow_duration_sec
			)

	return {"hits": hits, "total_wear": total_wear}


func _apply_door_state(instant: bool) -> void:
	if _door_pivot != null and instant:
		_door_pivot.rotation.y = _target_door_angle
	if _door_leaf_col != null:
		_door_leaf_col.disabled = is_open
	if _door_leaf_body != null:
		if is_open:
			if _door_leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE):
				_door_leaf_body.remove_from_group(EntityTags.GROUP_BASE_STRUCTURE)
		else:
			if not _door_leaf_body.is_in_group(EntityTags.GROUP_BASE_STRUCTURE):
				_door_leaf_body.add_to_group(EntityTags.GROUP_BASE_STRUCTURE)


func _apply_pit_state() -> void:
	if _pit_exhausted_mesh != null:
		_pit_exhausted_mesh.visible = pit_exhausted
	if piece_data != null and piece_data.is_pit:
		if pit_exhausted:
			if is_in_group(EntityTags.GROUP_HAZARD_TRAP):
				remove_from_group(EntityTags.GROUP_HAZARD_TRAP)
		else:
			if not is_in_group(EntityTags.GROUP_HAZARD_TRAP):
				add_to_group(EntityTags.GROUP_HAZARD_TRAP)


func _apply_damage_tint() -> void:
	var dmg_t: float = 1.0 - hp_ratio
	for i: int in _tint_materials.size():
		var mat: StandardMaterial3D = _tint_materials[i]
		var base_col: Color = _base_colors[i]
		mat.albedo_color = base_col.lerp(Color(0.26, 0.12, 0.10, 1.0), dmg_t * 0.62)


func _register_mat(mat: StandardMaterial3D) -> StandardMaterial3D:
	_tint_materials.append(mat)
	_base_colors.append(mat.albedo_color)
	return mat


func _tag_structure_body(
	body: StaticBody3D,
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


func _build_piece_geometry() -> void:
	if piece_data == null:
		return
	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var lh: float = config_data.level_height_m if config_data != null else 2.0
	var h: float = piece_data.height_m if piece_data.height_m > 0.0 else lh

	if piece_data.is_door:
		_build_door(cs, h)
	elif piece_data.is_fence:
		_build_fence(cs, h)
	elif piece_data.is_half_wall:
		_build_half_wall(cs, h)
	elif piece_data.is_pit:
		_build_pit(cs)
	elif piece_data.is_fire_trap:
		_build_fire_trap(cs)
	elif piece_data.is_trap:
		_build_spikes(cs)
	elif piece_data.scaffold_enabled or h >= 3.2:
		_build_high_wall(cs, h)
	else:
		_build_wall(cs, h)


func _make_wood_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	m.albedo_color = tint
	m.roughness = 0.88
	return _register_mat(m)


func _make_metal_mat(tint: Color, metallic: float = 0.65, roughness: float = 0.48) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	m.albedo_color = tint
	m.metallic = metallic
	m.roughness = roughness
	return _register_mat(m)


func _build_wall(cs: float, h: float) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	_primary_body = StaticBody3D.new()
	_primary_body.name = "WallBody"
	_tag_structure_body(_primary_body, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	add_child(_primary_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	_primary_body.add_child(col)

	var core_mat: StandardMaterial3D = _make_wood_mat(Color(0.46, 0.43, 0.38, 1.0))
	var trim_mat: StandardMaterial3D = _make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.55, 0.55)

	var body_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(cs - 0.04, h - 0.06, thickness - 0.04)
	body_mesh.mesh = bm
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	body_mesh.material_override = core_mat
	add_child(body_mesh)

	var cap_mesh := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(cs, 0.08, thickness + 0.04)
	cap_mesh.mesh = cm
	cap_mesh.position = Vector3(0.0, h - 0.04, 0.0)
	cap_mesh.material_override = trim_mat
	add_child(cap_mesh)

	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.16, h, thickness + 0.04)
		post.mesh = pm
		post.position = Vector3(sx * (cs * 0.5 - 0.08), h * 0.5, 0.0)
		post.material_override = trim_mat
		add_child(post)


func _build_half_wall(cs: float, h: float) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	_primary_body = StaticBody3D.new()
	_primary_body.name = "HalfWallBody"
	_tag_structure_body(_primary_body, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, false, true)
	add_child(_primary_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	_primary_body.add_child(col)

	var wood_mat: StandardMaterial3D = _make_wood_mat(Color(0.52, 0.42, 0.30, 1.0))
	var brace_mat: StandardMaterial3D = _make_metal_mat(Color(0.30, 0.33, 0.36, 1.0), 0.50, 0.56)

	var body_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(cs - 0.06, h - 0.06, thickness - 0.04)
	body_mesh.mesh = bm
	body_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	body_mesh.material_override = wood_mat
	add_child(body_mesh)

	var rail_mesh := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(cs, 0.07, thickness + 0.04)
	rail_mesh.mesh = rm
	rail_mesh.position = Vector3(0.0, h - 0.035, 0.0)
	rail_mesh.material_override = brace_mat
	add_child(rail_mesh)


func _build_fence(cs: float, h: float) -> void:
	var thickness: float = 0.28
	_primary_body = StaticBody3D.new()
	_primary_body.name = "FenceBody"
	_tag_structure_body(
		_primary_body,
		EntityTags.OBSTACLE_KIND_FENCE,
		EntityTags.LAYER_BALLISTIC_TRANSPARENT,
		true,
		false
	)
	add_child(_primary_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	_primary_body.add_child(col)

	var metal_mat: StandardMaterial3D = _make_metal_mat(Color(0.42, 0.46, 0.50, 1.0), 0.78, 0.42)
	var curb_mat: StandardMaterial3D = _make_wood_mat(Color(0.32, 0.30, 0.28, 1.0))

	var curb := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(cs, 0.14, thickness)
	curb.mesh = cm
	curb.position = Vector3(0.0, 0.07, 0.0)
	curb.material_override = curb_mat
	add_child(curb)

	var top_rail := MeshInstance3D.new()
	var trm := BoxMesh.new()
	trm.size = Vector3(cs, 0.09, thickness * 0.75)
	top_rail.mesh = trm
	top_rail.position = Vector3(0.0, h - 0.045, 0.0)
	top_rail.material_override = metal_mat
	add_child(top_rail)

	var mid_rail := MeshInstance3D.new()
	var mrm := BoxMesh.new()
	mrm.size = Vector3(cs, 0.06, thickness * 0.55)
	mid_rail.mesh = mrm
	mid_rail.position = Vector3(0.0, h * 0.5, 0.0)
	mid_rail.material_override = metal_mat
	add_child(mid_rail)

	var post_x: float = cs * 0.5 - 0.06
	for sx: float in [-1.0, 1.0]:
		var side_post := MeshInstance3D.new()
		var spm := BoxMesh.new()
		spm.size = Vector3(0.12, h, thickness * 0.85)
		side_post.mesh = spm
		side_post.position = Vector3(sx * post_x, h * 0.5, 0.0)
		side_post.material_override = metal_mat
		add_child(side_post)

	var bar_count: int = 5
	var inner_span: float = cs - 0.34
	for bi: int in bar_count:
		var t: float = float(bi) / float(bar_count - 1) if bar_count > 1 else 0.5
		var bx: float = lerpf(-inner_span * 0.5, inner_span * 0.5, t)
		var bar := MeshInstance3D.new()
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.055, h - 0.22, 0.055)
		bar.mesh = bmesh
		bar.position = Vector3(bx, h * 0.5 + 0.02, 0.0)
		bar.material_override = metal_mat
		add_child(bar)


func _build_door(cs: float, h: float) -> void:
	var frame_mat: StandardMaterial3D = _make_metal_mat(Color(0.32, 0.35, 0.38, 1.0), 0.60, 0.50)
	var leaf_mat: StandardMaterial3D = _make_wood_mat(Color(0.56, 0.44, 0.30, 1.0))

	var frame_body := StaticBody3D.new()
	frame_body.name = "DoorFrameBody"
	frame_body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	frame_body.collision_mask = 0
	frame_body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
	frame_body.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	add_child(frame_body)

	var pillar_w: float = 0.20
	var pillar_d: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var half_x: float = cs * 0.5 - pillar_w * 0.5
	for side: float in [-1.0, 1.0]:
		var p_col := CollisionShape3D.new()
		var p_box := BoxShape3D.new()
		p_box.size = Vector3(pillar_w, h, pillar_d)
		p_col.shape = p_box
		p_col.position = Vector3(side * half_x, h * 0.5, 0.0)
		frame_body.add_child(p_col)

		var p_mesh := MeshInstance3D.new()
		var p_bm := BoxMesh.new()
		p_bm.size = Vector3(pillar_w, h, pillar_d)
		p_mesh.mesh = p_bm
		p_mesh.position = Vector3(side * half_x, h * 0.5, 0.0)
		p_mesh.material_override = frame_mat
		add_child(p_mesh)

	var lintel_mesh := MeshInstance3D.new()
	var lintel_bm := BoxMesh.new()
	lintel_bm.size = Vector3(cs, 0.14, pillar_d)
	lintel_mesh.mesh = lintel_bm
	lintel_mesh.position = Vector3(0.0, h - 0.07, 0.0)
	lintel_mesh.material_override = frame_mat
	add_child(lintel_mesh)

	var opening_w: float = cs - pillar_w * 2.0 - 0.04
	_door_pivot = Node3D.new()
	_door_pivot.name = "DoorHinge"
	_door_pivot.position = Vector3(-opening_w * 0.5, 0.0, 0.0)
	add_child(_door_pivot)

	_door_leaf_body = StaticBody3D.new()
	_door_leaf_body.name = "DoorLeafBody"
	_tag_structure_body(_door_leaf_body, EntityTags.OBSTACLE_KIND_BARRICADE, EntityTags.LAYER_WORLD_SOLID, true, false)
	_door_pivot.add_child(_door_leaf_body)

	_door_leaf_col = CollisionShape3D.new()
	var leaf_box := BoxShape3D.new()
	leaf_box.size = Vector3(opening_w, h - 0.16, 0.16)
	_door_leaf_col.shape = leaf_box
	_door_leaf_col.position = Vector3(opening_w * 0.5, (h - 0.16) * 0.5, 0.0)
	_door_leaf_body.add_child(_door_leaf_col)

	var leaf_mesh := MeshInstance3D.new()
	var lbm := BoxMesh.new()
	lbm.size = Vector3(opening_w, h - 0.16, 0.14)
	leaf_mesh.mesh = lbm
	leaf_mesh.position = Vector3(opening_w * 0.5, (h - 0.16) * 0.5, 0.0)
	leaf_mesh.material_override = leaf_mat
	_door_pivot.add_child(leaf_mesh)

	_prompt_label = Label3D.new()
	_prompt_label.text = "[E] Abrir puerta"
	_prompt_label.position = Vector3(0.0, h + 0.38, 0.0)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.font_size = 28
	_prompt_label.outline_size = 8
	_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
	_prompt_label.visible = false
	add_child(_prompt_label)


func _build_high_wall(cs: float, h: float) -> void:
	var thickness: float = BasePlacementRulesLogic.EDGE_HALF_THICKNESS_M * 2.0
	var deck_y: float = piece_data.scaffold_deck_y if piece_data != null else 2.75
	_primary_body = StaticBody3D.new()
	_primary_body.name = "HighWallBody"
	_tag_structure_body(_primary_body, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	add_child(_primary_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(cs, h, thickness)
	col.shape = box
	col.position = Vector3(0.0, h * 0.5, 0.0)
	_primary_body.add_child(col)

	var stone_mat: StandardMaterial3D = _make_metal_mat(Color(0.35, 0.37, 0.40, 1.0), 0.45, 0.62)
	var wood_mat: StandardMaterial3D = _make_wood_mat(Color(0.48, 0.39, 0.28, 1.0))
	var trim_mat: StandardMaterial3D = _make_metal_mat(Color(0.24, 0.27, 0.30, 1.0), 0.72, 0.46)

	var wall_mesh := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(cs - 0.02, h - 0.06, thickness - 0.02)
	wall_mesh.mesh = wm
	wall_mesh.position = Vector3(0.0, h * 0.5, 0.0)
	wall_mesh.material_override = stone_mat
	add_child(wall_mesh)

	var parapet := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(cs, 0.12, thickness + 0.08)
	parapet.mesh = pm
	parapet.position = Vector3(0.0, h - 0.06, 0.0)
	parapet.material_override = trim_mat
	add_child(parapet)

	for sx: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.18, h, thickness + 0.08)
		post.mesh = pbm
		post.position = Vector3(sx * (cs * 0.5 - 0.09), h * 0.5, 0.0)
		post.material_override = trim_mat
		add_child(post)

	# Plataforma trasera de andamio (transitable y conectable lateralmente)
	var scaffold_body := StaticBody3D.new()
	scaffold_body.name = "ScaffoldBody"
	scaffold_body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	scaffold_body.collision_mask = 0
	scaffold_body.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	add_child(scaffold_body)

	var deck_col := CollisionShape3D.new()
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(cs, 0.14, 1.32)
	deck_col.shape = deck_box
	deck_col.position = Vector3(0.0, deck_y - 0.07, 0.85)
	scaffold_body.add_child(deck_col)

	var deck_mesh := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(cs, 0.14, 1.30)
	deck_mesh.mesh = dm
	deck_mesh.position = Vector3(0.0, deck_y - 0.07, 0.85)
	deck_mesh.material_override = wood_mat
	add_child(deck_mesh)

	# Guardapies trasero para evitar caídas accidentales manteniendo abiertos -X/+X
	var curb_mesh := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(cs, 0.12, 0.08)
	curb_mesh.mesh = cbm
	curb_mesh.position = Vector3(0.0, deck_y + 0.06, 1.46)
	curb_mesh.material_override = trim_mat
	add_child(curb_mesh)

	# Puntales diagonales y escalera visual trasera
	for sx: float in [-0.72, 0.72]:
		var strut := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.10, 1.25, 0.10)
		strut.mesh = sm
		strut.position = Vector3(sx, deck_y - 0.52, 0.65)
		strut.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		strut.material_override = trim_mat
		add_child(strut)

	for sx: float in [-0.24, 0.24]:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.06, deck_y, 0.06)
		rail.mesh = rm
		rail.position = Vector3(sx, deck_y * 0.5, 1.49)
		rail.material_override = trim_mat
		add_child(rail)
	for ri: int in range(6):
		var rung := MeshInstance3D.new()
		var rgm := BoxMesh.new()
		rgm.size = Vector3(0.46, 0.045, 0.045)
		rung.mesh = rgm
		rung.position = Vector3(0.0, 0.38 + float(ri) * ((deck_y - 0.55) / 5.0), 1.49)
		rung.material_override = wood_mat
		add_child(rung)

	_prompt_label = Label3D.new()
	_prompt_label.text = "[E] Subir al andamio"
	_prompt_label.position = Vector3(0.0, 2.05, 1.15)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.font_size = 28
	_prompt_label.outline_size = 8
	_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
	_prompt_label.visible = false
	add_child(_prompt_label)


func _build_pit(cs: float) -> void:
	add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)

	var rim_mat: StandardMaterial3D = _make_wood_mat(Color(0.38, 0.30, 0.22, 1.0))
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.03, 0.03, 0.035, 1.0)
	void_mat.roughness = 1.0
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var inner_wall_mat: StandardMaterial3D = _make_wood_mat(Color(0.16, 0.13, 0.11, 1.0))
	var rim_w: float = 0.16
	var outer: float = cs * 0.94
	var half_span: float = outer * 0.5 - rim_w * 0.5

	for side_z: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(outer, 0.09, rim_w)
		beam.mesh = bm
		beam.position = Vector3(0.0, 0.045, side_z * half_span)
		beam.material_override = rim_mat
		add_child(beam)
	for side_x: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rim_w, 0.09, outer - rim_w * 2.0)
		beam.mesh = bm
		beam.position = Vector3(side_x * half_span, 0.045, 0.0)
		beam.material_override = rim_mat
		add_child(beam)

	var hole_span: float = outer - rim_w * 2.0
	var dark_floor := MeshInstance3D.new()
	var dfm := BoxMesh.new()
	dfm.size = Vector3(hole_span, 0.02, hole_span)
	dark_floor.mesh = dfm
	dark_floor.position = Vector3(0.0, 0.015, 0.0)
	dark_floor.material_override = void_mat
	add_child(dark_floor)

	# Paredes internas bajas sobre la ilusión oscura para dar lectura de profundidad -2 m
	for side_z: float in [-1.0, 1.0]:
		var iw := MeshInstance3D.new()
		var iwm := BoxMesh.new()
		iwm.size = Vector3(hole_span, 0.05, 0.06)
		iw.mesh = iwm
		iw.position = Vector3(0.0, 0.035, side_z * (hole_span * 0.5 - 0.03))
		iw.material_override = inner_wall_mat
		add_child(iw)

	# Tablones de colmatado visibles cuando el foso alcanza las 8 caídas
	_pit_exhausted_mesh = Node3D.new()
	_pit_exhausted_mesh.name = "PitExhaustedBridge"
	_pit_exhausted_mesh.visible = pit_exhausted
	add_child(_pit_exhausted_mesh)
	var fill_mat: StandardMaterial3D = _make_wood_mat(Color(0.32, 0.28, 0.24, 1.0))
	for pz: float in [-0.42, 0.0, 0.42]:
		var plank := MeshInstance3D.new()
		var pbm := BoxMesh.new()
		pbm.size = Vector3(hole_span + 0.08, 0.06, 0.24)
		plank.mesh = pbm
		plank.position = Vector3(0.0, 0.055, pz)
		plank.rotation_degrees = Vector3(0.0, pz * 14.0, 0.0)
		plank.material_override = fill_mat
		_pit_exhausted_mesh.add_child(plank)


func _build_fire_trap(cs: float) -> void:
	add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	var aoe_r: float = piece_data.fire_aoe_radius if piece_data != null else 1.65
	set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.48)
	set_meta(EntityTags.META_HAZARD_RADIUS, aoe_r)

	var iron_mat: StandardMaterial3D = _make_metal_mat(Color(0.22, 0.20, 0.20, 1.0), 0.78, 0.52)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.95, 0.34, 0.08, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.08, 1.0)
	ember_mat.emission_energy_multiplier = 2.0

	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.56, 0.12, 0.78)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.48, 0.10, 1.0)
	flame_mat.emission_energy_multiplier = 2.4

	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = cs * 0.36
	rm.bottom_radius = cs * 0.42
	rm.height = 0.14
	rm.radial_segments = 12
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.07, 0.0)
	ring.material_override = iron_mat
	add_child(ring)

	var ember_bed := MeshInstance3D.new()
	var em := CylinderMesh.new()
	em.top_radius = cs * 0.31
	em.bottom_radius = cs * 0.31
	em.height = 0.06
	em.radial_segments = 12
	ember_bed.mesh = em
	ember_bed.position = Vector3(0.0, 0.13, 0.0)
	ember_bed.material_override = ember_mat
	add_child(ember_bed)

	var flame_mesh := CylinderMesh.new()
	flame_mesh.top_radius = 0.02
	flame_mesh.bottom_radius = 0.14
	flame_mesh.height = 0.34
	flame_mesh.radial_segments = 6

	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.28, 0.0),
		Vector3(-0.24, 0.24, -0.18),
		Vector3(0.24, 0.24, -0.16),
		Vector3(0.0, 0.24, 0.25),
	]
	for off: Vector3 in offsets:
		var fl := MeshInstance3D.new()
		fl.mesh = flame_mesh
		fl.position = off
		fl.material_override = flame_mat
		add_child(fl)
		_fire_flames.append(fl)


func _build_spikes(cs: float) -> void:
	add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)
	var base_mat: StandardMaterial3D = _make_wood_mat(Color(0.36, 0.28, 0.22, 1.0))
	var spike_mat: StandardMaterial3D = _make_metal_mat(Color(0.58, 0.60, 0.62, 1.0), 0.80, 0.36)

	var base_plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(cs * 0.90, 0.08, cs * 0.90)
	base_plate.mesh = pm
	base_plate.position = Vector3(0.0, 0.04, 0.0)
	base_plate.material_override = base_mat
	add_child(base_plate)

	var spike_mesh := CylinderMesh.new()
	spike_mesh.top_radius = 0.012
	spike_mesh.bottom_radius = 0.050
	spike_mesh.height = 0.38
	spike_mesh.radial_segments = 6

	var span: float = cs * 0.28
	var offsets: Array[float] = [-span, 0.0, span]
	for ox: float in offsets:
		for oz: float in offsets:
			var sp := MeshInstance3D.new()
			sp.mesh = spike_mesh
			sp.position = Vector3(ox, 0.22, oz)
			sp.rotation_degrees = Vector3(12.0 if oz < 0.0 else -12.0, 0.0, 10.0 if ox > 0.0 else -10.0)
			sp.material_override = spike_mat
			add_child(sp)

