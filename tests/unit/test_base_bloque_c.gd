class_name TestBaseBloqueC
extends TestCaseBase


func run() -> void:
	_test_catalog_eight_pieces_and_no_ramp()
	_test_high_wall_pressure_scaffold_melee_and_collapse()
	_test_pit_nav_detour_trap_exhaust_and_repair()
	_test_fire_trap_aoe_no_propagation()
	_test_channeled_repair_cancel_and_debris_salvage()
	_test_horde_proximity_intensity_and_hud()
	_test_alloy_rollback_base_center_and_structure_pooling()
	_test_modular_helpers_and_pit_exhaustion_same_tick()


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


func _test_catalog_eight_pieces_and_no_ramp() -> void:
	var pieces: Dictionary = GameDataCatalog.load_base_piece_map()
	assert_eq(pieces.size(), 9, "base catalog has 9 pieces including base_stash_chest")
	assert_false(pieces.has(&"base_ramp"), "base_ramp is completely removed")
	assert_eq(BaseBuildController.PIECE_ORDER.size(), 9, "BaseBuildController exposes 9 build hotkeys")
	assert_false(BaseBuildController.PIECE_ORDER.has(&"base_ramp"), "BaseBuildController removes base_ramp")
	assert_true(BaseBuildController.PIECE_ORDER.has(&"base_stash_chest"), "BaseBuildController includes base_stash_chest in slot 9")

	var high_wall := pieces[&"base_high_wall"] as BasePieceData
	assert_true(high_wall != null and high_wall.is_edge_piece(), "base_high_wall is an EDGE piece")
	assert_near(high_wall.height_m, 4.0, 0.001, "base_high_wall is 4.0m tall")
	assert_eq(high_wall.tier, 3, "base_high_wall is tier 3")
	assert_true(high_wall.scaffold_enabled and high_wall.scaffold_capacity == 2, "base_high_wall enables 2-slot rear scaffold")
	assert_true(high_wall.advanced_cost > 0, "base_high_wall costs alloy (tier 3)")

	var pit := pieces[&"base_pit"] as BasePieceData
	assert_true(pit != null and not pit.is_edge_piece(), "base_pit is a CELL piece")
	assert_eq(pit.tier, 2, "base_pit is tier 2")
	assert_true(pit.is_pit and pit.pit_max_falls == 8, "base_pit supports 8 falls before exhaustion")
	assert_near(pit.pit_trap_sec, 4.0, 0.001, "base_pit traps standard zombies for 4.0s")
	assert_near(pit.pit_tank_trap_sec, 1.8, 0.001, "base_pit releases tanks faster (1.8s)")

	var fire := pieces[&"base_fire_trap"] as BasePieceData
	assert_true(fire != null and not fire.is_edge_piece(), "base_fire_trap is a CELL piece")
	assert_eq(fire.tier, 3, "base_fire_trap is tier 3")
	assert_true(fire.is_trap and fire.fire_aoe_radius > 1.2, "base_fire_trap defines circular AoE radius")
	assert_true(fire.advanced_cost > 0, "base_fire_trap costs alloy (tier 3)")


