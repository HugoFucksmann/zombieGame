class_name TestWorldChunks
extends TestCaseBase

const TEST_WORLD_SAVE_DIR: String = "user://test_world_chunks_saves_tmp"


func run() -> void:
	_test_chunk_grid_hysteresis_and_budgets()
	_test_region_zones_and_budgets()
	_test_chunk_state_deltas_and_respawn()
	_test_mutant_chunk_director_lifecycle()
	_test_world_chunk_service_and_save_integration()
	_test_chunk_layout_determinism_and_safe_zone()
	_test_loot_search_hold_cancel_and_remainder()
	_test_chunk_terrain_service_and_crate_integration()
	_test_initial_spawn_clear_without_active_base()
	_test_world_region_changed_events_and_cleanup()
	_test_prop_catalog_and_fit()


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


func _make_horde_config() -> MutantHordeConfigData:
	var hcfg := MutantHordeConfigData.new()
	hcfg.chunk_population_enabled = true
	hcfg.chunk_max_total_mutants = 160
	hcfg.chunk_base_mutant_count = 2
	hcfg.chunk_mutants_per_danger_tier = 1
	hcfg.chunk_respawn_hours = 12.0
	return hcfg


func _make_common_arch() -> MutantArchetypeData:
	var arch := MutantArchetypeData.new()
	arch.archetype_id = &"common"
	arch.entity_type = EntityTags.TYPE_MUTANT_COMMON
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
	var origin_unplaced: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(0, 0), cfg, Vector3.ZERO, false)
	assert_eq(origin_unplaced["zone_id"], WorldRegionLogic.ZONE_SUBURB, "origin chunk is suburb when no portable base is placed")
	assert_true(int(origin_unplaced["danger_tier"]) >= 1, "unplaced origin chunk has positive danger_tier")
	assert_false(bool(origin_unplaced["is_safe_zone"]), "unplaced origin chunk is not safe zone")

	var camp: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(2, 0), cfg, Vector3(128.0, 0.0, 0.0), true)
	assert_eq(camp["zone_id"], WorldRegionLogic.ZONE_CAMP_PERIMETER, "active portable base marks its chunk as camp perimeter")
	assert_eq(int(camp["danger_tier"]), 0, "camp perimeter has danger_tier=0")
	assert_true(bool(camp["is_safe_zone"]), "camp perimeter is safe zone")
	assert_eq(int(camp["suggested_mutant_budget"]), 0, "camp perimeter suggests zero mutants")

	var origin_with_far_base: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(0, 0), cfg, Vector3(128.0, 0.0, 0.0), true)
	assert_eq(origin_with_far_base["zone_id"], WorldRegionLogic.ZONE_SUBURB, "origin chunk reverts to suburb when portable base is elsewhere")

	var sub: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(2, 0), cfg, Vector3.ZERO, false)
	assert_eq(sub["zone_id"], WorldRegionLogic.ZONE_SUBURB, "mid distance chunk maps to suburb")
	assert_true(int(sub["danger_tier"]) >= 1, "suburb has positive danger_tier")

	var ind: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(4, 0), cfg, Vector3.ZERO, false)
	assert_eq(ind["zone_id"], WorldRegionLogic.ZONE_INDUSTRIAL, "further chunk maps to industrial")
	assert_true(int(ind["danger_tier"]) >= int(sub["danger_tier"]), "industrial danger >= suburb danger")

	var wild: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(9, 0), cfg, Vector3.ZERO, false)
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
	var only_visited := WorldChunkStateLogic.new()
	only_visited.mark_chunk_visited(Vector2i(7, -3), 2.0)
	var compact_rec: Dictionary = (only_visited.to_dict()["chunks"] as Dictionary)[WorldChunkGridLogic.chunk_key(Vector2i(7, -3))] as Dictionary
	assert_false(compact_rec.has("looted") or compact_rec.has("destroyed_obstacles"), "save omits empty containers of visited-only chunk")
	var reloaded := WorldChunkStateLogic.new()
	reloaded.from_dict(only_visited.to_dict())
	reloaded.mark_loot_taken(Vector2i(7, -3), &"crate_a", 3.0)
	reloaded.mark_obstacle_destroyed(Vector2i(7, -3), &"obs_a")
	assert_true(reloaded.is_loot_taken(Vector2i(7, -3), &"crate_a", 3.0) and reloaded.is_obstacle_destroyed(Vector2i(7, -3), &"obs_a"), "compact record accepts new deltas after load")
	assert_true(restored.is_loot_taken(c, &"crate_02", 15.0, 24.0), "roundtrip preserves active loot delta")
	assert_true(restored.is_obstacle_destroyed(c, &"fence_west"), "roundtrip preserves destroyed obstacles")

	restored.from_dict({})
	assert_eq(restored.get_discovered_count(), 0, "empty payload resets chunk state cleanly")


