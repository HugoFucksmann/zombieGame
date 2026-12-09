class_name BaseService
extends Node

## Servicio coordinador de escena para construcción, puertas, andamios, fosos, trampas, escombros y persistencia.
## Actúa como fachada de autoridad única (`execute_command`), cobra/reembolsa recursos vía `EventBus`,
## sincroniza `BaseGridLogic` con `BaseStructure3D` y delega reparación canalizada (`BaseRepairChannelLogic`),
## andamios (`BaseScaffoldCoordinator`) y peligros/escombros (`BaseHazardRunner`).

signal repair_channel_completed(actor_id: StringName, structure_id: StringName, ok: bool, message: String)

const DOOR_INTERACT_RADIUS: float = BaseInteractResolver.DOOR_INTERACT_RADIUS
const REPAIR_CHANNEL_DURATION: float = BaseRepairChannelLogic.DEFAULT_DURATION
const REPAIR_MAX_MOVE_DIST: float = BaseRepairChannelLogic.MAX_MOVE_DIST
const REPAIR_MAX_TARGET_DIST: float = BaseRepairChannelLogic.MAX_TARGET_DIST
const PIT_PLAYER_COOLDOWN: float = 1.6
const PIT_ZOMBIE_COOLDOWN: float = 1.2

var grid: BaseGridLogic = BaseGridLogic.new()
var structures_3d: Dictionary = {} # StringName (structure_id) -> BaseStructure3D
var debris_nodes: Dictionary = {} # StringName (debris_id) -> Node3D
var ghost_preview: BaseGhostPreview3D
var interact_suppressed: bool = false:
	set(v):
		if interact_suppressed == v:
			return
		interact_suppressed = v
		if interact_suppressed:
			_set_highlighted_interact(&"", &"")

var _repair_channels: BaseRepairChannelLogic = BaseRepairChannelLogic.new()
var _scaffolds: BaseScaffoldCoordinator = BaseScaffoldCoordinator.new()
var _hazards: BaseHazardRunner = BaseHazardRunner.new()

var _structures_root: Node3D
var _debris_root: Node3D
var _player_node: Node3D
var _highlighted_interact_id: StringName = &""
var _highlighted_interact_kind: StringName = &""
var _economy: BaseMaterialEconomy = BaseMaterialEconomy.new(grid)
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
		[EventBus.supply_consume_resolved, _economy.on_supply_consume_resolved],
		[EventBus.character_died_permanently, _on_character_died_permanently],
		[EventBus.character_switched, _on_character_switched],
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
			_scaffolds.sync_live_occupants(get_tree(), grid, _scaffold_ids, structures_3d)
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
	var actor_id: StringName = _resolve_actor_id(cmd)

	if action == &"toggle_scaffold":
		var sid := StringName(str(cmd.get("structure_id", "")))
		var scaf_res: Dictionary = _scaffolds.execute_toggle(
			sid, actor_id, grid, _scaffold_ids, structures_3d, Callable(self, "_find_actor_node"), _player_node
		)
		if bool(scaf_res.get("ok", false)) and actor_id != &"":
			cancel_repair_channel(actor_id, "Reparación cancelada al usar andamio")
		return scaf_res

	var validation: Dictionary = grid.validate_command(cmd, actor_positions, unlocked_blueprints)
	if not bool(validation["ok"]):
		return {"ok": false, "reason": str(validation.get("reason", "Comando inválido")), "record": {}, "refund": 0, "cost": 0}

	match action:
		&"place":
			return _cmd_place(cmd, validation, actor_id, free_cost, unlocked_blueprints)
		&"repair":
			return _cmd_repair(cmd, validation, actor_id, free_cost)
		&"demolish":
			return _cmd_demolish(cmd, actor_id)
		&"salvage_debris":
			return _cmd_salvage_debris(cmd, actor_id)
		&"toggle_door":
			return _cmd_toggle_door(cmd)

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
	var eff_actor_id: StringName = actor_id if actor_id != &"" else _resolve_actor_id()
	if eff_actor_id == &"" or structure_id == &"":
		return {"ok": false, "reason": "Actor o estructura inválida"}
	var check: Dictionary = grid.validate_command({"action": &"repair", "structure_id": structure_id})
	if not bool(check["ok"]):
		return {"ok": false, "reason": str(check.get("reason", "No requiere reparación"))}

	var actor_node: Node3D = _find_actor_node(eff_actor_id)
	var s_pos: Vector3 = grid.get_structure_world_pos(grid.get_structure(structure_id))
	var start_pos: Vector3 = actor_node.global_position if actor_node != null else s_pos
	if actor_node != null and SimLod.flat_distance(start_pos, s_pos) > REPAIR_MAX_TARGET_DIST:
		return {"ok": false, "reason": "Acercate más para reparar"}

	_repair_channels.start_channel(eff_actor_id, structure_id, start_pos, free_cost, REPAIR_CHANNEL_DURATION)
	return {"ok": true, "duration": REPAIR_CHANNEL_DURATION, "costs": check.get("costs", {})}