func _test_high_wall_pressure_scaffold_melee_and_collapse() -> void:
	# 1. Umbral de presión U(4.0) = 4 * U_reja (12.0) y cruce de escalador sobre Muro alto
	assert_near(ZombieBarrierPressureLogic.compute_threshold(4.0, 3.0), 12.0, 0.001, "4m high wall pressure threshold is 12.0")

	var grid := BaseGridLogic.new()
	var hw_edge_rec: Dictionary = grid.place_structure(&"base_high_wall", Vector2i(0, 0), 0, 0)
	var hw_edge_id: StringName = hw_edge_rec["id"] as StringName
	grid.place_structure(&"base_high_wall", Vector2i(0, 0), 0, 1)
	grid.place_structure(&"base_high_wall", Vector2i(0, 0), 0, 2)
	grid.place_structure(&"base_high_wall", Vector2i(0, 0), 0, 3)

	var nav := BaseNavGraphLogic.new()
	nav.set_edges(grid.base_center, grid.config.cell_size_m, grid.config.build_radius_m, grid.export_nav_edges(0))
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.05, 0.2)}]
	nav.update_target_fields(targets, 3.85, 18.0)

	var common_arch := load("res://data/zombies/common_zombie.tres") as ZombieArchetypeData
	var tank_arch := load("res://data/zombies/tank_zombie.tres") as ZombieArchetypeData
	var cfg := load("res://data/zombies/horde_config.tres") as ZombieHordeConfigData
	var archs: Dictionary = {&"common": common_arch, &"tank": tank_arch}
	var pressure := ZombieBarrierPressureLogic.new()

	var recs: Dictionary = {}
	# 2 atacantes + 4 tanques en cola (4 * 3 = 12.0) + 1 común en cola (1.0) = 13.0 >= 12.0
	for i: int in range(3):
		var rc := ZombieRecord.new()
		rc.zombie_id = StringName("hc_%d" % i)
		rc.archetype_id = &"common"
		rc.lod_tier = SimLod.Tier.NEAR
		rc.ai_state = ZombieStateMachine.AiState.CHASE
		rc.target_id = &"p1"
		rc.target_pos = Vector3(0.0, 0.05, 0.2)
		rc.position = Vector3(-0.2 + float(i) * 0.2, 0.05, -1.65)
		recs[rc.zombie_id] = rc
	for t: int in range(4):
		var rt := ZombieRecord.new()
		rt.zombie_id = StringName("ht_%d" % t)
		rt.archetype_id = &"tank"
		rt.lod_tier = SimLod.Tier.NEAR
		rt.ai_state = ZombieStateMachine.AiState.CHASE
		rt.target_id = &"p1"
		rt.target_pos = Vector3(0.0, 0.05, 0.2)
		rt.position = Vector3(-0.3 + float(t) * 0.2, 0.05, -2.05)
		recs[rt.zombie_id] = rt

	pressure.step_barriers(0.1, recs, nav, archs, cfg)
	var fstate: Dictionary = pressure.get_face_state(hw_edge_id, -1)
	assert_true(bool(fstate.get("pile_active", false)), "pressure >= 12.0 activates pile on 4m high wall")
	var crossings: Array[Dictionary] = pressure.step_barriers(cfg.pressure_cross_interval_sec + 0.05, recs, nav, archs, cfg)
	assert_eq(crossings.size(), 1, "active 4m high wall pile launches a climber")
	assert_true(String(crossings[0]["zombie_id"]).begins_with("hc_"), "can_vault climber crosses 4m high wall rather than tank")

	# 2. Andamio [E], capacidad 2, inmunidad melee desde suelo y colapso con 50% vida sin mitigar
	var root: Node3D = _mount_root("TestHighWallRoot")
	var base_svc := BaseService.new()
	var zombies := ZombieService.new()
	var player := PlayerCombatController.new()
	var comp := CompanionFollower3D.new()
	root.add_child(player)
	root.add_child(comp)
	root.add_child(zombies)
	root.add_child(base_svc)
	base_svc.bind_player_node(player)

	comp.char_id = &"comp_hw"
	comp.set_meta(EntityTags.META_ENTITY_ID, comp.char_id)
	comp.max_hp = 100.0
	comp.current_hp = 100.0

	var hw_res: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(0, -2), 0, 0, &"", [], true)
	assert_true(bool(hw_res["ok"]), "builds base_high_wall cleanly")
	var hw_id: StringName = (hw_res["record"] as Dictionary)["id"] as StringName

	assert_true(base_svc.grid.add_scaffold_occupant(hw_id, &"occ_1"), "scaffold accepts occupant 1")
	assert_true(base_svc.grid.add_scaffold_occupant(hw_id, &"occ_2"), "scaffold accepts occupant 2")
	assert_false(base_svc.grid.can_enter_scaffold(hw_id, &"occ_3"), "scaffold enforces max capacity of 2")
	base_svc.grid.remove_scaffold_occupant(hw_id, &"occ_1")
	base_svc.grid.remove_scaffold_occupant(hw_id, &"occ_2")

	var toggle_up: Dictionary = base_svc.toggle_scaffold(hw_id, player.entity_id)
	assert_true(bool(toggle_up.get("ok", false)) and bool(toggle_up.get("on_scaffold", false)), "toggle_scaffold climbs player onto rear deck")
	assert_near(player.global_position.y, 2.75, 0.2, "player stands at rear scaffold deck height (2.75m)")

	# Zombi justo debajo no debe alcanzar cuerpo a cuerpo al jugador en andamio
	var z_id: StringName = zombies.spawn_zombie(&"common", Vector3(player.global_position.x, 0.05, player.global_position.z))
	var zrec := zombies.sim.records[z_id] as ZombieRecord
	zrec.lod_tier = SimLod.Tier.NEAR
	zrec.ai_state = ZombieStateMachine.AiState.CHASE
	zrec.target_id = player.entity_id
	zrec.target_pos = player.global_position
	zrec.alert_timer = 7.0
	zrec.awareness = 1.0
	var live_targets: Array[Dictionary] = [{
		"id": player.entity_id,
		"pos": player.global_position,
		"visibility_mult": 1.0,
		"flashlight_on": false,
	}]
	assert_true(
		ZombiePerceptionLogic.live_target_pos_in_reach(zrec, common_arch, live_targets, Callable()) == null,
		"live_target_pos_in_reach ignores elevated player on scaffold"
	)
	ZombieAiLogic.step_zombie(
		zrec, common_arch, 0.05, live_targets, false, Callable(),
		zombies.sim.records, zombies.sim.spatial_grid, zombies.sim.aim_focuses,
		zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
	)
	assert_true(zrec.ai_state != ZombieStateMachine.AiState.ATTACK, "ground zombie does not swing melee at scaffolded player above")

	# Destruir el muro con jugador encima (incluso con DR/invulnerable): cae al suelo y pierde 50% de HP actual
	player.health_component.logic.set_damage_reduction(0.70)
	player.health_component.logic.invulnerable = true
	player.health_component.logic.current_hp = 80.0
	base_svc.damage_structure(hw_id, 5000.0, &"z_breaker")
	assert_near(player.global_position.y, 0.05, 0.1, "collapsing high wall ejects scaffold occupant to ground")
	assert_near(player.health_component.logic.current_hp, 40.0, 0.1, "collapsing high wall deals unmitigated 50% current HP fall damage")
	player.health_component.logic.invulnerable = false

	# Verificar que compañero también recibe daño sin mitigación por colapso
	comp._combat.stats.damage_reduction = 0.70
	EventBus.damage_requested.emit(comp.char_id, 50.0, EntityTags.SOURCE_HIGH_WALL_COLLAPSE, Vector3.ZERO, false, &"")
	assert_near(comp.current_hp, 50.0, 0.1, "companion also takes unmitigated scaffold collapse damage")

	_unmount_root(root)


