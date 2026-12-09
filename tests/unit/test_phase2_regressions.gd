class_name TestPhase2Regressions
extends TestCaseBase


func run() -> void:
	_test_companion_loadout_preserves_mag_and_reload_state()
	_test_aim_state_cleanup_on_switch_permadeath_and_reset()
	_test_concurrent_melee_outcomes_carry_distinct_attacker_id()
	_test_base_siege_alerts_and_throttling()
	_test_world_survivor_encounter_rescue_and_persistence()
	_test_obstacle_probe_camera_ray_null_safety()
	_test_base_stash_chest_resets_proximity_on_deactivate_or_move()
	_test_world_atmosphere_service_exit_tree_zero_leaks()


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


func _test_companion_loadout_preserves_mag_and_reload_state() -> void:
	var exec := CompanionCombatExecutor.new()
	exec.load_catalogs()

	var pistol_loadout := {
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [12],
		"slot_effective_stats": [{"magazine_size": 12, "reload_time": 1.2}],
		"reserve_ammo": {&"pistol": 30},
		"total_medicines": 2,
	}
	exec.apply_loadout(pistol_loadout, {})
	assert_eq(exec.mag_ammo, 12, "initial companion pistol loadout loads 12 rounds")

	# Simular disparos y recarga en curso antes de un refresh de inventario (ej. recoger venda)
	exec.mag_ammo = 4
	assert_true(exec.try_start_reload(), "companion begins reload from 4/12")
	exec.tick_timers(&"comp_a", 0.5)
	assert_true(exec.is_reloading, "companion is mid-reload at 0.5s")
	var timer_before_refresh: float = exec.ranged_runtime.reload_timer
	assert_true(timer_before_refresh > 0.1, "reload_timer has remaining time before loadout refresh")

	var refresh_loadout := {
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [12], # El snapshot de inventario trae el valor estático de mochila
		"slot_effective_stats": [{"magazine_size": 14, "reload_time": 1.2}],
		"reserve_ammo": {&"pistol": 42},
		"total_medicines": 3,
	}
	exec.apply_loadout(refresh_loadout, {})
	assert_eq(exec.mag_ammo, 4, "loadout refresh with same ranged weapon preserves live mag_ammo")
	assert_true(exec.is_reloading, "loadout refresh with same ranged weapon preserves active reload")
	assert_near(exec.ranged_runtime.reload_timer, timer_before_refresh, 0.001, "reload_timer survives non-weapon loadout refresh")
	assert_eq(exec.medkits, 3, "non-weapon fields (medkits) still update on refresh")
	assert_eq(exec.reserve_ammo, 42, "reserve display updates on refresh")
	assert_eq(exec.ranged_runtime.effective_magazine_size, 14, "effective magazine size updates via apply_effective_stats")

	# Cambiar realmente de arma sí reinicia la recarga y sincroniza el nuevo cargador
	var shotgun_loadout := {
		"equipped_ranged_id": &"shotgun",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [&"shotgun"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [6],
		"slot_effective_stats": [{"magazine_size": 6, "reload_time": 1.6}],
		"reserve_ammo": {&"shotgun": 18},
		"total_medicines": 3,
	}
	exec.apply_loadout(shotgun_loadout, {})
	assert_false(exec.is_reloading, "switching to a different ranged weapon cancels previous reload")
	assert_eq(exec.mag_ammo, 6, "switching to shotgun loads shotgun mag_ammo")


func _test_aim_state_cleanup_on_switch_permadeath_and_reset() -> void:
	var base_aim_conns: int = EventBus.get_signal_connection_list(&"aim_state_changed").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase2AimRoot")
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var mutants := MutantService.new()
	root.add_child(comm)
	root.add_child(player)
	root.add_child(mutants)
	comm.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Uno", &"survivor_01", stats, Color.WHITE)
	var c2: StringName = comm.recruit_survivor("Dos", &"survivor_02", stats, Color.CYAN)
	comm.set_base_zone(true, Vector3.ZERO, false)
	assert_true(comm.toggle_companion(c2, true), "equips c2 as companion")

	var aim_events: Array[Dictionary] = []
	var on_aim := func(eid: StringName, aiming: bool, wid: StringName, ret: int) -> void:
		aim_events.append({"id": eid, "aiming": aiming, "weapon": wid, "ret": ret})
	EventBus.aim_state_changed.connect(on_aim)

	# 1) Simular apuntado en c1 y relevo a c2
	player._weapons.is_aiming = true
	EventBus.aim_state_changed.emit(c1, true, &"pistol", 0)
	mutants.sim.set_aim_focus(c1, Vector3.ZERO, Vector3.FORWARD)
	assert_true(mutants.combat._aiming_shooters.has(c1), "MutantCombatEventHandler tracks c1 aiming")
	assert_true(mutants.sim.aim_focuses.has(c1), "MutantSimLogic stores aim_focus for c1")

	aim_events.clear()
	assert_true(comm.switch_to_character(c2), "switches active survivor from c1 to c2")
	assert_false(player._weapons.is_aiming, "PlayerWeaponCoordinator clears is_aiming on character switch")
	assert_false(mutants.combat._aiming_shooters.has(c1), "MutantCombatEventHandler clears _aiming_shooters on switch")
	assert_false(mutants.sim.aim_focuses.has(c1), "MutantSimLogic clears aim_focus on switch")
	var emitted_c1_off: bool = false
	for ev: Dictionary in aim_events:
		if ev["id"] == c1 and not bool(ev["aiming"]):
			emitted_c1_off = true
	assert_true(emitted_c1_off, "emits aim_state_changed(c1, false) when switching away from aiming character")

	# 2) Simular apuntado en c2 y muerte permanente de c2
	player._weapons.is_aiming = true
	EventBus.aim_state_changed.emit(c2, true, &"pistol", 0)
	mutants.sim.set_aim_focus(c2, Vector3.ZERO, Vector3.FORWARD)
	aim_events.clear()
	comm.kill_member_permanently(c2)
	assert_false(player._weapons.is_aiming, "PlayerWeaponCoordinator clears is_aiming on permadeath")
	assert_false(mutants.combat._aiming_shooters.has(c2), "MutantCombatEventHandler clears _aiming_shooters on permadeath")
	assert_false(mutants.sim.aim_focuses.has(c2), "MutantSimLogic clears aim_focus on permadeath")
	var emitted_c2_off: bool = false
	for ev: Dictionary in aim_events:
		if ev["id"] == c2 and not bool(ev["aiming"]):
			emitted_c2_off = true
	assert_true(emitted_c2_off, "emits aim_state_changed(c2, false) on permadeath")

	# 3) Simular apuntado en c1 y world_state_reset
	player._weapons.is_aiming = true
	aim_events.clear()
	EventBus.world_state_reset.emit()
	assert_false(player._weapons.is_aiming, "PlayerWeaponCoordinator clears is_aiming on world_state_reset")
	var emitted_reset_off: bool = false
	for ev: Dictionary in aim_events:
		if ev["id"] == c1 and not bool(ev["aiming"]):
			emitted_reset_off = true
	assert_true(emitted_reset_off, "emits aim_state_changed(c1, false) on world_state_reset")

	EventBus.aim_state_changed.disconnect(on_aim)
	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"aim_state_changed").size(), base_aim_conns, "zero leaked aim_state_changed after aim test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after aim test")


