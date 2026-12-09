class_name SandboxBaseBridge
extends Node

## Pegamento de la escena entre construcción (`base/`), comunidad (`community/`) y progresión (`progression/`):
## cablea los proveedores del `BaseBuildController`, sincroniza planos desbloqueados por personaje activo
## y mantiene el cofre 3D y la zona de base alineados con la estructura registrada en `BaseService`.
## Vive en `scenes/` (raíz de composición) para que los módulos no se referencien entre sí.

signal zone_synced()

var _community: CommunityService
var _progression: ProgressionService
var _base: BaseService
var _build_controller: BaseBuildController
var _chest: BaseStashChest3D
var _player: PlayerCombatController
var _bound_events: Array[Array] = []


func setup(
	community: CommunityService,
	progression: ProgressionService,
	base: BaseService,
	build_controller: BaseBuildController,
	chest: BaseStashChest3D,
	player: PlayerCombatController
) -> void:
	_community = community
	_progression = progression
	_base = base
	_build_controller = build_controller
	_chest = chest
	_player = player
	_wire_build_controller()
	_community.base_zone_changed.connect(_on_base_zone_changed)
	_community.base_stash_chest_emergency_deploy_requested.connect(_on_emergency_chest_deploy_requested)
	_bound_events = SignalBinder.bind([
		[EventBus.character_effective_stats_updated, _on_character_effective_stats_updated],
		[EventBus.character_switched, _on_character_switched],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


## Nueva partida: entrega el cofre al protagonista y sincroniza zona y planos.
func on_new_game(main_id: StringName) -> void:
	_community.set_base_zone(false, Vector3.ZERO)
	_community.grant_stash_chest_to_character(main_id)
	sync_chest_and_zone()
	sync_blueprints(main_id)


func sync_blueprints(char_id: StringName) -> void:
	if char_id == &"" or _progression == null:
		_build_controller.set_unlocked_blueprints([])
		return
	var eff: Dictionary = _progression.get_effective_stats(char_id)
	_build_controller.set_unlocked_blueprints(eff.get("unlocked_blueprints", []) as Array)


func sync_chest_and_zone() -> void:
	var placed: bool = _community.base_placed
	var bpos: Vector3 = _community.base_position
	var chest_sid: StringName = &""
	var chest_yaw: float = 0.0
	if placed:
		var chest_ids: Array[StringName] = _base.grid.find_structure_ids_by_piece(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
		if not chest_ids.is_empty():
			chest_sid = chest_ids[0]
			var rec: Dictionary = _base.grid.get_structure(chest_sid)
			chest_yaw = BasePlacementRulesLogic.rot_steps_to_yaw(int(rec.get("rot_steps", 0)))
			bpos = _base.grid.get_structure_world_pos(rec)
	_chest.set_chest_active(placed, bpos, chest_sid, chest_yaw)


func _wire_build_controller() -> void:
	var chest_item: StringName = GameDataCatalog.BASE_STASH_CHEST_ITEM_ID
	_build_controller.active_actor_id_provider = func() -> StringName:
		return _community.roster.active_char_id
	_build_controller.scrap_count_provider = func() -> int:
		return _community.get_available_supply(&"mat_scrap", _community.roster.active_char_id, true)
	_build_controller.alloy_count_provider = func() -> int:
		return _community.get_available_supply(&"mat_alloy", _community.roster.active_char_id, true)
	_build_controller.item_owned_provider = func(item_id: StringName) -> bool:
		if item_id == chest_item:
			return _community.has_stash_chest_in_inventory(_community.roster.active_char_id)
		return true
	_build_controller.custom_place_commit_handler = func(piece_id: StringName, world_pos: Vector3, _structure_id: StringName) -> bool:
		if piece_id != chest_item:
			return false
		return _community.consume_stash_chest_from_inventory(_community.roster.active_char_id, world_pos)
	_build_controller.custom_demolish_validator = func(_structure_id: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != chest_item:
			return {"ok": false, "reason": "No disponible"}
		var chk: Dictionary = _community.can_pickup_stash_chest(_community.roster.active_char_id)
		return {"ok": bool(chk.get("allowed", false)), "reason": str(chk.get("reason", ""))}
	_build_controller.custom_demolish_commit_handler = func(_structure_id: StringName, piece_id: StringName) -> Dictionary:
		if piece_id != chest_item:
			return {"ok": false, "reason": "No disponible"}
		return _community.pickup_stash_chest_to_inventory(_community.roster.active_char_id, false)
	_build_controller.build_mode_changed.connect(func(is_building: bool) -> void:
		_player.set_build_mode_active(is_building)
	)


func _on_base_zone_changed(_placed: bool, _base_pos: Vector3) -> void:
	sync_chest_and_zone()
	zone_synced.emit()


func _on_emergency_chest_deploy_requested(world_pos: Vector3) -> void:
	if _base == null or _community == null:
		return
	var chest_item: StringName = GameDataCatalog.BASE_STASH_CHEST_ITEM_ID
	var existing_ids: Array[StringName] = _base.grid.find_structure_ids_by_piece(chest_item)
	if not existing_ids.is_empty():
		var existing_pos: Vector3 = _base.grid.get_structure_world_pos(_base.grid.get_structure(existing_ids[0]))
		_community.set_base_zone(true, existing_pos, true)
		return

	if _base.grid.structures.is_empty():
		_base.set_base_center(world_pos, false)

	var placed_pos: Vector3 = _try_deploy_emergency_chest_around(world_pos)
	if placed_pos == Vector3.INF and _base.grid.base_center.distance_squared_to(world_pos) > 0.01:
		placed_pos = _try_deploy_emergency_chest_around(_base.grid.base_center)
	if placed_pos == Vector3.INF:
		placed_pos = world_pos

	_community.set_base_zone(true, placed_pos, true)
	EventBus.system_notification.emit("Mochilas llenas: Cofre Base desplegado en el suelo")


func _try_deploy_emergency_chest_around(anchor_pos: Vector3) -> Vector3:
	var chest_item: StringName = GameDataCatalog.BASE_STASH_CHEST_ITEM_ID
	var origin_cell: Vector2i = BasePlacementRulesLogic.world_to_cell(anchor_pos, _base.grid.base_center, _base.grid.config)
	var actor_id: StringName = _community.roster.active_char_id
	for radius: int in range(0, 6):
		for dx: int in range(-radius, radius + 1):
			for dz: int in range(-radius, radius + 1):
				if radius > 0 and absi(dx) != radius and absi(dz) != radius:
					continue
				var cand := Vector2i(origin_cell.x + dx, origin_cell.y + dz)
				var res: Dictionary = _base.build_structure(chest_item, cand, 0, 0, actor_id, [], true)
				if bool(res.get("ok", false)):
					return _base.grid.get_structure_world_pos(res.get("record", {}) as Dictionary)
	return Vector3.INF


func _on_character_effective_stats_updated(char_id: StringName, eff_stats: Dictionary) -> void:
	if char_id != _community.roster.active_char_id:
		return
	_build_controller.set_unlocked_blueprints(eff_stats.get("unlocked_blueprints", []) as Array)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	sync_blueprints(new_active_id)


func _on_world_state_reset() -> void:
	_build_controller.set_unlocked_blueprints([])
	sync_chest_and_zone()