func _test_pit_nav_detour_trap_exhaust_and_repair() -> void:
	var root: Node3D = _mount_root("TestPitRoot")
	var base_svc := BaseService.new()
	var zombies := ZombieService.new()
	var player := PlayerCombatController.new()
	root.add_child(player)
	root.add_child(zombies)
	root.add_child(base_svc)

	var pit_res: Dictionary = base_svc.build_structure(&"base_pit", Vector2i(0, 0), 0, 0, &"", [], true)
	assert_true(bool(pit_res["ok"]), "places base_pit cell trap")
	var pit_id: StringName = (pit_res["record"] as Dictionary)["id"] as StringName

	assert_true(zombies.sim.nav_graph.has_data(), "ZombieService nav_graph detects pit cell data without edges")
	assert_true(zombies.sim.nav_graph.is_pit_cell(Vector2i.ZERO), "pit cell registers in BaseNavGraphLogic")

	var common_id: StringName = zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, 0.0))
	var tank_id: StringName = zombies.spawn_zombie(&"tank", Vector3(0.2, 0.05, 0.1))
	var crec := zombies.sim.records[common_id] as ZombieRecord
	var trec := zombies.sim.records[tank_id] as ZombieRecord
	crec.lod_tier = SimLod.Tier.NEAR
	crec.target_id = player.entity_id
	crec.target_pos = Vector3(0.0, 0.05, 6.0)
	trec.lod_tier = SimLod.Tier.NEAR
	trec.target_id = player.entity_id
	trec.target_pos = Vector3(0.0, 0.05, 6.0)
	zombies._near_pool.sync_with_sim(0.016, zombies.sim, zombies._all_variants)

	player.global_position = Vector3(10.0, 0.0, 10.0)
	base_svc._step_pits(0.05)

	assert_eq(crec.ai_state, ZombieStateMachine.AiState.PIT_TRAPPED, "common zombie entering pit enters PIT_TRAPPED")
	assert_near(crec.state_timer, 4.0, 0.05, "common zombie pit trap duration is 4.0s")
	assert_eq(trec.ai_state, ZombieStateMachine.AiState.PIT_TRAPPED, "tank zombie entering pit enters PIT_TRAPPED")
	assert_near(trec.state_timer, 1.8, 0.05, "tank exits pit faster (1.8s)")
	assert_true(crec.pit_exit_pos.distance_squared_to(Vector3.ZERO) > 1.0, "pit selects neighboring exit cell toward goal")

	# Actor visual se hunde y quita mask de desplazamiento mientras sigue disparable
	var c_actor: ZombieActor3D = zombies._near_pool.active_actors.get(common_id, null) as ZombieActor3D
	if c_actor != null:
		c_actor.step_physics(0.1)
		assert_eq(c_actor.collision_mask, 0, "PIT_TRAPPED actor clears movement collision mask")
		assert_eq(c_actor.collision_layer, 4, "PIT_TRAPPED actor remains shootable on layer 4")
		assert_true(c_actor._visual_pivot.position.y < -0.1, "PIT_TRAPPED actor visually sinks into pit")

	# Completar tiempo atrapado -> sale a pit_exit_pos
	var common_arch: ZombieArchetypeData = zombies.sim.get_archetype(&"common")
	for _s: int in range(42):
		ZombieAiLogic.step_zombie(
			crec, common_arch, 0.1, [], false, Callable(),
			zombies.sim.records, zombies.sim.spatial_grid, zombies.sim.aim_focuses,
			zombies.sim.config, zombies.sim._rng, true, Vector3.ZERO, 0.0, Callable()
		)
		if crec.ai_state != ZombieStateMachine.AiState.PIT_TRAPPED:
			break
	assert_true(crec.ai_state != ZombieStateMachine.AiState.PIT_TRAPPED, "zombie exits PIT_TRAPPED after timer expires")
	assert_true(crec.position.is_equal_approx(crec.pit_exit_pos), "zombie moves to neighbor exit cell after pit trap")
	assert_true(crec.pit_cooldown_timer > 0.5, "zombie gets brief pit cooldown on exit")

	# Completar 8 caídas -> foso se vuelve transitable hasta repararlo
	for _f: int in range(6):
		base_svc.grid.record_pit_fall(pit_id)
	assert_true(base_svc.grid.is_pit_exhausted(base_svc.grid.get_structure(pit_id)), "8 pit falls exhaust the pit")
	base_svc._sync_nav_graph()
	assert_false(zombies.sim.nav_graph.is_pit_cell(Vector2i.ZERO), "exhausted pit clears nav penalty")

	var rep_pit: Dictionary = base_svc.repair_structure(pit_id, &"", true)
	assert_true(bool(rep_pit.get("ok", false)), "repairing exhausted pit resets falls")
	assert_false(base_svc.grid.is_pit_exhausted(base_svc.grid.get_structure(pit_id)), "repaired pit is active again")
	assert_true(zombies.sim.nav_graph.is_pit_cell(Vector2i.ZERO), "repaired pit restores nav cell penalty")

	# Jugador caminando sobre foso recibe daño leve y slow
	player.global_position = Vector3(0.0, 0.0, 0.0)
	var p_hp0: float = player.health_component.logic.current_hp
	base_svc._step_pits(0.05)
	assert_near(player.health_component.logic.current_hp, p_hp0 - 8.0, 0.1, "player stepping into active pit takes light fall damage")
	assert_true(player._slow_factor < 0.6, "player stepping into active pit receives temporary slow")

	_unmount_root(root)