func _test_concurrent_melee_outcomes_carry_distinct_attacker_id() -> void:
	var base_outcome_conns: int = EventBus.get_signal_connection_list(&"melee_outcome_confirmed").size()
	var base_kill_conns: int = EventBus.get_signal_connection_list(&"kill_confirmed").size()

	var root: Node3D = _mount_root("TestPhase2MeleeRoot")
	var mutants := MutantService.new()
	root.add_child(mutants)

	var arch: MutantArchetypeData = mutants.sim.get_archetype(&"common")
	var z_a := &"z_melee_a"
	var z_b := &"z_melee_b"
	mutants.sim.spawn_mutant(z_a, arch.archetype_id, Vector3(0.0, 0.0, -3.0))
	mutants.sim.spawn_mutant(z_b, arch.archetype_id, Vector3(2.0, 0.0, -3.0))

	var outcomes: Dictionary = {} # target_id -> attacker_id
	var kills: Dictionary = {} # target_id -> killer_id
	var on_outcome := func(attacker_id: StringName, target_id: StringName, _d: bool, _k: bool, _ik: bool, _p: Vector3) -> void:
		outcomes[target_id] = attacker_id
	var on_kill := func(killer_id: StringName, target_id: StringName, _t: StringName, _p: Vector3) -> void:
		kills[target_id] = killer_id
	EventBus.melee_outcome_confirmed.connect(on_outcome)
	EventBus.kill_confirmed.connect(on_kill)

	# Ambos realizan ataques en el mismo frame antes de resolver los outcomes en distinto orden
	EventBus.melee_attack_performed.emit(&"player_1", Vector3.ZERO, Vector3.FORWARD, &"combat_knife")
	EventBus.melee_attack_performed.emit(&"comp_1", Vector3(2.0, 0.0, 0.0), Vector3.FORWARD, &"crowbar")

	EventBus.melee_outcome_triggered.emit(z_a, false, false, true, Vector3(0.0, 1.0, -3.0), &"player_1")
	EventBus.melee_outcome_triggered.emit(z_b, false, false, true, Vector3(2.0, 1.0, -3.0), &"comp_1")

	assert_eq(outcomes.get(z_a, &""), &"player_1", "z_a melee_outcome_confirmed preserves player_1 attacker_id despite comp_1 swing")
	assert_eq(outcomes.get(z_b, &""), &"comp_1", "z_b melee_outcome_confirmed preserves comp_1 attacker_id")
	assert_eq(kills.get(z_a, &""), &"player_1", "kill_confirmed attributes z_a instant kill to player_1")
	assert_eq(kills.get(z_b, &""), &"comp_1", "kill_confirmed attributes z_b instant kill to comp_1")

	EventBus.melee_outcome_confirmed.disconnect(on_outcome)
	EventBus.kill_confirmed.disconnect(on_kill)
	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"melee_outcome_confirmed").size(), base_outcome_conns, "zero leaked melee_outcome_confirmed")
	assert_eq(EventBus.get_signal_connection_list(&"kill_confirmed").size(), base_kill_conns, "zero leaked kill_confirmed")


