class_name BaseStructure3D
extends Node3D

## Representación 3D física y visual de una estructura de base sobre grilla de 2.0 m:
## - Borde (EDGE): Muro (2.0m), Medio muro (0.95m, escalable), Reja (2.0m, capa 16 pasante a tiros/LOS), Puerta [E].
## - Celda (CELL): Pinchos (trampa de desgaste en GROUP_HAZARD_TRAP), Rampa.

var structure_id: StringName = &""
var piece_data: BasePieceData
var config_data: BaseConfigData
var is_open: bool = false
var hp_ratio: float = 1.0

var _primary_body: StaticBody3D
var _door_pivot: Node3D
var _door_leaf_body: StaticBody3D
var _door_leaf_col: CollisionShape3D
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
		_apply_damage_tint()


func _ready() -> void:
	name = String(structure_id) if structure_id != &"" else "BaseStructure"
	add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	set_meta(EntityTags.META_ENTITY_ID, structure_id)
	_build_piece_geometry()
	_apply_door_state(true)
	_apply_damage_tint()


func _process(delta: float) -> void:
	if _door_pivot != null:
		_door_pivot.rotation.y = MathUtils.damp_angle(_door_pivot.rotation.y, _target_door_angle, 12.0, delta)


func set_door_open(open_state: bool, instant: bool = false) -> void:
	is_open = open_state
	_target_door_angle = -PI * 0.48 if is_open else 0.0
	_apply_door_state(instant)


func set_hp_ratio(ratio: float) -> void:
	hp_ratio = clampf(ratio, 0.0, 1.0)
	_apply_damage_tint()


func set_prompt_visible(show_prompt: bool, prompt_text: String = "") -> void:
	if _prompt_label == null:
		return
	_prompt_label.visible = show_prompt
	if show_prompt and not prompt_text.is_empty():
		_prompt_label.text = prompt_text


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
		if absf(actor_pos.x - center.x) > half_xz or absf(actor_pos.z - center.z) > half_xz:
			continue
		if absf(actor_pos.y - center.y) > 0.65:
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
	elif piece_data.is_ramp:
		_build_ramp(cs, lh)
	elif piece_data.is_trap:
		_build_spikes(cs)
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


func _build_ramp(cs: float, lh: float) -> void:
	_primary_body = StaticBody3D.new()
	_primary_body.name = "RampBody"
	_tag_structure_body(_primary_body, EntityTags.OBSTACLE_KIND_WALL, EntityTags.LAYER_WORLD_SOLID, true, false)
	add_child(_primary_body)

	var hw: float = cs * 0.5
	var hd: float = cs * 0.5
	var v_bsl := Vector3(-hw, 0.0, hd)
	var v_bsr := Vector3(hw, 0.0, hd)
	var v_bnl := Vector3(-hw, 0.0, -hd)
	var v_bnr := Vector3(hw, 0.0, -hd)
	var v_tnl := Vector3(-hw, lh, -hd)
	var v_tnr := Vector3(hw, lh, -hd)

	var col := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = PackedVector3Array([v_bsl, v_bsr, v_bnl, v_bnr, v_tnl, v_tnr])
	col.shape = convex
	_primary_body.add_child(col)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_quad(st, v_bsl, v_bsr, v_tnr, v_tnl)
	_add_quad(st, v_bnr, v_bnl, v_tnl, v_tnr)
	_add_quad(st, v_bnl, v_bnr, v_bsr, v_bsl)
	_add_tri(st, v_bsl, v_tnl, v_bnl)
	_add_tri(st, v_bsr, v_bnr, v_tnr)
	st.generate_normals()

	var ramp_mesh := MeshInstance3D.new()
	ramp_mesh.mesh = st.commit()
	ramp_mesh.material_override = _make_wood_mat(Color(0.50, 0.45, 0.36, 1.0))
	add_child(ramp_mesh)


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


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_uv(Vector2(0.5, 1.0))
	st.add_vertex(c)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(c)
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(d)