func _test_mutant_chunk_director_lifecycle() -> void:
	var hcfg: MutantHordeConfigData = _make_horde_config()
	var sim := MutantSimLogic.new(404)
	sim.register_archetype(_make_common_arch())
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 22.0

	var director := MutantChunkDirectorLogic.new()
	var safe_spawns: Array[Dictionary] = director.on_chunk_loaded(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_CAMP_PERIMETER, 0, 100, 1.0, hcfg, sim
	)
	assert_true(safe_spawns.is_empty(), "danger_tier=0 spawns zero mutants")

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
		sim.spawn_mutant(zid, sp["archetype_id"] as StringName, sp["pos"] as Vector3, 0, str(sp["chunk_key"]))

	# Recargar el mismo chunk con sus mutados vivos no duplica
	var spawns_dup: Array[Dictionary] = director.on_chunk_loaded(
		chunk_coord, chunk_origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 2.0, hcfg, sim
	)
	assert_true(spawns_dup.is_empty(), "reloading chunk with alive horde does not duplicate spawns")

	# Matar un mutado reduce remaining_quota; al descargar se conserva el mutado alertado y se reciclan los tranquilos
	var killed_id: StringName = spawned_ids[0]
	var killed_rec: MutantRecord = sim.records[killed_id] as MutantRecord
	killed_rec.is_dead = true
	director.on_mutant_died(killed_rec, 2.5)
	var st_after_kill: Dictionary = director.get_chunk_state(chunk_coord)
	assert_eq(int(st_after_kill["remaining_quota"]), spawns1.size() - 1, "killing chunk mutant decrements remaining_quota")

	var alerted_id: StringName = spawned_ids[1]
	var alerted_rec: MutantRecord = sim.records[alerted_id] as MutantRecord
	alerted_rec.ai_state = MutantStateMachine.AiState.CHASE
	alerted_rec.alert_timer = 10.0
	alerted_rec.lod_tier = SimLod.Tier.MID

	var recycled: Array[StringName] = director.on_chunk_unloaded(chunk_coord, sim, {})
	assert_true(recycled.has(killed_id), "unloading chunk recycles dead mutant record")
	assert_false(recycled.has(alerted_id), "unloading chunk preserves alerted mutant")
	for rz: StringName in recycled:
		sim.remove_mutant(rz)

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
	var restored_dir := MutantChunkDirectorLogic.new()
	restored_dir.from_dict(saved_dir)
	assert_eq(
		int(restored_dir.get_chunk_state(chunk_coord).get("remaining_quota", -1)),
		int(director.get_chunk_state(chunk_coord).get("remaining_quota", -2)),
		"director roundtrip preserves remaining_quota"
	)


