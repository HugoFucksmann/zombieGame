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

	SandboxArenaBuilder.build(self, CommunityService.BASE_ZONE_RADIUS, false)

	_progression = ProgressionService.new()
	_progression.name = "ProgressionService"
	add_child(_progression)

	_community = CommunityService.new()
	_community.name = "CommunityService"
	add_child(_community)

	_player = PlayerCombatController.new()
	_player.name = "Player"
	_player.position = Vector3(0.0, 0.1, 0.0)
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
	_base_stash_chest.position = Vector3(-2.4, 0.0, 2.2)
	add_child(_base_stash_chest)

	var vfx_service := CombatVfxService.new()
	vfx_service.name = "CombatVfxService"
	add_child(vfx_service)
	vfx_service.bind_player(_player)

	var projectile_service := CombatProjectileService.new()
	projectile_service.name = "CombatProjectileService"
	add_child(projectile_service)

	var loot_spawner := SupplyLootSpawner.new()
	loot_spawner.name = "SupplyLootSpawner"
	add_child(loot_spawner)

	_zombies = ZombieService.new()
	_zombies.name = "ZombieService"
	add_child(_zombies)
	_zombies.sim.safe_zone_center = _community.base_position
	_zombies.sim.safe_zone_radius = CommunityService.BASE_ZONE_RADIUS
	_zombies.set_hostility_enabled(false)
	# Zombis visibles al frente para probar rápido común, tanque, ruido y desmembramiento
	_zombies.spawn_zombie(&"common", Vector3(-2.5, 0.05, -23.5))
	_zombies.spawn_zombie(&"common", Vector3(2.8, 0.05, -22.0))
	_zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, -26.0))
	_zombies.spawn_zombie(&"tank", Vector3(4.5, 0.05, -30.0))

	_world_chunks = WorldChunkService.new()
	_world_chunks.name = "WorldChunkService"
	_world_chunks.base_center = _community.base_position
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
	_build_controller.build_mode_changed.connect(func(is_building: bool) -> void:
		if _player != null:
			_player.set_build_mode_active(is_building)
	)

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
	_progression.register_character(comp_id, comp_stats)
	_community.toggle_companion(comp_id)

	_seed_starter_base_stash()
	if _base != null:
		_base.initialize_starter_outpost()
	_sync_build_blueprints(main_id)
	_zombies.set_hostility_enabled(true)
	_ui.on_game_started()


func _seed_starter_base_stash() -> void:
	var tmpls: Dictionary = _community.get_item_templates()
	var starter_items: Array[StringName] = [
		&"eq_head_riot",
		&"eq_body_heavy",
		&"eq_legs_cargo",
		&"eq_feet_boots",
		&"mod_suppressor",
		&"mod_red_dot",
		&"mod_mag_extended",
		&"mod_bipod",
		&"med_painkiller",
	]
	for item_id: StringName in starter_items:
		if tmpls.has(item_id):
			var inst := ItemInstanceLogic.new(_community.id_gen.next_id(&"itm"), item_id, 1)
			_community.base_stash.add_item(inst, tmpls)
	if tmpls.has(&"mat_scrap"):
		_community.base_stash.grid.add_stackable(&"mat_scrap", 200, tmpls, _community.id_gen)
	if tmpls.has(&"mat_alloy"):
		_community.base_stash.grid.add_stackable(&"mat_alloy", 80, tmpls, _community.id_gen)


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


func _on_world_state_reset() -> void:
	if _build_controller != null:
		_build_controller.set_unlocked_blueprints([])
