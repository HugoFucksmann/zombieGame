class_name TestServicesIntegration
extends TestCaseBase

const TEST_INT_SAVE_DIR: String = "user://test_integration_saves_tmp"


func run() -> void:
	_test_progression_service_flow_and_persistence()
	_test_community_service_lifecycle_and_events()
	_test_full_save_service_multi_module_roundtrip()
	_test_menu_router_windows_and_pause()
	_test_hud_compass_base_beacon_and_world_region()


func _mount_root(root_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)
	return root


func _unmount_root(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()


func _test_progression_service_flow_and_persistence() -> void:
	var base_reset_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestProgRoot")

	var prog := ProgressionService.new()
	root.add_child(prog)

	# Bonos de equipamiento recibidos antes de register_character se aplican al registrar
	EventBus.character_loadout_updated.emit(&"c_pre", {
		"equipment_modifiers": {&"max_hp_bonus": 20.0}
	})
	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	stats[StatDefinitionData.STAT_CARRY_CAPACITY] = 10
	var c_pre: CharacterProgressionLogic = prog.register_character(&"c_pre", stats)
	var c_other: CharacterProgressionLogic = prog.register_character(&"c_other", stats)
	assert_true(float(c_pre.compute_effective_stats()["max_hp"]) > float(c_other.compute_effective_stats()["max_hp"]), "applies pre-cached equipment bonus on register_character")

	EventBus.character_switched.emit(&"c_pre", &"")
	assert_eq(prog.active_char_id, &"c_pre", "character_switched updates active_char_id")

	var unlocked_events: Array[StringName] = []
	var stat_events: Array[StringName] = []
	var skill_cb := func(cid: StringName, skill_id: StringName, _rank: int) -> void:
		if cid == &"c_pre":
			unlocked_events.append(skill_id)
	var stat_cb := func(cid: StringName, stat_id: StringName, _lvl: int) -> void:
		if cid == &"c_pre":
			stat_events.append(stat_id)
	EventBus.skill_unlocked.connect(skill_cb)
	EventBus.stat_upgraded.connect(stat_cb)

	prog.grant_xp_to_active(260)
	assert_true(c_pre.level >= 2, "grant_xp_to_active levels up active character")
	assert_eq(c_other.level, 1, "grant_xp_to_active leaves companion/other characters untouched")

	assert_true(prog.invest_skill(&"c_pre", &"start_raider"), "ProgressionService invests valid start skill")
	assert_eq(unlocked_events, [&"start_raider"], "emits EventBus.skill_unlocked for invested skill")
	assert_true(prog.invest_stat(&"c_pre", StatDefinitionData.STAT_MAX_HP), "ProgressionService upgrades valid stat")
	assert_eq(stat_events, [StatDefinitionData.STAT_MAX_HP], "emits EventBus.stat_upgraded for upgraded stat")

	EventBus.skill_unlocked.disconnect(skill_cb)
	EventBus.stat_upgraded.disconnect(stat_cb)

	var exported: Dictionary = prog.export_state()
	EventBus.world_state_reset.emit()
	assert_true(prog.profiles.is_empty(), "world_state_reset clears ProgressionService profiles")
	assert_eq(prog.active_char_id, &"", "world_state_reset clears active_char_id")

	var prog_events: Array[StringName] = []
	var prog_levels: Dictionary = {}
	var stats_events: Array[StringName] = []
	var stats_snapshots: Dictionary = {}
	var prog_cb := func(cid: StringName, lvl: int, _sp: int, _stp: int) -> void:
		prog_events.append(cid)
		prog_levels[cid] = lvl
	var eff_cb := func(cid: StringName, snap: Dictionary) -> void:
		stats_events.append(cid)
		stats_snapshots[cid] = snap
	EventBus.character_progressed.connect(prog_cb)
	EventBus.character_effective_stats_updated.connect(eff_cb)

	prog.import_state(exported)

	EventBus.character_progressed.disconnect(prog_cb)
	EventBus.character_effective_stats_updated.disconnect(eff_cb)

	assert_eq(prog.active_char_id, &"c_pre", "import_state restores active_char_id")
	var restored: CharacterProgressionLogic = prog.get_profile(&"c_pre")
	assert_true(restored != null and restored.skill_ranks.has(&"start_raider"), "import_state restores invested skills")
	assert_eq(int(restored.stat_upgrade_levels.get(StatDefinitionData.STAT_MAX_HP, 0)), 1, "import_state restores stat levels")
	assert_true(prog_events.has(&"c_pre") and prog_events.has(&"c_other"), "import_state broadcasts character_progressed for all restored profiles")
	assert_eq(prog_events[prog_events.size() - 1], &"c_pre", "import_state broadcasts active_char_id last for character_progressed")
	assert_eq(int(prog_levels.get(&"c_pre", 0)), restored.level, "import_state broadcasts restored level for c_pre")
	assert_true(stats_events.has(&"c_pre") and stats_events.has(&"c_other"), "import_state broadcasts character_effective_stats_updated for all restored profiles")
	assert_eq(stats_events[stats_events.size() - 1], &"c_pre", "import_state broadcasts active_char_id last for effective stats")
	assert_true(stats_snapshots.get(&"c_pre", {}) is Dictionary and not (stats_snapshots[&"c_pre"] as Dictionary).is_empty(), "import_state broadcasts non-empty effective stats snapshot")

	_unmount_root(root)
	assert_eq(
		EventBus.get_signal_connection_list(&"world_state_reset").size(),
		base_reset_conns,
		"ProgressionService _exit_tree leaves zero leaked EventBus connections"
	)


func _test_community_service_lifecycle_and_events() -> void:
	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var root: Node3D = _mount_root("TestCommRoot")

	var cs := CommunityService.new()
	root.add_child(cs)

	var player_dummy := Node3D.new()
	player_dummy.position = Vector3.ZERO
	root.add_child(player_dummy)
	cs.bind_player_node(player_dummy)

	var base_stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var cid1: StringName = cs.recruit_survivor("Ana", &"survivor_01", base_stats, Color.WHITE)
	var cid2: StringName = cs.recruit_survivor("Luis", &"survivor_02", base_stats, Color.WHITE, &"crowbar")
	assert_eq(cs.roster.active_char_id, cid1, "first recruited survivor becomes active")
	cs.set_base_zone(true, Vector3.ZERO)
	assert_true(cs.toggle_companion(cid2), "adds second survivor to companion squad while in base")
	assert_true(cs._squad.has_companion_node(cid2), "spawns CompanionFollower3D node inside squad controller")

	# Relevo dentro de base permitido
	assert_true(bool(cs.can_switch_to(cid2)["allowed"]), "allows switching inside base")
	assert_true(cs.switch_to_character(cid2), "switches active survivor to cid2")
	assert_eq(cs.roster.active_char_id, cid2, "roster active_char_id updates to cid2")
	assert_true(cs._squad.has_companion_node(cid1), "previous active survivor becomes companion node")

	# Regla de distancia fuera de base (> 22 m)
	player_dummy.global_position = Vector3(60.0, 0.0, 0.0)
	var comp1: Node3D = cs._squad.nodes[cid1] as Node3D
	comp1.global_position = Vector3.ZERO
	var far_check: Dictionary = cs.can_switch_to(cid1)
	assert_false(bool(far_check["allowed"]), "blocks switching outside base when companion > 25m away")
	comp1.global_position = Vector3(52.0, 0.0, 0.0)
	assert_true(bool(cs.can_switch_to(cid1)["allowed"]), "allows switching outside base when companion is within 25m")

	# Recolección de botín vía EventBus
	var inv2: CharacterInventoryLogic = cs.get_inventory(cid2)
	var ammo_before: int = inv2.backpack.get_total_count(&"ammo_pistol")
	var resolved_rem: Array[int] = []
	var loot_cb := func(p_id: StringName, rem: int) -> void:
		if p_id == &"loot_test_1":
			resolved_rem.append(rem)
	EventBus.loot_pickup_resolved.connect(loot_cb)
	EventBus.loot_pickup_requested.emit(&"loot_test_1", cid2, &"ammo_pistol", 15)
	EventBus.loot_pickup_resolved.disconnect(loot_cb)
	assert_eq(resolved_rem, [0], "loot_pickup_requested resolves remaining amount 0")
	assert_eq(inv2.backpack.get_total_count(&"ammo_pistol"), ammo_before + 15, "adds picked-up ammo to survivor backpack")

	# Devolución de materiales con la mochila llena: en la base va al alijo, fuera de ella se informa como sobrante
	for _i: int in 400:
		if inv2.add_item_to_backpack(&"mat_scrap", 50) <= 0:
			break
	cs.set_base_zone(true, Vector3.ZERO, false)
	player_dummy.global_position = Vector3.ZERO
	var stash_before: int = cs.base_stash.grid.get_total_count(&"mat_scrap")
	var refund_rem: Array[int] = []
	var refund_cb := func(p_id: StringName, rem: int) -> void:
		if p_id == &"refund_test_1" or p_id == &"refund_test_2":
			refund_rem.append(rem)
	EventBus.loot_pickup_resolved.connect(refund_cb)
	EventBus.loot_pickup_requested.emit(&"refund_test_1", cid2, &"mat_scrap", 20)
	player_dummy.global_position = Vector3(60.0, 0.0, 0.0)
	EventBus.loot_pickup_requested.emit(&"refund_test_2", cid2, &"mat_scrap", 20)
	EventBus.loot_pickup_resolved.disconnect(refund_cb)
	assert_eq(refund_rem, [0, 20], "material refund overflows to base stash only while in base")
	assert_eq(cs.base_stash.grid.get_total_count(&"mat_scrap"), stash_before + 20, "overflowing scrap lands in base stash")

	# Uso de medicina vía EventBus y curación en base
	player_dummy.global_position = Vector3.ZERO
	cs.roster.set_member_vitals(cid2, 60.0, 100.0)
	var healed_amounts: Array[float] = []
	var heal_cb := func(cid: StringName, amt: float) -> void:
		if cid == cid2:
			healed_amounts.append(amt)
	EventBus.character_healed.connect(heal_cb)
	EventBus.medkit_use_requested.emit(cid2)
	EventBus.character_healed.disconnect(heal_cb)
	assert_true(healed_amounts.size() == 1 and healed_amounts[0] > 0.0, "medkit_use_requested heals and emits character_healed")
	assert_true(float(cs.roster.members[cid2]["hp"]) > 60.0, "updates roster HP when healed inside base")

	# Muerte permanente del activo promueve al superviviente vivo restante
	EventBus.entity_died.emit(cid2, EntityTags.TYPE_PLAYER, Vector3.ZERO)
	assert_false(cs.roster.is_alive(cid2), "entity_died triggers permanent death in roster")
	assert_eq(cs.roster.active_char_id, cid1, "promotes remaining survivor cid1 as active after permadeath")
	assert_eq(cs.roster.get_alive_count(), 1, "alive count decrements cleanly after permadeath")

	_unmount_root(root)
	assert_eq(
		EventBus.get_signal_connection_list(&"loot_pickup_requested").size(),
		base_loot_conns,
		"CommunityService _exit_tree leaves zero leaked EventBus connections"
	)


func _test_full_save_service_multi_module_roundtrip() -> void:
	var base_reset_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestSaveIntRoot")

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var mutants := MutantService.new()
	var base_svc := BaseService.new()
	var world := WorldAtmosphereService.new()
	var save_svc := SaveService.new()
	save_svc.repository = SaveRepositoryLogic.new(TEST_INT_SAVE_DIR)
	save_svc.repository.delete_slot("full_roundtrip")

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(mutants)
	root.add_child(base_svc)
	root.add_child(world)
	root.add_child(save_svc)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)

	save_svc.register_section(&"progression", Callable(prog, "export_state"), Callable(prog, "import_state"), 10)
	save_svc.register_section(&"community", Callable(comm, "export_state"), Callable(comm, "import_state"), 20)
	save_svc.register_section(&"player", Callable(player, "export_state"), Callable(player, "import_state"), 30)
	save_svc.register_section(&"mutants", Callable(mutants, "export_state"), Callable(mutants, "import_state"), 40)
	save_svc.register_section(&"base", Callable(base_svc, "export_state"), Callable(base_svc, "import_state"), 45)
	save_svc.register_section(&"world", Callable(world, "export_state"), Callable(world, "import_state"), 50)

	# 1) Poblar estado real en todos los módulos
	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Rick", &"survivor_01", stats, Color.WHITE)
	var c2: StringName = comm.recruit_survivor("Elena", &"survivor_02", stats, Color.WHITE, &"crowbar")
	prog.register_character(c1, stats)
	prog.register_character(c2, stats)
	prog.grant_xp_to_active(140)
	prog.invest_skill(c1, &"start_raider")
	prog.invest_stat(c1, StatDefinitionData.STAT_MAX_HP)

	comm.set_base_zone(true, Vector3.ZERO)
	comm.toggle_companion(c2)
	comm.set_companion_order(c2, EntityTags.ORDER_STEALTH, false)
	var tmpls: Dictionary = comm.get_item_templates()
	var stash_item := ItemInstanceLogic.new(comm.id_gen.next_id(&"itm"), &"med_painkiller", 1)
	assert_true(comm.base_stash.add_item(stash_item, tmpls), "adds item to base_stash before save")

	player.global_position = Vector3(3.5, 0.1, -4.5)
	var z_c: StringName = mutants.spawn_mutant(&"common", Vector3(0.0, 0.05, -24.0))
	var z_t: StringName = mutants.spawn_mutant(&"tank", Vector3(5.0, 0.05, -35.0))
	mutants.sim.apply_damage(z_c, 35.0, c1)
	var expected_zc_hp: float = (mutants.sim.records[z_c] as MutantRecord).hp

	world.set_time_hours(14.5)
	world.set_weather(WorldAtmosphereConfigData.WEATHER_HEAVY_FOG, true)
	base_svc.initialize_starter_outpost()
	var extra_wall: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 3), 0, 1, c1, [], true)
	assert_true(bool(extra_wall["ok"]), "builds custom base structure before save")
	var base_count_saved: int = base_svc.structures_3d.size()
	save_svc.playtime_sec = 42.5

	assert_true(save_svc.save_game("full_roundtrip"), "saves full multi-module game state")

	# 2) Alterar estado local antes de cargar
	world.set_time_hours(2.0)
	world.set_weather(WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE, true)
	player.global_position = Vector3(40.0, 0.1, 40.0)
	if bool(extra_wall.get("ok", false)):
		base_svc.demolish_structure((extra_wall["record"] as Dictionary)["id"] as StringName, c1, false)
	save_svc.playtime_sec = 0.0

	var load_results: Array[bool] = []
	var load_cb := func(slot: String, ok: bool, _msg: String) -> void:
		if slot == "full_roundtrip":
			load_results.append(ok)
	EventBus.load_game_completed.connect(load_cb)
	assert_true(save_svc.load_game("full_roundtrip"), "loads full multi-module game state")
	EventBus.load_game_completed.disconnect(load_cb)
	assert_eq(load_results, [true], "emits load_game_completed(true) after multi-module restore")

	# 3) Verificar restauración íntegra en los 5 servicios
	assert_eq(prog.active_char_id, c1, "restores active_char_id in ProgressionService")
	var p1_restored: CharacterProgressionLogic = prog.get_profile(c1)
	assert_true(p1_restored != null and p1_restored.skill_ranks.has(&"start_raider"), "restores skill tree in ProgressionService")
	assert_eq(int(p1_restored.stat_upgrade_levels.get(StatDefinitionData.STAT_MAX_HP, 0)), 1, "restores stat upgrades in ProgressionService")

	assert_eq(comm.roster.get_alive_count(), 2, "restores both survivors in CommunityService")
	assert_eq(comm.roster.companion_ids, [c2], "restores companion list in CommunityService")
	assert_eq(comm.get_companion_order(c2), EntityTags.ORDER_STEALTH, "restores companion tactical order")
	assert_eq(comm.base_stash.grid.items.size(), 1, "restores base stash contents")

	assert_eq(player.entity_id, c1, "restores PlayerCombatController entity_id")
	assert_true(player.global_position.is_equal_approx(Vector3(3.5, 0.1, -4.5)), "restores PlayerCombatController world position")

	assert_eq(mutants.sim.records.size(), 2, "restores spawned mutants in MutantService")
	assert_true(mutants.sim.records.has(z_c) and mutants.sim.records.has(z_t), "restores exact mutant IDs")
	assert_near((mutants.sim.records[z_c] as MutantRecord).hp, expected_zc_hp, 0.01, "restores damaged mutant HP")
	assert_eq(mutants.sim.player_level, p1_restored.level, "syncs restored player level into MutantService threat context")

	assert_near(world.logic.time_of_day_hours, 14.5, 0.01, "restores world time_of_day_hours")
	assert_eq(world.logic.current_weather, WorldAtmosphereConfigData.WEATHER_HEAVY_FOG, "restores world weather_id")
	assert_eq(base_svc.structures_3d.size(), base_count_saved, "restores BaseService structures count in multi-module load")
	assert_true(not base_svc.grid.get_edge_structure_at(Vector2i(0, 3), 1, 0).is_empty(), "restores custom built base edge wall in multi-module load")
	assert_near(save_svc.playtime_sec, 42.5, 0.01, "restores SaveService playtime_sec")

	save_svc.repository.delete_slot("full_roundtrip")
	DirAccess.remove_absolute(TEST_INT_SAVE_DIR)

	_unmount_root(root)
	assert_eq(
		EventBus.get_signal_connection_list(&"world_state_reset").size(),
		base_reset_conns,
		"all mounted services disconnect cleanly on _exit_tree without leaking EventBus listeners"
	)