func _test_world_chunk_service_and_save_integration() -> void:
	var base_chunk_conns: int = EventBus.get_signal_connection_list(&"world_chunk_loaded").size()
	var base_reset_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var base_zone_conns: int = EventBus.get_signal_connection_list(&"base_zone_changed").size()

	var root := Node3D.new()
	root.name = "TestWorldChunkIntRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var mutants := MutantService.new()
	var world_atmo := WorldAtmosphereService.new()
	var world_chunks := WorldChunkService.new(_make_test_config())
	var save_svc := SaveService.new()
	save_svc.repository = SaveRepositoryLogic.new(TEST_WORLD_SAVE_DIR)
	save_svc.repository.delete_slot("world_chunks_rt")

	world_chunks.streaming_enabled = false
	world_chunks.follow_target = player

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(mutants)
	root.add_child(world_atmo)
	root.add_child(world_chunks)
	root.add_child(save_svc)
	comm.bind_player_node(player)

	save_svc.register_section(&"progression", Callable(prog, "export_state"), Callable(prog, "import_state"), 10)
	save_svc.register_section(&"community", Callable(comm, "export_state"), Callable(comm, "import_state"), 20)
	save_svc.register_section(&"player", Callable(player, "export_state"), Callable(player, "import_state"), 30)
	save_svc.register_section(&"mutants", Callable(mutants, "export_state"), Callable(mutants, "import_state"), 40)
	save_svc.register_section(&"world", Callable(world_atmo, "export_state"), Callable(world_atmo, "import_state"), 50)
	save_svc.register_section(&"world_chunks", Callable(world_chunks, "export_state"), Callable(world_chunks, "import_state"), 55)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Mila", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)

	assert_false(world_chunks.base_placed, "WorldChunkService starts without active portable base")
	assert_near(mutants.sim.safe_zone_radius, 0.0, 0.001, "MutantService starts with safe_zone_radius = 0 without active base")

	comm.set_base_zone(true, Vector3.ZERO)
	assert_true(world_chunks.base_placed, "EventBus.base_zone_changed activates WorldChunkService.base_placed")
	assert_near(mutants.sim.safe_zone_radius, CommunityService.BASE_ZONE_RADIUS, 0.01, "EventBus.base_zone_changed syncs MutantService.sim.safe_zone_radius")

	world_chunks.streaming_enabled = true
	world_chunks.step_streaming_now(true)

	# Al iniciar en (0,0,0) con base colocada y far_chunk_radius=2, debe haber 25 chunks cargados y mutados solo fuera de la zona segura
	assert_eq(world_chunks.grid_logic.get_loaded_count(), 25, "WorldChunkService loads initial ring on _ready")
	assert_eq(world_chunks.state_logic.get_discovered_count(), 25, "initial chunks are marked visited")
	var initial_mutants: int = mutants.sim.records.size()
	assert_true(initial_mutants > 0, "MutantService populates dangerous outer chunks on world_chunk_loaded")

	for rec_var: Variant in mutants.sim.records.values():
		var zrec := rec_var as MutantRecord
		assert_true(
			SimLod.flat_distance_sq(zrec.position, Vector3.ZERO) >= CommunityService.BASE_ZONE_RADIUS * CommunityService.BASE_ZONE_RADIUS,
			"chunk mutants respect safe zone perimeter"
		)

	# Mover jugador a (180, 0.1, 0) y ejecutar streaming completo + registrar delta de botín
	player.global_position = Vector3(180.0, 0.1, 0.0)
	var move_diff: Dictionary = world_chunks.step_streaming_now(true)
	assert_true((move_diff["unloaded"] as Array).size() > 0, "moving far unloads distant chunks")
	assert_true((move_diff["loaded"] as Array).size() > 0, "moving far loads new frontier chunks")

	var cur_coord: Vector2i = world_chunks.get_chunk_coord_at(player.global_position)
	world_chunks.mark_loot_taken(cur_coord, &"stash_crate_01")
	assert_true(world_chunks.is_loot_taken(cur_coord, &"stash_crate_01"), "loot delta recorded on current chunk")

	var z_count_before_save: int = mutants.sim.records.size()
	var discovered_before_save: int = world_chunks.state_logic.get_discovered_count()
	assert_true(save_svc.save_game("world_chunks_rt"), "saves integrated world_chunks + mutants state")

	# Alterar estado y recargar
	player.global_position = Vector3(-400.0, 0.1, -400.0)
	world_chunks.step_streaming_now(true)
	assert_true(save_svc.load_game("world_chunks_rt"), "loads integrated world_chunks + mutants state")

	assert_true(player.global_position.is_equal_approx(Vector3(180.0, 0.1, 0.0)), "load restores player position before chunk re-stream")
	assert_eq(world_chunks.grid_logic.anchor_chunk, cur_coord, "load restores chunk anchor around player")
	assert_eq(world_chunks.state_logic.get_discovered_count(), discovered_before_save, "load restores exact discovered chunk count")
	assert_true(world_chunks.is_loot_taken(cur_coord, &"stash_crate_01"), "load restores chunk loot delta")
	assert_eq(mutants.sim.records.size(), z_count_before_save, "load restores exact mutant count without duplicating chunk spawns")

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
	assert_eq(
		EventBus.get_signal_connection_list(&"base_zone_changed").size(),
		base_zone_conns,
		"unmounting services leaves zero leaked base_zone_changed connections"
	)