func _test_base_siege_alerts_and_throttling() -> void:
	# 1) Lógica pura de enfriamiento y filtrado por source_id
	var fb := HudFeedbackLogic.new()
	assert_eq(fb.evaluate_base_damage_alert(&"trap_wear", 1000), "", "ignores self-wear damage alerts from traps")
	assert_eq(fb.evaluate_base_damage_alert(&"player_demolish", 1000), "", "ignores player_demolish source on damage alerts")

	var first_msg: String = fb.evaluate_base_damage_alert(&"mutant_1", 1000)
	assert_true(not first_msg.is_empty(), "emits base siege alert on mutant structure damage")
	assert_eq(fb.evaluate_base_damage_alert(&"mutant_2", 3500), "", "throttles repeated base siege alerts within cooldown")
	var after_cd_msg: String = fb.evaluate_base_damage_alert(&"mutant_2", 1000 + HudFeedbackLogic.BASE_SIEGE_ALERT_COOLDOWN_MS)
	assert_true(not after_cd_msg.is_empty(), "allows siege alert again after cooldown expires")

	assert_eq(fb.evaluate_base_destroyed_alert(&"base_wall", &"player_demolish", 7000), "", "suppresses destruction alert for player_demolish")
	var trap_msg: String = fb.evaluate_base_destroyed_alert(&"base_spikes", &"trap_wear", 7000)
	assert_true(not trap_msg.is_empty(), "reports depleted trap separately when destroyed by trap_wear")
	var enemy_dest_msg: String = fb.evaluate_base_destroyed_alert(&"base_wall", &"mutant_1", 9000)
	assert_true(not enemy_dest_msg.is_empty() and enemy_dest_msg != trap_msg, "reports enemy destruction alert distinct from trap wear")

	# 2) Integración BaseService -> EventBus -> WeaponReticleHud
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"base_structure_damaged").size()
	var base_dest_conns: int = EventBus.get_signal_connection_list(&"base_structure_destroyed").size()

	var root: Node3D = _mount_root("TestPhase2SiegeHudRoot")
	var base_svc := BaseService.new()
	var hud := WeaponReticleHud.new()
	root.add_child(base_svc)
	root.add_child(hud)

	var w_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(1, 0), 0, 0, &"p1", [], true)
	var wall_id: StringName = (w_res["record"] as Dictionary)["id"] as StringName

	# Desgaste de trampa NO debe encolar alerta
	base_svc.damage_structure(wall_id, 5.0, &"trap_wear")
	assert_true(hud._banner_overlay._notify_queue.is_empty() and not hud._banner_overlay._notify_active, "trap_wear never pushes HUD siege alert")

	# Demolición del jugador NO debe encolar alerta
	var w2_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(2, 0), 0, 0, &"p1", [], true)
	var wall2_id: StringName = (w2_res["record"] as Dictionary)["id"] as StringName
	base_svc.demolish_structure(wall2_id, &"p1", false)
	assert_true(hud._banner_overlay._notify_queue.is_empty() and not hud._banner_overlay._notify_active, "player_demolish never pushes HUD destruction alert")

	# Daño de mutado SÍ muestra notificación en HUD
	base_svc.damage_structure(wall_id, 15.0, &"z_siege")
	assert_true(hud._banner_overlay._notify_active or not hud._banner_overlay._notify_queue.is_empty(), "mutant damage triggers WeaponReticleHud siege notification")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"base_structure_damaged").size(), base_dmg_conns, "zero leaked base_structure_damaged")
	assert_eq(EventBus.get_signal_connection_list(&"base_structure_destroyed").size(), base_dest_conns, "zero leaked base_structure_destroyed")


