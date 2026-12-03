extends Node3D

## Escena integradora de pruebas (composición raíz):
## Conecta combat/, progression/, community/, zombies/, world/, save/ y menus/ sin acoplarlos entre sí.

var _player: PlayerCombatController
var _progression: ProgressionService
var _community: CommunityService
var _zombies: ZombieService
var _world_atmosphere: WorldAtmosphereService
var _save: SaveService
var _base_stash_chest: BaseStashChest3D
var _ui: SandboxUiCoordinator

var _class_names: Dictionary = {}


func _ready() -> void:
	InputActions.ensure_registered()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	SandboxArenaBuilder.build(self, CommunityService.BASE_ZONE_RADIUS)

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

	_community.bind_player_node(_player)

	_base_stash_chest = BaseStashChest3D.new()
	_base_stash_chest.name = "BaseStashChest"
	_base_stash_chest.position = Vector3(-2.4, 0.0, 2.2)
	add_child(_base_stash_chest)

	var vfx_service := CombatVfxService.new()
	vfx_service.name = "CombatVfxService"
	add_child(vfx_service)

	var loot_spawner := SupplyLootSpawner.new()
	loot_spawner.name = "SupplyLootSpawner"
	add_child(loot_spawner)

	_zombies = ZombieService.new()
	_zombies.name = "ZombieService"
	add_child(_zombies)
	_zombies.sim.safe_zone_center = _community.base_position
	_zombies.sim.safe_zone_radius = CommunityService.BASE_ZONE_RADIUS
	_zombies.set_hostility_enabled(false)
	_zombies.spawn_test_population(196, Vector3.ZERO, 22.0, 140.0, 0.07)
	# Zombis visibles al frente para probar rápido común, tanque, ruido y desmembramiento
	_zombies.spawn_zombie(&"common", Vector3(-2.5, 0.05, -23.5))
	_zombies.spawn_zombie(&"common", Vector3(2.8, 0.05, -22.0))
	_zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, -26.0))
	_zombies.spawn_zombie(&"tank", Vector3(4.5, 0.05, -30.0))

	for cls: CharacterClassData in _progression.catalog.get_all():
		_class_names[cls.class_id] = "%s (%s)" % [cls.display_name, cls.specialty_label]

	_save = SaveService.new()
	_save.name = "SaveService"
	add_child(_save)
	_save.register_section(&"progression", Callable(_progression, "export_state"), Callable(_progression, "import_state"), 10)
	_save.register_section(&"community", Callable(_community, "export_state"), Callable(_community, "import_state"), 20)
	_save.register_section(&"player", Callable(_player, "export_state"), Callable(_player, "import_state"), 30)
	_save.register_section(&"zombies", Callable(_zombies, "export_state"), Callable(_zombies, "import_state"), 40)
	_save.register_section(&"world", Callable(_world_atmosphere, "export_state"), Callable(_world_atmosphere, "import_state"), 50)
	_save.summary_provider = Callable(self, "_build_save_summary")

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
		_class_names
	)
	_ui.main_character_confirmed.connect(_on_main_character_confirmed)


func _on_main_character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary) -> void:
	if _save != null:
		_save.playtime_sec = 0.0
		_save.tracking_playtime = true
	if _world_atmosphere != null:
		_world_atmosphere.reset_cycle()

	var main_tint: Color = GameDataCatalog.get_class_tint(class_id)
	var main_id: StringName = _community.recruit_survivor(display_name, class_id, rolled_stats, main_tint)
	_progression.register_character(main_id, class_id, rolled_stats)

	# Comunidad inicial de 7 miembros (clases repetibles incluidas) con tiradas propias
	var initial_recruits: Array[Dictionary] = [
		{"name": "Elena", "class": &"soldier", "color": Color(0.25, 0.50, 0.36, 1.0), "comp": true},
		{"name": "Marcus", "class": &"breacher", "comp": true},
		{"name": "Vera", "class": &"sniper", "comp": false},
		{"name": "Tomás", "class": &"raider", "comp": false},
		{"name": "Lucía", "class": &"hunter", "comp": false},
		{"name": "Dante", "class": &"gunslinger", "comp": false},
	]
	for rec: Dictionary in initial_recruits:
		var r_stats: Dictionary = StatUpgradeLogic.roll_all_stats()
		var r_class: StringName = rec["class"] as StringName
		var r_tint: Color = rec.get("color", GameDataCatalog.get_class_tint(r_class)) as Color
		var cid: StringName = _community.recruit_survivor(rec["name"], r_class, r_stats, r_tint)
		_progression.register_character(cid, r_class, r_stats)
		if bool(rec["comp"]):
			_community.toggle_companion(cid)

	_seed_starter_base_stash()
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


func _build_save_summary() -> Dictionary:
	var active_rec: Dictionary = _community.roster.members.get(_community.roster.active_char_id, {})
	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	return {
		"active_name": str(active_rec.get("name", "Superviviente")),
		"alive_count": _community.roster.get_alive_count(),
		"level": active_prog.level if active_prog != null else 1,
	}