func _test_chunk_layout_determinism_and_safe_zone() -> void:
	assert_eq(WorldChunkLayoutLogic.sample_ground_y(123.4, -567.8), 0.0, "sample_ground_y returns flat y=0 hook")

	var coord := Vector2i(2, -1)
	var origin := Vector3(128.0, 0.0, -64.0)
	var layout_a: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		coord, origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 8899, Vector3.ZERO, 36.0
	)
	var layout_b: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		coord, origin, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 8899, Vector3.ZERO, 36.0
	)
	var obs_a: Array = layout_a["obstacles"] as Array
	var obs_b: Array = layout_b["obstacles"] as Array
	var loot_a: Array = layout_a["loot_spots"] as Array
	var loot_b: Array = layout_b["loot_spots"] as Array

	assert_eq(obs_a.size(), obs_b.size(), "chunk obstacle layout is deterministic for same seed")
	assert_eq(loot_a.size(), loot_b.size(), "chunk loot spot layout is deterministic for same seed")
	assert_true(obs_a.size() >= 4, "suburb chunk generates obstacle cover")
	assert_true(loot_a.size() >= 1, "suburb chunk generates at least one loot crate")

	# Verificar que nada se solape y que permanezcan dentro del chunk
	var all_points: Array[Vector3] = []
	for obs_var: Variant in obs_a:
		var obs := obs_var as Dictionary
		var opos: Vector3 = obs["pos"] as Vector3
		assert_true(
			opos.x > origin.x and opos.x < origin.x + 64.0 and opos.z > origin.z and opos.z < origin.z + 64.0,
			"obstacle stays inside chunk boundaries"
		)
		for prev: Vector3 in all_points:
			assert_true(SimLod.flat_distance_sq(opos, prev) >= 4.0, "obstacles keep separation from other placed items")
		all_points.append(opos)

	for spot_var: Variant in loot_a:
		var spot := spot_var as Dictionary
		var lpos: Vector3 = spot["pos"] as Vector3
		for prev: Vector3 in all_points:
			assert_true(SimLod.flat_distance_sq(lpos, prev) >= 4.0, "loot crates never overlap obstacles or other crates")
		all_points.append(lpos)

	# Sin base colocada (chunk (0,0), ZONE_SUBURB tier 1, radio seguro 0): genera cajas y no reserva círculo vacío
	var unplaced_origin_layout: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_SUBURB, 1, 555, Vector3.ZERO, 0.0
	)
	assert_true((unplaced_origin_layout["loot_spots"] as Array).size() >= 1, "origin suburb chunk without active base spawns loot crates")

	# Zona segura del campamento (chunk (0,0), tier 0): cero cajas y obstáculos fuera de safe_camp_radius_m + 3
	var safe_layout: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_CAMP_PERIMETER, 0, 555, Vector3.ZERO, 36.0
	)
	assert_true((safe_layout["loot_spots"] as Array).is_empty(), "camp perimeter spawns zero loot crates")
	var min_safe_sq: float = 39.0 * 39.0
	for obs_var: Variant in safe_layout["obstacles"] as Array:
		var obs := obs_var as Dictionary
		var opos: Vector3 = obs["pos"] as Vector3
		assert_true(
			SimLod.flat_distance_sq(opos, Vector3.ZERO) >= min_safe_sq,
			"chunk obstacles respect safe camp radius margin"
		)

	var bundle1: Array[Dictionary] = WorldChunkLayoutLogic.roll_loot_bundle(8899, &"crate_2_-1_00", 3)
	var bundle2: Array[Dictionary] = WorldChunkLayoutLogic.roll_loot_bundle(8899, &"crate_2_-1_00", 3)
	assert_true(not bundle1.is_empty(), "roll_loot_bundle returns at least one item")
	assert_eq(bundle1.size(), bundle2.size(), "roll_loot_bundle is deterministic for chunk_seed + loot_key")
	for entry: Dictionary in bundle1:
		assert_true((entry["item_id"] as StringName) != &"", "rolled item has valid item_id")
		assert_true(int(entry["amount"]) > 0, "rolled item has positive amount")


