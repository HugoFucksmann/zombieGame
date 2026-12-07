class_name TestWorldChunks
extends TestCaseBase

const TEST_WORLD_SAVE_DIR: String = "user://test_world_chunks_saves_tmp"


func run() -> void:
	_test_chunk_grid_hysteresis_and_budgets()
	_test_region_zones_and_budgets()
	_test_chunk_state_deltas_and_respawn()
	_test_zombie_chunk_director_lifecycle()
	_test_world_chunk_service_and_save_integration()


func _make_test_config() -> WorldStreamConfigData:
	var cfg := WorldStreamConfigData.new()
	cfg.world_seed = 1337
	cfg.chunk_size_m = 64.0
	cfg.near_chunk_radius = 1
	cfg.far_chunk_radius = 2
	cfg.hysteresis_margin_m = 8.0
	cfg.max_loads_per_step = 2
	cfg.max_unloads_per_step = 3
	cfg.safe_camp_radius_m = 36.0
	cfg.suburb_radius_m = 200.0
	cfg.industrial_radius_m = 400.0
	cfg.max_danger_tier = 5
	cfg.loot_respawn_hours = 24.0
	cfg.spawner_respawn_hours = 12.0
	return cfg


func _make_horde_config() -> ZombieHordeConfigData:
	var hcfg := ZombieHordeConfigData.new()
	hcfg.chunk_population_enabled = true
	hcfg.chunk_max_total_zombies = 160
	hcfg.chunk_base_zombie_count = 2
	hcfg.chunk_zombies_per_danger_tier = 1
	hcfg.chunk_respawn_hours = 12.0
	return hcfg


func _make_common_arch() -> ZombieArchetypeData:
	var arch := ZombieArchetypeData.new()
	arch.archetype_id = &"common"
	arch.entity_type = EntityTags.TYPE_ZOMBIE_COMMON
	arch.max_hp = 80.0
	return arch


func _test_chunk_grid_hysteresis_and_budgets() -> void:
	var cfg: WorldStreamConfigData = _make_test_config()
	var grid := WorldChunkGridLogic.new(cfg)

	assert_eq(WorldChunkGridLogic.world_pos_to_chunk(Vector3(0.0, 0.0, 0.0), 64.0), Vector2i(0, 0), "origin maps to chunk (0,0)")
	assert_eq(WorldChunkGridLogic.world_pos_to_chunk(Vector3(-0.1, 0.0, -64.1), 64.0), Vector2i(-1, -2), "negative world coords floor cleanly")
	assert_eq(WorldChunkGridLogic.parse_chunk_key(WorldChunkGridLogic.chunk_key(Vector2i(-3, 7))), Vector2i(-3, 7), "chunk_key roundtrips negative/positive coords")
	assert_eq(WorldChunkGridLogic.chebyshev_distance(Vector2i(1, -2), Vector2i(4, 0)), 3, "chebyshev distance computes max axis delta")

	var seed_a: int = WorldChunkGridLogic.compute_chunk_seed(cfg.world_seed, Vector2i(2, -1))
	var seed_b: int = WorldChunkGridLogic.compute_chunk_seed(cfg.world_seed, Vector2i(2, -1))
	var seed_c: int = WorldChunkGridLogic.compute_chunk_seed(cfg.world_seed, Vector2i(-1, 2))
	assert_true(seed_a > 0 and seed_a == seed_b, "chunk seed is positive and deterministic")
	assert_true(seed_a != seed_c, "asymmetric coords yield distinct seeds")

	# Paso completo inicial con far_chunk_radius=2 -> 5x5 = 25 chunks
	var diff0: Dictionary = grid.step_streaming(Vector3(32.0, 0.0, 32.0), true)
	assert_true(bool(diff0["anchor_changed"]), "first step updates anchor")
	assert_eq(grid.anchor_chunk, Vector2i(0, 0), "anchor starts at (0,0)")
	assert_eq((diff0["loaded"] as Array).size(), 25, "full step loads complete 5x5 chunk ring")
	assert_eq(grid.get_loaded_count(), 25, "active_chunks holds 25 loaded chunks")
	assert_eq(grid.get_chunk_tier(Vector2i(0, 0)), int(SimLod.Tier.NEAR), "center chunk is NEAR")
	assert_eq(grid.get_chunk_tier(Vector2i(2, 0)), int(SimLod.Tier.MID), "outer ring chunk is MID")

	# Histéresis de borde: cruzar +3m sobre x=64 (dentro del margen de 8m) NO cambia el ancla
	var diff_hyst: Dictionary = grid.step_streaming(Vector3(67.0, 0.0, 32.0), false)
	assert_false(bool(diff_hyst["anchor_changed"]), "border hysteresis keeps anchor inside margin")
	assert_eq(grid.anchor_chunk, Vector2i(0, 0), "anchor remains (0,0) inside 8m margin")

	# Superar el margen de 8m (x = 73.0 > 64 + 8) sí mueve el ancla a (1,0)
	var diff_move: Dictionary = grid.step_streaming(Vector3(73.0, 0.0, 32.0), false)
	assert_true(bool(diff_move["anchor_changed"]), "crossing hysteresis margin shifts anchor")
	assert_eq(grid.anchor_chunk, Vector2i(1, 0), "anchor shifts to (1,0)")
	assert_eq((diff_move["unloaded"] as Array).size(), 3, "incremental step respects max_unloads_per_step=3")
	assert_eq((diff_move["loaded"] as Array).size(), 2, "incremental step respects max_loads_per_step=2")
	assert_true((diff_move["tier_changed"] as Array).size() > 0, "moving anchor transitions NEAR/MID tiers")