func _test_fire_trap_aoe_no_propagation() -> void:
	var base_dmg_conns: int = EventBus.get_signal_connection_list(&"damage_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestFireTrapRoot")
	var base_svc := BaseService.new()
	var zombies := ZombieService.new()
	root.add_child(zombies)
	root.add_child(base_svc)

	var wall_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, 0), 0, 0, &"", [], true)
	var wall_id: StringName = (wall_res["record"] as Dictionary)["id"] as StringName
	var wall_hp0: float = float(base_svc.grid.get_structure(wall_id)["hp"])

	var fire_res: Dictionary = base_svc.build_structure(&"base_fire_trap", Vector2i(0, 0), 0, 0, &"", [], true)
	assert_true(bool(fire_res["ok"]), "places base_fire_trap cleanly")
	var fire_id: StringName = (fire_res["record"] as Dictionary)["id"] as StringName
	var fire_hp0: float = float(base_svc.grid.get_structure(fire_id)["hp"])

	var z_near: StringName = zombies.spawn_zombie(&"common", Vector3(1.1, 0.0, 0.0))
	var z_far: StringName = zombies.spawn_zombie(&"common", Vector3(2.2, 0.0, 0.0))
	var r_near := zombies.sim.records[z_near] as ZombieRecord
	var r_far := zombies.sim.records[z_far] as ZombieRecord
	r_near.lod_tier = SimLod.Tier.NEAR
	r_far.lod_tier = SimLod.Tier.NEAR
	zombies._near_pool.sync_with_sim(0.016, zombies.sim, zombies._all_variants)

	var near_hp0: float = r_near.hp
	var far_hp0: float = r_far.hp
	base_svc.step_traps(0.05)

	assert_near(r_near.hp, near_hp0 - 22.0, 0.1, "fire trap deals AoE damage within fire_aoe_radius")
	assert_near(r_far.hp, far_hp0, 0.01, "fire trap does not damage outside fire_aoe_radius")
	assert_near(float(base_svc.grid.get_structure(fire_id)["hp"]), fire_hp0 - 5.0, 0.1, "fire trap consumes wear per hit")
	assert_near(float(base_svc.grid.get_structure(wall_id)["hp"]), wall_hp0, 0.01, "fire trap never propagates fire damage to adjacent structures")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"damage_requested").size(), base_dmg_conns, "zero leaked damage_requested connections after fire trap test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections after fire trap test")


