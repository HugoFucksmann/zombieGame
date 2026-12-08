class_name BaseService
extends Node

## Servicio coordinador de escena para construcción, puertas, andamios, fosos, trampas, escombros y persistencia.
## Actúa como autoridad única para comandos (`place`, `repair`, `demolish`, `toggle_door`, `toggle_scaffold`, `salvage_debris`),
## reparación canalizada interrumpible, cobra/reembolsa recursos vía `EventBus` y sincroniza `BaseGridLogic` con `BaseStructure3D`.

signal repair_channel_completed(actor_id: StringName, structure_id: StringName, ok: bool, message: String)

const DOOR_INTERACT_RADIUS: float = 2.8
const REPAIR_CHANNEL_DURATION: float = 1.6
const REPAIR_MAX_MOVE_DIST: float = 1.5
const REPAIR_MAX_TARGET_DIST: float = 4.6
const PIT_PLAYER_COOLDOWN: float = 1.6
const PIT_ZOMBIE_COOLDOWN: float = 1.2

var grid: BaseGridLogic = BaseGridLogic.new()
var structures_3d: Dictionary = {} # StringName (structure_id) -> BaseStructure3D
var debris_nodes: Dictionary = {} # StringName (debris_id) -> Node3D
var ghost_preview: BaseGhostPreview3D

static var _debris_mat: StandardMaterial3D
static var _debris_meshes: Array[BoxMesh] = []

var _structures_root: Node3D
var _debris_root: Node3D
var _player_node: Node3D
var _highlighted_interact_id: StringName = &""
var _highlighted_interact_kind: StringName = &""
var interact_suppressed: bool = false
var _pending_supply_results: Dictionary = {} # request_id -> {"ok": bool, "consumed": int}
var _req_seq: int = 0
var _pit_cooldowns: Dictionary = {} # "pit_id|actor_id" -> remaining_sec
var _repair_channels: Dictionary = {} # actor_id -> Dictionary
var _scaffold_sync_accum: float = 0.0
var _bound_events: Array[Array] = []
var _trap_ids: Dictionary = {} # StringName -> true
var _pit_ids: Dictionary = {} # StringName -> true
var _door_ids: Dictionary = {} # StringName -> true
var _scaffold_ids: Dictionary = {} # StringName -> true


func _ready() -> void:
	_structures_root = Node3D.new()
	_structures_root.name = "BaseStructures"
	add_child(_structures_root)

	_debris_root = Node3D.new()
	_debris_root.name = "BaseDebris"
	add_child(_debris_root)

	ghost_preview = BaseGhostPreview3D.new()
	ghost_preview.name = "BaseGhostPreview"
	add_child(ghost_preview)

	_bound_events = SignalBinder.bind([
		[EventBus.damage_requested, _on_damage_requested],
		[EventBus.supply_consume_resolved, _on_supply_consume_resolved],
		[EventBus.world_state_reset, _on_world_state_reset],
	])
	call_deferred("_sync_nav_graph")


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_player_node(player_node: Node3D) -> void:
	_player_node = player_node


func _physics_process(delta: float) -> void:
	step_traps(delta)
	_step_pits(delta)
	_step_repair_channels(delta)
	if not _scaffold_ids.is_empty():
		_scaffold_sync_accum += delta
		if _scaffold_sync_accum >= 0.2:
			_scaffold_sync_accum = 0.0
			_sync_live_scaffold_occupants()
	else:
		_scaffold_sync_accum = 0.0
	_update_interaction()


func initialize_starter_outpost() -> Array[Dictionary]:
	var seeded: Array[Dictionary] = grid.seed_starter_outpost()
	for rec: Dictionary in seeded:
		_spawn_structure_node(rec)
	_sync_nav_graph()
	return seeded