func _test_loot_search_hold_cancel_and_remainder() -> void:
	var logic := WorldLootSearchLogic.new()
	logic.configure([
		{"item_id": &"ammo", "amount": 10},
		{"item_id": &"med_bandage", "amount": 2},
	], false, 1.4)

	assert_false(logic.is_searched, "fresh crate starts unsearched")
	assert_false(logic.is_empty(), "fresh crate starts with items")
	assert_eq(logic.step_interaction(0.016, false, false, true), WorldLootSearchLogic.RESULT_IDLE, "idle when not holding interact")

	# Sostener parcialmente y soltar cancela y reinicia a 0
	assert_eq(logic.step_interaction(0.6, true, true, true), WorldLootSearchLogic.RESULT_SEARCHING, "holding interact advances search")
	assert_true(logic.get_progress_ratio() > 0.35, "progress ratio advances during hold")
	assert_eq(logic.step_interaction(0.016, false, false, true), WorldLootSearchLogic.RESULT_SEARCH_CANCELLED, "releasing key cancels search")
	assert_eq(logic.progress_sec, 0.0, "cancelling search resets progress to zero")

	# Salir de rango mientras se mantiene también cancela y reinicia a 0
	assert_eq(logic.step_interaction(0.5, true, false, true), WorldLootSearchLogic.RESULT_SEARCHING, "re-holding starts from zero")
	assert_eq(logic.progress_sec, 0.5, "progress reflects only new hold")
	assert_eq(logic.step_interaction(0.016, true, false, false), WorldLootSearchLogic.RESULT_SEARCH_CANCELLED, "leaving range cancels search")
	assert_eq(logic.progress_sec, 0.0, "out-of-range cancellation resets progress to zero")

	# Mantener completo hasta completar apertura
	assert_eq(logic.step_interaction(0.8, true, false, true), WorldLootSearchLogic.RESULT_SEARCHING, "partial hold before completion stays searching")
	assert_eq(logic.step_interaction(0.7, true, false, true), WorldLootSearchLogic.RESULT_SEARCH_COMPLETED, "completing duration finishes search once")
	assert_true(logic.is_searched, "is_searched stays true once opened")

	# Simular retirada parcial en contenedor: ammo deja sobrante 4, bandage se retira completo
	assert_false(logic.set_remaining_items([{"item_id": &"ammo", "amount": 4}]), "crate not empty while ammo remainder exists")
	assert_eq(logic.items.size(), 1, "only uncollected remainder stays in crate")
	assert_eq(int(logic.items[0]["amount"]), 4, "remainder keeps exact uncollected amount")

	# Seguir manteniendo [E] justo al terminar no dispara auto-apertura infinita; pulsar [E] reabre al instante sin esperar
	assert_eq(logic.step_interaction(0.016, true, false, true), WorldLootSearchLogic.RESULT_AWAITING_REMAINDER, "opened crate with remainder awaits fresh interact press")
	assert_eq(logic.step_interaction(0.016, true, true, true), WorldLootSearchLogic.RESULT_COLLECT_REMAINDER, "fresh [E] press reopens container immediately")
	assert_true(logic.set_remaining_items([]), "emptying container items marks crate empty")
	assert_true(logic.is_empty(), "crate reports empty after remainder taken")
	assert_eq(logic.step_interaction(0.016, true, true, true), WorldLootSearchLogic.RESULT_EMPTY, "empty crate reports RESULT_EMPTY")

	# Caja ya marcada como tomada en chunk
	logic.configure([{"item_id": &"ammo", "amount": 5}], true, 1.4)
	assert_true(logic.is_searched and logic.is_empty(), "already_taken initializes crate as searched and empty")

	# Caja ya registrada previamente con sobrante guardado en chunk
	logic.configure([{"item_id": &"mat_scrap", "amount": 3}], false, 1.4, true)
	assert_true(logic.is_searched and not logic.is_empty(), "already_searched initializes crate open with persisted remainder")
	assert_eq(logic.step_interaction(0.016, true, true, true), WorldLootSearchLogic.RESULT_COLLECT_REMAINDER, "reopening remainder chest opens immediately")