func cancel_repair_channel(actor_id: StringName, reason: String = "Reparación cancelada") -> bool:
	var res: Dictionary = _repair_channels.cancel_channel(actor_id, reason)
	if not bool(res.get("cancelled", false)):
		return false
	repair_channel_completed.emit(actor_id, res.get("structure_id", &"") as StringName, false, reason)
	return true


func get_channel_snapshot(actor_id: StringName) -> Dictionary:
	return _repair_channels.get_snapshot(actor_id)


func find_nearest_scaffold_id(world_pos: Vector3, max_dist: float = DOOR_INTERACT_RADIUS) -> StringName:
	return _scaffolds.find_nearest_scaffold_id(world_pos, _scaffold_ids, structures_3d, max_dist)


func has_active_interact_target() -> bool:
	return not interact_suppressed and _highlighted_interact_id != &""


func set_base_center(p_center: Vector3, sync_nav: bool = true) -> void:
	if grid.base_center.distance_squared_to(p_center) <= 0.0001:
		grid.base_center = p_center
		return
	grid.base_center = p_center
	if sync_nav:
		_sync_nav_graph()


func resolve_interact_target(
	player_pos: Vector3,
	look_origin: Vector3 = Vector3.ZERO,
	look_dir: Vector3 = Vector3.ZERO,
	aim_collider: Object = null
) -> Dictionary:
	return BaseInteractResolver.resolve(
		grid, _door_ids, _scaffold_ids, structures_3d, player_pos, look_origin, look_dir, aim_collider
	)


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
	if piece != null and piece.indestructible:
		return {"valid": false, "destroyed": false, "indestructible": true}
	if piece != null and piece.is_door and bool(current_rec.get("is_open", false)):
		return {"valid": false, "destroyed": false}

	var pre_damage_hp: float = float(current_rec.get("hp", 0.0))
	var will_destroy: bool = pre_damage_hp - amount <= 0.0 and amount > 0.0
	var scaffold_victims: Array[Node3D] = []
	if will_destroy and piece != null and piece.scaffold_enabled:
		scaffold_victims = _scaffolds.collect_actors(
			structure_id, get_tree(), grid, structures_3d, Callable(self, "_find_actor_node")
		)

	var res: Dictionary = grid.apply_damage(structure_id, amount)
	if not bool(res["valid"]):
		return res

	var rec: Dictionary = res["record"] as Dictionary
	var destroyed: bool = bool(res["destroyed"])
	if destroyed:
		_cancel_channels_for_structure(structure_id, "Estructura destruida")
		_scaffolds.apply_collapse_damage(scaffold_victims, grid.base_center)
		_despawn_structure_node(structure_id)
		var deb_rec: Dictionary = res.get("debris_record", {}) as Dictionary
		if not deb_rec.is_empty():
			_hazards.spawn_debris_node(deb_rec, _debris_root, debris_nodes, grid)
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
	var wear_events: Array[Dictionary] = _hazards.step_traps(delta, get_tree(), _trap_ids, structures_3d)
	for ev: Dictionary in wear_events:
		damage_structure(ev["structure_id"] as StringName, float(ev["wear"]), &"trap_wear")


func export_state() -> Dictionary:
	return grid.to_dict()


