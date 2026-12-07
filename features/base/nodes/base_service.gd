class_name BaseService
extends Node

## Servicio coordinador de escena para construcción, puertas, trampas y persistencia de la base.
## Orquesta `BaseGridLogic` y nodos `BaseStructure3D`, comunicándose con el resto de módulos vía `EventBus`.

const DOOR_INTERACT_RADIUS: float = 2.8

var grid: BaseGridLogic = BaseGridLogic.new()
var structures_3d: Dictionary = {} # StringName (structure_id) -> BaseStructure3D
var ghost_preview: BaseGhostPreview3D

var _structures_root: Node3D
var _player_node: Node3D
var _highlighted_door_id: StringName = &""
var interact_suppressed: bool = false
var _pending_supply_results: Dictionary = {} # request_id -> {"ok": bool, "consumed": int}
var _req_seq: int = 0
var _bound_events: Array[Array] = []


func _ready() -> void:
	_structures_root = Node3D.new()
	_structures_root.name = "BaseStructures"
	add_child(_structures_root)

	ghost_preview = BaseGhostPreview3D.new()
	ghost_preview.name = "BaseGhostPreview"
	add_child(ghost_preview)

	_bound_events = SignalBinder.bind([
		[EventBus.damage_requested, _on_damage_requested],
		[EventBus.supply_consume_resolved, _on_supply_consume_resolved],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node


func _physics_process(delta: float) -> void:
	step_traps(delta)
	_update_door_interaction()


func initialize_starter_outpost() -> Array[Dictionary]:
	var seeded: Array[Dictionary] = grid.seed_starter_outpost()
	for rec: Dictionary in seeded:
		_spawn_structure_node(rec)
	return seeded


func build_structure(
	piece_id: StringName,
	cell: Vector2i,
	level: int,
	rot_steps: int = 0,
	actor_id: StringName = &"",
	actor_positions: Array[Vector3] = [],
	free_cost: bool = false,
	unlocked_blueprints: Array = []
) -> Dictionary:
	var check: Dictionary = grid.can_place(piece_id, cell, level, unlocked_blueprints)
	if not bool(check["ok"]):
		return {"ok": false, "reason": str(check["reason"]), "record": {}}

	var piece: BasePieceData = grid.get_piece(piece_id)
	if BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, grid.base_center, grid.config):
		return {"ok": false, "reason": "No podés construir sobre un superviviente o zombi", "record": {}}

	if not free_cost and piece.scrap_cost > 0:
		var paid: Dictionary = _request_consume_scrap(actor_id, piece.scrap_cost)
		if not bool(paid["ok"]):
			return {"ok": false, "reason": "Chatarra insuficiente (%d requerida)" % piece.scrap_cost, "record": {}}

	var rec: Dictionary = grid.place_structure(piece_id, cell, level, rot_steps, &"", unlocked_blueprints)
	if rec.is_empty():
		return {"ok": false, "reason": "No se pudo colocar la estructura", "record": {}}

	_spawn_structure_node(rec)
	var sid: StringName = rec["id"] as StringName
	EventBus.base_structure_placed.emit(sid, piece_id, cell, level)
	return {"ok": true, "reason": "", "record": rec}


func toggle_door(structure_id: StringName) -> bool:
	var res: Dictionary = grid.toggle_door(structure_id)
	if not bool(res["valid"]):
		return false
	var is_open: bool = bool(res["is_open"])
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	if node3d != null:
		node3d.set_door_open(is_open)
		if structure_id == _highlighted_door_id:
			node3d.set_prompt_visible(true, "[E] Cerrar puerta" if is_open else "[E] Abrir puerta")
	return true


func find_nearest_door_id(world_pos: Vector3, max_dist: float = DOOR_INTERACT_RADIUS) -> StringName:
	var best_id: StringName = &""
	var best_sq: float = max_dist * max_dist
	for sid_var: Variant in grid.structures.keys():
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
		if piece == null or not piece.is_door:
			continue
		var door_pos: Vector3 = grid.cell_to_world(rec["cell"] as Vector2i, int(rec["level"])) + Vector3(0.0, 1.0, 0.0)
		if absf(world_pos.y - float(rec["level"]) * grid.config.level_height_m) > 1.8:
			continue
		var d_sq: float = SimLod.flat_distance_sq(world_pos, door_pos)
		if d_sq <= best_sq:
			best_sq = d_sq
			best_id = sid_var as StringName
	return best_id


func damage_structure(
	structure_id: StringName,
	amount: float,
	source_id: StringName = &""
) -> Dictionary:
	if not grid.structures.has(structure_id):
		return {"valid": false, "destroyed": false}
	if EntityTags.is_allied_actor_id(get_tree(), source_id):
		return {"valid": false, "destroyed": false, "blocked_friendly_fire": true}
	var current_rec: Dictionary = grid.get_structure(structure_id)
	var piece: BasePieceData = grid.get_piece(current_rec.get("piece_id", &"") as StringName)
	if piece != null and piece.is_door and bool(current_rec.get("is_open", false)):
		return {"valid": false, "destroyed": false}

	var res: Dictionary = grid.apply_damage(structure_id, amount)
	if not bool(res["valid"]):
		return res

	var rec: Dictionary = res["record"] as Dictionary
	var destroyed: bool = bool(res["destroyed"])
	if destroyed:
		_despawn_structure_node(structure_id)
		var world_pos: Vector3 = grid.cell_to_world(rec["cell"] as Vector2i, int(rec["level"]))
		EventBus.base_structure_destroyed.emit(structure_id, rec["piece_id"] as StringName, rec["cell"] as Vector2i, int(rec["level"]))
		EventBus.entity_died.emit(structure_id, EntityTags.TYPE_BASE_STRUCTURE, world_pos)
	else:
		var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
		if node3d != null:
			var max_hp: float = maxf(1.0, float(res["max_hp"]))
			node3d.set_hp_ratio(float(res["hp"]) / max_hp)
		EventBus.base_structure_damaged.emit(structure_id, float(res["hp"]), float(res["max_hp"]))
	return res


func repair_structure(
	structure_id: StringName,
	actor_id: StringName = &"",
	free_cost: bool = false
) -> Dictionary:
	if not grid.structures.has(structure_id):
		return {"ok": false, "reason": "Estructura no encontrada", "cost": 0}
	var cost: int = grid.compute_repair_cost(structure_id)
	if cost <= 0:
		return {"ok": false, "reason": "No necesita reparación", "cost": 0}

	if not free_cost:
		var paid: Dictionary = _request_consume_scrap(actor_id, cost)
		if not bool(paid["ok"]):
			return {"ok": false, "reason": "Chatarra insuficiente (%d requerida)" % cost, "cost": cost}

	var res: Dictionary = grid.repair_structure(structure_id)
	if not bool(res["repaired"]):
		return {"ok": false, "reason": "No se pudo reparar", "cost": cost}

	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	if node3d != null:
		node3d.set_hp_ratio(1.0)
	return {"ok": true, "reason": "", "cost": cost, "record": res["record"]}


func demolish_structure(
	structure_id: StringName,
	actor_id: StringName = &"",
	grant_refund: bool = true
) -> Dictionary:
	var res: Dictionary = grid.remove_structure(structure_id)
	if not bool(res["valid"]):
		return {"ok": false, "refund": 0, "record": {}}
	_despawn_structure_node(structure_id)
	var rec: Dictionary = res["record"] as Dictionary
	var refund: int = int(res["refund"])
	EventBus.base_structure_destroyed.emit(structure_id, rec["piece_id"] as StringName, rec["cell"] as Vector2i, int(rec["level"]))
	if grant_refund and refund > 0 and actor_id != &"":
		_req_seq += 1
		var pickup_id := StringName("baserefund_%d" % _req_seq)
		EventBus.loot_pickup_requested.emit(pickup_id, actor_id, grid.config.material_item_id, refund)
	return {"ok": true, "refund": refund, "record": rec}


func step_traps(delta: float) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var target_nodes: Array[Node] = []
	for group_name: StringName in [EntityTags.GROUP_ZOMBIE, EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(group_name):
			if node != null and is_instance_valid(node):
				target_nodes.append(node)
	var trap_ids: Array[StringName] = []
	for sid_var: Variant in structures_3d.keys():
		var node3d: BaseStructure3D = structures_3d[sid_var] as BaseStructure3D
		if node3d != null and node3d.piece_data != null and node3d.piece_data.is_trap:
			trap_ids.append(sid_var as StringName)

	for sid: StringName in trap_ids:
		var trap_node: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
		if trap_node == null:
			continue
		var res: Dictionary = trap_node.step_trap(delta, target_nodes)
		var wear: float = float(res.get("total_wear", 0.0))
		if wear > 0.0:
			damage_structure(sid, wear, &"trap_wear")


func export_state() -> Dictionary:
	return grid.to_dict()


func import_state(data: Dictionary) -> void:
	_clear_all_nodes()
	grid.from_dict(data)
	for sid_var: Variant in grid.structures.keys():
		_spawn_structure_node(grid.structures[sid_var] as Dictionary)


func _update_door_interaction() -> void:
	if interact_suppressed or _player_node == null or not is_instance_valid(_player_node) or EntityTags.is_actor_dead(_player_node):
		_set_highlighted_door(&"")
		return
	var near_door: StringName = find_nearest_door_id(_player_node.global_position, DOOR_INTERACT_RADIUS)
	_set_highlighted_door(near_door)
	if near_door != &"" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed(InputActions.INTERACT):
		toggle_door(near_door)


func _set_highlighted_door(door_id: StringName) -> void:
	if _highlighted_door_id != &"" and _highlighted_door_id != door_id:
		var prev_node: BaseStructure3D = structures_3d.get(_highlighted_door_id, null) as BaseStructure3D
		if prev_node != null:
			prev_node.set_prompt_visible(false)
	_highlighted_door_id = door_id
	if door_id != &"":
		var cur_node: BaseStructure3D = structures_3d.get(door_id, null) as BaseStructure3D
		if cur_node != null:
			cur_node.set_prompt_visible(true, "[E] Cerrar puerta" if cur_node.is_open else "[E] Abrir puerta")


func _request_consume_scrap(actor_id: StringName, amount: int) -> Dictionary:
	_req_seq += 1
	var req_id := StringName("basesup_%d" % _req_seq)
	_pending_supply_results.erase(req_id)
	EventBus.supply_consume_requested.emit(req_id, actor_id, grid.config.material_item_id, amount, true)
	var result: Dictionary = _pending_supply_results.get(req_id, {"ok": false, "consumed": 0}) as Dictionary
	_pending_supply_results.erase(req_id)
	return result


func _on_supply_consume_resolved(request_id: StringName, success: bool, consumed_amount: int) -> void:
	_pending_supply_results[request_id] = {"ok": success, "consumed": consumed_amount}


func _on_damage_requested(
	target_id: StringName,
	amount: float,
	source_id: StringName,
	_hit_position: Vector3,
	_is_melee: bool,
	_weapon_id: StringName = &""
) -> void:
	if grid.structures.has(target_id):
		damage_structure(target_id, amount, source_id)


func _on_world_state_reset() -> void:
	_clear_all_nodes()
	grid.clear()


func _spawn_structure_node(rec: Dictionary) -> void:
	if _structures_root == null or rec.is_empty():
		return
	var sid: StringName = rec["id"] as StringName
	var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
	if sid == &"" or piece == null:
		return
	if structures_3d.has(sid):
		_despawn_structure_node(sid)
	var node3d := BaseStructure3D.new()
	node3d.configure(rec, piece, grid.config)
	_structures_root.add_child(node3d)
	structures_3d[sid] = node3d


func _despawn_structure_node(structure_id: StringName) -> void:
	if _highlighted_door_id == structure_id:
		_highlighted_door_id = &""
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	structures_3d.erase(structure_id)
	if node3d != null and is_instance_valid(node3d):
		if node3d.get_parent() != null:
			node3d.get_parent().remove_child(node3d)
		node3d.queue_free()


func _clear_all_nodes() -> void:
	_highlighted_door_id = &""
	for sid_var: Variant in structures_3d.keys().duplicate():
		_despawn_structure_node(sid_var as StringName)
	structures_3d.clear()