func _test_chunk_terrain_service_and_crate_integration() -> void:
	var base_loaded_conns: int = EventBus.get_signal_connection_list(&"world_chunk_loaded").size()
	var base_unloaded_conns: int = EventBus.get_signal_connection_list(&"world_chunk_unloaded").size()
	var base_reset_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var base_zone_conns: int = EventBus.get_signal_connection_list(&"base_zone_changed").size()
	var base_loot_req_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_loot_res_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_resolved").size()

	var root := Node3D.new()
	root.name = "TestWorldTerrainIntRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var terrain := WorldChunkTerrainService.new()
	var world_chunks := WorldChunkService.new(_make_test_config())

	terrain.bind_chunk_service(world_chunks)
	world_chunks.follow_target = player

	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(terrain)
	root.add_child(world_chunks)
	comm.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Elena", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)

	assert_eq(terrain.get_loaded_chunk_node_count(), 25, "WorldChunkTerrainService spawns chunk roots on initial stream")
	var target_coord := Vector2i(2, 0)
	assert_true(terrain.has_chunk_node(target_coord), "suburb chunk (2,0) exists in scene")

	var chunk_node: Node3D = terrain.get_node("Chunk_2_0") as Node3D
	assert_true(chunk_node != null, "Chunk_2_0 node is named cleanly")

	var first_crate: WorldLootCrate3D = null
	var first_obs: StaticBody3D = null
	var tagged_obstacles: int = 0
	for ch: Node in chunk_node.get_children():
		if ch is WorldLootCrate3D and first_crate == null:
			first_crate = ch as WorldLootCrate3D
		elif ch is StaticBody3D:
			var sb := ch as StaticBody3D
			if sb.is_in_group(EntityTags.GROUP_HIGH_OBSTACLE) or sb.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE):
				tagged_obstacles += 1
				assert_true(sb.has_meta(EntityTags.META_OBSTACLE_KIND), "chunk obstacle carries META_OBSTACLE_KIND contract")
				if first_obs == null:
					first_obs = sb

	assert_true(tagged_obstacles > 0, "chunk generates tagged obstacles")
	assert_true(first_crate != null, "suburb chunk spawns at least one WorldLootCrate3D")
	assert_false(first_crate.search_logic.is_searched, "fresh crate starts unsearched")
	assert_false(first_crate.search_logic.is_empty(), "fresh crate starts populated")

	# Simular retención completa y flujo contenedor (lo que sobra queda persistido en el chunk)
	var tracked_items: Array = first_crate.search_logic.items.duplicate(true)
	assert_true(not tracked_items.is_empty(), "fresh crate carries non-empty rolled loot")
	var opened_crates: Array[WorldLootCrate3D] = []
	var open_cb := func(c: WorldLootCrate3D) -> void:
		opened_crates.append(c)
	terrain.crate_open_requested.connect(open_cb)

	var step_res: StringName = first_crate.search_logic.step_interaction(1.5, true, false, true)
	assert_eq(step_res, WorldLootSearchLogic.RESULT_SEARCH_COMPLETED, "completing hold triggers RESULT_SEARCH_COMPLETED")
	first_crate.loot_searched.emit(first_crate.chunk_coord, first_crate.loot_key)
	first_crate.loot_open_requested.emit(first_crate)

	assert_eq(opened_crates.size(), 1, "searching crate requests container UI open")
	assert_false(world_chunks.is_loot_taken(target_coord, first_crate.loot_key), "loot_searched keeps crate non-taken until player takes everything")
	var rem_after_search: Dictionary = world_chunks.get_loot_remainder(target_coord, first_crate.loot_key)
	assert_true(bool(rem_after_search.get("has_remainder", false)), "loot_searched stores initial crate contents as remainder")

	# Simular retirada parcial: queda mat_scrap x3 dentro de la caja
	first_crate.apply_container_remaining_items([{"item_id": &"mat_scrap", "amount": 3}])
	assert_false(world_chunks.is_loot_taken(target_coord, first_crate.loot_key), "partial loot keeps crate active in chunk delta")

	# Marcar un obstáculo destruido y descargar/recargar chunk (2,0)
	var destroyed_obs_name: StringName = StringName(first_obs.name)
	var saved_loot_key: StringName = first_crate.loot_key
	world_chunks.mark_obstacle_destroyed(target_coord, destroyed_obs_name)

	player.global_position = Vector3(450.0, 0.0, 0.0)
	world_chunks.step_streaming_now(true)
	assert_false(terrain.has_chunk_node(target_coord), "moving far unloads Chunk_2_0 terrain node")

	player.global_position = Vector3(128.0, 0.0, 0.0)
	world_chunks.step_streaming_now(true)
	assert_true(terrain.has_chunk_node(target_coord), "returning reloads Chunk_2_0 terrain node")

	var reloaded_chunk: Node3D = terrain.get_node("Chunk_2_0") as Node3D
	var reloaded_crate: WorldLootCrate3D = reloaded_chunk.get_node_or_null(String(saved_loot_key)) as WorldLootCrate3D
	assert_true(reloaded_crate != null, "reloaded chunk keeps deterministic crate node")
	assert_true(reloaded_crate.search_logic.is_searched and not reloaded_crate.search_logic.is_empty(), "reloaded crate keeps open state with remaining items")
	assert_eq(reloaded_crate.search_logic.items.size(), 1, "reloaded crate restores exact remainder count")
	assert_eq(reloaded_crate.search_logic.items[0]["item_id"] as StringName, &"mat_scrap", "reloaded crate restores exact remaining item_id")
	assert_eq(int(reloaded_crate.search_logic.items[0]["amount"]), 3, "reloaded crate restores exact remaining amount")
	assert_true(reloaded_chunk.get_node_or_null(String(destroyed_obs_name)) == null, "reloaded chunk omits destroyed obstacle")

	# Vaciar lo restante marca el botín como tomado definitivamente incluso tras recargar el chunk
	reloaded_crate.apply_container_remaining_items([])
	assert_true(world_chunks.is_loot_taken(target_coord, saved_loot_key), "emptying container marks crate taken in chunk delta")
	player.global_position = Vector3(450.0, 0.0, 0.0)
	world_chunks.step_streaming_now(true)
	player.global_position = Vector3(128.0, 0.0, 0.0)
	world_chunks.step_streaming_now(true)
	var final_chunk: Node3D = terrain.get_node("Chunk_2_0") as Node3D
	var final_crate: WorldLootCrate3D = final_chunk.get_node_or_null(String(saved_loot_key)) as WorldLootCrate3D
	assert_true(final_crate != null and final_crate.search_logic.is_searched and final_crate.search_logic.is_empty(), "reloaded emptied crate stays empty")
	terrain.crate_open_requested.disconnect(open_cb)

	EventBus.world_state_reset.emit()
	assert_eq(terrain.get_loaded_chunk_node_count(), 0, "world_state_reset clears all terrain chunk nodes")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"world_chunk_loaded").size(), base_loaded_conns, "zero leaked world_chunk_loaded connections")
	assert_eq(EventBus.get_signal_connection_list(&"world_chunk_unloaded").size(), base_unloaded_conns, "zero leaked world_chunk_unloaded connections")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_reset_conns, "zero leaked world_state_reset connections")
	assert_eq(EventBus.get_signal_connection_list(&"base_zone_changed").size(), base_zone_conns, "zero leaked base_zone_changed connections")
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_req_conns, "zero leaked loot_pickup_requested connections")
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_resolved").size(), base_loot_res_conns, "zero leaked loot_pickup_resolved connections")