func import_state(data: Dictionary) -> void:
	_reset_runtime_state()
	grid.from_dict(data)
	for sid_var: Variant in grid.structures.keys():
		_spawn_structure_node(grid.structures[sid_var] as Dictionary)
	for did_var: Variant in grid.debris.keys():
		_hazards.spawn_debris_node(grid.debris[did_var] as Dictionary, _debris_root, debris_nodes, grid)
	_sync_nav_graph()


func restore_debris_records(records: Array[Dictionary]) -> void:
	if records.is_empty():
		return
	for drec: Dictionary in records:
		grid.restore_debris_record(drec)
	_hazards.sync_debris_nodes(_debris_root, debris_nodes, grid)


func _cmd_place(
	cmd: Dictionary,
	validation: Dictionary,
	actor_id: StringName,
	free_cost: bool,
	unlocked_blueprints: Array
) -> Dictionary:
	var piece_id := StringName(str(cmd.get("piece_id", "")))
	var cell: Vector2i = cmd.get("cell", Vector2i.ZERO) as Vector2i
	var level: int = int(cmd.get("level", 0))
	var rot_steps: int = int(cmd.get("rot_steps", 0))
	var costs: Dictionary = validation.get("costs", {}) as Dictionary
	var scrap_cost: int = int(costs.get("scrap", 0))
	var alloy_cost: int = int(costs.get("alloy", 0))
	if not free_cost:
		var pay_res: Dictionary = _economy.request_consume(actor_id, scrap_cost, alloy_cost)
		if not bool(pay_res["ok"]):
			return {"ok": false, "reason": str(pay_res["reason"]), "record": {}}
	var rec: Dictionary = grid.place_structure(piece_id, cell, level, rot_steps, &"", unlocked_blueprints)
	if rec.is_empty():
		if not free_cost and actor_id != &"":
			_economy.grant_refund(actor_id, grid.config.material_item_id, scrap_cost)
			_economy.grant_refund(actor_id, grid.config.advanced_material_item_id, alloy_cost)
		return {"ok": false, "reason": "No se pudo colocar la estructura", "record": {}}
	_hazards.sync_debris_nodes(_debris_root, debris_nodes, grid)
	_spawn_structure_node(rec)
	var sid: StringName = rec["id"] as StringName
	EventBus.base_structure_placed.emit(sid, piece_id, rec["cell"] as Vector2i, level)
	_sync_nav_graph()
	return {"ok": true, "reason": "", "record": rec}


func _cmd_repair(cmd: Dictionary, validation: Dictionary, actor_id: StringName, free_cost: bool) -> Dictionary:
	var sid := StringName(str(cmd.get("structure_id", "")))
	var costs: Dictionary = validation.get("costs", {}) as Dictionary
	var scrap_cost: int = int(costs.get("scrap", 0))
	var alloy_cost: int = int(costs.get("alloy", 0))
	if not free_cost:
		var pay_res: Dictionary = _economy.request_consume(actor_id, scrap_cost, alloy_cost)
		if not bool(pay_res["ok"]):
			return {"ok": false, "reason": str(pay_res["reason"]), "cost": scrap_cost, "costs": costs}
	var res: Dictionary = grid.repair_structure(sid)
	if not bool(res["repaired"]):
		if not free_cost and actor_id != &"":
			_economy.grant_refund(actor_id, grid.config.material_item_id, scrap_cost)
			_economy.grant_refund(actor_id, grid.config.advanced_material_item_id, alloy_cost)
		return {"ok": false, "reason": "No se pudo reparar", "cost": scrap_cost, "costs": costs}
	var node3d: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
	if node3d != null:
		node3d.set_hp_ratio(1.0)
		node3d.set_pit_exhausted(false)
	_sync_nav_graph()
	return {"ok": true, "reason": "", "cost": scrap_cost, "costs": costs, "record": res["record"]}