func _test_region_zones_and_budgets() -> void:
	var cfg: WorldStreamConfigData = _make_test_config()
	var camp: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(0, 0), cfg, Vector3.ZERO)
	assert_eq(camp["zone_id"], WorldRegionLogic.ZONE_CAMP_PERIMETER, "origin chunk belongs to camp perimeter")
	assert_eq(int(camp["danger_tier"]), 0, "camp perimeter has danger_tier=0")
	assert_true(bool(camp["is_safe_zone"]), "camp perimeter is safe zone")
	assert_eq(int(camp["suggested_zombie_budget"]), 0, "camp perimeter suggests zero zombies")

	var sub: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(2, 0), cfg, Vector3.ZERO)
	assert_eq(sub["zone_id"], WorldRegionLogic.ZONE_SUBURB, "mid distance chunk maps to suburb")
	assert_true(int(sub["danger_tier"]) >= 1, "suburb has positive danger_tier")

	var ind: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(4, 0), cfg, Vector3.ZERO)
	assert_eq(ind["zone_id"], WorldRegionLogic.ZONE_INDUSTRIAL, "further chunk maps to industrial")
	assert_true(int(ind["danger_tier"]) >= int(sub["danger_tier"]), "industrial danger >= suburb danger")

	var wild: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(9, 0), cfg, Vector3.ZERO)
	assert_eq(wild["zone_id"], WorldRegionLogic.ZONE_WILDERNESS, "far chunk maps to wilderness")
	assert_eq(int(wild["danger_tier"]), cfg.max_danger_tier, "wilderness reaches max_danger_tier")


func _test_chunk_state_deltas_and_respawn() -> void:
	var st := WorldChunkStateLogic.new()
	var c := Vector2i(2, -1)

	assert_false(st.has_chunk_record(c), "unvisited chunk creates no delta record")
	assert_true(st.mark_chunk_visited(c, 5.0), "first visit returns true")
	assert_false(st.mark_chunk_visited(c, 6.0), "second visit returns false")
	assert_eq(st.get_discovered_count(), 1, "discovered count tracks unique visited chunks")

	st.mark_loot_taken(c, &"crate_01", 10.0)
	assert_true(st.is_loot_taken(c, &"crate_01", 20.0, 24.0), "loot remains taken before respawn window")
	assert_false(st.is_loot_taken(c, &"crate_01", 34.5, 24.0), "loot respawns after 24h elapsed")

	st.mark_spawner_cleared(c, &"nest_a", 10.0)
	assert_true(st.is_spawner_cleared(c, &"nest_a", 18.0, 12.0), "spawner remains cleared before 12h")
	assert_false(st.is_spawner_cleared(c, &"nest_a", 23.0, 12.0), "spawner resets after 12h")

	st.mark_obstacle_destroyed(c, &"fence_west")
	assert_true(st.is_obstacle_destroyed(c, &"fence_west"), "destroyed obstacle stays recorded")

	st.mark_loot_taken(c, &"crate_02", 12.0)
	var saved: Dictionary = st.to_dict()
	var restored := WorldChunkStateLogic.new()
	restored.from_dict(saved)
	assert_eq(restored.get_discovered_count(), 1, "roundtrip preserves discovered count")
	assert_true(restored.is_loot_taken(c, &"crate_02", 15.0, 24.0), "roundtrip preserves active loot delta")
	assert_true(restored.is_obstacle_destroyed(c, &"fence_west"), "roundtrip preserves destroyed obstacles")

	restored.from_dict({})
	assert_eq(restored.get_discovered_count(), 0, "empty payload resets chunk state cleanly")