func _test_initial_spawn_clear_without_active_base() -> void:
	# 1) WorldChunkLayoutLogic despeja radio inicial sin falsificar base colocada (safe_camp_radius_m == 0)
	var spawn_pt := Vector3(16.0, 0.0, 16.0)
	var layout: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_SUBURB, 1, 555,
		Vector3.ZERO, 0.0, spawn_pt, 16.0
	)
	var obs_list: Array = layout["obstacles"] as Array
	var loot_list: Array = layout["loot_spots"] as Array
	assert_true(obs_list.size() > 0 or loot_list.size() > 0, "origin chunk still generates content outside initial spawn clear zone")
	for obs_var: Variant in obs_list:
		var obs := obs_var as Dictionary
		assert_true(
			SimLod.flat_distance(obs["pos"] as Vector3, spawn_pt) >= 16.0,
			"chunk obstacles respect initial spawn clear radius without active base"
		)
	for spot_var: Variant in loot_list:
		var spot := spot_var as Dictionary
		assert_true(
			SimLod.flat_distance(spot["pos"] as Vector3, spawn_pt) >= 16.0,
			"chunk loot crates respect initial spawn clear radius without active base"
		)

	# 2) MutantChunkDirectorLogic respeta exclusión inicial con safe_zone_radius == 0
	var hcfg: MutantHordeConfigData = _make_horde_config()
	var sim := MutantSimLogic.new(505)
	sim.register_archetype(_make_common_arch())
	sim.safe_zone_radius = 0.0

	var director := MutantChunkDirectorLogic.new()
	director.set_spawn_exclusion(Vector3(32.0, 0.0, 32.0), 18.0)
	var spawns: Array[Dictionary] = director.on_chunk_loaded(
		Vector2i(0, 0), Vector3.ZERO, 64.0, WorldRegionLogic.ZONE_SUBURB, 2, 777, 1.0, hcfg, sim
	)
	assert_true(spawns.size() > 0, "chunk still populates mutants outside initial spawn exclusion")
	assert_near(sim.safe_zone_radius, 0.0, 0.001, "initial spawn exclusion keeps safe_zone_radius at 0.0")
	for sp: Dictionary in spawns:
		assert_true(
			SimLod.flat_distance(sp["pos"] as Vector3, Vector3(32.0, 0.0, 32.0)) >= 18.0,
			"chunk mutants avoid initial spawn exclusion perimeter"
		)

	# 3) WorldChunkService con streaming_enabled = false no carga chunks hasta activarlo explícitamente
	var root := Node3D.new()
	root.name = "TestDeferredChunkStreamRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var terrain := WorldChunkTerrainService.new()
	var chunks := WorldChunkService.new(_make_test_config())
	chunks.streaming_enabled = false
	terrain.bind_chunk_service(chunks)
	terrain.set_initial_spawn_clear_zone(Vector3.ZERO, 16.0)
	root.add_child(terrain)
	root.add_child(chunks)

	assert_eq(chunks.grid_logic.get_loaded_count(), 0, "streaming_enabled=false loads zero chunks during _ready")
	assert_eq(terrain.get_loaded_chunk_node_count(), 0, "streaming_enabled=false spawns zero terrain nodes during _ready")

	chunks.streaming_enabled = true
	chunks.step_streaming_now(true)
	assert_eq(chunks.grid_logic.get_loaded_count(), 25, "explicit step_streaming_now loads chunks once game starts")
	assert_eq(terrain.get_loaded_chunk_node_count(), 25, "terrain builds chunks once streaming starts")

	EventBus.world_state_reset.emit()
	assert_near(terrain._initial_spawn_clear_radius_m, 0.0, 0.001, "world_state_reset clears initial spawn clear radius")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()


