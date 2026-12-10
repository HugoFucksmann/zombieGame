extends Node3D

## Escena integradora de pruebas (composición raíz):
## Conecta combat/, progression/, community/, mutants/, world/, save/ y menus/ sin acoplarlos entre sí.

var _player: PlayerCombatController
var _progression: ProgressionService
var _community: CommunityService
var _weapon_table: SandboxWeaponTable
var _mutants: MutantService
var _world_atmosphere: WorldAtmosphereService
var _world_chunks: WorldChunkService
var _world_terrain: WorldChunkTerrainService
var _save: SaveService
var _base: BaseService
var _build_controller: BaseBuildController
var _base_bridge: SandboxBaseBridge
var _base_stash_chest: BaseStashChest3D
var _audio: AudioService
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
	_player.position = Vector3(0.0, 0.1, 0.0)  # se recoloca al empezar la partida (ver spawn_pos)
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

	_weapon_table = SandboxWeaponTable.new()
	_weapon_table.name = "WeaponTable"
	_weapon_table.position = Vector3(0.0, 0.0, -5.0)
	add_child(_weapon_table)
	_weapon_table.build()
	_weapon_table.equip_requested.connect(_on_weapon_table_equip_requested)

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

	_audio = AudioService.new()
	_audio.name = "AudioService"
	add_child(_audio)
	_audio.bind_player(_player)

	_community.set_base_zone(false, Vector3.ZERO, false)

	_mutants = MutantService.new()
	_mutants.name = "MutantService"
	add_child(_mutants)
	_mutants.set_hostility_enabled(false)

	_world_chunks = WorldChunkService.new()
	_world_chunks.name = "WorldChunkService"
	_world_chunks.streaming_enabled = false
	_world_chunks.follow_target = _player

	_world_terrain = WorldChunkTerrainService.new()
	_world_terrain.name = "WorldChunkTerrainService"
	_world_terrain.bind_chunk_service(_world_chunks)
	_world_terrain.can_recruit_provider = Callable(self, "_can_recruit_survivor")
	_world_terrain.survivor_rescue_requested.connect(_on_world_survivor_rescue_requested)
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
	_base_bridge = SandboxBaseBridge.new()
	_base_bridge.name = "SandboxBaseBridge"
	add_child(_base_bridge)
	_base_bridge.setup(_community, _progression, _base, _build_controller, _base_stash_chest, _player)

	_save = SaveService.new()
	_save.name = "SaveService"
	add_child(_save)
	_save.register_section(&"progression", Callable(_progression, "export_state"), Callable(_progression, "import_state"), 10)
	_save.register_section(&"community", Callable(_community, "export_state"), Callable(_community, "import_state"), 20)
	_save.register_section(&"player", Callable(_player, "export_state"), Callable(_player, "import_state"), 30)
	_save.register_section(&"mutants", Callable(_mutants, "export_state"), Callable(_mutants, "import_state"), 40)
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
		_mutants,
		_player,
		reticle_hud,
		_base_stash_chest,
		_base,
		_build_controller,
		_world_terrain
	)
	_ui.main_character_confirmed.connect(_on_main_character_confirmed)
	_ui.menu_window_opened.connect(_audio.notify_menu_opened)
	_ui.menu_window_closed.connect(_audio.notify_menu_closed)
	_base_bridge.zone_synced.connect(_on_base_zone_synced)
	_bound_events = SignalBinder.bind([
		[EventBus.load_game_completed, _on_load_game_completed],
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
	if _world_chunks != null and _world_chunks.config != null and _world_chunks.config.city != null:
		spawn_pos = _world_chunks.config.city.player_spawn
	if _player != null:
		_player.global_position = spawn_pos
		_player.velocity = Vector3.ZERO
	_progression.register_character(comp_id, comp_stats)
	_community.toggle_companion(comp_id, true)

	_base_bridge.on_new_game(main_id)
	if _world_terrain != null:
		_world_terrain.set_initial_spawn_clear_zone(spawn_pos, 16.0)
	if _mutants != null:
		_mutants.set_initial_spawn_exclusion(spawn_pos, 18.0)
		_mutants.set_hostility_enabled(true)
	if _world_chunks != null:
		_world_chunks.streaming_enabled = true
		_world_chunks.step_streaming_now(true)
	if _player != null:
		_player.set_physics_process(true)
	if _audio != null:
		_audio.set_gameplay_active(true)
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


func _on_base_zone_synced() -> void:
	if _ui != null:
		_ui.refresh_all()


func _on_load_game_completed(_slot_name: String, success: bool, _message: String) -> void:
	if not success:
		return
	if _world_terrain != null:
		_world_terrain.clear_initial_spawn_clear_zone()
	if _mutants != null:
		_mutants.clear_initial_spawn_exclusion()
		_mutants.set_hostility_enabled(true)
	_base_bridge.sync_chest_and_zone()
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


func _can_recruit_survivor() -> bool:
	return _community != null and _community.roster.get_alive_count() < CommunityRosterLogic.MAX_ALIVE_MEMBERS


func _on_world_survivor_rescue_requested(
	chunk_coord: Vector2i,
	encounter_key: StringName,
	survivor_profile: Dictionary
) -> void:
	if _community == null or _progression == null:
		return
	var display_name: String = str(survivor_profile.get("name", "Superviviente"))
	if not _can_recruit_survivor():
		EventBus.system_notification.emit("Comunidad completa (8/8). No hay espacio para %s" % display_name)
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = maxi(1, int(survivor_profile.get("seed", 1)))
	var rolled_stats: Dictionary = StatUpgradeLogic.roll_all_stats(rng)
	var skin_id: StringName = GameDataCatalog.resolve_skin_id(survivor_profile.get("skin_id", ""))
	var tint: Color = survivor_profile.get("tint_color", GameDataCatalog.get_skin_tint(skin_id)) as Color
	var melee_id: StringName = StringName(str(survivor_profile.get("melee_id", GameDataCatalog.COMPANION_STARTER_MELEE_ID)))

	var char_id: StringName = _community.recruit_survivor(display_name, skin_id, rolled_stats, tint, melee_id)
	if char_id == &"":
		return
	_progression.register_character(char_id, rolled_stats)
	if _world_chunks != null:
		_world_chunks.mark_encounter_resolved(chunk_coord, encounter_key)

	if _community.roster.companion_ids.size() < CommunityRosterLogic.MAX_COMPANIONS:
		_community.toggle_companion(char_id, true)
		EventBus.system_notification.emit("%s rescatado y unido a tu expedición" % display_name)
	else:
		EventBus.system_notification.emit("%s rescatado y enviado al campamento" % display_name)

	if _ui != null:
		_ui.refresh_all()


## Mesa de armas: entrega el arma elegida directamente a la ranura activa (a distancia) o a la de cuerpo a cuerpo,
## sin pasar por la mochila (que suele estar llena); la que llevaba se queda "en la mesa". Suma munición para probarla.
func _on_weapon_table_equip_requested(weapon_id: StringName, is_melee: bool) -> void:
	var char_id: StringName = _community.roster.active_char_id
	var inv: CharacterInventoryLogic = _community.get_inventory(char_id)
	if inv == null:
		return
	var held: StringName = inv.get_equipped_melee_id() if is_melee else inv.get_equipped_ranged_id()
	var display: String = GameDataCatalog.get_weapon_display_name(weapon_id)
	if held == weapon_id:
		EventBus.system_notification.emit("Ya llevas equipado: %s" % display)
		return
	if is_melee:
		inv.melee_weapon = ItemInstanceLogic.new(inv.id_gen.next_id(&"mel"), weapon_id, 1)
	else:
		var data: RangedWeaponData = inv.templates.get(weapon_id, null) as RangedWeaponData
		if data == null:
			return
		var inst := ItemInstanceLogic.new(inv.id_gen.next_id(&"wpn"), weapon_id, 1, data.magazine_size)
		if inv.active_ranged_slot == 1:
			inv.secondary_weapon = inst
		else:
			inv.primary_weapon = inst
		inv.add_ammo(weapon_id, 60)
	_community.publish_inventory(char_id, inv)
	EventBus.system_notification.emit("Equipado: %s" % display)