func _test_zombie_chunk_director_lifecycle() -> void:
	var hcfg: ZombieHordeConfigData = _make_horde_config()
	var sim := ZombieSimLogic.new(404)
	sim.register_archetype(_make_common_arch())
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 22.0

	var director := ZombieChunkDirectorLogic.new()
	var safe_spawns: Array[Dictionary] = director.on_chunk_loaded(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_CAMP_PERIMETER, 0, 100, 1.0, hcfg, sim
	)
	assert_true(safe_spawns.is_empty(), "danger_tier=0 spawns zero zombies")

	var chunk_coord := Vector2i(2, 0)
	var chunk_origin := Vector3(128.0, 0.0, 0.0)
	var spawns1: Array[Dictionary] = director.on_chunk_loaded(
		chunk_coord, chunk_origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 1.0, hcfg, sim
	)
	assert_true(spawns1.size() >= 3, "dangerous chunk generates deterministic initial spawns")

	var spawned_ids: Array[StringName] = []
	for i: int in spawns1.size():
		var sp: Dictionary = spawns1[i]
		var zid := StringName("zd_%d" % i)
		spawned_ids.append(zid)
		sim.spawn_zombie(zid, sp["archetype_id"] as StringName, sp["pos"] as Vector3, 0, str(sp["chunk_key"]))

	# Recargar el mismo chunk con sus zombis vivos no duplica
	var spawns_dup: Array[Dictionary] = director.on_chunk_loaded(
		chunk_coord, chunk_origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 2.0, hcfg, sim
	)
	assert_true(spawns_dup.is_empty(), "reloading chunk with alive horde does not duplicate spawns")

	# Matar un zombi reduce remaining_quota; al descargar se conserva el zombi alertado y se reciclan los tranquilos
	var killed_id: StringName = spawned_ids[0]
	var killed_rec: ZombieRecord = sim.records[killed_id] as ZombieRecord
	killed_rec.is_dead = true
	director.on_zombie_died(killed_rec, 2.5)
	var st_after_kill: Dictionary = director.get_chunk_state(chunk_coord)
	assert_eq(int(st_after_kill["remaining_quota"]), spawns1.size() - 1, "killing chunk zombie decrements remaining_quota")

	var alerted_id: StringName = spawned_ids[1]
	var alerted_rec: ZombieRecord = sim.records[alerted_id] as ZombieRecord
	alerted_rec.ai_state = ZombieStateMachine.AiState.CHASE
	alerted_rec.alert_timer = 10.0
	alerted_rec.lod_tier = SimLod.Tier.MID

	var recycled: Array[StringName] = director.on_chunk_unloaded(chunk_coord, sim, {})
	assert_true(recycled.has(killed_id), "unloading chunk recycles dead zombie record")
	assert_false(recycled.has(alerted_id), "unloading chunk preserves alerted zombie")
	for rz: StringName in recycled:
		sim.remove_zombie(rz)

	# Al volver antes del respawn solo repone la cuota restante (descontando el ya muerto y el alertado vivo)
	var spawns_return: Array[Dictionary] = director.on_chunk_loaded(
		chunk_coord, chunk_origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 4.0, hcfg, sim
	)
	assert_eq(spawns_return.size(), spawns1.size() - 2, "returning before respawn restores only remaining alive quota")

	# Tras pasar chunk_respawn_hours (12h), recupera la cuota completa
	var spawns_respawn: Array[Dictionary] = director.on_chunk_loaded(
		chunk_coord, chunk_origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 17.0, hcfg, sim
	)
	assert_true(spawns_respawn.size() >= 1, "passing chunk_respawn_hours replenishes chunk quota")

	var saved_dir: Dictionary = director.to_dict()
	var restored_dir := ZombieChunkDirectorLogic.new()
	restored_dir.from_dict(saved_dir)
	assert_eq(
		int(restored_dir.get_chunk_state(chunk_coord).get("remaining_quota", -1)),
		int(director.get_chunk_state(chunk_coord).get("remaining_quota", -2)),
		"director roundtrip preserves remaining_quota"
	)