func execute_command(
	cmd: Dictionary,
	actor_positions: Array[Vector3] = [],
	free_cost: bool = false,
	unlocked_blueprints: Array = []
) -> Dictionary:
	var action := StringName(str(cmd.get("action", "")))
	var actor_id: StringName = StringName(str(cmd.get("actor_id", "")))

	if action == &"toggle_scaffold":
		var sid := StringName(str(cmd.get("structure_id", "")))
		return _execute_toggle_scaffold(sid, actor_id)

	var validation: Dictionary = grid.validate_command(cmd, actor_positions, unlocked_blueprints)
	if not bool(validation["ok"]):
		return {"ok": false, "reason": str(validation.get("reason", "Comando inválido")), "record": {}, "refund": 0, "cost": 0}

	match action:
		&"place":
			var piece_id := StringName(str(cmd.get("piece_id", "")))
			var cell: Vector2i = cmd.get("cell", Vector2i.ZERO) as Vector2i
			var level: int = int(cmd.get("level", 0))
			var rot_steps: int = int(cmd.get("rot_steps", 0))
			var costs: Dictionary = validation.get("costs", {}) as Dictionary
			var scrap_cost: int = int(costs.get("scrap", 0))
			var alloy_cost: int = int(costs.get("alloy", 0))
			if not free_cost:
				var pay_res: Dictionary = _request_consume_materials(actor_id, scrap_cost, alloy_cost)
				if not bool(pay_res["ok"]):
					return {"ok": false, "reason": str(pay_res["reason"]), "record": {}}
			var rec: Dictionary = grid.place_structure(piece_id, cell, level, rot_steps, &"", unlocked_blueprints)
			if rec.is_empty():
				if not free_cost and actor_id != &"":
					_grant_material_refund(actor_id, grid.config.material_item_id, scrap_cost)
					_grant_material_refund(actor_id, grid.config.advanced_material_item_id, alloy_cost)
				return {"ok": false, "reason": "No se pudo colocar la estructura", "record": {}}
			_sync_debris_nodes()
			_spawn_structure_node(rec)
			var sid: StringName = rec["id"] as StringName
			EventBus.base_structure_placed.emit(sid, piece_id, rec["cell"] as Vector2i, level)
			_sync_nav_graph()
			return {"ok": true, "reason": "", "record": rec}

		&"repair":
			var sid := StringName(str(cmd.get("structure_id", "")))
			var costs: Dictionary = validation.get("costs", {}) as Dictionary
			var scrap_cost: int = int(costs.get("scrap", 0))
			var alloy_cost: int = int(costs.get("alloy", 0))
			if not free_cost:
				var pay_res: Dictionary = _request_consume_materials(actor_id, scrap_cost, alloy_cost)
				if not bool(pay_res["ok"]):
					return {"ok": false, "reason": str(pay_res["reason"]), "cost": scrap_cost, "costs": costs}
			var res: Dictionary = grid.repair_structure(sid)
			if not bool(res["repaired"]):
				if not free_cost and actor_id != &"":
					_grant_material_refund(actor_id, grid.config.material_item_id, scrap_cost)
					_grant_material_refund(actor_id, grid.config.advanced_material_item_id, alloy_cost)
				return {"ok": false, "reason": "No se pudo reparar", "cost": scrap_cost, "costs": costs}
			var node3d: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
			if node3d != null:
				node3d.set_hp_ratio(1.0)
				node3d.set_pit_exhausted(false)
			_sync_nav_graph()
			return {"ok": true, "reason": "", "cost": scrap_cost, "costs": costs, "record": res["record"]}

		&"demolish":
			var sid := StringName(str(cmd.get("structure_id", "")))
			var grant_refund: bool = bool(cmd.get("grant_refund", true))
			_eject_scaffold_on_demolish(sid)
			var res: Dictionary = grid.remove_structure(sid)
			if not bool(res["valid"]):
				return {"ok": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
			_cancel_channels_for_structure(sid, "Estructura demolida")
			_despawn_structure_node(sid)
			var rec: Dictionary = res["record"] as Dictionary
			var refunds: Dictionary = res.get("refunds", {"scrap": int(res["refund"]), "alloy": 0}) as Dictionary
			EventBus.base_structure_destroyed.emit(sid, rec["piece_id"] as StringName, rec["cell"] as Vector2i, int(rec["level"]))
			_sync_nav_graph()
			if grant_refund and actor_id != &"":
				_grant_material_refund(actor_id, grid.config.material_item_id, int(refunds.get("scrap", 0)))
				_grant_material_refund(actor_id, grid.config.advanced_material_item_id, int(refunds.get("alloy", 0)))
			return {"ok": true, "refund": int(refunds.get("scrap", 0)), "refunds": refunds, "record": rec}

		&"salvage_debris":
			var did := StringName(str(cmd.get("debris_id", "")))
			var res: Dictionary = grid.salvage_debris(did)
			if not bool(res["valid"]):
				return {"ok": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
			_despawn_debris_node(did)
			var refunds: Dictionary = res.get("refunds", {"scrap": 0, "alloy": 0}) as Dictionary
			if actor_id != &"":
				_grant_material_refund(actor_id, grid.config.material_item_id, int(refunds.get("scrap", 0)))
				_grant_material_refund(actor_id, grid.config.advanced_material_item_id, int(refunds.get("alloy", 0)))
			return {"ok": true, "refund": int(refunds.get("scrap", 0)), "refunds": refunds, "record": res["record"]}

		&"toggle_door":
			var sid := StringName(str(cmd.get("structure_id", "")))
			var res: Dictionary = grid.toggle_door(sid)
			if not bool(res["valid"]):
				return {"ok": false, "is_open": false}
			var is_open: bool = bool(res["is_open"])
			var node3d: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
			if node3d != null:
				node3d.set_door_open(is_open)
				if sid == _highlighted_interact_id:
					node3d.set_prompt_visible(true, "[E] Cerrar puerta" if is_open else "[E] Abrir puerta")
			_sync_nav_graph()
			return {"ok": true, "is_open": is_open, "record": res["record"]}

	return {"ok": false, "reason": "Comando no soportado"}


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
	return execute_command(
		{
			"action": &"place",
			"piece_id": piece_id,
			"cell": cell,
			"level": level,
			"rot_steps": rot_steps,
			"actor_id": actor_id,
		},
		actor_positions,
		free_cost,
		unlocked_blueprints
	)


func toggle_door(structure_id: StringName) -> bool:
	var res: Dictionary = execute_command({"action": &"toggle_door", "structure_id": structure_id})
	return bool(res.get("ok", false))


func toggle_scaffold(structure_id: StringName, actor_id: StringName = &"") -> Dictionary:
	return execute_command({"action": &"toggle_scaffold", "structure_id": structure_id, "actor_id": actor_id})


func salvage_debris(debris_id: StringName, actor_id: StringName = &"") -> Dictionary:
	return execute_command({"action": &"salvage_debris", "debris_id": debris_id, "actor_id": actor_id})


func start_repair_channel(
	actor_id: StringName,
	structure_id: StringName,
	free_cost: bool = false
) -> Dictionary:
	if actor_id == &"" or structure_id == &"":
		return {"ok": false, "reason": "Actor o estructura inválida"}
	var check: Dictionary = grid.validate_command({"action": &"repair", "structure_id": structure_id})
	if not bool(check["ok"]):
		return {"ok": false, "reason": str(check.get("reason", "No requiere reparación"))}

	var actor_node: Node3D = _find_actor_node(actor_id)
	var start_pos: Vector3 = actor_node.global_position if actor_node != null else grid.get_structure_world_pos(grid.get_structure(structure_id))
	var s_pos: Vector3 = grid.get_structure_world_pos(grid.get_structure(structure_id))
	if actor_node != null and SimLod.flat_distance(start_pos, s_pos) > REPAIR_MAX_TARGET_DIST:
		return {"ok": false, "reason": "Acercate más para reparar"}

	_repair_channels[actor_id] = {
		"actor_id": actor_id,
		"structure_id": structure_id,
		"elapsed": 0.0,
		"duration": REPAIR_CHANNEL_DURATION,
		"start_pos": start_pos,
		"free_cost": free_cost,
	}
	return {"ok": true, "duration": REPAIR_CHANNEL_DURATION, "costs": check.get("costs", {})}


func cancel_repair_channel(actor_id: StringName, reason: String = "Reparación cancelada") -> bool:
	if not _repair_channels.has(actor_id):
		return false
	var ch: Dictionary = _repair_channels[actor_id] as Dictionary
	_repair_channels.erase(actor_id)
	repair_channel_completed.emit(actor_id, ch.get("structure_id", &"") as StringName, false, reason)
	return true


func get_channel_snapshot(actor_id: StringName) -> Dictionary:
	if actor_id == &"" or not _repair_channels.has(actor_id):
		return {"active": false, "structure_id": &"", "progress": 0.0, "elapsed": 0.0, "duration": REPAIR_CHANNEL_DURATION}
	var ch: Dictionary = _repair_channels[actor_id] as Dictionary
	var dur: float = maxf(0.1, float(ch.get("duration", REPAIR_CHANNEL_DURATION)))
	var el: float = float(ch.get("elapsed", 0.0))
	return {
		"active": true,
		"structure_id": ch.get("structure_id", &""),
		"progress": clampf(el / dur, 0.0, 1.0),
		"elapsed": el,
		"duration": dur,
	}


func find_nearest_door_id(world_pos: Vector3, max_dist: float = DOOR_INTERACT_RADIUS) -> StringName:
	if _door_ids.is_empty():
		return &""
	var best_id: StringName = &""
	var best_sq: float = max_dist * max_dist
	for sid_var: Variant in _door_ids.keys():
		if not grid.structures.has(sid_var):
			continue
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		var door_pos: Vector3 = grid.get_structure_world_pos(rec) + Vector3(0.0, 1.0, 0.0)
		if absf(world_pos.y - float(rec["level"]) * grid.config.level_height_m) > 1.8:
			continue
		var d_sq: float = SimLod.flat_distance_sq(world_pos, door_pos)
		if d_sq <= best_sq:
			best_sq = d_sq
			best_id = sid_var as StringName
	return best_id


func find_nearest_scaffold_id(world_pos: Vector3, max_dist: float = DOOR_INTERACT_RADIUS) -> StringName:
	if _scaffold_ids.is_empty():
		return &""
	var best_id: StringName = &""
	var best_sq: float = max_dist * max_dist
	for sid_var: Variant in _scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d == null or node3d.piece_data == null or not node3d.piece_data.scaffold_enabled:
			continue
		if node3d.is_world_pos_on_scaffold(world_pos):
			return sid_var as StringName
		var base_pos: Vector3 = node3d.global_position if node3d.is_inside_tree() else node3d.position
		var rear_ladder_pos: Vector3 = base_pos + Vector3(0.0, 0.0, 1.45).rotated(Vector3.UP, node3d.rotation.y)
		if absf(world_pos.y - base_pos.y) > 1.8:
			continue
		var d_sq: float = SimLod.flat_distance_sq(world_pos, rear_ladder_pos)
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

	var pre_damage_hp: float = float(current_rec.get("hp", 0.0))
	var will_destroy: bool = pre_damage_hp - amount <= 0.0 and amount > 0.0
	var scaffold_victims: Array[Node3D] = []
	if will_destroy and piece != null and piece.scaffold_enabled:
		scaffold_victims = _collect_scaffold_actors(structure_id)

	var res: Dictionary = grid.apply_damage(structure_id, amount)
	if not bool(res["valid"]):
		return res

	var rec: Dictionary = res["record"] as Dictionary
	var destroyed: bool = bool(res["destroyed"])
	if destroyed:
		_cancel_channels_for_structure(structure_id, "Estructura destruida")
		_apply_scaffold_collapse_damage(scaffold_victims)
		_despawn_structure_node(structure_id)
		var deb_rec: Dictionary = res.get("debris_record", {}) as Dictionary
		if not deb_rec.is_empty():
			_spawn_debris_node(deb_rec)
		var world_pos: Vector3 = grid.get_structure_world_pos(rec)
		EventBus.base_structure_destroyed.emit(structure_id, rec["piece_id"] as StringName, rec["cell"] as Vector2i, int(rec["level"]))
		EventBus.entity_died.emit(structure_id, EntityTags.TYPE_BASE_STRUCTURE, world_pos)
	else:
		var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
		if node3d != null:
			var max_hp: float = maxf(1.0, float(res["max_hp"]))
			node3d.set_hp_ratio(float(res["hp"]) / max_hp)
		EventBus.base_structure_damaged.emit(structure_id, float(res["hp"]), float(res["max_hp"]))
	_sync_nav_graph()
	return res


func repair_structure(
	structure_id: StringName,
	actor_id: StringName = &"",
	free_cost: bool = false
) -> Dictionary:
	return execute_command(
		{"action": &"repair", "structure_id": structure_id, "actor_id": actor_id},
		[],
		free_cost
	)


func demolish_structure(
	structure_id: StringName,
	actor_id: StringName = &"",
	grant_refund: bool = true
) -> Dictionary:
	return execute_command(
		{
			"action": &"demolish",
			"structure_id": structure_id,
			"actor_id": actor_id,
			"grant_refund": grant_refund,
		}
	)


func step_traps(delta: float) -> void:
	if _trap_ids.is_empty():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var target_nodes: Array[Node] = []
	for group_name: StringName in [EntityTags.GROUP_ZOMBIE, EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(group_name):
			var n3 := node as Node3D
			if n3 == null or not is_instance_valid(n3) or not n3.visible:
				continue
			if EntityTags.is_actor_dead(n3) or EntityTags.is_actor_invulnerable(n3):
				continue
			target_nodes.append(n3)

	for sid_var: Variant in _trap_ids.keys().duplicate():
		var sid := sid_var as StringName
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
	_reset_runtime_state()
	grid.from_dict(data)
	for sid_var: Variant in grid.structures.keys():
		_spawn_structure_node(grid.structures[sid_var] as Dictionary)
	for did_var: Variant in grid.debris.keys():
		_spawn_debris_node(grid.debris[did_var] as Dictionary)
	_sync_nav_graph()


func _step_pits(delta: float) -> void:
	if not _pit_cooldowns.is_empty():
		var expired: Array[String] = []
		for k_var: Variant in _pit_cooldowns.keys():
			var rem: float = float(_pit_cooldowns[k_var]) - delta
			if rem <= 0.0:
				expired.append(str(k_var))
			else:
				_pit_cooldowns[k_var] = rem
		for ek: String in expired:
			_pit_cooldowns.erase(ek)

	if _pit_ids.is_empty():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var pit_ids: Array[StringName] = []
	for sid_var: Variant in _pit_ids.keys():
		if not grid.structures.has(sid_var):
			continue
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		if not grid.is_pit_exhausted(rec):
			pit_ids.append(sid_var as StringName)
	if pit_ids.is_empty():
		return

	var zombies: Array[Node3D] = []
	for z_var: Variant in tree.get_nodes_in_group(EntityTags.GROUP_ZOMBIE):
		var zn := z_var as Node3D
		if zn != null and is_instance_valid(zn) and zn.visible and not EntityTags.is_actor_dead(zn):
			zombies.append(zn)
	var allies: Array[Node3D] = []
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for a_var: Variant in tree.get_nodes_in_group(grp):
			var an := a_var as Node3D
			if an != null and is_instance_valid(an) and an.visible and not EntityTags.is_actor_dead(an):
				allies.append(an)

	var half_xz: float = grid.config.cell_size_m * 0.46
	var nav_dirty: bool = false

	for pid: StringName in pit_ids:
		if not grid.structures.has(pid):
			continue
		var rec: Dictionary = grid.structures[pid] as Dictionary
		if grid.is_pit_exhausted(rec):
			continue
		var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
		var center: Vector3 = grid.get_structure_world_pos(rec)
		var pit_node: BaseStructure3D = structures_3d.get(pid, null) as BaseStructure3D

		for zn: Node3D in zombies:
			if not grid.structures.has(pid) or grid.is_pit_exhausted(grid.structures[pid] as Dictionary):
				break
			var zid: StringName = zn.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if zid == &"":
				continue
			var ck: String = "%s|%s" % [String(pid), String(zid)]
			if _pit_cooldowns.has(ck):
				continue
			var zpos: Vector3 = zn.global_position if zn.is_inside_tree() else zn.position
			if absf(zpos.x - center.x) > half_xz or absf(zpos.z - center.z) > half_xz or absf(zpos.y - center.y) > 0.75:
				continue

			_pit_cooldowns[ck] = piece.pit_trap_sec + PIT_ZOMBIE_COOLDOWN
			EventBus.pit_trap_triggered.emit(
				pid, zid, center, piece.pit_trap_sec, piece.pit_tank_trap_sec, piece.pit_player_damage
			)
			var fall_res: Dictionary = grid.record_pit_fall(pid)
			if bool(fall_res.get("exhausted", false)):
				if pit_node != null:
					pit_node.set_pit_exhausted(true)
				nav_dirty = true

		for an: Node3D in allies:
			if EntityTags.is_actor_invulnerable(an):
				continue
			var aid: StringName = an.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if aid == &"":
				continue
			var ack: String = "%s|%s" % [String(pid), String(aid)]
			if _pit_cooldowns.has(ack):
				continue
			var apos: Vector3 = an.global_position if an.is_inside_tree() else an.position
			if absf(apos.x - center.x) > half_xz or absf(apos.z - center.z) > half_xz or absf(apos.y - center.y) > 0.75:
				continue

			_pit_cooldowns[ack] = PIT_PLAYER_COOLDOWN
			EventBus.damage_requested.emit(aid, piece.pit_player_damage, pid, center, true, &"")
			EventBus.entity_slow_requested.emit(aid, piece.trap_slow_factor, piece.trap_slow_duration_sec)

	if nav_dirty:
		_sync_nav_graph()


func _step_repair_channels(delta: float) -> void:
	if _repair_channels.is_empty():
		return
	for actor_var: Variant in _repair_channels.keys().duplicate():
		var actor_id := actor_var as StringName
		var ch: Dictionary = _repair_channels[actor_id] as Dictionary
		var sid := ch.get("structure_id", &"") as StringName
		if not grid.structures.has(sid):
			cancel_repair_channel(actor_id, "Estructura destruida")
			continue

		var actor_node: Node3D = _find_actor_node(actor_id)
		if actor_node != null:
			if EntityTags.is_actor_dead(actor_node):
				cancel_repair_channel(actor_id, "Reparación cancelada")
				continue
			var start_pos: Vector3 = ch.get("start_pos", Vector3.ZERO) as Vector3
			if SimLod.flat_distance(actor_node.global_position, start_pos) > REPAIR_MAX_MOVE_DIST:
				cancel_repair_channel(actor_id, "Reparación cancelada por movimiento")
				continue
			var s_pos: Vector3 = grid.get_structure_world_pos(grid.get_structure(sid))
			if SimLod.flat_distance(actor_node.global_position, s_pos) > REPAIR_MAX_TARGET_DIST:
				cancel_repair_channel(actor_id, "Demasiado lejos para reparar")
				continue

		var elapsed: float = float(ch.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.1, float(ch.get("duration", REPAIR_CHANNEL_DURATION)))
		ch["elapsed"] = elapsed
		if elapsed >= dur:
			_repair_channels.erase(actor_id)
			var res: Dictionary = execute_command(
				{"action": &"repair", "structure_id": sid, "actor_id": actor_id},
				[],
				bool(ch.get("free_cost", false))
			)
			var ok: bool = bool(res.get("ok", false))
			var rep_costs: Dictionary = res.get("costs", {}) as Dictionary
			var rep_scrap: int = int(rep_costs.get("scrap", res.get("cost", 0)))
			var rep_alloy: int = int(rep_costs.get("alloy", 0))
			var cost_txt: String = BaseGridLogic.format_material_pair(rep_scrap, rep_alloy)
			var msg: String = "Reparado (-%s)" % cost_txt if ok else str(res.get("reason", "No se pudo reparar"))
			repair_channel_completed.emit(actor_id, sid, ok, msg)


func _execute_toggle_scaffold(sid: StringName, p_actor_id: StringName) -> Dictionary:
	if sid == &"" or not grid.has_scaffold(sid):
		return {"ok": false, "reason": "Andamio no encontrado"}
	var node3d: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
	if node3d == null:
		return {"ok": false, "reason": "Andamio no disponible"}

	var actor_id: StringName = p_actor_id
	var actor_node: Node3D = _find_actor_node(actor_id)
	if actor_node == null and _player_node != null and is_instance_valid(_player_node):
		actor_node = _player_node
		actor_id = _player_node.get_meta(EntityTags.META_ENTITY_ID, &"player") as StringName
	if actor_id == &"":
		actor_id = &"player"

	var on_scaffold: bool = false
	for occ_sid_var: Variant in _scaffold_ids.keys():
		if grid.get_scaffold_occupants(occ_sid_var as StringName).has(actor_id):
			on_scaffold = true
			break
	if not on_scaffold and actor_node != null and node3d.is_world_pos_on_scaffold(actor_node.global_position):
		on_scaffold = true

	if on_scaffold:
		for occ_sid_var: Variant in _scaffold_ids.keys():
			grid.remove_scaffold_occupant(occ_sid_var as StringName, actor_id)
		if actor_node != null:
			actor_node.global_position = node3d.get_scaffold_ground_exit_world_pos()
			EntityTags.reset_actor_velocity(actor_node)
		return {"ok": true, "on_scaffold": false, "structure_id": sid}

	if not grid.can_enter_scaffold(sid, actor_id):
		return {"ok": false, "reason": "Andamio lleno (máx. 2)"}
	grid.add_scaffold_occupant(sid, actor_id)
	if actor_node != null:
		actor_node.global_position = node3d.get_scaffold_deck_world_pos()
		EntityTags.reset_actor_velocity(actor_node)
	return {"ok": true, "on_scaffold": true, "structure_id": sid}


func _sync_live_scaffold_occupants() -> void:
	if _scaffold_ids.is_empty():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var actors: Array[Node3D] = []
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(grp):
			var n3 := node as Node3D
			if n3 != null and is_instance_valid(n3) and n3.visible and not EntityTags.is_actor_dead(n3):
				actors.append(n3)
	for an: Node3D in actors:
		var aid: StringName = an.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		if aid == &"":
			continue
		var matched_sid: StringName = &""
		for sid_var: Variant in _scaffold_ids.keys():
			var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
			if node3d != null and node3d.is_world_pos_on_scaffold(an.global_position):
				matched_sid = sid_var as StringName
				break
		for sid_var: Variant in _scaffold_ids.keys():
			var sid := sid_var as StringName
			if sid == matched_sid:
				grid.add_scaffold_occupant(sid, aid)
			else:
				grid.remove_scaffold_occupant(sid, aid)


func _collect_scaffold_actors(structure_id: StringName) -> Array[Node3D]:
	var victims: Array[Node3D] = []
	var seen: Dictionary = {}
	for aid: StringName in grid.get_scaffold_occupants(structure_id):
		var an: Node3D = _find_actor_node(aid)
		if an != null and is_instance_valid(an) and not EntityTags.is_actor_dead(an):
			seen[an.get_instance_id()] = true
			victims.append(an)
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	var tree: SceneTree = get_tree()
	if node3d != null and tree != null:
		for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
			for node: Node in tree.get_nodes_in_group(grp):
				var n3 := node as Node3D
				if n3 == null or not is_instance_valid(n3) or EntityTags.is_actor_dead(n3):
					continue
				if seen.has(n3.get_instance_id()):
					continue
				if node3d.is_world_pos_on_scaffold(n3.global_position):
					seen[n3.get_instance_id()] = true
					victims.append(n3)
	return victims


func _apply_scaffold_collapse_damage(victims: Array[Node3D]) -> void:
	for actor_node: Node3D in victims:
		if actor_node == null or not is_instance_valid(actor_node) or EntityTags.is_actor_dead(actor_node):
			continue
		var aid: StringName = actor_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		var ground_y: float = grid.base_center.y + 0.05
		var pos: Vector3 = actor_node.global_position
		actor_node.global_position = Vector3(pos.x, ground_y, pos.z)
		EntityTags.reset_actor_velocity(actor_node)
		var cur_hp: float = EntityTags.get_actor_current_hp(actor_node)
		var fall_dmg: float = maxf(1.0, cur_hp * 0.5) if cur_hp > 0.0 else 50.0
		if aid != &"":
			EventBus.damage_requested.emit(
				aid,
				fall_dmg,
				EntityTags.SOURCE_HIGH_WALL_COLLAPSE,
				actor_node.global_position,
				false,
				&""
			)


func _eject_scaffold_on_demolish(structure_id: StringName) -> void:
	var victims: Array[Node3D] = _collect_scaffold_actors(structure_id)
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	for actor_node: Node3D in victims:
		if actor_node == null or not is_instance_valid(actor_node):
			continue
		if node3d != null:
			actor_node.global_position = node3d.get_scaffold_ground_exit_world_pos()
		else:
			var p: Vector3 = actor_node.global_position
			actor_node.global_position = Vector3(p.x, grid.base_center.y + 0.05, p.z)
		EntityTags.reset_actor_velocity(actor_node)


func _update_interaction() -> void:
	if interact_suppressed or _player_node == null or not is_instance_valid(_player_node) or EntityTags.is_actor_dead(_player_node):
		_set_highlighted_interact(&"", &"")
		return
	var player_pos: Vector3 = _player_node.global_position
	var player_id: StringName = _player_node.get_meta(EntityTags.META_ENTITY_ID, &"player") as StringName

	# Prioridad 1: si ya está sobre un andamio, permitir bajar con [E]
	for sid_var: Variant in _scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d != null and node3d.is_world_pos_on_scaffold(player_pos):
			_set_highlighted_interact(sid_var as StringName, &"scaffold_down")
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed(InputActions.INTERACT):
				toggle_scaffold(sid_var as StringName, player_id)
			return

	var near_door: StringName = find_nearest_door_id(player_pos, DOOR_INTERACT_RADIUS)
	if near_door != &"":
		_set_highlighted_interact(near_door, &"door")
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed(InputActions.INTERACT):
			toggle_door(near_door)
		return

	var near_scaffold: StringName = find_nearest_scaffold_id(player_pos, DOOR_INTERACT_RADIUS)
	if near_scaffold != &"":
		_set_highlighted_interact(near_scaffold, &"scaffold_up")
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed(InputActions.INTERACT):
			toggle_scaffold(near_scaffold, player_id)
		return

	_set_highlighted_interact(&"", &"")


func _set_highlighted_interact(struct_id: StringName, kind: StringName) -> void:
	if _highlighted_interact_id == struct_id and _highlighted_interact_kind == kind:
		return
	if _highlighted_interact_id != &"" and _highlighted_interact_id != struct_id:
		var prev_node: BaseStructure3D = structures_3d.get(_highlighted_interact_id, null) as BaseStructure3D
		if prev_node != null:
			prev_node.set_prompt_visible(false)
	_highlighted_interact_id = struct_id
	_highlighted_interact_kind = kind
	if struct_id != &"":
		var cur_node: BaseStructure3D = structures_3d.get(struct_id, null) as BaseStructure3D
		if cur_node != null:
			match kind:
				&"door":
					cur_node.set_prompt_visible(true, "[E] Cerrar puerta" if cur_node.is_open else "[E] Abrir puerta")
				&"scaffold_down":
					cur_node.set_prompt_visible(true, "[E] Bajar del andamio")
				&"scaffold_up":
					cur_node.set_prompt_visible(true, "[E] Subir al andamio")


func _find_actor_node(actor_id: StringName) -> Node3D:
	if actor_id == &"":
		return null
	if _player_node != null and is_instance_valid(_player_node) and _player_node.get_meta(EntityTags.META_ENTITY_ID, &"") == actor_id:
		return _player_node
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(grp):
			var n3 := node as Node3D
			if n3 != null and is_instance_valid(n3) and n3.get_meta(EntityTags.META_ENTITY_ID, &"") == actor_id:
				return n3
	return null


func _cancel_channels_for_structure(structure_id: StringName, reason: String) -> void:
	for actor_var: Variant in _repair_channels.keys().duplicate():
		var ch: Dictionary = _repair_channels[actor_var] as Dictionary
		if ch.get("structure_id", &"") == structure_id:
			cancel_repair_channel(actor_var as StringName, reason)


func _request_consume_materials(actor_id: StringName, scrap_cost: int, alloy_cost: int) -> Dictionary:
	if alloy_cost > 0:
		var paid_alloy: Dictionary = _request_consume_supply(actor_id, grid.config.advanced_material_item_id, alloy_cost)
		if not bool(paid_alloy["ok"]):
			return {"ok": false, "reason": "Aleación insuficiente (%d requerida)" % alloy_cost}
	if scrap_cost > 0:
		var paid_scrap: Dictionary = _request_consume_supply(actor_id, grid.config.material_item_id, scrap_cost)
		if not bool(paid_scrap["ok"]):
			if alloy_cost > 0:
				_grant_material_refund(actor_id, grid.config.advanced_material_item_id, alloy_cost)
			return {"ok": false, "reason": "Chatarra insuficiente (%d requerida)" % scrap_cost}
	return {"ok": true, "reason": ""}


func _request_consume_supply(actor_id: StringName, item_id: StringName, amount: int) -> Dictionary:
	_req_seq += 1
	var req_id := StringName("basesup_%d" % _req_seq)
	_pending_supply_results.erase(req_id)
	EventBus.supply_consume_requested.emit(req_id, actor_id, item_id, amount, true)
	var result: Dictionary = _pending_supply_results.get(req_id, {"ok": false, "consumed": 0}) as Dictionary
	_pending_supply_results.erase(req_id)
	return result


func _grant_material_refund(actor_id: StringName, item_id: StringName, amount: int) -> void:
	if amount <= 0 or actor_id == &"":
		return
	_req_seq += 1
	var pickup_id := StringName("baserefund_%d" % _req_seq)
	EventBus.loot_pickup_requested.emit(pickup_id, actor_id, item_id, amount)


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
	elif amount > 0.0 and _repair_channels.has(target_id):
		cancel_repair_channel(target_id, "Reparación interrumpida por golpe")


func _reset_runtime_state() -> void:
	_clear_all_nodes()
	_repair_channels.clear()
	_pit_cooldowns.clear()
	_pending_supply_results.clear()
	_scaffold_sync_accum = 0.0


func _on_world_state_reset() -> void:
	_reset_runtime_state()
	grid.clear()
	_sync_nav_graph()


func _sync_nav_graph() -> void:
	EventBus.base_nav_edges_synced.emit(
		grid.base_center,
		grid.config.cell_size_m,
		grid.config.build_radius_m,
		grid.export_nav_edges(0)
	)
	EventBus.base_nav_cells_synced.emit(
		grid.base_center,
		grid.config.cell_size_m,
		grid.config.build_radius_m,
		grid.export_nav_cells(0)
	)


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
	node3d.configure(rec, piece, grid.config, grid.base_center)
	_structures_root.add_child(node3d)
	structures_3d[sid] = node3d
	if piece.is_trap:
		_trap_ids[sid] = true
	if piece.is_pit:
		_pit_ids[sid] = true
	if piece.is_door:
		_door_ids[sid] = true
	if piece.scaffold_enabled:
		_scaffold_ids[sid] = true


func _despawn_structure_node(structure_id: StringName) -> void:
	if _highlighted_interact_id == structure_id:
		_highlighted_interact_id = &""
		_highlighted_interact_kind = &""
	_trap_ids.erase(structure_id)
	_pit_ids.erase(structure_id)
	_door_ids.erase(structure_id)
	_scaffold_ids.erase(structure_id)
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	structures_3d.erase(structure_id)
	if node3d != null and is_instance_valid(node3d):
		if node3d.get_parent() != null:
			node3d.get_parent().remove_child(node3d)
		node3d.queue_free()


static func _ensure_debris_resources() -> void:
	if _debris_mat == null:
		_debris_mat = StandardMaterial3D.new()
		_debris_mat.albedo_color = Color(0.28, 0.25, 0.22, 1.0)
		_debris_mat.roughness = 0.94
	if _debris_meshes.is_empty():
		for i: int in range(3):
			var bm := BoxMesh.new()
			bm.size = Vector3(0.42 - float(i) * 0.05, 0.14, 0.26)
			_debris_meshes.append(bm)


func _spawn_debris_node(drec: Dictionary) -> void:
	if _debris_root == null or drec.is_empty():
		return
	var did: StringName = drec.get("id", &"") as StringName
	if did == &"":
		return
	if debris_nodes.has(did):
		_despawn_debris_node(did)

	_ensure_debris_resources()

	var deb := Node3D.new()
	deb.name = String(did)
	deb.position = grid.get_structure_world_pos(drec)
	deb.rotation.y = BasePlacementRulesLogic.rot_steps_to_yaw(int(drec.get("rot_steps", 0)))
	deb.set_meta(EntityTags.META_ENTITY_ID, did)

	var is_edge: bool = int(drec.get("edge_axis", -1)) >= 0
	var count: int = _debris_meshes.size()
	for i: int in range(count):
		var chunk := MeshInstance3D.new()
		chunk.mesh = _debris_meshes[i]
		var ox: float = (-0.52 + float(i) * 0.52) if is_edge else (-0.35 + float(i) * 0.35)
		var oz: float = 0.08 * float((i % 2) * 2 - 1) if is_edge else (-0.28 + float(i) * 0.26)
		chunk.position = Vector3(ox, 0.07, oz)
		chunk.rotation_degrees = Vector3(0.0, 18.0 * float(i - 1), 6.0 * float((i % 2) * 2 - 1))
		chunk.material_override = _debris_mat
		deb.add_child(chunk)

	_debris_root.add_child(deb)
	debris_nodes[did] = deb


func _despawn_debris_node(debris_id: StringName) -> void:
	var node: Node3D = debris_nodes.get(debris_id, null) as Node3D
	debris_nodes.erase(debris_id)
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()


func _sync_debris_nodes() -> void:
	for did_var: Variant in debris_nodes.keys().duplicate():
		if not grid.debris.has(did_var):
			_despawn_debris_node(did_var as StringName)
	for did_var: Variant in grid.debris.keys():
		if not debris_nodes.has(did_var):
			_spawn_debris_node(grid.debris[did_var] as Dictionary)


func _clear_all_nodes() -> void:
	_highlighted_interact_id = &""
	_highlighted_interact_kind = &""
	_trap_ids.clear()
	_pit_ids.clear()
	_door_ids.clear()
	_scaffold_ids.clear()
	for sid_var: Variant in structures_3d.keys().duplicate():
		_despawn_structure_node(sid_var as StringName)
	structures_3d.clear()
	for did_var: Variant in debris_nodes.keys().duplicate():
		_despawn_debris_node(did_var as StringName)
	debris_nodes.clear()