func _test_menu_router_windows_and_pause() -> void:
	var root: Node3D = _mount_root("TestMenuRouterRoot")
	var router := MenuRouter.new()
	router.gameplay_active = true
	root.add_child(router)

	var inv_ctrl := Control.new()
	var pause_ctrl := Control.new()
	var safe_ctrl := Control.new()
	var state := {
		"allow_safe": false,
		"inv_open_cb_calls": 0,
		"inv_close_cb_calls": 0,
	}
	var open_events: Array[StringName] = []
	var close_events: Array[StringName] = []
	var denied_events: Array[StringName] = []

	router.window_opened.connect(func(wid: StringName, _kind: int) -> void: open_events.append(wid))
	router.window_closed.connect(func(wid: StringName, _kind: int) -> void: close_events.append(wid))
	router.access_denied.connect(func(wid: StringName) -> void: denied_events.append(wid))

	router.register_window(
		&"inv", inv_ctrl, MenuRouter.WindowKind.LIVE_OVERLAY,
		Callable(),
		func() -> void: state["inv_open_cb_calls"] = int(state["inv_open_cb_calls"]) + 1,
		func() -> void: state["inv_close_cb_calls"] = int(state["inv_close_cb_calls"]) + 1
	)
	router.register_window(
		&"safe_panel", safe_ctrl, MenuRouter.WindowKind.FULLSCREEN_SAFE,
		func() -> bool: return bool(state["allow_safe"])
	)
	router.register_window(&"pause", pause_ctrl, MenuRouter.WindowKind.PAUSE_MODAL)

	assert_false(inv_ctrl.visible, "registered window starts hidden")
	assert_false(router.open_window(&"nonexistent"), "unknown window returns false")

	# Safety check denegado
	assert_false(router.open_window(&"safe_panel"), "safety_check=false blocks opening")
	assert_eq(denied_events, [&"safe_panel"], "emits access_denied when blocked")
	assert_false(router.has_open_window(), "no window remains active after denial")

	# Live overlay no pausa el árbol
	assert_true(router.open_window(&"inv"), "opens live overlay window")
	assert_true(inv_ctrl.visible and router.is_open(&"inv"), "marks live overlay visible and active")
	assert_eq(int(state["inv_open_cb_calls"]), 1, "invokes on_open callback")
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null:
		assert_false(tree.paused, "LIVE_OVERLAY does not pause SceneTree")

	# Abrir otra ventana cierra la anterior y PAUSE_MODAL pausa el árbol
	assert_true(router.open_window(&"pause"), "opens pause modal window")
	assert_false(inv_ctrl.visible, "opening pause modal closes previous window")
	assert_eq(int(state["inv_close_cb_calls"]), 1, "invokes on_close on previous window")
	assert_true(pause_ctrl.visible and router.get_active_kind() == MenuRouter.WindowKind.PAUSE_MODAL, "pause modal becomes active")
	if tree != null:
		assert_true(tree.paused, "PAUSE_MODAL pauses SceneTree")

	# Toggle cierra ventana activa y restaura pausa a false
	assert_false(router.toggle_window(&"pause"), "toggle_window closes active pause window")
	assert_false(router.has_open_window(), "no active window after toggle close")
	if tree != null:
		assert_false(tree.paused, "closing pause modal unpauses SceneTree")

	state["allow_safe"] = true
	assert_true(router.toggle_window(&"safe_panel"), "opens FULLSCREEN_SAFE once safety_check passes")
	assert_eq(open_events, [&"inv", &"pause", &"safe_panel"], "emits window_opened sequence cleanly")
	assert_eq(close_events, [&"inv", &"pause"], "emits window_closed sequence cleanly")

	router.close_all()
	assert_false(safe_ctrl.visible or router.has_open_window(), "close_all closes any active window")
	if tree != null:
		tree.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_unmount_root(root)