func _test_world_chunk_service_and_save_integration() -> void:
	var base_chunk_conns: int = EventBus.get_signal_connection_list(&"world_chunk_loaded").size()
	var base_reset_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root := Node3D.new()
	root.name = "TestWorldChunkIntRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var zombies := ZombieService.new()
	var world_atmo := WorldAtmosphereService.new()
	var world_chunks := WorldChunkService.new(_make_test_config())
	var save_svc := SaveService.new()
	save_svc.repository = SaveRepositoryLogic.new(TEST_WORLD_SAVE_DIR)
	save_svc.repository.delete_slot("world_chunks_rt")

	zombies.sim.safe_zone_center = Vector3.ZERO
	zombies.sim.safe_zone_radius = CommunityService.BASE_ZONE_RADIUS
	world_chunks.follow_target = player

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(zombies)
	root.add_child(world_atmo)
	root.add_child(world_chunks)
	root.add_child(save_svc)
	comm.bind_player_node(player)

	save_svc.register_section(&"progression", Callable(prog, "export_state"), Callable(prog, "import_state"), 10)
	save_svc.register_section(&"community", Callable(comm, "export_state"), Callable(comm, "import_state"), 20)
	save_svc.register_section(&"player", Callable(player, "export_state"), Callable(player, "import_state"), 30)
	save_svc.register_section(&"zombies", Callable(zombies, "export_state"), Callable(zombies, "import_state"), 40)
	save_svc.register_section(&"world", Callable(world_atmo, "export_state"), Callable(world_atmo, "import_state"), 50)
	save_svc.register_section(&"world_chunks", Callable(world_chunks, "export_state"), Callable(world_chunks, "import_state"), 55)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Mila", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)

	# Al iniciar en (0,0,0) con far_chunk_radius=2, debe haber 25 chunks cargados y zombis solo fuera de la zona segura
	assert_eq(world_chunks.grid_logic.get_loaded_count(), 25, "WorldChunkService loads initial ring on _ready")
	assert_eq(world_chunks.state_logic.get_discovered_count(), 25, "initial chunks are marked visited")
	var initial_zombies: int = zombies.sim.records.size()
	assert_true(initial_zombies > 0, "ZombieService populates dangerous outer chunks on world_chunk_loaded")

	for rec_var: Variant in zombies.sim.records.values():
		var zrec := rec_var as ZombieRecord
		assert_true(
			SimLod.flat_distance_sq(zrec.position, Vector3.ZERO) >= CommunityService.BASE_ZONE_RADIUS * CommunityService.BASE_ZONE_RADIUS,
			"chunk zombies respect safe zone perimeter"
		)

	# Mover jugador a (180, 0.1, 0) y ejecutar streaming completo + registrar delta de botín
	player.global_position = Vector3(180.0, 0.1, 0.0)
	var move_diff: Dictionary = world_chunks.step_streaming_now(true)
	assert_true((move_diff["unloaded"] as Array).size() > 0, "moving far unloads distant chunks")
	assert_true((move_diff["loaded"] as Array).size() > 0, "moving far loads new frontier chunks")

	var cur_coord: Vector2i = world_chunks.get_chunk_coord_at(player.global_position)
	world_chunks.mark_loot_taken(cur_coord, &"stash_crate_01")
	assert_true(world_chunks.is_loot_taken(cur_coord, &"stash_crate_01"), "loot delta recorded on current chunk")

	var z_count_before_save: int = zombies.sim.records.size()
	var discovered_before_save: int = world_chunks.state_logic.get_discovered_count()
	assert_true(save_svc.save_game("world_chunks_rt"), "saves integrated world_chunks + zombies state")

	# Alterar estado y recargar
	player.global_position = Vector3(-400.0, 0.1, -400.0)
	world_chunks.step_streaming_now(true)
	assert_true(save_svc.load_game("world_chunks_rt"), "loads integrated world_chunks + zombies state")

	assert_true(player.global_position.is_equal_approx(Vector3(180.0, 0.1, 0.0)), "load restores player position before chunk re-stream")
	assert_eq(world_chunks.grid_logic.anchor_chunk, cur_coord, "load restores chunk anchor around player")
	assert_eq(world_chunks.state_logic.get_discovered_count(), discovered_before_save, "load restores exact discovered chunk count")
	assert_true(world_chunks.is_loot_taken(cur_coord, &"stash_crate_01"), "load restores chunk loot delta")
	assert_eq(zombies.sim.records.size(), z_count_before_save, "load restores exact zombie count without duplicating chunk spawns")

	save_svc.repository.delete_slot("world_chunks_rt")
	DirAccess.remove_absolute(TEST_WORLD_SAVE_DIR)

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(
		EventBus.get_signal_connection_list(&"world_chunk_loaded").size(),
		base_chunk_conns,
		"unmounting services leaves zero leaked world_chunk_loaded connections"
	)
	assert_eq(
		EventBus.get_signal_connection_list(&"world_state_reset").size(),
		base_reset_conns,
		"unmounting services leaves zero leaked world_state_reset connections"
	)