func _cmd_demolish(cmd: Dictionary, actor_id: StringName) -> Dictionary:
	var sid := StringName(str(cmd.get("structure_id", "")))
	var grant_refund: bool = bool(cmd.get("grant_refund", true))
	_scaffolds.eject_on_demolish(sid, get_tree(), grid, structures_3d, Callable(self, "_find_actor_node"))
	var res: Dictionary = grid.remove_structure(sid)
	if not bool(res["valid"]):
		return {"ok": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
	_cancel_channels_for_structure(sid, "Estructura demolida")
	_despawn_structure_node(sid)
	var rec: Dictionary = res["record"] as Dictionary
	var dem_piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
	if dem_piece != null and dem_piece.is_chest and grid.structures.is_empty() and grid.debris.is_empty():
		grid.base_center = Vector3.ZERO
	var refunds: Dictionary = res.get("refunds", {"scrap": int(res["refund"]), "alloy": 0}) as Dictionary
	EventBus.base_structure_destroyed.emit(sid, rec["piece_id"] as StringName, rec["cell"] as Vector2i, int(rec["level"]))
	_sync_nav_graph()
	if grant_refund and actor_id != &"":
		_economy.grant_refund(actor_id, grid.config.material_item_id, int(refunds.get("scrap", 0)))
		_economy.grant_refund(actor_id, grid.config.advanced_material_item_id, int(refunds.get("alloy", 0)))
	return {"ok": true, "refund": int(refunds.get("scrap", 0)), "refunds": refunds, "record": rec}


func _cmd_salvage_debris(cmd: Dictionary, actor_id: StringName) -> Dictionary:
	var did := StringName(str(cmd.get("debris_id", "")))
	var res: Dictionary = grid.salvage_debris(did)
	if not bool(res["valid"]):
		return {"ok": false, "refund": 0, "refunds": {"scrap": 0, "alloy": 0}, "record": {}}
	_hazards.despawn_debris_node(did, debris_nodes)
	var refunds: Dictionary = res.get("refunds", {"scrap": 0, "alloy": 0}) as Dictionary
	if actor_id != &"":
		_economy.grant_refund(actor_id, grid.config.material_item_id, int(refunds.get("scrap", 0)))
		_economy.grant_refund(actor_id, grid.config.advanced_material_item_id, int(refunds.get("alloy", 0)))
	return {"ok": true, "refund": int(refunds.get("scrap", 0)), "refunds": refunds, "record": res["record"]}


func _cmd_toggle_door(cmd: Dictionary) -> Dictionary:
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


func _step_pits(delta: float) -> void:
	if _hazards.step_pits(
		delta,
		get_tree(),
		grid,
		_pit_ids,
		structures_3d,
		PIT_ZOMBIE_COOLDOWN,
		PIT_PLAYER_COOLDOWN
	):
		_sync_nav_graph()


func _step_repair_channels(delta: float) -> void:
	var step_res: Dictionary = _repair_channels.step(
		delta,
		grid,
		Callable(self, "_get_repair_actor_state"),
		REPAIR_MAX_MOVE_DIST,
		REPAIR_MAX_TARGET_DIST
	)
	for cancel_ev: Dictionary in (step_res.get("cancelled", []) as Array):
		repair_channel_completed.emit(
			cancel_ev["actor_id"] as StringName,
			cancel_ev["structure_id"] as StringName,
			false,
			str(cancel_ev["reason"])
		)
	for comp_ev: Dictionary in (step_res.get("completed", []) as Array):
		var actor_id: StringName = comp_ev["actor_id"] as StringName
		var sid: StringName = comp_ev["structure_id"] as StringName
		var res: Dictionary = execute_command(
			{"action": &"repair", "structure_id": sid, "actor_id": actor_id},
			[],
			bool(comp_ev.get("free_cost", false))
		)
		var ok: bool = bool(res.get("ok", false))
		var rep_costs: Dictionary = res.get("costs", {}) as Dictionary
		var rep_scrap: int = int(rep_costs.get("scrap", res.get("cost", 0)))
		var rep_alloy: int = int(rep_costs.get("alloy", 0))
		var cost_txt: String = BaseGridLogic.format_material_pair(rep_scrap, rep_alloy)
		var msg: String = "Reparado (-%s)" % cost_txt if ok else str(res.get("reason", "No se pudo reparar"))
		repair_channel_completed.emit(actor_id, sid, ok, msg)


func _get_repair_actor_state(actor_id: StringName) -> Dictionary:
	var actor_node: Node3D = _find_actor_node(actor_id)
	if actor_node == null:
		return {}
	return {
		"dead": EntityTags.is_actor_dead(actor_node),
		"pos": actor_node.global_position,
	}


func _update_interaction() -> void:
	if interact_suppressed or _player_node == null or not is_instance_valid(_player_node) or EntityTags.is_actor_dead(_player_node):
		_set_highlighted_interact(&"", &"")
		return
	var player_pos: Vector3 = _player_node.global_position
	var player_id: StringName = _player_node.get_meta(EntityTags.META_ENTITY_ID, &"player") as StringName

	var look_origin: Vector3 = player_pos + Vector3(0.0, 1.35, 0.0)
	var look_dir: Vector3 = EntityTags.get_actor_aim_forward(_player_node)
	var aim_collider: Object = null

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		var center: Vector2 = vp.get_visible_rect().size * 0.5
		look_origin = cam.project_ray_origin(center)
		look_dir = cam.project_ray_normal(center)
		var world_3d: World3D = cam.get_world_3d()
		if world_3d != null:
			var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
			if space_state != null:
				var query := PhysicsRayQueryParameters3D.create(
					look_origin,
					look_origin + look_dir * 4.2,
					EntityTags.MASK_ACTOR_MOVE_ENV
				)
				query.collide_with_areas = true
				var ray_res: Dictionary = space_state.intersect_ray(query)
				if not ray_res.is_empty():
					aim_collider = ray_res.get("collider", null)

	var target: Dictionary = resolve_interact_target(player_pos, look_origin, look_dir, aim_collider)
	var target_id: StringName = target.get("id", &"") as StringName
	var target_kind: StringName = target.get("kind", &"") as StringName
	_set_highlighted_interact(target_id, target_kind)

	if target_id != &"" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed(InputActions.INTERACT):
		match target_kind:
			&"door":
				toggle_door(target_id)
			&"scaffold_down", &"scaffold_up":
				toggle_scaffold(target_id, player_id)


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


func _resolve_actor_id(cmd: Dictionary = {}) -> StringName:
	var explicit_id := StringName(str(cmd.get("actor_id", "")))
	if explicit_id != &"":
		return explicit_id
	if _player_node != null and is_instance_valid(_player_node):
		var meta_id := _player_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		if meta_id != &"":
			return meta_id
	return &""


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
	for cancel_ev: Dictionary in _repair_channels.cancel_for_structure(structure_id, reason):
		repair_channel_completed.emit(
			cancel_ev["actor_id"] as StringName,
			cancel_ev["structure_id"] as StringName,
			false,
			str(cancel_ev["reason"])
		)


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
	elif amount > 0.0 and _repair_channels.has_channel(target_id):
		cancel_repair_channel(target_id, "Reparación interrumpida por golpe")


func _reset_runtime_state() -> void:
	_clear_all_nodes()
	_repair_channels.clear()
	_hazards.reset()
	_economy.reset()
	_scaffold_sync_accum = 0.0


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	if dead_id == &"":
		return
	for sid_var: Variant in _scaffold_ids.keys():
		grid.remove_scaffold_occupant(sid_var as StringName, dead_id)
	cancel_repair_channel(dead_id, "Personaje fallecido")


func _on_character_switched(new_char_id: StringName, prev_char_id: StringName) -> void:
	if prev_char_id != &"" and prev_char_id != new_char_id:
		cancel_repair_channel(prev_char_id, "Cambio de personaje")
	if not _scaffold_ids.is_empty():
		_scaffolds.sync_live_occupants(get_tree(), grid, _scaffold_ids, structures_3d)


func _on_world_state_reset() -> void:
	_reset_runtime_state()
	grid.clear()
	_sync_nav_graph()


func _sync_nav_graph() -> void:
	var bounds: Dictionary = grid.compute_nav_sync_bounds()
	var anchor_cell: Vector2i = bounds["anchor_cell"] as Vector2i
	var sync_center: Vector3 = bounds["center"] as Vector3
	var sync_radius: float = float(bounds["radius"])
	EventBus.base_nav_edges_synced.emit(
		sync_center,
		grid.config.cell_size_m,
		sync_radius,
		grid.export_nav_edges(0, anchor_cell)
	)
	EventBus.base_nav_cells_synced.emit(
		sync_center,
		grid.config.cell_size_m,
		sync_radius,
		grid.export_nav_cells(0, anchor_cell)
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
		_hazards.despawn_debris_node(did_var as StringName, debris_nodes)
	debris_nodes.clear()