func _test_channeled_repair_cancel_and_debris_salvage() -> void:
	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestChannelDebrisRoot")
	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(base_svc)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Elena", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)
	comm.base_stash.grid.add_stackable(&"mat_scrap", 40, comm.get_item_templates(), comm.id_gen)

	# 1. Destrucción genera escombros reciclables sin bloquear reconstrucción
	var w_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -1), 0, 0, c1, [], false)
	var w_id: StringName = (w_res["record"] as Dictionary)["id"] as StringName
	base_svc.damage_structure(w_id, 999.0, &"z1")
	assert_eq(base_svc.grid.debris.size(), 1, "destroyed structure spawns debris")
	assert_eq(base_svc.debris_nodes.size(), 1, "BaseService spawns 3D debris node")

	# Reconstruir encima reemplaza el escombro sin bloquear
	var rebuild: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(0, -1), 0, 0, c1, [], false)
	assert_true(bool(rebuild.get("ok", false)), "debris does not block rebuilding on same edge")
	assert_eq(base_svc.grid.debris.size(), 0, "rebuilding clears overlapping debris")
	var w2_id: StringName = (rebuild["record"] as Dictionary)["id"] as StringName

	# Destruir de nuevo y limpiar escombros con [X] sin devolución de materiales
	base_svc.damage_structure(w2_id, 999.0, &"z1")
	var deb_id: StringName = base_svc.grid.debris.keys()[0] as StringName
	var bp0: int = comm.get_inventory(c1).backpack.get_total_count(&"mat_scrap")
	var salv: Dictionary = base_svc.salvage_debris(deb_id, c1)
	assert_true(bool(salv.get("ok", false)) and int(salv.get("refund", -1)) == 0, "salvage_debris clears debris with 0 scrap refund")
	assert_eq(comm.get_inventory(c1).backpack.get_total_count(&"mat_scrap"), bp0, "clearing debris leaves backpack scrap unchanged")
	assert_eq(base_svc.debris_nodes.size(), 0, "clearing debris removes 3D debris node")

	# 2. Canalización de reparación: completa en 1.6 s, cancela por movimiento y cancela por daño
	var rw_res: Dictionary = base_svc.build_structure(&"base_wall", Vector2i(1, -1), 0, 0, c1, [], true)
	var rw_id: StringName = (rw_res["record"] as Dictionary)["id"] as StringName
	var w_pos: Vector3 = base_svc.grid.get_structure_world_pos(rw_res["record"] as Dictionary)
	player.global_position = w_pos + Vector3(0.0, 0.0, 1.2)
	base_svc.damage_structure(rw_id, 130.0, &"z1")

	var start_ok: Dictionary = base_svc.start_repair_channel(c1, rw_id, false)
	assert_true(bool(start_ok.get("ok", false)), "starts repair channel near damaged wall")
	base_svc._step_repair_channels(1.0)
	assert_true(float(base_svc.grid.get_structure(rw_id)["hp"]) < 200.0, "repair does not complete before 1.6s")
	base_svc._step_repair_channels(0.7)
	assert_near(float(base_svc.grid.get_structure(rw_id)["hp"]), 260.0, 0.01, "repair completes after 1.6s channel")
	assert_false(bool(base_svc.get_channel_snapshot(c1)["active"]), "channel deactivates after completion")

	# Cancelación al alejarse > 1.5 m
	base_svc.damage_structure(rw_id, 130.0, &"z1")
	base_svc.start_repair_channel(c1, rw_id, true)
	player.global_position += Vector3(2.0, 0.0, 0.0)
	base_svc._step_repair_channels(0.1)
	assert_false(bool(base_svc.get_channel_snapshot(c1)["active"]), "moving away > 1.5m cancels repair channel")
	assert_near(float(base_svc.grid.get_structure(rw_id)["hp"]), 130.0, 0.01, "cancelled channel leaves wall damaged")

	# Cancelación al recibir golpe
	player.global_position = w_pos + Vector3(0.0, 0.0, 1.2)
	base_svc.start_repair_channel(c1, rw_id, true)
	EventBus.damage_requested.emit(c1, 5.0, &"z1", player.global_position, true, &"")
	assert_false(bool(base_svc.get_channel_snapshot(c1)["active"]), "receiving damage cancels repair channel")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_conns, "zero leaked loot_pickup_requested connections after debris test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections after debris test")