func _test_world_survivor_encounter_rescue_and_persistence() -> void:
	# 1) Máquina de estados pura + persistencia por deltas
	var enc_logic := WorldSurvivorEncounterLogic.new()
	enc_logic.configure({"name": "Lucía", "seed": 123}, false, 1.6)
	assert_eq(enc_logic.step_interaction(0.5, true, true, false), WorldSurvivorEncounterLogic.RESULT_COMMUNITY_FULL, "blocks rescue when community is full")
	assert_near(enc_logic.progress_sec, 0.0, 0.001, "progress stays 0 when community is full")

	assert_eq(enc_logic.step_interaction(0.8, true, true, true), WorldSurvivorEncounterLogic.RESULT_RESCUING, "advances rescue progress while holding")
	assert_eq(enc_logic.step_interaction(0.1, false, true, true), WorldSurvivorEncounterLogic.RESULT_CANCELLED, "cancels rescue when releasing interact")
	assert_near(enc_logic.progress_sec, 0.0, 0.001, "resets progress on cancel")

	assert_eq(enc_logic.step_interaction(0.8, true, true, true), WorldSurvivorEncounterLogic.RESULT_RESCUING, "partial hold resumes cleanly from 0")
	assert_eq(enc_logic.step_interaction(0.9, true, true, true), WorldSurvivorEncounterLogic.RESULT_COMPLETED, "completes rescue after full hold duration")
	assert_true(enc_logic.is_resolved, "marks encounter resolved on completion")
	assert_eq(enc_logic.step_interaction(0.1, true, true, true), WorldSurvivorEncounterLogic.RESULT_RESOLVED, "resolved encounter does not re-trigger")

	var st := WorldChunkStateLogic.new()
	var coord := Vector2i(3, 1)
	assert_false(st.is_encounter_resolved(coord, &"surv_3_1_00"), "unmarked encounter starts unresolved")
	st.mark_encounter_resolved(coord, &"surv_3_1_00", 14.5)
	assert_true(st.is_encounter_resolved(coord, &"surv_3_1_00"), "marked encounter reports resolved")
	var st2 := WorldChunkStateLogic.new()
	st2.from_dict(st.to_dict())
	assert_true(st2.is_encounter_resolved(coord, &"surv_3_1_00"), "chunk state roundtrip preserves resolved_encounters")

	# 2) Integración en escena: arbitraje único [E], reclutamiento -> CommunityService/ProgressionService y no-respawn al recargar chunk
	var base_loaded_conns: int = EventBus.get_signal_connection_list(&"world_chunk_loaded").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root: Node3D = _mount_root("TestPhase2WorldSurvivorRoot")
	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := CharacterBody3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.set_meta(EntityTags.META_ENTITY_ID, &"lead_1")

	var cfg := WorldStreamConfigData.new()
	cfg.world_seed = 2025
	cfg.chunk_size_m = 64.0
	cfg.near_chunk_radius = 1
	cfg.far_chunk_radius = 1
	var chunks := WorldChunkService.new(cfg)
	chunks.streaming_enabled = false
	chunks.follow_target = player

	var terrain := WorldChunkTerrainService.new()
	terrain.bind_chunk_service(chunks)
	terrain.can_recruit_provider = func() -> bool:
		return comm.roster.get_alive_count() < CommunityRosterLogic.MAX_ALIVE_MEMBERS

	var rescued_profiles: Array[Dictionary] = []
	terrain.survivor_rescue_requested.connect(func(c: Vector2i, ek: StringName, prof: Dictionary) -> void:
		rescued_profiles.append({"coord": c, "key": ek, "profile": prof})
		var rng := RandomNumberGenerator.new()
		rng.seed = maxi(1, int(prof.get("seed", 1)))
		var rstats: Dictionary = StatUpgradeLogic.roll_all_stats(rng)
		var sid: StringName = GameDataCatalog.resolve_skin_id(prof.get("skin_id", ""))
		var cid: StringName = comm.recruit_survivor(
			str(prof.get("name", "Superviviente")),
			sid,
			rstats,
			prof.get("tint_color", Color.WHITE) as Color,
			StringName(str(prof.get("melee_id", GameDataCatalog.COMPANION_STARTER_MELEE_ID)))
		)
		if cid != &"":
			prog.register_character(cid, rstats)
	)

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(terrain)
	root.add_child(chunks)

	var lead_stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var lead_id: StringName = comm.recruit_survivor("Líder", &"survivor_01", lead_stats, Color.WHITE)
	prog.register_character(lead_id, lead_stats)

	# Buscar determinísticamente un chunk suburbano que contenga un encuentro de superviviente
	var found_coord := Vector2i(999, 999)
	var found_spot: Dictionary = {}
	for cx: int in range(1, 10):
		var c := Vector2i(cx, 0)
		var info: Dictionary = WorldRegionLogic.evaluate_chunk(c, cfg, Vector3.ZERO, false)
		var layout: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
			c, info["origin"] as Vector3, float(info["chunk_size_m"]), info["zone_id"] as StringName,
			int(info["danger_tier"]), int(info["chunk_seed"]), Vector3.ZERO, 0.0
		)
		var spots: Array = layout.get("survivor_spots", []) as Array
		if not spots.is_empty():
			found_coord = c
			found_spot = spots[0] as Dictionary
			break
	assert_true(not found_spot.is_empty(), "WorldChunkLayoutLogic deterministically spawns survivor encounter in suburban/danger chunks")

	var info_hit: Dictionary = WorldRegionLogic.evaluate_chunk(found_coord, cfg, Vector3.ZERO, false)
	player.global_position = found_spot["pos"] as Vector3
	chunks.streaming_enabled = true
	chunks.step_streaming_now(true)

	var key_str: String = WorldChunkGridLogic.chunk_key(found_coord)
	var spawned_encs: Array = terrain._chunk_encounters.get(key_str, []) as Array
	assert_eq(spawned_encs.size(), 1, "WorldChunkTerrainService spawns WorldSurvivorEncounter3D for chunk")
	var enc_node := spawned_encs[0] as WorldSurvivorEncounter3D
	var enc_key: StringName = enc_node.encounter_key

	# Arbitraje compartido [E]: colocar una caja muy cerca y verificar que solo UNO gana interact_allowed
	var comp_crate := WorldLootCrate3D.new()
	comp_crate.configure(found_coord, &"crate_competing", [], false)
	terrain._chunk_nodes[key_str].add_child(comp_crate)
	comp_crate.global_position = enc_node.global_position + Vector3(1.2, 0.0, 0.0)
	(terrain._chunk_crates[key_str] as Array).append(comp_crate)
	terrain._process(WorldChunkTerrainService.CRATE_WAKE_INTERVAL_SEC + 0.05)
	assert_true(enc_node.interact_allowed != comp_crate.interact_allowed, "shared [E] arbiter picks exactly one winner between crate and survivor encounter")

	# Completar rescate y comprobar reclutamiento + persistencia sin reaparición
	var step_done: StringName = enc_node.encounter_logic.step_interaction(WorldSurvivorEncounter3D.RESCUE_DURATION_SEC + 0.1, true, true, true)
	assert_eq(step_done, WorldSurvivorEncounterLogic.RESULT_COMPLETED, "encounter logic completes full hold")
	enc_node._on_completed()

	assert_eq(rescued_profiles.size(), 1, "emits survivor_rescue_requested once")
	assert_eq(comm.roster.get_alive_count(), 2, "recruited world survivor increases alive community roster")
	assert_true(chunks.is_encounter_resolved(found_coord, enc_key), "WorldChunkService persists encounter as resolved")
	assert_true(prog.get_profile(comm.roster.ordered_ids[1]) != null, "recruited survivor receives ProgressionService profile")

	# Alejar para descargar chunk y regresar para recargar -> NO debe reaparecer
	player.global_position = Vector3(float(info_hit["origin"].x) + 500.0, 0.0, 0.0)
	chunks.step_streaming_now(true)
	assert_false(terrain.has_chunk_node(found_coord), "unloads encounter chunk when moving away")
	player.global_position = found_spot["pos"] as Vector3
	chunks.step_streaming_now(true)
	var reloaded_encs: Array = terrain._chunk_encounters.get(key_str, []) as Array
	assert_true(reloaded_encs.is_empty(), "resolved survivor encounter does not respawn upon chunk reload")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"world_chunk_loaded").size(), base_loaded_conns, "zero leaked world_chunk_loaded")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset")