func _test_hud_compass_base_beacon_and_world_region() -> void:
	var base_region_conns: int = EventBus.get_signal_connection_list(&"world_region_changed").size()
	var base_zone_conns: int = EventBus.get_signal_connection_list(&"base_zone_changed").size()
	var root: Node3D = _mount_root("TestHudNavRoot")

	var player_stub := Node3D.new()
	player_stub.position = Vector3.ZERO
	root.add_child(player_stub)

	var hud := WeaponReticleHud.new()
	hud.visible = true
	root.add_child(hud)
	hud._player_node = player_stub

	# Base placed 50m to the East (+X -> bearing 90 deg)
	EventBus.base_zone_changed.emit(true, Vector3(50.0, 0.0, 0.0), 22.0)
	assert_true(hud._compass_bar.has_base_beacon, "base_zone_changed(true) activates compass base beacon")
	assert_near(hud._compass_bar.base_bearing_deg, 90.0, 0.5, "computes east bearing toward base")
	assert_near(hud._compass_bar.base_distance_m, 50.0, 0.5, "computes flat distance toward base")

	# World time + region readout formatting
	EventBus.world_time_updated.emit(12.0, &"day", 3)
	EventBus.world_region_changed.emit(WorldRegionLogic.ZONE_INDUSTRIAL, 4)
	assert_true(hud._world_clock.visible, "world_clock becomes visible on time/region update")
	assert_true(hud._world_clock.text.contains("Industrial · P4"), "world_clock includes region name and danger tier")
	assert_true(hud._world_clock.text.contains("D3"), "world_clock keeps day readout alongside region")

	# World reset clears base beacon and clock/region state
	EventBus.world_state_reset.emit()
	assert_false(hud._compass_bar.has_base_beacon, "world_state_reset hides compass base beacon")
	assert_false(hud._world_clock.visible, "world_state_reset hides world_clock")

	_unmount_root(root)
	assert_eq(
		EventBus.get_signal_connection_list(&"world_region_changed").size(),
		base_region_conns,
		"WeaponReticleHud disconnects world_region_changed cleanly"
	)
	assert_eq(
		EventBus.get_signal_connection_list(&"base_zone_changed").size(),
		base_zone_conns,
		"WeaponReticleHud disconnects base_zone_changed cleanly"
	)