func _test_horde_proximity_intensity_and_hud() -> void:
	var sim := ZombieSimLogic.new(12)
	for i: int in range(4):
		sim.spawn_zombie(StringName("hp_%d" % i), &"common", Vector3(float(i) * 1.5, 0.05, 0.0))
	assert_near(sim.compute_horde_proximity_intensity(Vector3.ZERO), 0.0, 0.001, "fewer than 5 nearby zombies gives zero horde intensity")

	sim.spawn_zombie(&"hp_4", &"common", Vector3(2.0, 0.05, 2.0))
	var int_5: float = sim.compute_horde_proximity_intensity(Vector3.ZERO)
	assert_true(int_5 > 0.2, "5 nearby zombies activates horde proximity pulse")

	for j: int in range(5, 18):
		sim.spawn_zombie(StringName("hp_%d" % j), &"common", Vector3(float(j % 4), 0.05, 1.0))
	assert_near(sim.compute_horde_proximity_intensity(Vector3.ZERO), 1.0, 0.001, "dense horde clamps proximity intensity at 1.0")

	var fb := HudFeedbackLogic.new()
	fb.record_horde_proximity(0.8)
	fb.step(0.5, false)
	assert_true(fb.horde_intensity > 0.5, "HudFeedbackLogic smoothly ramps horde_intensity")
	fb.reset()
	assert_near(fb.horde_intensity, 0.0, 0.001, "HudFeedbackLogic reset clears horde_intensity")