func _test_obstacle_probe_camera_ray_null_safety() -> void:
	var ray_null: Dictionary = ObstacleProbeUtils.get_camera_center_ray(null)
	assert_false(bool(ray_null.get("ok", true)), "get_camera_center_ray(null) returns ok=false")
	assert_eq(ray_null.get("origin", Vector3.ONE), Vector3.ZERO, "get_camera_center_ray(null) returns zero origin")
	assert_eq(ray_null.get("dir", Vector3.ZERO), Vector3.FORWARD, "get_camera_center_ray(null) returns FORWARD dir")
	assert_true(ray_null.get("space_state", 1) == null, "get_camera_center_ray(null) returns null space_state")

	var cast_null: Dictionary = ObstacleProbeUtils.cast_camera_center_ray(null, 4.2)
	var inner_ray: Dictionary = cast_null.get("ray", {}) as Dictionary
	var inner_hit: Dictionary = cast_null.get("hit", {"dummy": true}) as Dictionary
	assert_false(bool(inner_ray.get("ok", true)), "cast_camera_center_ray(null) reports ok=false")
	assert_true(inner_hit.is_empty(), "cast_camera_center_ray(null) returns empty hit")


func _test_base_stash_chest_resets_proximity_on_deactivate_or_move() -> void:
	var root: Node3D = _mount_root("TestPhase2StashRoot")
	var player := Node3D.new()
	player.add_to_group(EntityTags.GROUP_PLAYER)
	player.position = Vector3.ZERO
	var chest := BaseStashChest3D.new()
	root.add_child(player)
	root.add_child(chest)

	assert_true(chest.is_player_in_range(), "chest detects in-range player immediately on ready")
	var emitted: Array[bool] = []
	chest.player_proximity_changed.connect(func(in_range: bool) -> void:
		emitted.append(in_range)
	)

	chest.set_chest_active(true, Vector3(25.0, 0.0, 0.0), &"st_1")
	assert_false(chest.is_player_in_range(), "moving active chest out of range updates _in_range immediately")
	assert_eq(emitted.size(), 1, "moving active chest out of range emits player_proximity_changed once")
	if emitted.size() >= 1:
		assert_false(emitted[0], "moving chest out of range emits false")

	chest.set_chest_active(true, Vector3(0.5, 0.0, 0.0), &"st_1")
	assert_true(chest.is_player_in_range(), "moving active chest back into range updates _in_range immediately")
	assert_eq(emitted.size(), 2, "moving chest into range emits player_proximity_changed")
	if emitted.size() >= 2:
		assert_true(emitted[1], "moving chest into range emits true")

	chest.set_chest_active(false)
	assert_false(chest.is_player_in_range(), "deactivating chest clears proximity")
	assert_eq(emitted.size(), 3, "deactivating in-range chest emits player_proximity_changed")
	if emitted.size() >= 3:
		assert_false(emitted[2], "deactivating chest emits false")

	_unmount_root(root)


func _test_world_atmosphere_service_exit_tree_zero_leaks() -> void:
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestPhase2AtmosLeakRoot")
	var atmos := WorldAtmosphereService.new()
	root.add_child(atmos)

	var shifted_h: float = fposmod(atmos.config.start_time_hours + 6.0, 24.0)
	atmos.set_time_hours(shifted_h)
	assert_near(atmos.logic.time_of_day_hours, shifted_h, 0.001, "set_time_hours shifts cycle before reset")

	EventBus.world_state_reset.emit()
	assert_near(
		atmos.logic.time_of_day_hours,
		fposmod(atmos.config.start_time_hours, 24.0),
		0.001,
		"WorldAtmosphereService responds to EventBus.world_state_reset"
	)

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset after WorldAtmosphereService exit")