func _test_world_region_changed_events_and_cleanup() -> void:
	var base_region_conns: int = EventBus.get_signal_connection_list(&"world_region_changed").size()
	var root := Node3D.new()
	root.name = "TestWorldRegionRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var player := Node3D.new()
	player.position = Vector3(16.0, 0.0, 16.0)
	root.add_child(player)

	var chunks := WorldChunkService.new(_make_test_config())
	chunks.follow_target = player
	chunks.streaming_enabled = true
	root.add_child(chunks)

	var regions: Array[Dictionary] = []
	var reg_cb := func(zone_id: StringName, danger_tier: int) -> void:
		regions.append({"zone": zone_id, "tier": danger_tier})
	EventBus.world_region_changed.connect(reg_cb)

	# Force initial emission from origin chunk (no base placed -> suburb tier >= 1)
	chunks.step_streaming_now(true)
	assert_true(regions.size() >= 1, "emits initial world_region_changed")
	assert_eq(regions[-1]["zone"], WorldRegionLogic.ZONE_SUBURB, "starts in suburb before base is placed")

	# Moving far into industrial triggers transition without redundant duplicates on same-tier ticks
	player.global_position = Vector3(260.0, 0.0, 0.0)
	chunks._process(0.016)
	assert_eq(regions[-1]["zone"], WorldRegionLogic.ZONE_INDUSTRIAL, "updates region to industrial on chunk cross")
	var count_before_idle: int = regions.size()
	chunks._process(0.016)
	assert_eq(regions.size(), count_before_idle, "does not re-emit world_region_changed when zone and tier are unchanged")

	# Placing portable base at current location transitions immediately to camp_perimeter (tier 0)
	EventBus.base_zone_changed.emit(true, player.global_position, 22.0)
	assert_eq(regions[-1]["zone"], WorldRegionLogic.ZONE_CAMP_PERIMETER, "placing base switches region to camp_perimeter")
	assert_eq(int(regions[-1]["tier"]), 0, "camp_perimeter reports danger_tier 0")

	EventBus.world_region_changed.disconnect(reg_cb)
	EventBus.world_state_reset.emit()
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(
		EventBus.get_signal_connection_list(&"world_region_changed").size(),
		base_region_conns,
		"WorldChunkService leaves zero leaked world_region_changed listeners"
	)




func _test_prop_catalog_and_fit() -> void:
	assert_eq(WorldPropCatalogLogic.prop_key(&"wall", &"rust"), &"wall:rust", "muro oxidado")
	assert_eq(WorldPropCatalogLogic.prop_key(&"wall", &"concrete"), &"wall:concrete", "muro de hormigón")
	assert_eq(WorldPropCatalogLogic.prop_key(&"fence", &"rust"), &"fence", "otros tipos usan su tipo")
	assert_eq(WorldPropCatalogLogic.pick_model_path(&"sin_modelo", &"obs_0_0_00"), "", "sin modelo → marcador")
	var a: String = WorldPropCatalogLogic.pick_model_path(&"vehicle", &"obs_3_4_01")
	assert_eq(a, WorldPropCatalogLogic.pick_model_path(&"vehicle", &"obs_3_4_01"), "variante determinista por id")
	for key: StringName in WorldPropCatalogLogic.MODELS.keys():
		for path: String in WorldPropCatalogLogic.model_paths(key):
			assert_true(ResourceLoader.exists(path), "modelo del catálogo existe: " + path)
	# Modelo largo en Z dentro de una caja larga en X: gira 90° y apoya la base.
	var f: Dictionary = WorldPropFitLogic.fit(AABB(Vector3(-1, 0, -2), Vector3(2, 1, 4)), Vector3(4.0, 2.0, 1.0))
	assert_near(float(f["yaw"]), PI * 0.5, 0.001, "gira para alinear el eje largo")
	assert_near(float(f["scale"]), 1.0, 0.001, "escala por largo y alto")
	assert_near((f["offset"] as Vector3).y, -1.0, 0.001, "base en el fondo de la caja")
	var g: Dictionary = WorldPropFitLogic.fit(AABB(Vector3.ZERO, Vector3.ZERO), Vector3.ONE)
	assert_near(float(g["scale"]), 1.0, 0.001, "modelo vacío: sin ajuste")