func _test_alloy_rollback_base_center_and_structure_pooling() -> void:
	assert_eq(BaseGridLogic.format_material_pair(6, 0), "6 ch.", "format_material_pair formats scrap only")
	assert_eq(BaseGridLogic.format_material_pair(0, 3), "3 al.", "format_material_pair formats alloy only")
	assert_eq(BaseGridLogic.format_material_pair(10, 2), "10 ch. + 2 al.", "format_material_pair formats dual cost")

	# from_dict restaura escombros incluso si `structures` no es un Array válido
	var g_deb := BaseGridLogic.new()
	g_deb.from_dict({
		"structures": "corrupt_entry",
		"debris": [{
			"id": "bdeb_9",
			"piece_id": "base_high_wall",
			"slot_type": 1,
			"cx": 1,
			"cz": -2,
			"edge_axis": 0,
			"level": 0,
			"rot_steps": 0,
			"refund_scrap": 3,
			"refund_alloy": 1,
		}],
	})
	assert_eq(g_deb.debris.size(), 1, "from_dict restores debris even when structures is non-array")
	var deb_refunds: Dictionary = g_deb.compute_debris_refunds(&"bdeb_9")
	assert_eq(int(deb_refunds["scrap"]), 0, "debris refunds 0 scrap when debris_refund_ratio is 0")
	assert_eq(int(deb_refunds["alloy"]), 0, "debris refunds 0 alloy when debris_refund_ratio is 0")

	var base_loot_conns: int = EventBus.get_signal_connection_list(&"loot_pickup_requested").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()
	var root: Node3D = _mount_root("TestAlloyAndPoolingRoot")
	var prog := ProgressionService.new()
	var comm := CommunityService.new()
	var player := PlayerCombatController.new()
	var base_svc := BaseService.new()
	root.add_child(prog)
	root.add_child(comm)
	root.add_child(player)
	root.add_child(base_svc)
	comm.bind_player_node(player)
	base_svc.bind_player_node(player)
	base_svc.grid.base_center = Vector3(12.0, 0.0, -8.0)
	player.global_position = Vector3(12.0, 0.0, -8.0)

	var stats: Dictionary = StatUpgradeLogic.roll_all_stats()
	var c1: StringName = comm.recruit_survivor("Mateo", &"survivor_01", stats, Color.WHITE)
	prog.register_character(c1, stats)

	var hw_piece: BasePieceData = base_svc.grid.get_piece(&"base_high_wall")
	assert_true(hw_piece != null and hw_piece.advanced_cost > 0, "base_high_wall requires alloy")

	# 1. Pago parcial fallido (aleación disponible, chatarra insuficiente) reembolsa aleación sin pérdida
	comm.base_stash.grid.add_stackable(&"mat_alloy", hw_piece.advanced_cost, comm.get_item_templates(), comm.id_gen)
	var fail_build: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(1, 0), 0, 0, c1, [], false)
	assert_false(bool(fail_build.get("ok", false)), "fails to build alloy piece when scrap is insufficient")
	var total_alloy_after_fail: int = comm.get_available_supply(&"mat_alloy", c1, true)
	assert_eq(total_alloy_after_fail, hw_piece.advanced_cost, "rolls back alloy payment when scrap check fails")

	# 2. Construcción con scrap + alloy, base_center aplicado al nodo 3D y snapshot dual en HUD
	comm.base_stash.grid.add_stackable(&"mat_scrap", 40, comm.get_item_templates(), comm.id_gen)
	var ok_hw: Dictionary = base_svc.build_structure(&"base_high_wall", Vector2i(1, 0), 0, 0, c1, [], false)
	assert_true(bool(ok_hw.get("ok", false)), "builds base_high_wall consuming scrap and alloy")
	var hw_id: StringName = (ok_hw["record"] as Dictionary)["id"] as StringName
	var hw_node: BaseStructure3D = base_svc.structures_3d[hw_id] as BaseStructure3D
	var expected_pos: Vector3 = base_svc.grid.get_structure_world_pos(ok_hw["record"] as Dictionary)
	assert_true(hw_node.position.is_equal_approx(expected_pos), "BaseStructure3D uses grid.base_center offset")
	assert_true(expected_pos.x > 10.0, "base_center shifts placed world position away from origin")

	# 3. _process gating y copy-on-write de materiales entre estructuras sanas/dañadas
	var w1_id: StringName = (base_svc.build_structure(&"base_wall", Vector2i(2, 0), 0, 0, c1, [], true)["record"] as Dictionary)["id"] as StringName
	var w2_id: StringName = (base_svc.build_structure(&"base_wall", Vector2i(3, 0), 0, 0, c1, [], true)["record"] as Dictionary)["id"] as StringName
	var w1_node: BaseStructure3D = base_svc.structures_3d[w1_id] as BaseStructure3D
	var w2_node: BaseStructure3D = base_svc.structures_3d[w2_id] as BaseStructure3D
	assert_false(w1_node.is_processing(), "static wall disables _process when idle")

	var w1_mesh: MeshInstance3D = w1_node.get_child(1) as MeshInstance3D
	var w2_mesh: MeshInstance3D = w2_node.get_child(1) as MeshInstance3D
	assert_eq(w1_mesh.mesh, w2_mesh.mesh, "healthy walls share BoxMesh instance")
	assert_eq(w1_mesh.material_override, w2_mesh.material_override, "healthy walls share StandardMaterial3D")

	base_svc.damage_structure(w1_id, 130.0, &"z1")
	assert_true(w1_mesh.material_override != w2_mesh.material_override, "damaged wall copies material without tinting sibling")
	base_svc.repair_structure(w1_id, c1, true)
	assert_eq(w1_mesh.material_override, w2_mesh.material_override, "repaired wall restores shared healthy material")

	var door_id: StringName = (base_svc.build_structure(&"base_door", Vector2i(4, 0), 0, 0, c1, [], true)["record"] as Dictionary)["id"] as StringName
	var door_node: BaseStructure3D = base_svc.structures_3d[door_id] as BaseStructure3D
	assert_false(door_node.is_processing(), "closed idle door disables _process")
	base_svc.toggle_door(door_id)
	assert_true(door_node.is_processing(), "opening door enables _process for smooth hinge rotation")

	var fire_id: StringName = (base_svc.build_structure(&"base_fire_trap", Vector2i(2, 0), 0, 0, c1, [], true)["record"] as Dictionary)["id"] as StringName
	var fire_node: BaseStructure3D = base_svc.structures_3d[fire_id] as BaseStructure3D
	assert_true(fire_node.is_processing(), "fire trap keeps _process active for flame animation")

	# 4. Snapshot HUD expone repair_costs y refunds duales
	var build_ctrl := BaseBuildController.new()
	root.add_child(build_ctrl)
	build_ctrl.bind_services(base_svc, player)
	build_ctrl.active_actor_id_provider = func() -> StringName: return c1
	build_ctrl.scrap_count_provider = func() -> int: return comm.get_available_supply(&"mat_scrap", c1, true)
	build_ctrl.alloy_count_provider = func() -> int: return comm.get_available_supply(&"mat_alloy", c1, true)
	base_svc.damage_structure(hw_id, hw_piece.max_hp * 0.5, &"z1")
	build_ctrl._last_aim_result = {
		"has_target": true,
		"can_build": false,
		"reason": "",
		"cell": Vector2i(1, 0),
		"level": 0,
		"rot_steps": 0,
		"world_pos": expected_pos,
		"target_structure_id": hw_id,
		"target_record": base_svc.grid.get_structure(hw_id),
		"target_debris_id": &"",
		"target_debris_record": {},
	}
	var snap: Dictionary = build_ctrl.build_hud_snapshot()
	var t_struct: Dictionary = snap.get("target_structure", {}) as Dictionary
	var rep_costs: Dictionary = t_struct.get("repair_costs", {}) as Dictionary
	var dem_refs: Dictionary = t_struct.get("refunds", {}) as Dictionary
	assert_true(int(rep_costs.get("scrap", 0)) > 0 and int(rep_costs.get("alloy", 0)) > 0, "HUD snapshot exposes dual repair_costs")
	assert_eq(int(dem_refs.get("scrap", -1)), 0, "HUD snapshot exposes 0 scrap refund on demolish")
	assert_eq(int(dem_refs.get("alloy", -1)), 0, "HUD snapshot exposes 0 alloy refund on demolish")

	_unmount_root(root)
	assert_eq(EventBus.get_signal_connection_list(&"loot_pickup_requested").size(), base_loot_conns, "zero leaked loot_pickup_requested connections after pooling test")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset connections after pooling test")


