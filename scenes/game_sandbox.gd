extends Node3D

## Escena integradora de pruebas (composición raíz):
## Conecta combat/, progression/, community/, zombies/, world/, save/ y menus/ sin acoplarlos entre sí.

var _player: PlayerCombatController
var _progression: ProgressionService
var _community: CommunityService
var _zombies: ZombieService
var _world_atmosphere: WorldAtmosphereService
var _world_chunks: WorldChunkService
var _world_terrain: WorldChunkTerrainService
var _save: SaveService
var _base: BaseService
var _build_controller: BaseBuildController
var _base_stash_chest: BaseStashChest3D
var _ui: SandboxUiCoordinator
var _bound_events: Array[Array] = []


func _ready() -> void:
	InputActions.ensure_registered()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	SandboxArenaBuilder.setup_environment(self)

	_progression = ProgressionService.new()
	_progression.name = "ProgressionService"
	add_child(_progression)

	_community = CommunityService.new()
	_community.name = "CommunityService"
	add_child(_community)

	_player = PlayerCombatController.new()
	_player.name = "Player"
	_player.position = Vector3(0.0, 0.1, 0.0)
	_player.set_physics_process(false)
	add_child(_player)

	_world_atmosphere = WorldAtmosphereService.new()
	_world_atmosphere.name = "WorldAtmosphereService"
	_world_atmosphere.follow_target = _player
	add_child(_world_atmosphere)
	_world_atmosphere.bind_environment(
		get_node_or_null("WorldEnvironment") as WorldEnvironment,
		get_node_or_null("SunLight") as DirectionalLight3D
	)

	var reticle_hud := WeaponReticleHud.new()
	reticle_hud.name = "WeaponReticleHud"
	reticle_hud.visible = false
	add_child(reticle_hud)
	reticle_hud.bind_player(_player)

	_community.bind_player_node(_player)

	_base_stash_chest = BaseStashChest3D.new()
	_base_stash_chest.name = "BaseStashChest"
	add_child(_base_stash_chest)
	_base_stash_chest.set_chest_active(false, Vector3.ZERO)

	var vfx_service := CombatVfxService.new()
	vfx_service.name = "CombatVfxService"
	add_child(vfx_service)
	vfx_service.bind_player(_player)

	var projectile_service := CombatProjectileService.new()
	projectile_service.name = "CombatProjectileService"
	add_child(projectile_service)

	# Sin SupplyLootSpawner: el botín proviene únicamente de cajas y contenedores del mundo
	_community.set_base_zone(false, Vector3.ZERO, false)

	_zombies = ZombieService.new()
	_zombies.name = "ZombieService"
	add_child(_zombies)
	_zombies.set_hostility_enabled(false)

	_world_chunks = WorldChunkService.new()
	_world_chunks.name = "WorldChunkService"
	_world_chunks.streaming_enabled = false
	_world_chunks.follow_target = _player

	_world_terrain = WorldChunkTerrainService.new()
	_world_terrain.name = "WorldChunkTerrainService"
	_world_terrain.bind_chunk_service(_world_chunks)
	add_child(_world_terrain)
	add_child(_world_chunks)

	_base = BaseService.new()
	_base.name = "BaseService"
	add_child(_base)
	_base.bind_player_node(_player)

	_build_controller = BaseBuildController.new()
	_build_controller.name = "BaseBuildController"
	add_child(_build_controller)
	_build_controller.bind_services(_base, _player)
	_build_controller.active_actor_id_provider = func() -> StringName:
		return _community.roster.active_char_id if _community != null else &""
	_build_controller.scrap_count_provider = func() -> int:
		return _community.get_available_supply(&"mat_scrap", _community.roster.active_char_id, true) if _community != null else 0
	_build_controller.alloy_count_provider = func() -> int:
		return _community.get_available_supply(&"mat_alloy", _community.roster.active_char_id, true) if _community != null else 0
	_build_controller.item_owned_provider = func(item_id: StringName) -> bool:
		if _community == null:
			return false
		if item_id == GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return _community.has_stash_chest_in_inventory(_community.roster.active_char_id)
		return true
	_build_controller.custom_place_commit_handler = func(piece_id: StringName, world_pos: Vector3, _structure_id: StringName) -> bool:
		if _community == null or piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return false
		return _community.consume_stash_chest_from_inventory(_community.roster.active_char_id, world_pos)
	_build_controller.custom_demolish_validator = func(_structure_id: StringName, piece_id: StringName) -> Dictionary:
		if _community == null or piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		var chk: Dictionary = _community.can_pickup_stash_chest(_community.roster.active_char_id)
		return {"ok": bool(chk.get("allowed", false)), "reason": str(chk.get("reason", ""))}
	_build_controller.custom_demolish_commit_handler = func(_structure_id: StringName, piece_id: StringName) -> Dictionary:
		if _community == null or piece_id != GameDataCatalog.BASE_STASH_CHEST_ITEM_ID:
			return {"ok": false, "reason": "No disponible"}
		return _community.pickup_stash_chest_to_inventory(_community.roster.active_char_id, false)
	_build_controller.build_mode_changed.connect(func(is_building: bool) -> void:
		if _player != null:
			_player.set_build_mode_active(is_building)
	)
	_community.base_zone_changed.connect(_on_base_zone_changed)

	_save = SaveService.new()
	_save.name = "SaveService"
	add_child(_save)
	_save.register_section(&"progression", Callable(_progression, "export_state"), Callable(_progression, "import_state"), 10)
	_save.register_section(&"community", Callable(_community, "export_state"), Callable(_community, "import_state"), 20)
	_save.register_section(&"player", Callable(_player, "export_state"), Callable(_player, "import_state"), 30)
	_save.register_section(&"zombies", Callable(_zombies, "export_state"), Callable(_zombies, "import_state"), 40)
	_save.register_section(&"base", Callable(_base, "export_state"), Callable(_base, "import_state"), 45)
	_save.register_section(&"world", Callable(_world_atmosphere, "export_state"), Callable(_world_atmosphere, "import_state"), 50)
	_save.register_section(&"world_chunks", Callable(_world_chunks, "export_state"), Callable(_world_chunks, "import_state"), 55)
	_save.summary_provider = Callable(self, "_build_save_summary")
	_save.can_autosave_provider = Callable(self, "_can_autosave")

	_ui = SandboxUiCoordinator.new()
	_ui.name = "SandboxUiCoordinator"
	add_child(_ui)
	_ui.setup(
		_community,
		_progression,
		_save,
		_zombies,
		_player,
		reticle_hud,
		_base_stash_chest,
		_base,
		_build_controller
	)
	_ui.main_character_confirmed.connect(_on_main_character_confirmed)
	_bound_events = SignalBinder.bind([
		[EventBus.character_effective_stats_updated, _on_character_effective_stats_updated],
		[EventBus.character_switched, _on_character_switched],
		[EventBus.load_game_completed, _on_load_game_completed],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _on_main_character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary) -> void:
	if _save != null:
		_save.playtime_sec = 0.0
		_save.tracking_playtime = true
		_save.autosave.reset(1)
	if _world_atmosphere != null:
		_world_atmosphere.reset_cycle()

	var safe_skin: StringName = skin_id if skin_id != &"" else GameDataCatalog.DEFAULT_SKIN_ID
	var main_tint: Color = GameDataCatalog.get_skin_tint(safe_skin)
	var main_id: StringName = _community.recruit_survivor(display_name, safe_skin, rolled_stats, main_tint)
	_progression.register_character(main_id, rolled_stats)

	# Comunidad inicial: protagonista + 1 acompañante con kit común y arma melee distinta
	var comp_skin: StringName = &"survivor_06" if safe_skin != &"survivor_06" else GameDataCatalog.pick_random_skin_id(safe_skin)
	var comp_tint: Color = GameDataCatalog.get_skin_tint(comp_skin)
	var comp_stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var comp_id: StringName = _community.recruit_survivor(
		"Elena",
		comp_skin,
		comp_stats,
		comp_tint,
		GameDataCatalog.COMPANION_STARTER_MELEE_ID
	)
	var spawn_pos := Vector3(0.0, 0.1, 0.0)
	if _player != null:
		_player.global_position = spawn_pos
		_player.velocity = Vector3.ZERO
	_progression.register_character(comp_id, comp_stats)
	_community.toggle_companion(comp_id, true)

	_community.set_base_zone(false, Vector3.ZERO)
	_community.grant_stash_chest_to_character(main_id)
	_sync_base_chest_and_zone()
	_sync_build_blueprints(main_id)
	if _world_terrain != null:
		_world_terrain.set_initial_spawn_clear_zone(spawn_pos, 16.0)
	if _zombies != null:
		_zombies.set_initial_spawn_exclusion(spawn_pos, 18.0)
		_zombies.set_hostility_enabled(true)
	if _world_chunks != null:
		_world_chunks.streaming_enabled = true
		_world_chunks.step_streaming_now(true)
	if _player != null:
		_player.set_physics_process(true)
	_ui.on_game_started()


func _can_autosave() -> bool:
	if _community == null or _community.roster.get_alive_count() <= 0:
		return false
	if _ui != null and _ui.is_game_over_visible():
		return false
	return true


func _build_save_summary() -> Dictionary:
	var active_rec: Dictionary = _community.roster.members.get(_community.roster.active_char_id, {})
	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	var day_num: int = 1
	if _world_atmosphere != null and _world_atmosphere.logic != null:
		day_num = maxi(1, _world_atmosphere.logic.day_count)
	return {
		"active_name": str(active_rec.get("name", "Superviviente")),
		"alive_count": _community.roster.get_alive_count(),
		"level": active_prog.level if active_prog != null else 1,
		"day": day_num,
	}


func _sync_build_blueprints(char_id: StringName) -> void:
	if _build_controller == null:
		return
	if char_id == &"" or _progression == null:
		_build_controller.set_unlocked_blueprints([])
		return
	var eff: Dictionary = _progression.get_effective_stats(char_id)
	_build_controller.set_unlocked_blueprints(eff.get("unlocked_blueprints", []) as Array)


func _on_character_effective_stats_updated(char_id: StringName, eff_stats: Dictionary) -> void:
	if _build_controller == null or _community == null:
		return
	if char_id != _community.roster.active_char_id:
		return
	_build_controller.set_unlocked_blueprints(eff_stats.get("unlocked_blueprints", []) as Array)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_sync_build_blueprints(new_active_id)


func _on_base_zone_changed(_placed: bool, _base_pos: Vector3) -> void:
	_sync_base_chest_and_zone()
	if _ui != null:
		_ui.refresh_all()


func _sync_base_chest_and_zone() -> void:
	var placed: bool = _community != null and _community.base_placed
	var bpos: Vector3 = _community.base_position if _community != null else Vector3.ZERO
	var chest_sid: StringName = &""
	var chest_yaw: float = 0.0
	if placed and _base != null:
		var chest_ids: Array[StringName] = _base.grid.find_structure_ids_by_piece(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID)
		if not chest_ids.is_empty():
			chest_sid = chest_ids[0]
			var rec: Dictionary = _base.grid.get_structure(chest_sid)
			chest_yaw = BasePlacementRulesLogic.rot_steps_to_yaw(int(rec.get("rot_steps", 0)))
			bpos = _base.grid.get_structure_world_pos(rec)
	if _base_stash_chest != null:
		_base_stash_chest.set_chest_active(placed, bpos, chest_sid, chest_yaw)


func _on_load_game_completed(_slot_name: String, success: bool, _message: String) -> void:
	if not success:
		return
	if _world_terrain != null:
		_world_terrain.clear_initial_spawn_clear_zone()
	if _zombies != null:
		_zombies.clear_initial_spawn_exclusion()
		_zombies.set_hostility_enabled(true)
	_reconcile_legacy_base_chest()
	_sync_base_chest_and_zone()
	if _world_chunks != null:
		_world_chunks.streaming_enabled = true
		_world_chunks.step_streaming_now(true)
	if _player != null:
		_player.velocity = Vector3.ZERO
		if _player.global_position.y < -1.0:
			_player.global_position.y = 0.1
		_player.set_physics_process(true)
	if _ui != null:
		_ui.refresh_all()


func _reconcile_legacy_base_chest() -> void:
	if _community == null or _base == null or not _community.base_placed:
		return
	if not _base.grid.find_structure_ids_by_piece(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID).is_empty():
		return
	var origin_cell: Vector2i = BasePlacementRulesLogic.world_to_cell(
		_community.base_position, _base.grid.base_center, _base.grid.config
	)
	var chosen_cell: Vector2i = origin_cell
	var found_free: bool = false
	for r: int in range(4):
		for dx: int in range(-r, r + 1):
			for dz: int in range(-r, r + 1):
				var cand := origin_cell + Vector2i(dx, dz)
				if bool(_base.grid.can_place(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, cand, 0)["ok"]):
					chosen_cell = cand
					found_free = true
					break
			if found_free:
				break
		if found_free:
			break
	if found_free:
		var res: Dictionary = _base.build_structure(GameDataCatalog.BASE_STASH_CHEST_ITEM_ID, chosen_cell, 0, 0, &"", [], true)
		if bool(res.get("ok", false)):
			_community.set_base_zone(true, _base.grid.cell_to_world(chosen_cell, 0), true)


func _on_world_state_reset() -> void:
	if _build_controller != null:
		_build_controller.set_unlocked_blueprints([])
	_sync_base_chest_and_zone()
