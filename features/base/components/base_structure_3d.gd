class_name BaseStructure3D
extends Node3D

## Representación 3D física y visual de una estructura de base sobre grilla de 2.0 m:
## - Borde (EDGE): Muro (2.0m), Medio muro (0.95m, escalable), Reja (2.0m, capa 16 pasante a tiros/LOS), Puerta [E], Muro alto (4.0m + andamio).
## - Celda (CELL): Pinchos, Foso (-2m visual), Trampa de fuego (AoE).

var structure_id: StringName = &""
var piece_data: BasePieceData
var config_data: BaseConfigData
var is_open: bool = false
var pit_exhausted: bool = false
var hp_ratio: float = 1.0

var _door_pivot: Node3D
var _door_leaf_body: StaticBody3D
var _door_leaf_col: CollisionShape3D
var _pit_exhausted_mesh: Node3D
var _fire_flames: Array[MeshInstance3D] = []
var _fire_anim_time: float = 0.0
var _prompt_label: Label3D
var _tint_entries: Array[Dictionary] = [] # {"mesh": MeshInstance3D, "shared_mat": StandardMaterial3D, "unique_mat": StandardMaterial3D, "base_color": Color}
var _target_door_angle: float = 0.0
var _trap_cooldowns: Dictionary = {} # actor_id -> float remaining_sec


func configure(
	p_record: Dictionary,
	p_piece: BasePieceData,
	p_config: BaseConfigData,
	p_base_center: Vector3 = Vector3.ZERO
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
		position = BasePlacementRulesLogic.edge_to_world(cell, edge_axis, level, p_base_center, config_data)
	elif p_piece != null and p_piece.is_edge_piece():
		var norm: Dictionary = BasePlacementRulesLogic.normalize_edge(cell, rot_steps)
		position = BasePlacementRulesLogic.edge_to_world(
			norm["canon_cell"] as Vector2i, int(norm["edge_axis"]), level, p_base_center, config_data
		)
	else:
		position = BasePlacementRulesLogic.cell_to_world(cell, level, p_base_center, config_data)
	rotation.y = BasePlacementRulesLogic.rot_steps_to_yaw(rot_steps)

	if is_inside_tree() or not _tint_entries.is_empty():
		_apply_door_state(true)
		_apply_pit_state()
		_apply_damage_tint()
		if is_inside_tree():
			_sync_process_state()


func _ready() -> void:
	name = String(structure_id) if structure_id != &"" else "BaseStructure"
	add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	set_meta(EntityTags.META_ENTITY_ID, structure_id)
	_build_piece_geometry()
	_apply_door_state(true)
	_apply_pit_state()
	_apply_damage_tint()
	_sync_process_state()


func _process(delta: float) -> void:
	if _door_pivot != null:
		var diff: float = wrapf(_target_door_angle - _door_pivot.rotation.y, -PI, PI)
		if absf(diff) <= 0.002:
			_door_pivot.rotation.y = _target_door_angle
		else:
			_door_pivot.rotation.y = MathUtils.damp_angle(_door_pivot.rotation.y, _target_door_angle, 12.0, delta)
			if absf(wrapf(_target_door_angle - _door_pivot.rotation.y, -PI, PI)) <= 0.002:
				_door_pivot.rotation.y = _target_door_angle
	if not _fire_flames.is_empty():
		_fire_anim_time += delta * 6.5
		for i: int in _fire_flames.size():
			var fl: MeshInstance3D = _fire_flames[i]
			if fl != null and is_instance_valid(fl):
				var pulse: float = 0.86 + 0.22 * sin(_fire_anim_time + float(i) * 1.4)
				fl.scale = Vector3(1.0, pulse, 1.0)
	if not _needs_process():
		set_process(false)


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
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	return base_pos + local_pt.rotated(Vector3.UP, rotation.y)


## Pie de la escalera trasera del andamio (donde se empieza a trepar).
func get_scaffold_ladder_foot_world_pos() -> Vector3:
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	return base_pos + Vector3(0.0, 0.05, 1.55).rotated(Vector3.UP, rotation.y)


func get_scaffold_ground_exit_world_pos() -> Vector3:
	var local_pt := Vector3(0.0, 0.05, 1.85)
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	return base_pos + local_pt.rotated(Vector3.UP, rotation.y)


## Cubierta del andamio como superficie de traversal (mismo rectángulo que `is_world_pos_on_scaffold`).
func get_scaffold_deck_surface() -> TraversalSurface:
	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var deck_y: float = piece_data.scaffold_deck_y if piece_data != null else 2.75
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var center: Vector3 = base_pos + Vector3(0.0, deck_y + 0.06, 0.85).rotated(Vector3.UP, rotation.y)
	return TraversalSurface.make(center, Vector2(cs * 1.08, 1.6), rotation.y)


func is_world_pos_on_scaffold(world_pos: Vector3) -> bool:
	if piece_data == null or not piece_data.scaffold_enabled:
		return false
	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var deck_y: float = piece_data.scaffold_deck_y
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var rel: Vector3 = (world_pos - base_pos).rotated(Vector3.UP, -rotation.y)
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


func _needs_process() -> bool:
	if not _fire_flames.is_empty():
		return true
	if _door_pivot != null and absf(wrapf(_target_door_angle - _door_pivot.rotation.y, -PI, PI)) > 0.002:
		return true
	return false


func _sync_process_state() -> void:
	set_process(_needs_process())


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
	if is_inside_tree():
		_sync_process_state()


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
	var healthy: bool = hp_ratio >= 0.999
	var dmg_t: float = 1.0 - hp_ratio
	for entry: Dictionary in _tint_entries:
		var mesh_inst: MeshInstance3D = entry["mesh"] as MeshInstance3D
		if mesh_inst == null or not is_instance_valid(mesh_inst):
			continue
		var shared_mat: StandardMaterial3D = entry["shared_mat"] as StandardMaterial3D
		if healthy:
			if mesh_inst.material_override != shared_mat:
				mesh_inst.material_override = shared_mat
			entry["unique_mat"] = null
		else:
			var unique_mat: StandardMaterial3D = entry["unique_mat"] as StandardMaterial3D
			if unique_mat == null:
				unique_mat = shared_mat.duplicate() as StandardMaterial3D
				entry["unique_mat"] = unique_mat
			var base_col: Color = entry["base_color"] as Color
			unique_mat.albedo_color = base_col.lerp(Color(0.26, 0.12, 0.10, 1.0), dmg_t * 0.62)
			if mesh_inst.material_override != unique_mat:
				mesh_inst.material_override = unique_mat


func _build_piece_geometry() -> void:
	var ctx: Dictionary = BaseStructureMeshFactory.build_geometry(
		self, structure_id, piece_data, config_data, pit_exhausted
	)
	_door_pivot = ctx.get("door_pivot", null) as Node3D
	_door_leaf_body = ctx.get("door_leaf_body", null) as StaticBody3D
	_door_leaf_col = ctx.get("door_leaf_col", null) as CollisionShape3D
	_pit_exhausted_mesh = ctx.get("pit_exhausted_mesh", null) as Node3D
	_fire_flames = ctx.get("fire_flames", [] as Array[MeshInstance3D]) as Array[MeshInstance3D]
	_prompt_label = ctx.get("prompt_label", null) as Label3D
	_tint_entries = ctx.get("tint_entries", [] as Array[Dictionary]) as Array[Dictionary]