func _test_modular_helpers_and_pit_exhaustion_same_tick() -> void:
	# 1. BaseRepairChannelLogic puro (headless): progreso, cancelación por movimiento y completado
	var grid := BaseGridLogic.new()
	var wall_rec: Dictionary = grid.place_structure(&"base_wall", Vector2i.ZERO, 0, 0)
	var wall_id: StringName = wall_rec["id"] as StringName
	grid.apply_damage(wall_id, 80.0)

	var ch_logic := BaseRepairChannelLogic.new()
	ch_logic.start_channel(&"p1", wall_id, Vector3.ZERO, false, 1.6)
	assert_true(ch_logic.has_channel(&"p1"), "BaseRepairChannelLogic tracks active channel")
	var snap_mid: Dictionary = ch_logic.step(0.8, grid, func(_aid: StringName) -> Dictionary: return {"dead": false, "pos": Vector3.ZERO})
	assert_true((snap_mid["cancelled"] as Array).is_empty() and (snap_mid["completed"] as Array).is_empty(), "half duration stays in progress")
	assert_near(float(ch_logic.get_snapshot(&"p1")["progress"]), 0.5, 0.01, "channel progress tracks elapsed/duration")

	var step_done: Dictionary = ch_logic.step(0.9, grid, func(_aid: StringName) -> Dictionary: return {"dead": false, "pos": Vector3.ZERO})
	assert_eq((step_done["completed"] as Array).size(), 1, "channel emits completion when duration finishes")
	assert_false(ch_logic.has_channel(&"p1"), "completed channel clears state")

	ch_logic.start_channel(&"p1", wall_id, Vector3.ZERO, true, 1.6)
	var step_moved: Dictionary = ch_logic.step(0.1, grid, func(_aid: StringName) -> Dictionary: return {"dead": false, "pos": Vector3(2.2, 0.0, 0.0)})
	assert_eq((step_moved["cancelled"] as Array).size(), 1, "moving beyond max_move_dist cancels channel")
	assert_false(ch_logic.has_channel(&"p1"), "cancelled channel clears state")

	# 2. BaseBuildHudLogic puro: firma estable y snapshot coherente
	var sig_a: String = BaseBuildHudLogic.build_signature(true, 0, 1, 12, 3, grid, {}, {"active": false, "progress": 0.0})
	var sig_b: String = BaseBuildHudLogic.build_signature(true, 0, 1, 12, 3, grid, {}, {"active": false, "progress": 0.0})
	var sig_c: String = BaseBuildHudLogic.build_signature(true, 1, 1, 12, 3, grid, {}, {"active": false, "progress": 0.0})
	assert_eq(sig_a, sig_b, "identical HUD state produces identical signature")
	assert_true(sig_a != sig_c, "changed selection alters HUD signature")

	var hud_snap: Dictionary = BaseBuildHudLogic.build_snapshot(
		true, 0, 1, 12, 3, BaseBuildController.PIECE_ORDER, grid, {}, {"active": false, "progress": 0.0}
	)
	assert_eq((hud_snap["pieces"] as Array).size(), 9, "BaseBuildHudLogic builds all 9 piece entries")
	assert_eq(int(hud_snap["scrap_count"]), 12, "BaseBuildHudLogic preserves scrap count")
	assert_eq(int(hud_snap["alloy_count"]), 3, "BaseBuildHudLogic preserves alloy count")

	# 3. Foso colmatado por un zombi en el mismo tick no daña a aliado parado encima
	var root: Node3D = _mount_root("TestPitSameTickExhaustRoot")
	var base_svc := BaseService.new()
	var zombies := ZombieService.new()
	var player := PlayerCombatController.new()
	root.add_child(player)
	root.add_child(zombies)
	root.add_child(base_svc)

	var pit_res: Dictionary = base_svc.build_structure(&"base_pit", Vector2i(0, 0), 0, 0, &"", [], true)
	var pit_id: StringName = (pit_res["record"] as Dictionary)["id"] as StringName
	for _f: int in range(7):
		base_svc.grid.record_pit_fall(pit_id)
	assert_false(base_svc.grid.is_pit_exhausted(base_svc.grid.get_structure(pit_id)), "pit remains active on 7/8 falls")

	var zid: StringName = zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, 0.0))
	var zrec := zombies.sim.records[zid] as ZombieRecord
	zrec.lod_tier = SimLod.Tier.NEAR
	zombies._near_pool.sync_with_sim(0.016, zombies.sim, zombies._all_variants)

	player.global_position = Vector3(0.0, 0.0, 0.0)
	var p_hp0: float = player.health_component.logic.current_hp
	base_svc._step_pits(0.05)

	assert_true(base_svc.grid.is_pit_exhausted(base_svc.grid.get_structure(pit_id)), "8th fall exhausts pit in tick")
	assert_near(player.health_component.logic.current_hp, p_hp0, 0.001, "ally standing on pit is not damaged after pit exhausts in same tick")

	_unmount_root(root)
