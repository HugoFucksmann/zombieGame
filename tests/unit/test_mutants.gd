class_name TestMutants
extends TestCaseBase


func run() -> void:
	_test_200_mutants_lod_tiers_and_pool_cap()
	_test_detection_by_sight_and_noise()
	_test_dismemberment_and_knockdown_lifecycle()
	_test_tank_archetype_and_mid_ray_hit()
	_test_tank_instant_kill_resistance_knockback_and_origin_target()
	_test_zonal_damage_head_body_legs()
	_test_stealth_visibility_reduces_detection()
	_test_safe_zone_wander_avoidance()
	_test_spatial_grid_separation_and_mid_spread()
	_test_tactical_roles_multi_target_and_reassignment()
	_test_wall_steering_and_stuck_recovery()
	_test_agile_sidestep_dodge()
	_test_vault_pressure_edge_cases_and_save_recovery()
	_test_200_plus_mutant_ai_budget()
	_test_lost_sight_uses_last_seen_pos_and_gives_up()
	_test_group_alert_on_sighting()
	_test_tumble_trajectory_and_medium_obstacle_crossing()
	_test_high_obstacle_climb_with_pile_and_hard_ceiling()
	_test_barrier_impact_noise_events()
	_test_attack_only_damages_target_actually_in_reach()
	_test_record_is_alerted_for_companion_filter()
	_test_mid_mutants_respect_move_blocker()
	_test_fall_damage_from_high_barrier()
	_test_investigate_search_before_wandering()
	_test_heavy_mutant_goes_around_short_and_steps_over_long()
	_test_common_flanker_vaults_reachable_high_obstacle()
	_test_vault_cancel_clears_graceful_and_mid_air_height()
	_test_blind_chase_updates_target_pos_on_own_noise()
	_test_post_refactor_mutant_edge_cases()
	_test_projectile_weapon_id_headshot_no_race()
	_test_mutant_ballistics_tracker()
	_test_mutant_service_mid_pierce_and_state_roundtrip()
	_test_mutant_service_mid_hitscan_pierce()
	_test_mutant_service_mid_projectile_single_step_pierce()
	_test_four_mutant_archetypes_and_variants()
	_test_crawler_los_hitzone_and_threat_scaling()
	_test_environment_damage_does_not_retarget()


func _test_mid_mutants_respect_move_blocker() -> void:
	var sim := MutantSimLogic.new(77)
	sim.register_archetype(_make_common_arch())
	# Un muro en z = -58: el bloqueador no deja pasar de ahí hacia -Z
	sim.move_blocker = func(from: Vector3, to: Vector3) -> Vector3:
		return Vector3(to.x, to.y, maxf(to.z, -58.0)) if from.z <= to.z else Vector3(to.x, to.y, minf(to.z, from.z))
	var z := sim.spawn_mutant(&"z_mid_wall", &"common", Vector3(0.0, 0.0, -60.0))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.target_pos = Vector3(0.0, 0.0, -20.0)
	z.alert_timer = 30.0
	var los_ok := func(_a: Vector3, _b: Vector3) -> bool: return true
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.0, -20.0)}]
	# El mutado está en el lado "−Z" y quiere ir hacia +Z: el muro simulado solo bloquea hacia -Z, así que avanza
	for _i: int in 20:
		sim.step_all(0.2, Vector3.ZERO, targets, los_ok)
	assert_true(z.position.z > -60.0, "MID mutant moves when the blocker allows it")
	# Bloqueador que lo frena todo: la posición no cambia
	var z2 := sim.spawn_mutant(&"z_mid_stop", &"common", Vector3(10.0, 0.0, -60.0))
	z2.ai_state = MutantStateMachine.AiState.CHASE
	z2.target_id = &"p1"
	z2.target_pos = Vector3(0.0, 0.0, -20.0)
	z2.alert_timer = 30.0
	sim.move_blocker = func(from: Vector3, _to: Vector3) -> Vector3: return from
	var start: Vector3 = z2.position
	for _i: int in 20:
		sim.step_all(0.2, Vector3.ZERO, targets, los_ok)
	assert_true(z2.position.is_equal_approx(start), "MID mutant cannot advance when the blocker stops it")


func _test_fall_damage_from_high_barrier() -> void:
	var cfg := MutantHordeConfigData.new()
	assert_near(MutantVaultLogic.fall_damage(1.0, cfg), 0.0, 0.001, "no fall damage below hard fall height")
	assert_true(MutantVaultLogic.fall_damage(2.1, cfg) > 15.0, "falling from 2.1 m hurts")
	# Aterrizaje real: cae del borde a 2,1 m con poca vida y muere
	var sim := MutantSimLogic.new(88)
	sim.register_archetype(_make_common_arch())
	var z := sim.spawn_mutant(&"z_fall", &"common", Vector3(0.0, 0.05, 0.0))
	z.hp = 10.0
	MutantVaultLogic.start_vault(z, Vector3(0.0, 0.05, -2.6), 2.1, sim.config, 1.0)
	for _i: int in 40:
		sim.step_all(0.1, Vector3(0.0, 0.0, 0.0), [])
		if z.is_dead:
			break
	assert_true(z.is_dead, "mutant with low hp dies from a hard fall")
	assert_eq(sim.drain_fall_deaths().size(), 1, "fall death is reported once for the service")
	assert_eq(sim.drain_fall_deaths().size(), 0, "fall deaths drain clears the queue")


func _test_investigate_search_before_wandering() -> void:
	var sim := MutantSimLogic.new(99)
	sim.register_archetype(_make_common_arch())
	var z := sim.spawn_mutant(&"z_search", &"common", Vector3(0.0, 0.0, -60.0))
	z.ai_state = MutantStateMachine.AiState.INVESTIGATE
	z.investigate_pos = z.position
	z.investigate_timer = 8.0
	var none: Array[Dictionary] = []
	var yaw0: float = z.yaw
	_step_n(sim, none, 10)
	assert_eq(z.ai_state, MutantStateMachine.AiState.INVESTIGATE, "mutant keeps searching right after arriving")
	assert_true(absf(z.yaw - yaw0) > 0.5, "searching mutant turns to look around")
	_step_n(sim, none, 30)
	assert_eq(z.ai_state, MutantStateMachine.AiState.WANDER, "gives up searching and resumes wandering")


func _test_heavy_mutant_goes_around_short_and_steps_over_long() -> void:
	var cfg := MutantHordeConfigData.new()
	var tank_arch := _make_common_arch()
	tank_arch.archetype_id = &"tank"
	tank_arch.can_vault = false
	tank_arch.steps_over_obstacles = true
	tank_arch.max_hop_height = 1.1
	tank_arch.max_climb_height = 1.1
	var base_sensor: Dictionary = {
		"center_blocked": true, "climbable": true, "barrier_height": 0.96, "is_vaultable": true,
		"vault_landing_ok": true, "landing_free": true, "landing_pos": Vector3(0.0, 0.05, -1.5), "barrier_top_y": 0.96,
		"left_blocked": true, "right_blocked": true,
	}
	var short_s: Dictionary = base_sensor.duplicate()
	short_s["extent_left"] = 3.0
	short_s["extent_right"] = 1.0
	assert_near(MutantVaultLogic.step_around_dir(short_s, cfg), 1.0, 0.001, "short obstacle: goes around the nearer (right) end")
	var long_s: Dictionary = base_sensor.duplicate()
	long_s["extent_left"] = 7.0
	long_s["extent_right"] = 7.0
	assert_near(MutantVaultLogic.step_around_dir(long_s, cfg), 0.0, 0.001, "long obstacle: steps over")
	assert_near(MutantVaultLogic.step_around_dir({}, cfg), 0.0, 0.001, "unmeasured extent: steps over")

	# Trayectoria de paso: sin retroceso, sube, cruza y baja sin pasarse del borde
	var a := Vector3(0.0, 0.05, 0.0)
	var b := Vector3(0.0, 0.05, -2.6)
	var max_y: float = 0.0
	var prev_z: float = 0.0
	var monotonic: bool = true
	for i: int in 41:
		var pos: Vector3 = TraversalMotion.step_over(a, b, 0.96, float(i) / 40.0)
		max_y = maxf(max_y, pos.y)
		if pos.z > prev_z + 0.0001:
			monotonic = false
		prev_z = pos.z
	assert_true(monotonic, "step-over never recoils backwards")
	assert_true(max_y > 0.96 and max_y < 1.3, "step-over clears the barrier edge without a high jump")

	# Pasa por encima: sin derribo ni daño, y vuelve a perseguir
	var sim := MutantSimLogic.new(123)
	sim.register_archetype(tank_arch)
	var z := sim.spawn_mutant(&"z_heavy", &"tank", Vector3(0.0, 0.05, 0.0))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.alert_timer = 30.0
	z.vault_cooldown_timer = 0.0
	var hp0: float = z.hp
	MutantVaultLogic.start_vault(z, Vector3(0.0, 0.05, -2.6), 0.96, sim.config, MutantVaultLogic.duration_scale_for(tank_arch, long_s, sim.config), true)
	assert_true(z.traversal.is_graceful(), "heavy vault is graceful")
	var landed: bool = false
	for _i: int in 60:
		landed = MutantVaultLogic.step_vault(z, 0.1, RandomNumberGenerator.new(), sim.config)
		if landed:
			break
	assert_true(landed, "heavy mutant finishes crossing")
	assert_eq(z.ai_state, MutantStateMachine.AiState.CHASE, "lands upright and keeps chasing (no knockdown)")
	assert_near(z.hp, hp0, 0.001, "no fall damage when stepping over")
	assert_true(not z.traversal.is_graceful(), "graceful flag cleared after landing")

	# Steering: obstáculo corto -> velocidad lateral; largo -> presiona para cruzar
	var z2 := sim.spawn_mutant(&"z_heavy2", &"tank", Vector3(0.0, 0.0, 5.0))
	z2.tactical_role = MutantRecord.TacticalRole.FRONT
	var res_short: Dictionary = MutantSteeringLogic.compute_move_velocity(z2, tank_arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, short_s, false, sim.config, 0.05)
	assert_true(absf((res_short["velocity"] as Vector3).x) > 0.5 and not bool(res_short["pressing_vaultable"]), "short obstacle: heavy mutant steers sideways instead of pressing")
	var z3 := sim.spawn_mutant(&"z_heavy3", &"tank", Vector3(0.0, 0.0, 5.0))
	var res_long: Dictionary = MutantSteeringLogic.compute_move_velocity(z3, tank_arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, long_s, false, sim.config, 0.05)
	assert_true(bool(res_long["pressing_vaultable"]), "long obstacle: heavy mutant presses to step over")
	# Anticipación: con el obstáculo aún lejos (sonda larga) rodea si es corto, pero no empieza a cruzar si es largo
	var far_short: Dictionary = short_s.duplicate()
	far_short["hit_distance"] = 4.0
	var z4 := sim.spawn_mutant(&"z_heavy4", &"tank", Vector3(0.0, 0.0, 5.0))
	var res_far: Dictionary = MutantSteeringLogic.compute_move_velocity(z4, tank_arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, far_short, false, sim.config, 0.05)
	assert_true(absf((res_far["velocity"] as Vector3).x) > 0.5, "heavy mutant starts avoiding a short obstacle from afar")
	var far_long: Dictionary = long_s.duplicate()
	far_long["hit_distance"] = 4.0
	var z5 := sim.spawn_mutant(&"z_heavy5", &"tank", Vector3(0.0, 0.0, 5.0))
	var res_far_long: Dictionary = MutantSteeringLogic.compute_move_velocity(z5, tank_arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, far_long, false, sim.config, 0.05)
	assert_true(not bool(res_far_long["pressing_vaultable"]), "does not press to cross a long obstacle until it is close")
	assert_true(not MutantVaultLogic.should_trigger_vault(z5, tank_arch, far_long, 0, true, 1.0, sim.config), "does not start crossing from afar")

	# Una valla de 3 m (altura > techo del pesado) no se cruza ni se rodea con la regla de paso
	var tall_s: Dictionary = long_s.duplicate()
	tall_s["barrier_height"] = 1.8
	assert_true(not MutantVaultLogic.is_climb_candidate(tank_arch, tall_s), "obstacle above heavy ceiling is not crossable")


func _test_common_flanker_vaults_reachable_high_obstacle() -> void:
	var sim := MutantSimLogic.new(321)
	var arch := _make_common_arch()
	sim.register_archetype(arch)
	var sensor: Dictionary = {
		"center_blocked": true, "left_blocked": false, "right_blocked": false, "climbable": true,
		"barrier_height": 1.5, "is_vaultable": false, "hit_distance": 1.2,
	}
	var z := sim.spawn_mutant(&"z_flank", &"common", Vector3(0.0, 0.0, 5.0))
	z.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	# Sin pila: 1,5 m supera su alcance (1,15 m): rodea por un costado libre
	z.last_crowd_behind = 0
	var around: Dictionary = MutantSteeringLogic.compute_move_velocity(z, arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, sensor, false, sim.config, 0.05)
	assert_true(not bool(around["pressing_vaultable"]), "flanker goes around a high obstacle it cannot reach yet")
	# Con pila de mutados detrás alcanza el borde: salta en lugar de rodear
	var z2 := sim.spawn_mutant(&"z_flank2", &"common", Vector3(0.0, 0.0, 5.0))
	z2.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	z2.last_crowd_behind = 3
	var cross: Dictionary = MutantSteeringLogic.compute_move_velocity(z2, arch, Vector3(0.0, 0.0, -1.0), 3.0, Vector3.ZERO, Vector3.ZERO, sensor, false, sim.config, 0.05)
	assert_true(bool(cross["pressing_vaultable"]), "flanker presses to vault a high obstacle once the pile reaches the edge")


func _test_record_is_alerted_for_companion_filter() -> void:
	var rec := MutantRecord.new()
	rec.ai_state = MutantStateMachine.AiState.WANDER
	assert_true(not rec.is_alerted(), "wandering mutant is not alerted")
	rec.ai_state = MutantStateMachine.AiState.IDLE
	assert_true(not rec.is_alerted(), "idle mutant is not alerted")
	for st in [MutantStateMachine.AiState.INVESTIGATE, MutantStateMachine.AiState.CHASE, MutantStateMachine.AiState.ATTACK]:
		rec.ai_state = st
		assert_true(rec.is_alerted(), "investigating/chasing/attacking mutant is alerted")
	rec.ai_state = MutantStateMachine.AiState.WANDER
	rec.target_id = &"player_1"
	assert_true(rec.is_alerted(), "mutant holding a target is alerted")
	rec.is_dead = true
	assert_true(not rec.is_alerted(), "dead mutant is never alerted")


func _test_tumble_trajectory_and_medium_obstacle_crossing() -> void:
	# Trayectoria pura: choque (rebote) -> remonte hasta el borde -> vuelco y caída
	var a := Vector3(0.0, 0.05, 0.0)
	var b := Vector3(0.0, 0.05, -2.6)
	var top: float = 0.96
	assert_true(TraversalMotion.tumble(a, b, top, 0.0).is_equal_approx(a), "tumble starts at start position")
	assert_true(TraversalMotion.tumble(a, b, top, 1.0).is_equal_approx(b), "tumble ends at landing position")
	var impact: Vector3 = TraversalMotion.tumble(a, b, top, 0.10)
	assert_near(impact.y, a.y, 0.001, "no vertical movement during impact")
	assert_true(impact.z > a.z, "impact recoils backwards, away from the obstacle")
	var peak_y: float = 0.0
	var peak_t: float = 0.0
	var prev: Vector3 = a
	var max_step: float = 0.0
	var falling_monotonic: bool = true
	var prev_fall_y: float = INF
	for i: int in 51:
		var t: float = float(i) / 50.0
		var pos: Vector3 = TraversalMotion.tumble(a, b, top, t)
		if pos.y > peak_y:
			peak_y = pos.y
			peak_t = t
		max_step = maxf(max_step, pos.distance_to(prev))
		prev = pos
		if t >= TraversalMotion.TUMBLE_TOP_END:
			if pos.y > prev_fall_y + 0.0001:
				falling_monotonic = false
			prev_fall_y = pos.y
	assert_near(peak_y, top + 0.12, 0.02, "body rises just above the barrier edge")
	assert_near(peak_t, TraversalMotion.TUMBLE_TOP_END, 0.04, "highest point is when crossing the edge")
	assert_true(falling_monotonic, "after the edge the body only falls")
	assert_true(max_step < 0.45, "trajectory is continuous (no teleports)")

	# Un obstáculo medio (<= max_hop_height) lo cruza un mutado solo, tras una breve espera
	var sim := MutantSimLogic.new(606)
	var arch := _make_common_arch()
	sim.register_archetype(arch)
	sim.config.vault_stumble_knockdown_chance = 1.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	var sensors: Dictionary = {}
	var zs: Array[MutantRecord] = []
	var heights: Array[float] = [0.96, 1.30]
	for i: int in heights.size():
		var zid := StringName("z_hop_%d" % i)
		var z := sim.spawn_mutant(zid, &"common", Vector3(float(i) * 6.0, 0.05, -2.5))
		z.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT # un flanqueador tampoco lo esquiva
		z.agile_dodger = false
		z.ai_state = MutantStateMachine.AiState.CHASE
		z.target_id = &"p1"
		z.alert_timer = 6.0
		zs.append(z)
		sensors[zid] = {
			"center_blocked": true, "left_blocked": false, "right_blocked": false,
			"is_vaultable": true, "vault_landing_ok": true, "landing_free": true,
			"landing_pos": Vector3(float(i) * 6.0, 0.05, -1.0),
			"barrier_top_y": heights[i], "barrier_height": heights[i], "climbable": true,
		}
	for _i: int in 4:
		sim.step_all(0.1, Vector3.ZERO, targets, Callable(), sensors)
	assert_eq(zs[0].ai_state, MutantStateMachine.AiState.VAULTING, "lone mutant crosses a medium obstacle without a crowd")
	assert_eq(zs[1].ai_state, MutantStateMachine.AiState.CHASE, "obstacle above max_hop_height still needs a pile to climb")
	sim.step_all(sim.config.vault_duration + 0.05, Vector3.ZERO, targets)
	assert_eq(zs[0].ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "mutant falls on the far side after the tumble")
	assert_near(zs[0].position.z, -1.0, 0.05, "tumble lands on far side")


func _test_high_obstacle_climb_with_pile_and_hard_ceiling() -> void:
	var sim := MutantSimLogic.new(707)
	var arch := _make_common_arch() # max_hop 1.15, techo duro 2.1
	sim.register_archetype(arch)
	var cfg: MutantHordeConfigData = sim.config
	cfg.vault_stumble_knockdown_chance = 0.0

	var make_sensor := func(h: float, climbable: bool) -> Dictionary:
		return {
			"center_blocked": true, "is_vaultable": false, "climbable": climbable,
			"vault_landing_ok": true, "landing_free": true, "barrier_height": h,
			"landing_pos": Vector3(0.0, 0.05, -1.0), "barrier_top_y": h,
		}
	# Intenta trepar durante `seconds`; devuelve true si en algún momento dispara el vuelco
	var tries := func(rec: MutantRecord, sensor: Dictionary, crowd: int, seconds: float) -> bool:
		rec.barrier_pressure_timer = 0.0
		var t: float = 0.0
		while t < seconds:
			if MutantVaultLogic.should_trigger_vault(rec, arch, sensor, crowd, true, 0.1, cfg):
				return true
			t += 0.1
		return false

	var z := sim.spawn_mutant(&"z_climb", &"common", Vector3(0.0, 0.05, -2.0))
	z.agile_dodger = false
	var wall_1_8: Dictionary = make_sensor.call(1.8, true)
	assert_false(tries.call(z, wall_1_8, 0, 3.0), "a lone non-agile mutant cannot climb a 1.8 m climbable")
	assert_false(tries.call(z, wall_1_8, 4, 3.0), "the crowd no longer adds abstract reach (the physical pile does)")
	assert_true(MutantVaultLogic.world_pile_face(z, arch, wall_1_8, true, cfg) != null, "pressing a 1.8 m climbable it can't reach asks for a pile")
	assert_true(MutantVaultLogic.world_pile_face(z, arch, make_sensor.call(1.0, true), true, cfg) == null, "a reachable one needs no pile")
	z.agile_dodger = true
	assert_true(tries.call(z, make_sensor.call(1.5, true), 0, 3.0), "agile mutant climbs 1.5 m alone")
	z.agile_dodger = false

	# Techo duro y tipo: solo, nunca lo muy alto ni lo no escalable
	assert_false(tries.call(z, make_sensor.call(2.5, true), 12, 4.0), "above the hard ceiling nothing crosses alone")
	assert_false(tries.call(z, make_sensor.call(1.8, false), 12, 4.0), "non-climbable wall is never crossed")
	assert_true(MutantVaultLogic.world_pile_face(z, arch, make_sensor.call(1.8, false), true, cfg) == null, "non-climbable never gets a pile")
	assert_true(MutantVaultLogic.is_climb_candidate(arch, make_sensor.call(1.8, true)), "1.8 m climbable is a climb candidate")
	assert_false(MutantVaultLogic.is_climb_candidate(arch, make_sensor.call(2.5, true)), "2.5 m is not a candidate")
	assert_false(MutantVaultLogic.is_climb_candidate(arch, make_sensor.call(1.8, false)), "smooth wall is not a candidate")

	# Los altos tardan más y las caídas duras siempre derriban
	assert_near(MutantVaultLogic.duration_scale_for(arch, make_sensor.call(0.96, true), cfg), 1.0, 0.001, "medium obstacle uses base duration")
	assert_near(MutantVaultLogic.duration_scale_for(arch, make_sensor.call(2.1, true), cfg), cfg.climb_duration_scale_max, 0.001, "ceiling-height obstacle uses the longest tumble")
	MutantVaultLogic.start_vault(z, Vector3(0.0, 0.05, -1.0), 1.8, cfg, 1.2)
	assert_near(z.traversal.duration, cfg.vault_duration * 1.2, 0.001, "duration scale applied to the tumble")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	MutantVaultLogic.step_vault(z, z.traversal.duration + 0.1, rng, cfg)
	assert_eq(z.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "hard fall from 1.8 m always knocks down")
	assert_near(z.state_timer, cfg.vault_stumble_duration * 1.5, 0.001, "hard fall takes longer to recover from")


func _test_attack_only_damages_target_actually_in_reach() -> void:
	var sim := MutantSimLogic.new(909)
	sim.register_archetype(_make_common_arch())
	var blocked := func(_a: Vector3, _b: Vector3) -> bool: return false
	var clear := func(_a: Vector3, _b: Vector3) -> bool: return true

	# Objetivo REAL lejos, pero la última posición vista (target_pos) a tiro del mutado:
	# el golpe cae en el vacío y no debe dañar a nadie
	var far_hits: int = 0
	var z := sim.spawn_mutant(&"z_swing", &"common", Vector3(0.0, 0.0, -3.5))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.target_pos = Vector3(0.0, 0.0, -2.0)
	z.alert_timer = 6.0
	var far_targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(25.0, 0.0, 0.0)}]
	for _i: int in 8:
		far_hits += sim.step_all(0.1, Vector3.ZERO, far_targets, clear).size()
	assert_eq(far_hits, 0, "swinging at the last seen spot never damages a target that is actually far away")

	# Objetivo real al alcance pero con una pared en medio: tampoco daña
	var z2 := sim.spawn_mutant(&"z_wall", &"common", Vector3(0.0, 0.0, -1.0))
	z2.ai_state = MutantStateMachine.AiState.ATTACK
	z2.target_id = &"p2"
	z2.target_pos = Vector3.ZERO
	z2.alert_timer = 6.0
	z2.attack_pending = true
	z2.attack_windup_timer = 0.05
	var near_targets: Array[Dictionary] = [{"id": &"p2", "pos": Vector3.ZERO}]
	assert_eq(sim.step_all(0.1, Vector3.ZERO, near_targets, blocked).size(), 0, "no damage through a wall")

	# Objetivo real al alcance y visible: sí daña, en la posición real
	var z3 := sim.spawn_mutant(&"z_hit", &"common", Vector3(50.0, 0.0, -1.0))
	z3.ai_state = MutantStateMachine.AiState.ATTACK
	z3.target_id = &"p3"
	z3.target_pos = Vector3(50.0, 0.0, 0.0)
	z3.alert_timer = 6.0
	z3.attack_pending = true
	z3.attack_windup_timer = 0.05
	var hit_targets: Array[Dictionary] = [{"id": &"p3", "pos": Vector3(50.0, 0.0, 0.0)}]
	var attacks: Array[Dictionary] = sim.step_all(0.1, Vector3(50.0, 0.0, 0.0), hit_targets, clear)
	assert_eq(attacks.size(), 1, "target in reach and visible is damaged")
	if attacks.size() == 1:
		assert_eq(attacks[0]["target_id"], &"p3", "attack carries the right target")


func _test_barrier_impact_noise_events() -> void:
	var sim := MutantSimLogic.new(808)
	sim.register_archetype(_make_common_arch())
	var cfg: MutantHordeConfigData = sim.config
	assert_near(MutantVaultLogic.barrier_noise_radius(EntityTags.OBSTACLE_KIND_FENCE, cfg), cfg.barrier_noise_fence, 0.001, "fence impact radius")
	assert_near(MutantVaultLogic.barrier_noise_radius(EntityTags.OBSTACLE_KIND_VEHICLE, cfg), cfg.barrier_noise_vehicle, 0.001, "vehicle impact radius")
	assert_near(MutantVaultLogic.barrier_noise_radius(&"", cfg), cfg.barrier_noise_default, 0.001, "unknown kind uses default radius")
	assert_true(cfg.barrier_noise_fence > cfg.barrier_noise_vehicle, "a metal fence rattles louder than a vehicle")

	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	var sensors: Dictionary = {}
	for i: int in 2:
		var zid := StringName("z_noise_%d" % i)
		var z := sim.spawn_mutant(zid, &"common", Vector3(float(i) * 3.0, 0.05, -2.5))
		z.ai_state = MutantStateMachine.AiState.CHASE
		z.target_id = &"p1"
		z.alert_timer = 6.0
		sensors[zid] = {
			"center_blocked": true, "left_blocked": false, "right_blocked": false,
			"is_vaultable": true, "vault_landing_ok": true, "landing_free": true,
			"landing_pos": Vector3(float(i) * 3.0, 0.05, -1.0),
			"barrier_top_y": 0.96, "barrier_height": 0.96, "climbable": true,
			"obstacle_kind": EntityTags.OBSTACLE_KIND_FENCE,
		}
	for _i: int in 4:
		sim.step_all(0.1, Vector3.ZERO, targets, Callable(), sensors)
	var events: Array[Dictionary] = sim.drain_barrier_events()
	assert_eq(events.size(), 1, "two mutants tumbling at once emit a single impact (cooldown)")
	assert_near(float(events[0]["radius"]), cfg.barrier_noise_fence, 0.001, "impact event carries the fence radius")
	assert_eq(events[0]["kind"], EntityTags.OBSTACLE_KIND_FENCE, "impact event carries the obstacle kind")
	assert_eq(sim.drain_barrier_events().size(), 0, "draining empties the queue")

	# El ruido alerta a un mutado ocioso cercano (sin source_id: no lo fija como objetivo)
	var idle := sim.spawn_mutant(&"z_idle_near", &"common", Vector3(10.0, 0.05, -2.5))
	idle.ai_state = MutantStateMachine.AiState.WANDER
	sim.apply_noise(events[0]["origin"], float(events[0]["radius"]), &"")
	assert_eq(idle.ai_state, MutantStateMachine.AiState.INVESTIGATE, "impact noise draws idle mutants to the fence")
	assert_eq(idle.target_id, &"", "impact noise does not set a target")


func _test_group_alert_on_sighting() -> void:
	var sim := MutantSimLogic.new(41)
	sim.register_archetype(_make_common_arch())
	var spotter := sim.spawn_mutant(&"z_spot", &"common", Vector3(0.0, 0.0, -3.0))
	spotter.yaw = PI
	var behind := sim.spawn_mutant(&"z_behind", &"common", Vector3(0.0, 0.0, -12.0))
	behind.yaw = 0.0 # de espaldas al objetivo: no lo ve por sí mismo
	var far_one := sim.spawn_mutant(&"z_far_quiet", &"common", Vector3(0.0, 0.0, -30.0))
	far_one.ai_state = MutantStateMachine.AiState.WANDER
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.05, Vector3.ZERO, targets)
	assert_eq(spotter.ai_state, MutantStateMachine.AiState.CHASE, "close mutant confirms sighting instantly")
	assert_eq(behind.ai_state, MutantStateMachine.AiState.INVESTIGATE, "nearby mutant is alerted by the spotter")
	assert_true(behind.investigate_pos.distance_to(Vector3.ZERO) < 0.01, "alerted mutant investigates the spotted position")
	assert_true(far_one.ai_state != MutantStateMachine.AiState.INVESTIGATE, "mutant outside shout radius is not alerted")


func _test_lost_sight_uses_last_seen_pos_and_gives_up() -> void:
	var sim := MutantSimLogic.new(31)
	sim.register_archetype(_make_common_arch())
	var blocked := func(_a: Vector3, _b: Vector3) -> bool: return false

	# Sin visión: no debe seguir la posición real del objetivo, sino la última vista
	var z := sim.spawn_mutant(&"z_lost", &"common", Vector3(0.0, 0.0, -10.0))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.target_pos = Vector3(0.0, 0.0, -2.0)
	z.alert_timer = 7.0
	var hidden: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.0, 0.0)}]
	sim.step_all(0.1, Vector3.ZERO, hidden, blocked)
	assert_eq(z.target_pos, Vector3(0.0, 0.0, -2.0), "target_pos stays at last seen position without line of sight")
	assert_eq(z.ai_state, MutantStateMachine.AiState.CHASE, "still heads to last seen position")

	# Sin objetivos vivos: la alerta caduca y pasa a investigar (no CHASE eterno)
	z.alert_timer = 0.05
	var none: Array[Dictionary] = []
	sim.step_all(0.1, Vector3.ZERO, none, blocked)
	assert_eq(z.ai_state, MutantStateMachine.AiState.INVESTIGATE, "gives up chase when no targets remain")
	assert_eq(z.target_id, &"", "target cleared after giving up")

	# Un mutado MID tampoco debe detectar a través de paredes
	var mid := sim.spawn_mutant(&"z_mid", &"common", Vector3(0.0, 0.0, -60.0))
	mid.ai_state = MutantStateMachine.AiState.WANDER
	mid.mid_accum = 1.0
	var near_target: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.0, -55.0)}]
	sim.step_all(0.05, Vector3.ZERO, near_target, blocked)
	assert_true(mid.ai_state != MutantStateMachine.AiState.CHASE, "MID mutant respects line of sight")


## Avanza la simulación n pasos de 0.1 s (la detección ahora es gradual, no instantánea).
func _step_n(sim: MutantSimLogic, targets: Array[Dictionary], n: int) -> void:
	for _i: int in n:
		sim.step_all(0.1, Vector3.ZERO, targets)


func _make_common_arch() -> MutantArchetypeData:
	var a := MutantArchetypeData.new()
	a.archetype_id = &"common"
	a.max_hp = 100.0
	a.walk_speed = 1.5
	a.chase_speed = 4.0
	a.crawl_speed_mult = 0.35
	a.attack_damage = 14.0
	a.attack_range = 1.8
	a.sight_range = 16.0
	a.proximity_sense_range = 4.0
	a.hearing_sensitivity = 1.0
	a.knockdown_duration = 1.5
	a.getup_duration = 0.8
	return a


func _make_tank_arch() -> MutantArchetypeData:
	var t := MutantArchetypeData.new()
	t.archetype_id = &"tank"
	t.entity_type = &"mutant_tank"
	t.max_hp = 520.0
	t.walk_speed = 1.2
	t.chase_speed = 3.2
	t.crawl_speed_mult = 0.42
	t.attack_damage = 34.0
	t.attack_range = 2.2
	t.knockdown_resistance = 0.5
	t.dismember_resistance = 0.4
	t.instant_kill_resistance = 0.85
	return t


func _test_200_mutants_lod_tiers_and_pool_cap() -> void:
	var sim := MutantSimLogic.new(123)
	sim.register_archetype(_make_common_arch())
	sim.register_archetype(_make_tank_arch())
	sim.max_near_active = 72

	# 100 mutados dentro de NEAR (deben capearse a 72 NEAR y 28 degradados a MID)
	for i: int in 100:
		sim.spawn_mutant(StringName("zn_%d" % i), &"common", Vector3(float(i % 10) * 2.0, 0.0, -5.0 - float(i / 10) * 2.0), i % 5)
	# 60 mutados en MID (~65m)
	for i: int in 60:
		sim.spawn_mutant(StringName("zm_%d" % i), &"common", Vector3(65.0 + float(i % 6), 0.0, float(i / 6)), i % 5)
	# 40 mutados en FAR (~135m)
	for i: int in 40:
		sim.spawn_mutant(StringName("zf_%d" % i), &"tank" if i < 10 else &"common", Vector3(135.0, 0.0, float(i)), 0)

	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.016, Vector3.ZERO, empty_targets)
	var counts: Dictionary = sim.get_counts_by_tier()
	assert_eq(counts["alive"], 200, "all 200 mutants alive in simulation")
	assert_eq(counts["near"], 72, "NEAR capped at max_near_active (72)")
	assert_eq(counts["mid"], 88, "excess near mutants fall back to MID alongside 60 MID")
	assert_eq(counts["far"], 40, "40 mutants simulated in FAR without rendering")


func _test_detection_by_sight_and_noise() -> void:
	var sim := MutantSimLogic.new(77)
	sim.register_archetype(_make_common_arch())

	# Mutado lejos de vista (35m)
	var z_noise := sim.spawn_mutant(&"z_noise", &"common", Vector3(0.0, 0.0, -35.0))
	# Mutado muy lejos (70m) fuera de ruido de ballesta (4m) pero dentro de sniper (75m)
	var z_far := sim.spawn_mutant(&"z_far", &"common", Vector3(0.0, 0.0, -70.0))

	# Ruido silencioso de ballesta no debe alertar a 35m
	var alerted_quiet: int = sim.apply_noise(Vector3.ZERO, 4.0, &"p1")
	assert_eq(alerted_quiet, 0, "silent crossbow noise does not alert distant mutants")
	assert_eq(z_noise.ai_state, MutantStateMachine.AiState.WANDER, "still wandering after silent shot")

	# Disparo de escopeta (radio 60m) sí alerta al de 35m pero no al de 70m
	var alerted_shotgun: int = sim.apply_noise(Vector3.ZERO, 60.0, &"p1")
	assert_eq(alerted_shotgun, 1, "shotgun noise alerts mutant within 60m")
	assert_eq(z_noise.ai_state, MutantStateMachine.AiState.INVESTIGATE, "mutant investigates gunshot origin")
	assert_eq(z_far.ai_state, MutantStateMachine.AiState.WANDER, "mutant outside 60m stays wandering")

	# Detección directa por proximidad/vista
	var z_sight := sim.spawn_mutant(&"z_sight", &"common", Vector3(0.0, 0.0, -8.0))
	z_sight.yaw = PI # mirando hacia +Z (donde está el jugador en 0,0,0)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.1, Vector3.ZERO, targets)
	assert_true(z_sight.awareness > 0.0 and z_sight.ai_state != MutantStateMachine.AiState.CHASE, "sighting at 8m builds awareness gradually instead of instant chase")
	_step_n(sim, targets, 15)
	assert_eq(z_sight.ai_state, MutantStateMachine.AiState.CHASE, "mutant chases target within sight cone")


func _test_dismemberment_and_knockdown_lifecycle() -> void:
	var sim := MutantSimLogic.new(99)
	sim.register_archetype(_make_common_arch())

	var rec := sim.spawn_mutant(&"z_melee", &"common", Vector3(0.0, 0.0, -5.0))
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	_step_n(sim, targets, 12)
	var normal_speed: float = rec.desired_velocity.length()

	# Desmembrar -> queda lento arrastrándose
	var res_dis: Dictionary = sim.apply_melee_outcome(&"z_melee", true, false, false)
	assert_true(res_dis["dismembered"], "dismemberment applied")
	assert_true(rec.is_dismembered, "mutant marked dismembered")
	sim.step_all(0.05, Vector3.ZERO, targets)
	var crawl_speed: float = rec.desired_velocity.length()
	assert_true(crawl_speed > 0.1 and crawl_speed < normal_speed * 0.5, "dismembered mutant crawls much slower")

	# Derribar -> cae (KNOCKED_DOWN), no se mueve, luego se levanta (GETTING_UP) y vuelve a perseguir
	var res_kd: Dictionary = sim.apply_melee_outcome(&"z_melee", false, true, false)
	assert_true(res_kd["knocked_down"], "knockdown applied")
	assert_eq(rec.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "enters KNOCKED_DOWN state")
	sim.step_all(0.5, Vector3.ZERO, targets)
	assert_near(rec.desired_velocity.length(), 0.0, 0.01, "cannot move while knocked down")

	# Pasa knockdown_duration (1.5s total) -> GETTING_UP
	sim.step_all(1.1, Vector3.ZERO, targets)
	assert_eq(rec.ai_state, MutantStateMachine.AiState.GETTING_UP, "transitions to GETTING_UP after knockdown")

	# Pasa getup_duration (0.8s) -> vuelve a CHASE (aún desmembrado/arrastrándose)
	sim.step_all(0.9, Vector3.ZERO, targets)
	assert_eq(rec.ai_state, MutantStateMachine.AiState.CHASE, "resumes CHASE after getting up")
	assert_true(rec.is_dismembered, "remains dismembered after getting up")


func _test_tank_archetype_and_mid_ray_hit() -> void:
	var sim := MutantSimLogic.new(55)
	sim.register_archetype(_make_common_arch())
	sim.register_archetype(_make_tank_arch())

	var tank := sim.spawn_mutant(&"z_tank", &"tank", Vector3(0.0, 0.0, -75.0))
	assert_near(tank.max_hp, 520.0, 0.01, "tank spawns with 520 HP")

	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.016, Vector3.ZERO, empty_targets)
	assert_eq(tank.lod_tier, SimLod.Tier.MID, "tank at 75m is in MID tier")

	var hit: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.1, 0.0), Vector3.FORWARD, 200.0)
	assert_false(hit.is_empty(), "sniper ray hits MID mutant without collider")
	assert_eq(hit["mutant_id"], &"z_tank", "ray hit identifies tank mutant")

	var killed: bool = sim.apply_damage(&"z_tank", 115.0, &"p1", hit["position"])
	assert_false(killed, "single sniper shot does not kill 520 HP tank")
	assert_near(tank.hp, 405.0, 0.01, "tank takes 115 damage")


func _test_tank_instant_kill_resistance_knockback_and_origin_target() -> void:
	var sim := MutantSimLogic.new(314)
	sim.register_archetype(_make_common_arch())
	var immune_tank := _make_tank_arch()
	immune_tank.instant_kill_resistance = 1.0
	sim.register_archetype(immune_tank)

	var tank := sim.spawn_mutant(&"z_tk", &"tank", Vector3(0.0, 0.0, -3.0))
	var res_ik: Dictionary = sim.apply_melee_outcome(&"z_tk", false, false, true)
	assert_false(res_ik["killed"], "tank with instant_kill_resistance=1.0 resists instant kill")
	assert_false(tank.is_dead, "tank remains alive after resisted instant kill")

	# Knockback escala según resistencia y decae durante simulación
	sim.apply_knockback(&"z_tk", Vector3.BACK, 6.0)
	assert_true(tank.knockback_velocity.z > 1.0, "knockback impulse applied")

	# Objetivo exactamente en Vector3.ZERO debe mantenerse en CHASE aunque salga del cono visual breve
	var z_c := sim.spawn_mutant(&"z_origin", &"common", Vector3(0.0, 0.0, -6.0))
	z_c.yaw = 0.0
	z_c.ai_state = MutantStateMachine.AiState.CHASE
	z_c.target_id = &"p1"
	z_c.target_pos = Vector3.ZERO
	z_c.alert_timer = 5.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.1, Vector3.ZERO, targets)
	assert_eq(z_c.ai_state, MutantStateMachine.AiState.CHASE, "keeps chasing target located at Vector3.ZERO")

	# Ruido de otra fuente no roba el foco de un mutado que ya persigue activamente
	sim.apply_noise(Vector3(12.0, 0.0, 0.0), 40.0, &"p2")
	assert_eq(z_c.target_id, &"p1", "noise does not hijack active chase target")


func _test_zonal_damage_head_body_legs() -> void:
	var z_pos := Vector3(0.0, 0.0, -5.0)
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 1.55, -5.0), z_pos, 1.80, false),
		MutantDamageLogic.HitZone.HEAD,
		"upper hit resolves to HEAD"
	)
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 1.00, -5.0), z_pos, 1.80, false),
		MutantDamageLogic.HitZone.BODY,
		"mid torso hit resolves to BODY"
	)
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.35, -5.0), z_pos, 1.80, false),
		MutantDamageLogic.HitZone.LEGS,
		"lower hit resolves to LEGS"
	)
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.25, -5.0), z_pos, 1.80, true),
		MutantDamageLogic.HitZone.BODY,
		"dismembered crawler cannot take LEGS zone hits"
	)

	var sim := MutantSimLogic.new(2026)
	var sturdy := _make_common_arch()
	sturdy.max_hp = 300.0
	sim.register_archetype(sturdy)

	var z_head := sim.spawn_mutant(&"zh", &"common", z_pos)
	var head_res: Dictionary = sim.apply_zonal_damage(&"zh", 50.0, MutantDamageLogic.HitZone.HEAD, &"p1", z_pos)
	assert_near(float(head_res["damage_applied"]), 50.0 * MutantDamageLogic.HEADSHOT_DAMAGE_MULT, 0.01, "HEAD applies 2.2x damage")
	if not bool(head_res["killed"]):
		assert_near(z_head.hp, 300.0 - 50.0 * MutantDamageLogic.HEADSHOT_DAMAGE_MULT, 0.01, "HEAD damage deducted from HP")

	var z_body := sim.spawn_mutant(&"zb", &"common", z_pos)
	var body_res: Dictionary = sim.apply_zonal_damage(&"zb", 50.0, MutantDamageLogic.HitZone.BODY, &"p1", z_pos)
	assert_near(float(body_res["damage_applied"]), 50.0, 0.01, "BODY applies 1.0x damage")
	assert_near(z_body.hp, 250.0, 0.01, "BODY damage deducted cleanly")

	var z_legs := sim.spawn_mutant(&"zl", &"common", z_pos)
	var legs_res: Dictionary = sim.apply_zonal_damage(&"zl", 50.0, MutantDamageLogic.HitZone.LEGS, &"p1", z_pos)
	assert_near(float(legs_res["damage_applied"]), 50.0 * MutantDamageLogic.LEGS_DAMAGE_MULT, 0.01, "LEGS applies 0.65x damage")
	assert_near(z_legs.hp, 300.0 - 50.0 * MutantDamageLogic.LEGS_DAMAGE_MULT, 0.01, "LEGS reduced damage deducted")

	var z_body_bonus := sim.spawn_mutant(&"zbb", &"common", z_pos)
	var body_scaled: Dictionary = sim.apply_zonal_damage(&"zbb", 50.0, MutantDamageLogic.HitZone.BODY, &"p1", z_pos, 1.0, 1.0, 1.0, 1.50)
	assert_near(float(body_scaled["damage_applied"]), 75.0, 0.01, "body_bonus_mult scales BODY hits cleanly")
	var head_unscaled: Dictionary = sim.apply_zonal_damage(&"zbb", 50.0, MutantDamageLogic.HitZone.HEAD, &"p1", z_pos, 1.0, 1.0, 1.0, 1.50)
	assert_near(float(head_unscaled["damage_applied"]), 50.0 * MutantDamageLogic.HEADSHOT_DAMAGE_MULT, 0.01, "body_bonus_mult does not scale HEAD hits")
	var legs_unscaled: Dictionary = sim.apply_zonal_damage(&"zbb", 50.0, MutantDamageLogic.HitZone.LEGS, &"p1", z_pos, 1.0, 1.0, 1.0, 1.50)
	assert_near(float(legs_unscaled["damage_applied"]), 50.0 * MutantDamageLogic.LEGS_DAMAGE_MULT, 0.01, "body_bonus_mult does not scale LEGS hits")



func _test_stealth_visibility_reduces_detection() -> void:
	var sim := MutantSimLogic.new(808)
	sim.register_archetype(_make_common_arch())

	# sight_range = 16.0; a 12m un objetivo agachado sin linterna (0.55 => 8.8m) no debe detectarse
	var z_far_cone := sim.spawn_mutant(&"z_stealth_far", &"common", Vector3(0.0, 0.0, -12.0))
	z_far_cone.yaw = PI
	var z_close_cone := sim.spawn_mutant(&"z_stealth_close", &"common", Vector3(0.0, 0.0, -7.5))
	z_close_cone.yaw = PI

	var crouched_targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO, "visibility_mult": 0.55}]
	_step_n(sim, crouched_targets, 20)
	assert_true(z_far_cone.ai_state != MutantStateMachine.AiState.CHASE, "crouched dark player at 12m avoids mutant sight detection")
	assert_eq(z_close_cone.ai_state, MutantStateMachine.AiState.CHASE, "crouched dark player at 7.5m still detected within reduced 8.8m cone")

	var standing_targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO, "visibility_mult": 1.0}]
	_step_n(sim, standing_targets, 20)
	assert_eq(z_far_cone.ai_state, MutantStateMachine.AiState.CHASE, "standing player at 12m is detected inside 16m sight cone")


func _test_safe_zone_wander_avoidance() -> void:
	var sim := MutantSimLogic.new(909)
	sim.register_archetype(_make_common_arch())
	sim.safe_zone_center = Vector3.ZERO
	sim.safe_zone_radius = 22.0

	var z_in := sim.spawn_mutant(&"z_inside", &"common", Vector3(0.0, 0.0, -10.0))
	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.05, Vector3.ZERO, empty_targets)
	var target_flat_dist: float = Vector2(z_in.wander_target.x, z_in.wander_target.z).length()
	assert_true(target_flat_dist >= 23.0, "wandering mutant inside base safe zone picks exit target outside perimeter")

	# Mutado en persecución sí puede seguir persiguiendo hacia la zona segura
	var z_chase := sim.spawn_mutant(&"z_chaser", &"common", Vector3(0.0, 0.0, -25.0))
	z_chase.ai_state = MutantStateMachine.AiState.CHASE
	z_chase.target_id = &"p1"
	z_chase.target_pos = Vector3.ZERO
	z_chase.alert_timer = 5.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.05, Vector3.ZERO, targets)
	assert_eq(z_chase.ai_state, MutantStateMachine.AiState.CHASE, "chasing mutant is not blocked by base wander safe zone")
	assert_true(z_chase.desired_velocity.z > 0.5, "chasing mutant advances toward target inside base")


func _test_spatial_grid_separation_and_mid_spread() -> void:
	var sim := MutantSimLogic.new(101)
	sim.register_archetype(_make_common_arch())
	sim.near_radius = 20.0
	sim.mid_radius = 90.0

	# Dos mutados muy juntos en MID (~50m) deben repelerse para no colapsar en el mismo punto
	var zm1 := sim.spawn_mutant(&"zm_1", &"common", Vector3(50.0, 0.0, 0.0))
	var zm2 := sim.spawn_mutant(&"zm_2", &"common", Vector3(50.25, 0.0, 0.0))
	zm1.ai_state = MutantStateMachine.AiState.CHASE
	zm2.ai_state = MutantStateMachine.AiState.CHASE
	zm1.target_id = &"p1"
	zm2.target_id = &"p1"
	zm1.alert_timer = 5.0
	zm2.alert_timer = 5.0
	zm1.mid_accum = MutantSimLogic.MID_TICK_INTERVAL
	zm2.mid_accum = MutantSimLogic.MID_TICK_INTERVAL

	var start_sep: float = zm1.position.distance_to(zm2.position)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(50.0, 0.0, -30.0)}]
	for _i: int in 4:
		sim.step_all(MutantSimLogic.MID_TICK_INTERVAL, Vector3.ZERO, targets)
	var end_sep: float = Vector2(zm1.position.x - zm2.position.x, zm1.position.z - zm2.position.z).length()
	assert_true(end_sep > start_sep + 0.15, "MID tier mutants separate via spatial grid instead of overlapping")


func _test_tactical_roles_multi_target_and_reassignment() -> void:
	var sim := MutantSimLogic.new(202)
	var common := _make_common_arch()
	common.can_flank = true
	var tank := _make_tank_arch()
	tank.can_flank = false
	sim.register_archetype(common)
	sim.register_archetype(tank)

	# Tanque siempre es FRONT aunque haya otros frontales
	var z_tank := sim.spawn_mutant(&"z_tk_role", &"tank", Vector3(0.0, 0.0, -10.0))
	var targets: Array[Dictionary] = [
		{"id": &"p1", "pos": Vector3.ZERO},
		{"id": &"comp1", "pos": Vector3(25.0, 0.0, 0.0)},
	]
	sim.step_all(0.05, Vector3.ZERO, targets)
	assert_eq(z_tank.tactical_role, MutantRecord.TacticalRole.FRONT, "tank always keeps FRONT tactical role")

	# 8 comunes persiguiendo a p1 deben repartirse roles variados (no todos FRONT)
	var roles_seen: Dictionary = {}
	for i: int in 8:
		var z := sim.spawn_mutant(StringName("zc_%d" % i), &"common", Vector3(float(i) * 0.8 - 3.0, 0.0, -10.0))
		z.yaw = PI
	# Se evalúa justo al empezar la persecución (después el detector de atasco rota roles legítimamente)
	for _i: int in 20:
		sim.step_all(0.1, Vector3.ZERO, targets)
		var all_chasing: bool = true
		for j: int in 8:
			if (sim.records[StringName("zc_%d" % j)] as MutantRecord).ai_state != MutantStateMachine.AiState.CHASE:
				all_chasing = false
		if all_chasing:
			break
	for i: int in 8:
		var z: MutantRecord = sim.records[StringName("zc_%d" % i)] as MutantRecord
		roles_seen[int(z.tactical_role)] = true
	assert_true(roles_seen.size() >= 3, "common pack distributes across front, flank, and encircle roles")

	# Si muere p1, mutado que lo perseguía limpia asignación y adopta nuevo target si comp1 entra en vista
	var tracked := sim.records[&"zc_0"] as MutantRecord
	var only_comp: Array[Dictionary] = [{"id": &"comp1", "pos": Vector3(25.0, 0.0, 0.0)}]
	tracked.alert_timer = 0.0
	sim.step_all(0.1, Vector3.ZERO, only_comp)
	assert_eq(tracked.target_id, &"", "dead/gone target clears target_id cleanly")


func _test_wall_steering_and_stuck_recovery() -> void:
	var sim := MutantSimLogic.new(303)
	sim.register_archetype(_make_common_arch())
	var z := sim.spawn_mutant(&"z_wall", &"common", Vector3(0.0, 0.0, -8.0))
	z.tactical_role = MutantRecord.TacticalRole.FRONT
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.alert_timer = 5.0

	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	var sensor_map: Dictionary = {
		&"z_wall": {
			"center_blocked": true,
			"left_blocked": true,
			"right_blocked": false,
			"is_vaultable": false,
		}
	}
	sim.step_all(0.05, Vector3.ZERO, targets, Callable(), sensor_map)
	# El mutado mira hacia +Z: su derecha (lado libre) es -X en el mundo
	assert_true(z.desired_velocity.x < -0.5, "blocked center & left steers toward clear right side")
	assert_true(z.avoid_commit_timer > 0.1, "commits turn direction to avoid wall oscillation")

	# Simular atasco sin movimiento durante > stuck_timeout_sec
	var prev_turn: float = z.avoid_turn_dir
	var prev_role: int = int(z.tactical_role)
	z.stuck_anchor_pos = z.position
	z.stuck_timer = 0.0
	sim.step_all(sim.config.stuck_timeout_sec + 0.1, Vector3.ZERO, targets, Callable(), sensor_map)
	assert_true(z.stuck_escape_timer > 0.1, "stuck detector activates escape recovery when stalled")
	assert_true(z.avoid_turn_dir != prev_turn or int(z.tactical_role) != prev_role, "stuck recovery flips turn or rotates role")


func _test_agile_sidestep_dodge() -> void:
	var sim := MutantSimLogic.new(404)
	sim.register_archetype(_make_common_arch())
	var z := sim.spawn_mutant(&"z_agile", &"common", Vector3(0.0, 0.0, -6.5))
	z.agile_dodger = true
	z.tactical_role = MutantRecord.TacticalRole.FRONT
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.alert_timer = 5.0

	sim.set_aim_focus(&"p1", Vector3.ZERO, Vector3.FORWARD)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]
	sim.step_all(0.05, Vector3.ZERO, targets)
	assert_true(z.sidestep_timer > 0.0, "agile mutant triggers sidestep when aimed at within range")
	assert_true(absf(z.desired_velocity.x) > 0.8, "sidestep adds strong lateral velocity component")


func _test_vault_pressure_edge_cases_and_save_recovery() -> void:
	var sim := MutantSimLogic.new(505)
	var common := _make_common_arch()
	common.can_vault = true
	sim.register_archetype(common)
	sim.config.hop_hesitation_sec = 0.6
	sim.config.vault_stumble_knockdown_chance = 1.0

	var z_front := sim.spawn_mutant(&"z_vfront", &"common", Vector3(0.0, 0.05, -2.5))
	z_front.tactical_role = MutantRecord.TacticalRole.FRONT
	z_front.ai_state = MutantStateMachine.AiState.CHASE
	z_front.target_id = &"p1"
	z_front.alert_timer = 6.0

	var sensor_vault_open: Dictionary = {
		&"z_vfront": {
			"center_blocked": true,
			"left_blocked": true,
			"right_blocked": true,
			"is_vaultable": true,
			"climbable": true,
			"barrier_height": 0.96,
			"vault_landing_ok": true,
			"landing_free": true,
			"landing_pos": Vector3(0.0, 0.05, -1.0),
			"barrier_top_y": 1.0,
		}
	}
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3.ZERO}]

	# 1 solo mutado aún no cumple la espera de duda ante el obstáculo bajo
	sim.step_all(0.30, Vector3.ZERO, targets, Callable(), sensor_vault_open)
	assert_eq(z_front.ai_state, MutantStateMachine.AiState.CHASE, "lone mutant hesitates before vaulting low fence")

	# Con 2 compañeros detrás la espera se acorta y debe iniciar VAULTING
	for i: int in 2:
		var zb := sim.spawn_mutant(StringName("zb_%d" % i), &"common", Vector3(float(i) * 0.4 - 0.2, 0.05, -3.5))
		zb.ai_state = MutantStateMachine.AiState.CHASE
		zb.target_id = &"p1"
		zb.yaw = PI
		zb.alert_timer = 6.0
	sim.step_all(0.25, Vector3.ZERO, targets, Callable(), sensor_vault_open)
	assert_eq(z_front.ai_state, MutantStateMachine.AiState.VAULTING, "crowd behind shortens hesitation and triggers VAULTING")

	# Completar el salto con vault_stumble_knockdown_chance = 1.0 -> cae KNOCKED_DOWN del otro lado
	sim.step_all(sim.config.vault_duration + 0.1, Vector3.ZERO, targets)
	assert_near(z_front.position.z, -1.0, 0.05, "vault lands cleanly on far side landing_pos")
	assert_eq(z_front.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "spillover vault can tumble mutant on landing")

	# Caso límite 1: aterrizaje bloqueado impide salto
	var z_blk := sim.spawn_mutant(&"z_blk", &"common", Vector3(4.0, 0.05, -2.5))
	z_blk.tactical_role = MutantRecord.TacticalRole.FRONT
	z_blk.ai_state = MutantStateMachine.AiState.CHASE
	z_blk.target_id = &"p1"
	z_blk.alert_timer = 6.0
	var sensor_blocked_land: Dictionary = {
		&"z_blk": {
			"center_blocked": true,
			"left_blocked": true,
			"right_blocked": true,
			"is_vaultable": true,
			"climbable": true,
			"barrier_height": 0.96,
			"vault_landing_ok": true,
			"landing_free": false,
			"landing_pos": Vector3(4.0, 0.05, -1.0),
			"barrier_top_y": 1.0,
		}
	}
	sim.step_all(0.40, Vector3.ZERO, targets, Callable(), sensor_blocked_land)
	assert_eq(z_blk.ai_state, MutantStateMachine.AiState.CHASE, "blocked landing aborts VAULTING cleanly")

	# Caso límite 2: muerte en pleno salto limpia estado de vaulting
	MutantVaultLogic.start_vault(z_blk, Vector3(4.0, 0.05, -1.0), 1.0, sim.config)
	assert_eq(z_blk.ai_state, MutantStateMachine.AiState.VAULTING, "started vault for mid-air kill test")
	assert_true(sim.apply_damage(&"z_blk", 999.0, &"p1"), "kills mutant mid-vault")
	assert_eq(z_blk.ai_state, MutantStateMachine.AiState.DEAD, "transitions to DEAD on mid-vault kill")
	assert_near(z_blk.traversal.duration, 0.0, 0.001, "clears vault duration on death")

	# Caso límite 3: guardado/carga en mitad de VAULTING (válido vs corrupto)
	var z_save := sim.spawn_mutant(&"z_vsave", &"common", Vector3(-2.0, 0.05, -2.5))
	z_save.target_id = &"p1"
	MutantVaultLogic.start_vault(z_save, Vector3(-2.0, 0.05, -1.0), 1.0, sim.config)
	z_save.traversal.progress = 0.5
	var saved_valid: Dictionary = z_save.to_dict()
	var restored_valid: MutantRecord = MutantRecord.from_dict(saved_valid)
	assert_eq(restored_valid.ai_state, MutantStateMachine.AiState.VAULTING, "valid mid-vault save preserves VAULTING")
	assert_near(restored_valid.traversal.progress, 0.5, 0.01, "restores exact vault_progress")

	var corrupt_save: Dictionary = saved_valid.duplicate()
	corrupt_save["vault_duration"] = 0.0
	var restored_corrupt: MutantRecord = MutantRecord.from_dict(corrupt_save)
	assert_eq(restored_corrupt.ai_state, MutantStateMachine.AiState.CHASE, "corrupted VAULTING save recovers safely to CHASE")


func _test_200_plus_mutant_ai_budget() -> void:
	var sim := MutantSimLogic.new(202602)
	sim.register_archetype(_make_common_arch())
	sim.register_archetype(_make_tank_arch())

	for i: int in 220:
		var ang: float = float(i) * 0.37
		var dist: float = 6.0 + float(i) * 0.55
		sim.spawn_mutant(
			StringName("zb_%d" % i),
			&"tank" if (i % 15 == 0) else &"common",
			Vector3(cos(ang) * dist, 0.05, sin(ang) * dist)
		)

	var targets: Array[Dictionary] = [
		{"id": &"p1", "pos": Vector3.ZERO},
		{"id": &"c1", "pos": Vector3(3.0, 0.0, 2.0)},
	]
	# Calentamiento + medición en ventana representativa
	sim.step_all(0.016, Vector3.ZERO, targets)
	var max_usec: int = 0
	for _tick: int in 10:
		sim.step_all(0.016, Vector3.ZERO, targets)
		max_usec = maxi(max_usec, sim.last_step_ai_usec)
	print("  [Benchmark 220 mutados] max_step_ai_usec=%d us (%.3f ms)" % [max_usec, float(max_usec) / 1000.0])
	assert_true(sim.get_counts_by_tier()["alive"] == 220, "220 mutants processed across SimLod tiers with timing recorded")


func _test_vault_cancel_clears_graceful_and_mid_air_height() -> void:
	var sim := MutantSimLogic.new(1111)
	var arch := _make_common_arch()
	arch.knockdown_resistance = 0.0
	sim.register_archetype(arch)

	# 1. cancel_vault limpia también vault_graceful
	var z_grace := sim.spawn_mutant(&"z_grace", &"common", Vector3(0.0, 0.05, -2.0))
	MutantVaultLogic.start_vault(z_grace, Vector3(0.0, 0.05, -0.5), 1.0, sim.config, 1.0, true)
	assert_true(z_grace.traversal.is_graceful(), "graceful vault starts with flag enabled")
	MutantVaultLogic.cancel_vault(z_grace)
	assert_false(z_grace.traversal.is_graceful(), "cancel_vault resets vault_graceful")

	# 2. Derribo a mitad de salto cancela el vaulting y baja position.y al plano base
	var z_kd := sim.spawn_mutant(&"z_kd_vault", &"common", Vector3(2.0, 0.05, -2.0))
	MutantVaultLogic.start_vault(z_kd, Vector3(2.0, 0.05, -0.5), 1.4, sim.config, 1.0, true)
	z_kd.position.y = 1.65
	var kd_res: Dictionary = sim.apply_melee_outcome(&"z_kd_vault", false, true, false)
	assert_true(bool(kd_res["knocked_down"]), "mid-vault knockdown succeeds")
	assert_false(z_kd.traversal.is_graceful(), "mid-vault knockdown clears vault_graceful")
	assert_true(z_kd.position.y <= 0.06, "mid-vault knockdown clamps airborne y down")

	# 3. Muerte en MID a mitad de salto también baja position.y al suelo (sin nodo Actor3D)
	var z_mid_dead := sim.spawn_mutant(&"z_mid_vault", &"common", Vector3(0.0, 0.05, -60.0))
	z_mid_dead.lod_tier = SimLod.Tier.MID
	MutantVaultLogic.start_vault(z_mid_dead, Vector3(0.0, 0.05, -58.5), 1.4, sim.config, 1.0, false)
	z_mid_dead.position.y = 1.55
	assert_true(sim.apply_damage(&"z_mid_vault", 999.0, &"p1"), "MID mutant dies mid-vault")
	assert_true(z_mid_dead.position.y <= 0.06, "MID mid-vault death clamps position.y down")


func _test_blind_chase_updates_target_pos_on_own_noise() -> void:
	var sim := MutantSimLogic.new(1212)
	sim.register_archetype(_make_common_arch())

	var z := sim.spawn_mutant(&"z_blind_chase", &"common", Vector3(0.0, 0.0, -10.0))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.target_pos = Vector3.ZERO
	z.alert_timer = 5.0

	# Ruido de otra fuente no roba target_id ni pisa target_pos
	sim.apply_noise(Vector3(-12.0, 0.0, 0.0), 40.0, &"p2")
	assert_eq(z.target_id, &"p1", "different noise source does not steal CHASE target_id")
	assert_true(z.target_pos.is_equal_approx(Vector3.ZERO), "different noise source does not overwrite CHASE target_pos")

	# Ruido del mismo objetivo perseguido tras perder visión sí actualiza última posición conocida
	var new_sound_pos := Vector3(10.0, 0.0, -4.0)
	var alerted: int = sim.apply_noise(new_sound_pos, 40.0, &"p1")
	assert_eq(alerted, 1, "own target noise refreshes blind chase tracking")
	assert_eq(z.target_id, &"p1", "keeps chasing same target_id")
	assert_true(z.target_pos.is_equal_approx(new_sound_pos), "updates target_pos to own target noise origin")
	assert_true(z.alert_timer >= 6.0, "extends alert_timer when hearing own target")


func _test_post_refactor_mutant_edge_cases() -> void:
	var arch: MutantArchetypeData = _make_common_arch()
	arch.instant_kill_resistance = 0.0
	arch.dismember_resistance = 0.0
	arch.knockdown_resistance = 0.0

	# 1) MutantDamageLogic.apply_zonal_damage: guardas y procs RNG (headshot instant-kill vs resistencia, piernas)
	var rng := RandomNumberGenerator.new()
	rng.seed = 202612
	var z_guard := MutantRecord.new()
	z_guard.mutant_id = &"zg"
	z_guard.max_hp = 100.0
	z_guard.hp = 100.0
	var zero_res: Dictionary = MutantDamageLogic.apply_zonal_damage(z_guard, arch, 0.0, MutantDamageLogic.HitZone.HEAD, &"p1", Vector3.ZERO, rng)
	assert_near(float(zero_res["damage_applied"]), 0.0, 0.001, "zero base_amount deals no zonal damage")
	assert_false(bool(zero_res["killed"]), "zero base_amount cannot kill")

	var headshot_ik_hits: int = 0
	for _i: int in 40:
		var z_hs := MutantRecord.new()
		z_hs.mutant_id = &"z_hs"
		z_hs.max_hp = 200.0
		z_hs.hp = 200.0
		var hs_res: Dictionary = MutantDamageLogic.apply_zonal_damage(z_hs, arch, 10.0, MutantDamageLogic.HitZone.HEAD, &"p1", Vector3.ZERO, rng)
		if bool(hs_res["killed"]):
			headshot_ik_hits += 1
	assert_true(headshot_ik_hits > 0, "surviving headshots proc instant-kill chance when unresisted")

	var leg_procs: int = 0
	for _i: int in 40:
		var z_leg := MutantRecord.new()
		z_leg.mutant_id = &"z_leg"
		z_leg.max_hp = 200.0
		z_leg.hp = 200.0
		var leg_res: Dictionary = MutantDamageLogic.apply_zonal_damage(z_leg, arch, 10.0, MutantDamageLogic.HitZone.LEGS, &"p1", Vector3.ZERO, rng)
		if bool(leg_res["dismembered"]) or bool(leg_res["knocked_down"]):
			leg_procs += 1
	assert_true(leg_procs > 0, "leg shots proc dismember/knockdown when unresisted")

	var tank_res_arch: MutantArchetypeData = _make_common_arch()
	tank_res_arch.instant_kill_resistance = 1.0
	tank_res_arch.dismember_resistance = 1.0
	tank_res_arch.knockdown_resistance = 1.0
	for _i: int in 15:
		var z_imm := MutantRecord.new()
		z_imm.mutant_id = &"z_imm"
		z_imm.max_hp = 200.0
		z_imm.hp = 200.0
		assert_false(bool(MutantDamageLogic.apply_zonal_damage(z_imm, tank_res_arch, 10.0, MutantDamageLogic.HitZone.HEAD, &"p1", Vector3.ZERO, rng)["killed"]), "full resistance blocks headshot instant-kill")
		var z_imm_leg := MutantDamageLogic.apply_zonal_damage(z_imm, tank_res_arch, 10.0, MutantDamageLogic.HitZone.LEGS, &"p1", Vector3.ZERO, rng)
		assert_false(bool(z_imm_leg["dismembered"]) or bool(z_imm_leg["knocked_down"]), "full resistance blocks leg procs")

	var z_hs_bonus := MutantRecord.new()
	z_hs_bonus.mutant_id = &"z_hs_bonus"
	z_hs_bonus.max_hp = 500.0
	z_hs_bonus.hp = 500.0
	var base_hs_res: Dictionary = MutantDamageLogic.apply_zonal_damage(z_hs_bonus, tank_res_arch, 20.0, MutantDamageLogic.HitZone.HEAD, &"p1", Vector3.ZERO, rng, 1.0)
	z_hs_bonus.hp = 500.0
	var boosted_hs_res: Dictionary = MutantDamageLogic.apply_zonal_damage(z_hs_bonus, tank_res_arch, 20.0, MutantDamageLogic.HitZone.HEAD, &"p1", Vector3.ZERO, rng, 1.5)
	assert_near(float(boosted_hs_res["damage_applied"]), float(base_hs_res["damage_applied"]) * 1.5, 0.01, "headshot_bonus_mult scales head zone damage cleanly")

	# 2) MutantPerceptionLogic.is_aimed_at: distancia mínima, máxima, cono y vacío
	assert_false(MutantPerceptionLogic.is_aimed_at(Vector3(0.0, 0.0, -5.0), {}), "empty aim_focuses returns false")
	var focuses: Dictionary = {&"p1": {"origin": Vector3.ZERO, "dir": Vector3.FORWARD}}
	assert_false(MutantPerceptionLogic.is_aimed_at(Vector3(0.0, 0.0, -1.5), focuses), "ignores target closer than 2.0 m")
	assert_false(MutantPerceptionLogic.is_aimed_at(Vector3(0.0, 0.0, -17.0), focuses), "ignores target beyond 16.0 m")
	assert_false(MutantPerceptionLogic.is_aimed_at(Vector3(5.0, 0.0, -2.0), focuses), "rejects off-axis target outside aim cone")
	assert_true(MutantPerceptionLogic.is_aimed_at(Vector3(0.5, 0.0, -6.0), focuses), "detects mutant inside aim cone and valid range")

	# 3) MutantSimLogic hostility_enabled = false desescalando CHASE/ATTACK y bloqueando ruido
	var sim := MutantSimLogic.new(404)
	sim.register_archetype(arch)
	var zc := sim.spawn_mutant(&"zc_hostile", &"common", Vector3(0.0, 0.0, -4.0))
	zc.ai_state = MutantStateMachine.AiState.CHASE
	zc.target_id = &"p1"
	zc.last_assigned_target_id = &"p1"
	var za := sim.spawn_mutant(&"za_hostile", &"common", Vector3(1.0, 0.0, -4.0))
	za.ai_state = MutantStateMachine.AiState.ATTACK
	za.target_id = &"p1"
	za.last_assigned_target_id = &"p1"
	za.attack_pending = true
	var zi := sim.spawn_mutant(&"zi_hostile", &"common", Vector3(-1.0, 0.0, -4.0))
	zi.ai_state = MutantStateMachine.AiState.INVESTIGATE
	zi.awareness = 0.8
	zi.alert_timer = 5.0
	zi.investigate_timer = 6.0

	sim.hostility_enabled = false
	var empty_targets: Array[Dictionary] = []
	sim.step_all(0.05, Vector3.ZERO, empty_targets)
	assert_eq(zc.ai_state, MutantStateMachine.AiState.WANDER, "hostility_enabled=false demotes CHASE to WANDER")
	assert_eq(za.ai_state, MutantStateMachine.AiState.WANDER, "hostility_enabled=false demotes ATTACK to WANDER")
	assert_eq(zi.ai_state, MutantStateMachine.AiState.WANDER, "hostility_enabled=false demotes INVESTIGATE to WANDER")
	assert_false(za.attack_pending, "hostility_enabled=false clears attack_pending")
	assert_near(zi.awareness, 0.0, 0.001, "hostility_enabled=false clears awareness")
	assert_near(zi.alert_timer, 0.0, 0.001, "hostility_enabled=false clears alert_timer")
	assert_near(zi.investigate_timer, 0.0, 0.001, "hostility_enabled=false clears investigate_timer")
	assert_eq(zc.target_id, &"", "hostility_enabled=false clears target_id")
	assert_eq(zc.last_assigned_target_id, &"", "hostility_enabled=false clears last_assigned_target_id")
	assert_eq(sim.apply_noise(Vector3.ZERO, 40.0, &"p1"), 0, "hostility_enabled=false ignores noise")

	# Segmento acotado (simulando paso de virote / alcance limitado por pared) en MID
	var zm_seg := sim.spawn_mutant(&"zm_seg", &"common", Vector3(0.0, 0.0, -60.0))
	zm_seg.lod_tier = SimLod.Tier.MID
	var clamped_miss: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.0, -57.0), Vector3.FORWARD, 2.0)
	assert_true(clamped_miss.is_empty(), "clamped max_range before mutant avoids hitting MID mutant behind wall")
	var seg_hit: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.0, -59.5), Vector3.FORWARD, 1.2)
	assert_false(seg_hit.is_empty(), "short bolt step segment detects MID mutant")
	assert_eq(seg_hit.get("mutant_id", &""), &"zm_seg", "short bolt step segment identifies target MID mutant")
	var zm_seg_back := sim.spawn_mutant(&"zm_seg_back", &"common", Vector3(0.0, 0.0, -60.5))
	zm_seg_back.lod_tier = SimLod.Tier.MID
	var seg_pierce_hit: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.0, -59.5), Vector3.FORWARD, 2.0, [&"zm_seg"])
	assert_eq(seg_pierce_hit.get("mutant_id", &""), &"zm_seg_back", "excluded MID mutant is skipped in favor of next MID target")
	var seg_no_more: Dictionary = sim.find_mid_ray_hit(Vector3(0.0, 1.0, -59.5), Vector3.FORWARD, 2.0, [&"zm_seg", &"zm_seg_back"])
	assert_true(seg_no_more.is_empty(), "returns empty when all overlapping MID mutants were already pierced")

	# 4) MutantAiLogic.resolve_light_move: desvío lateral comprometido, inversión si bloqueado y skip con detour=false
	var z_det := MutantRecord.new()
	z_det.mutant_id = &"z_detour"
	z_det.position = Vector3.ZERO
	var wall_only_z := func(from: Vector3, to: Vector3) -> Vector3:
		return Vector3(to.x, to.y, maxf(from.z, to.z))
	var moved: Vector3 = MutantAiLogic.resolve_light_move(z_det, Vector3(0.0, 0.0, -2.0), wall_only_z, true)
	assert_true(absf(moved.x) > 0.2, "resolve_light_move takes lateral detour when straight Z is blocked")
	assert_true(MutantDetourLogic.is_active(z_det), "starts a persistent detour (MutantDetourLogic)")
	var first_dir: float = z_det.detour_side
	assert_true(absf(first_dir) > 0.5, "sets a non-zero detour side")

	var boxed_blocker := func(from: Vector3, _to: Vector3) -> Vector3:
		return from
	var stuck_res: Vector3 = MutantAiLogic.resolve_light_move(z_det, Vector3(0.0, 0.0, -2.0), boxed_blocker, true)
	assert_true(stuck_res.is_equal_approx(Vector3.ZERO), "returns blocked origin when detour also fails")
	assert_near(z_det.detour_side, first_dir, 0.001, "one stall keeps the detour side (no left/right oscillation)")
	MutantAiLogic.resolve_light_move(z_det, Vector3(0.0, 0.0, -2.0), boxed_blocker, true)
	assert_near(z_det.detour_side, -first_dir, 0.001, "repeated stalls flip the detour side (closed corner)")

	var z_kb := MutantRecord.new()
	z_kb.mutant_id = &"z_kb"
	z_kb.position = Vector3.ZERO
	MutantAiLogic.resolve_light_move(z_kb, Vector3(0.0, 0.0, -2.0), boxed_blocker, false)
	assert_false(MutantDetourLogic.is_active(z_kb), "detour=false (knockback) skips detour")

	# 5) Serialización de MutantSimLogic con include_dead=true, clave dict sin mutant_id interno y formato Array legado
	sim.hostility_enabled = true
	var z_dead := sim.spawn_mutant(&"z_dead_exp", &"common", Vector3(3.0, 0.0, -3.0))
	sim.apply_damage(&"z_dead_exp", 999.0, &"p1")
	assert_true(z_dead.is_dead, "marks z_dead_exp dead")
	var exported_alive_only: Dictionary = sim.to_dict(false)
	assert_false((exported_alive_only["records"] as Dictionary).has("z_dead_exp"), "to_dict(false) excludes dead mutants")
	var exported_with_dead: Dictionary = sim.to_dict(true)
	assert_true((exported_with_dead["records"] as Dictionary).has("z_dead_exp"), "to_dict(true) includes dead mutants")

	var sim_dict := MutantSimLogic.new(1)
	sim_dict.from_dict({
		"records": {
			"z_keyed": {"archetype_id": "common", "position": [1.0, 0.0, 2.0], "hp": 50.0, "max_hp": 100.0}
		}
	})
	assert_true(sim_dict.records.has(&"z_keyed"), "from_dict recovers mutant_id from dictionary key when omitted internally")

	var sim_arr := MutantSimLogic.new(1)
	sim_arr.from_dict({
		"records": [
			{"mutant_id": "z_legacy", "archetype_id": "common", "position": [2.0, 0.0, -4.0], "hp": 80.0, "max_hp": 100.0}
		]
	})
	assert_true(sim_arr.records.has(&"z_legacy"), "from_dict supports legacy array format for records")


func _test_projectile_weapon_id_headshot_no_race() -> void:
	var zs := MutantService.new()
	zs.combat.ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var arch: MutantArchetypeData = _make_common_arch()
	arch.max_hp = 500.0
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	zs.combat.on_character_effective_stats_updated(&"p1", {
		"ranged_category_headshot_mult": {
			int(RangedWeaponData.WeaponCategory.BOW_CROSSBOW): 1.8,
			int(RangedWeaponData.WeaponCategory.PISTOL): 1.0,
		}
	})
	# Simulamos que el tirador cambió a pistola antes de que impacte el virote de ballesta
	zs.combat.on_character_weapons_sync(&"p1", &"pistol", &"", 0)
	assert_near(zs.combat.get_shooter_headshot_mult(&"p1", &"crossbow"), 1.8, 0.001, "resolves crossbow headshot mult by weapon_id despite active pistol")
	assert_near(zs.combat.get_shooter_headshot_mult(&"p1", &"pistol"), 1.0, 0.001, "resolves pistol headshot mult by weapon_id")

	var head_y: float = arch.body_height * 0.9
	var z_near := zs.sim.spawn_mutant(&"z_near_hs", &"common", Vector3(0.0, 0.0, -5.0))
	var z_pistol := zs.sim.spawn_mutant(&"z_pistol_hs", &"common", Vector3(2.0, 0.0, -5.0))
	zs.combat.on_damage_requested(z_near.mutant_id, 50.0, &"p1", Vector3(0.0, head_y, -5.0), false, &"crossbow")
	zs.combat.on_damage_requested(z_pistol.mutant_id, 50.0, &"p1", Vector3(2.0, head_y, -5.0), false, &"pistol")
	var dmg_crossbow: float = z_near.max_hp - z_near.hp
	var dmg_pistol: float = z_pistol.max_hp - z_pistol.hp
	assert_near(dmg_crossbow, dmg_pistol * 1.8, 0.01, "crossbow damage_requested applies 1.8x headshot bonus after switching to pistol")

	var z_mid := zs.sim.spawn_mutant(&"z_mid_hs", &"common", Vector3(0.0, 0.0, -60.0))
	z_mid.lod_tier = SimLod.Tier.MID
	zs.combat.on_projectile_segment_stepped(901, &"p1", Vector3(0.0, head_y, -59.4), Vector3(0.0, head_y, -60.6), 50.0, &"crossbow")
	var dmg_mid_crossbow: float = z_mid.max_hp - z_mid.hp
	assert_near(dmg_mid_crossbow, dmg_pistol * 1.8, 0.01, "MID projectile_segment_stepped applies crossbow headshot bonus after switching to pistol")

	zs.free()


func _test_mutant_ballistics_tracker() -> void:
	var tracker := MutantBallisticsTracker.new()
	var catalog: Dictionary = GameDataCatalog.load_ranged_weapon_map()

	assert_near(tracker.get_headshot_mult(&"unknown", &"pistol", catalog), 1.0, 0.001, "unknown shooter defaults to 1.0 headshot mult")

	tracker.update_shooter_stats(&"p1", {
		"headshot_damage_mult": 1.25,
		"ranged_category_headshot_mult": {
			int(RangedWeaponData.WeaponCategory.BOW_CROSSBOW): 2.0,
			int(RangedWeaponData.WeaponCategory.PISTOL): 1.15,
		}
	})
	tracker.record_shooter_weapon(&"p1", &"pistol", catalog)
	assert_near(tracker.get_headshot_mult(&"p1", &"crossbow", catalog), 2.0, 0.001, "explicit weapon_id uses weapon category headshot mult")
	assert_near(tracker.get_headshot_mult(&"p1", &"", catalog), 1.15, 0.001, "empty weapon_id falls back to recorded shooter category")

	# Registro acotado de perforación MID (evicta el más antiguo al superar 64)
	for i: int in MutantBallisticsTracker.MAX_TRACKED_PIERCING_PROJECTILES + 2:
		tracker.record_pierced_mid(100 + i, StringName("z_%d" % i))
	assert_eq(tracker.pierced_mid_order.size(), MutantBallisticsTracker.MAX_TRACKED_PIERCING_PROJECTILES, "caps tracked piercing projectiles at 64")
	assert_true(tracker.get_pierced_mid(100).is_empty(), "oldest projectile entry is evicted once capacity is exceeded")
	assert_true(tracker.get_pierced_mid(101).is_empty(), "second oldest projectile entry is evicted once capacity is exceeded")
	assert_eq(tracker.get_pierced_mid(165), [&"z_65"], "latest projectile entry stays tracked")

	tracker.record_pierced_mid(165, &"z_65")
	assert_eq(tracker.get_pierced_mid(165).size(), 1, "does not duplicate same mutant_id for same projectile")

	tracker.clear_projectiles()
	assert_true(tracker.pierced_mid_order.is_empty(), "clear_projectiles empties MID piercing queue")
	assert_true(tracker.shooter_stats.has(&"p1"), "clear_projectiles preserves shooter stats cache")

	tracker.clear_all()
	assert_true(tracker.shooter_stats.is_empty(), "clear_all wipes shooter stats")
	assert_true(tracker.shooter_weapon_category.is_empty(), "clear_all wipes recorded categories")


func _test_mutant_service_mid_pierce_and_state_roundtrip() -> void:
	var zs := MutantService.new()
	zs.combat.ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var arch: MutantArchetypeData = _make_common_arch()
	arch.max_hp = 300.0
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	var z_m1 := zs.sim.spawn_mutant(&"zm_p1", &"common", Vector3(0.0, 0.0, -60.0))
	var z_m2 := zs.sim.spawn_mutant(&"zm_p2", &"common", Vector3(0.0, 0.0, -61.5))
	z_m1.lod_tier = SimLod.Tier.MID
	z_m2.lod_tier = SimLod.Tier.MID

	var mid_hits: Array[Vector3] = []
	var hit_cb := func(proj_id: int, pos: Vector3) -> void:
		if proj_id == 77:
			mid_hits.append(pos)
	EventBus.projectile_mid_hit.connect(hit_cb)

	# Primer segmento impacta al primer mutado MID y lo registra como perforado para el proyectil 77
	zs.combat.on_projectile_segment_stepped(77, &"p1", Vector3(0.0, 1.0, -59.0), Vector3(0.0, 1.0, -62.5), 40.0, &"crossbow")
	assert_true(z_m1.hp < z_m1.max_hp, "first MID step damages front mutant zm_p1")
	assert_near(z_m2.hp, z_m2.max_hp, 0.01, "first MID step stops after hitting zm_p1")

	# Segundo segmento del mismo proyectil perforante omite zm_p1 y alcanza zm_p2
	zs.combat.on_projectile_segment_stepped(77, &"p1", Vector3(0.0, 1.0, -59.0), Vector3(0.0, 1.0, -62.5), 40.0, &"crossbow")
	assert_true(z_m2.hp < z_m2.max_hp, "second MID step skips pierced zm_p1 and hits zm_p2")

	# Tercer segmento con ambos perforados ya no genera más impactos
	zs.combat.on_projectile_segment_stepped(77, &"p1", Vector3(0.0, 1.0, -59.0), Vector3(0.0, 1.0, -62.5), 40.0, &"crossbow")
	assert_eq(mid_hits.size(), 2, "only emits projectile_mid_hit once per newly pierced MID mutant")

	EventBus.projectile_mid_hit.disconnect(hit_cb)

	# Variantes mínimas inyectadas (el servicio las carga en _ready, no en el test)
	for vid: StringName in [&"test_a", &"test_b"]:
		var tv := MutantVariantData.new()
		tv.variant_id = vid
		zs._common_variants.append(tv)
		zs._all_variants.append(tv)

	# Exportar, resetear e importar conserva estado e id_gen sin colisiones
	var spawned_id: StringName = zs.spawn_mutant(&"common", Vector3(4.0, 0.0, -10.0))
	var saved_state: Dictionary = zs.export_state()
	zs._on_world_state_reset()
	assert_eq(zs.sim.records.size(), 0, "world_state_reset clears MutantService sim records")
	assert_true(zs.combat.ballistics.get_pierced_mid(77).is_empty(), "world_state_reset clears piercing tracker")

	zs.import_state(saved_state)
	assert_true(zs.sim.records.has(&"zm_p1") and zs.sim.records.has(spawned_id), "import_state restores mutants")
	var restored_m1: MutantRecord = zs.sim.records[&"zm_p1"] as MutantRecord
	assert_near(restored_m1.hp, z_m1.hp, 0.01, "import_state preserves damaged mutant HP")
	var next_id: StringName = zs.spawn_mutant(&"common", Vector3(6.0, 0.0, -12.0))
	assert_true(next_id != spawned_id, "import_state restores id_gen counter without ID collisions")

	# La variante se guarda por id: sobrevive al ciclo y un id desconocido cae a una variante válida
	var spawned_rec: MutantRecord = zs.sim.records[spawned_id] as MutantRecord
	assert_true(spawned_rec.variant_id != &"", "spawn_mutant records variant_id")
	var variant_state: Dictionary = zs.export_state()
	var rec_dicts: Dictionary = (variant_state["sim"] as Dictionary)["records"] as Dictionary
	assert_eq(str((rec_dicts[String(spawned_id)] as Dictionary)["variant_id"]), String(spawned_rec.variant_id), "export stores variant_id")
	(rec_dicts[String(spawned_id)] as Dictionary)["variant_id"] = "variante_inexistente"
	zs.import_state(variant_state)
	var fallback_rec: MutantRecord = zs.sim.records[spawned_id] as MutantRecord
	assert_true(fallback_rec.variant_index >= 0 and fallback_rec.variant_index < zs._all_variants.size(), "unknown variant_id falls back to a valid index")
	assert_eq(fallback_rec.variant_id, zs._all_variants[fallback_rec.variant_index].variant_id, "fallback rewrites variant_id")

	zs.free()


func _test_mutant_service_mid_hitscan_pierce() -> void:
	var zs := MutantService.new()
	zs.combat.ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var arch: MutantArchetypeData = _make_common_arch()
	arch.max_hp = 300.0
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	var z_h1 := zs.sim.spawn_mutant(&"zm_h1", &"common", Vector3(0.0, 0.0, -60.0))
	var z_h2 := zs.sim.spawn_mutant(&"zm_h2", &"common", Vector3(0.0, 0.0, -62.0))
	var z_h3 := zs.sim.spawn_mutant(&"zm_h3", &"common", Vector3(0.0, 0.0, -64.0))
	z_h1.lod_tier = SimLod.Tier.MID
	z_h2.lod_tier = SimLod.Tier.MID
	z_h3.lod_tier = SimLod.Tier.MID

	var mid_shot_hits: Array[Vector3] = []
	var hit_cb := func(shooter_id: StringName, pos: Vector3) -> void:
		if shooter_id == &"p1":
			mid_shot_hits.append(pos)
	EventBus.mid_shot_hit.connect(hit_cb)

	zs.combat.on_shot_fired(&"p1", Vector3(0.0, 1.0, -55.0), Vector3(0.0, 0.0, -1.0), &"sniper", 80.0, 40.0, 0)
	assert_eq(mid_shot_hits.size(), 0, "remaining_hits=0 emits no MID hitscan hits")
	assert_near(z_h1.hp, z_h1.max_hp, 0.01, "remaining_hits=0 deals no damage to zm_h1")

	zs.combat.on_shot_fired(&"p1", Vector3(0.0, 1.0, -55.0), Vector3(0.0, 0.0, -1.0), &"sniper", 80.0, 40.0, 1)
	assert_eq(mid_shot_hits.size(), 1, "remaining_hits=1 emits one MID hitscan hit")
	assert_true(z_h1.hp < z_h1.max_hp, "remaining_hits=1 damages first MID mutant zm_h1")
	assert_near(z_h2.hp, z_h2.max_hp, 0.01, "remaining_hits=1 stops before zm_h2")
	assert_near(z_h3.hp, z_h3.max_hp, 0.01, "remaining_hits=1 leaves zm_h3 untouched")

	mid_shot_hits.clear()
	z_h1.hp = z_h1.max_hp

	zs.combat.on_shot_fired(&"p1", Vector3(0.0, 1.0, -55.0), Vector3(0.0, 0.0, -1.0), &"sniper", 80.0, 40.0, 2)
	assert_eq(mid_shot_hits.size(), 2, "remaining_hits=2 pierces and emits two MID hitscan hits")
	assert_true(z_h1.hp < z_h1.max_hp, "remaining_hits=2 damages first MID mutant zm_h1")
	assert_true(z_h2.hp < z_h2.max_hp, "remaining_hits=2 damages second MID mutant zm_h2")
	assert_near(z_h3.hp, z_h3.max_hp, 0.01, "remaining_hits=2 stops after two hits without hitting zm_h3")

	EventBus.mid_shot_hit.disconnect(hit_cb)
	zs.free()


func _test_mutant_service_mid_projectile_single_step_pierce() -> void:
	var zs := MutantService.new()
	zs.combat.ranged_catalog = GameDataCatalog.load_ranged_weapon_map()
	var arch: MutantArchetypeData = _make_common_arch()
	arch.max_hp = 300.0
	arch.instant_kill_resistance = 1.0
	zs.sim.register_archetype(arch)

	var z_m1 := zs.sim.spawn_mutant(&"zm_sp1", &"common", Vector3(0.0, 0.0, -60.0))
	var z_m2 := zs.sim.spawn_mutant(&"zm_sp2", &"common", Vector3(0.0, 0.0, -61.5))
	var z_m3 := zs.sim.spawn_mutant(&"zm_sp3", &"common", Vector3(0.0, 0.0, -63.0))
	z_m1.lod_tier = SimLod.Tier.MID
	z_m2.lod_tier = SimLod.Tier.MID
	z_m3.lod_tier = SimLod.Tier.MID

	var mid_hits: Array[Vector3] = []
	var hit_cb := func(proj_id: int, pos: Vector3) -> void:
		if proj_id == 88:
			mid_hits.append(pos)
	EventBus.projectile_mid_hit.connect(hit_cb)

	zs.combat.on_projectile_segment_stepped(88, &"p1", Vector3(0.0, 1.0, -59.0), Vector3(0.0, 1.0, -64.0), 40.0, &"crossbow", 2)
	assert_eq(mid_hits.size(), 2, "remaining_hits=2 pierces two MID mutants in a single projectile step")
	assert_true(z_m1.hp < z_m1.max_hp, "single-step pierce damages first MID mutant zm_sp1")
	assert_true(z_m2.hp < z_m2.max_hp, "single-step pierce damages second MID mutant zm_sp2")
	assert_near(z_m3.hp, z_m3.max_hp, 0.01, "single-step pierce stops after exhausting remaining_hits=2")

	zs.combat.on_projectile_segment_stepped(88, &"p1", Vector3(0.0, 1.0, -59.0), Vector3(0.0, 1.0, -64.0), 40.0, &"crossbow", 1)
	assert_eq(mid_hits.size(), 3, "subsequent step skips already pierced MID mutants and hits zm_sp3")
	assert_true(z_m3.hp < z_m3.max_hp, "subsequent step damages third MID mutant zm_sp3")

	EventBus.projectile_mid_hit.disconnect(hit_cb)
	zs.free()


func _test_four_mutant_archetypes_and_variants() -> void:
	var catalog_archs: Dictionary = GameDataCatalog.load_mutant_archetype_map()
	assert_eq(catalog_archs.size(), 4, "catalog loads all 4 mutant archetypes (common, tank, crawler, long)")
	for req_id: StringName in [&"common", &"tank", &"crawler", &"long"]:
		assert_true(catalog_archs.has(req_id), "archetype present in catalog: %s" % String(req_id))

	var common_arch := catalog_archs[&"common"] as MutantArchetypeData
	var tank_arch := catalog_archs[&"tank"] as MutantArchetypeData
	var crawler_arch := catalog_archs[&"crawler"] as MutantArchetypeData
	var long_arch := catalog_archs[&"long"] as MutantArchetypeData
	assert_eq(common_arch.variants.size(), 4, "common has 4 visual variants")
	assert_eq(tank_arch.variants.size(), 2, "tank has 2 visual variants")
	assert_eq(crawler_arch.variants.size(), 1, "crawler starts with 1 visual variant")
	assert_eq(long_arch.variants.size(), 5, "long has 5 visual variants")
	assert_eq(crawler_arch.clip_profile, &"crawler", "crawler uses crawler clip profile")
	assert_eq(crawler_arch.visual_scale, 1.0, "crawler decouples visual_scale from low capsule height")

	var zs := MutantService.new()
	zs._load_defaults()
	assert_eq(zs._all_variants.size(), 12, "MutantService registers all 12 unique variant resources")
	for arch_id: StringName in [&"common", &"tank", &"crawler", &"long"]:
		var arch := catalog_archs[arch_id] as MutantArchetypeData
		var allowed_ids: Array[StringName] = []
		for v: MutantVariantData in arch.variants:
			allowed_ids.append(v.variant_id)
		var zid: StringName = zs.spawn_mutant(arch_id, Vector3(0.0, 0.05, -60.0))
		var rec := zs.sim.records[zid] as MutantRecord
		rec.lod_tier = SimLod.Tier.MID
		assert_eq(rec.archetype_id, arch_id, "spawned mutant keeps archetype %s" % String(arch_id))
		assert_true(allowed_ids.has(rec.variant_id), "spawned %s picks variant belonging to its archetype" % String(arch_id))

	# El director de chunks distribuye los 4 arquetipos cuando están registrados
	var hcfg := load("res://data/mutants/horde_config.tres") as MutantHordeConfigData
	var director := MutantChunkDirectorLogic.new()
	var seen_archs: Dictionary = {}
	for chunk_x: int in range(1, 20):
		var spawns: Array[Dictionary] = director.on_chunk_loaded(
			Vector2i(chunk_x, 0),
			Vector3(float(chunk_x) * 64.0, 0.0, 0.0),
			64.0,
			&"wilderness",
			5,
			1000 + chunk_x * 37,
			1.0,
			hcfg,
			zs.sim
		)
		for sp: Dictionary in spawns:
			seen_archs[sp["archetype_id"] as StringName] = true
	for arch_id: StringName in [&"common", &"tank", &"crawler", &"long"]:
		assert_true(seen_archs.has(arch_id), "chunk director spawns archetype %s" % String(arch_id))

	# MultiMesh MID separa los 4 arquetipos en sus lotes respectivos
	var mm := MutantMultiMeshRenderer.new()
	mm._ready()
	mm.update_batches(zs.sim.records, zs._all_variants)
	assert_eq(mm._common_mm.visible_instance_count, 1, "MultiMesh renders 1 MID common")
	assert_eq(mm._tank_mm.visible_instance_count, 1, "MultiMesh renders 1 MID tank")
	assert_eq(mm._crawler_mm.visible_instance_count, 1, "MultiMesh renders 1 MID crawler")
	assert_eq(mm._long_mm.visible_instance_count, 1, "MultiMesh renders 1 MID long")
	mm.free()
	zs.free()


func _test_crawler_los_hitzone_and_threat_scaling() -> void:
	var arch_map: Dictionary = GameDataCatalog.load_mutant_archetype_map()
	var common_arch := arch_map[&"common"] as MutantArchetypeData
	var crawler_arch := arch_map[&"crawler"] as MutantArchetypeData
	var hcfg := load("res://data/mutants/horde_config.tres") as MutantHordeConfigData

	assert_near(crawler_arch.dismember_resistance, 1.0, 0.001, "crawler is immune to redundant leg dismemberment")
	assert_true(crawler_arch.max_hop_height <= 0.66, "crawler max_hop_height lowered for low posture")
	assert_true(crawler_arch.max_climb_height <= 1.06, "crawler max_climb_height lowered for low posture")

	var crawler_eye: float = MutantPerceptionLogic.compute_eye_height(crawler_arch, false)
	var common_eye: float = MutantPerceptionLogic.compute_eye_height(common_arch, false)
	assert_true(crawler_eye < 0.85 and crawler_eye < common_eye, "crawler eye height is significantly lower than standing mutant")

	# Verificar que step_perception pasa el punto ocular real del crawler al los_checker
	var sim_los := MutantSimLogic.new(101)
	sim_los.register_archetype(crawler_arch)
	var cr_rec := sim_los.spawn_mutant(&"z_cr_los", &"crawler", Vector3(0.0, 0.0, -5.0))
	cr_rec.yaw = PI
	var seen_from_y: Array[float] = []
	var spy_los := func(eye_from: Vector3, _eye_to: Vector3) -> bool:
		seen_from_y.append(eye_from.y)
		return false
	sim_los.step_all(0.1, Vector3.ZERO, [{"id": &"p1", "pos": Vector3.ZERO}], spy_los)
	assert_true(not seen_from_y.is_empty(), "perception invoked los_checker for crawler")
	assert_near(seen_from_y[0], crawler_eye, 0.01, "crawler passes scaled eye height into los_checker")

	# Hit-zone sin penalización LEGS y resistencia al desmembramiento
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.15, 0.0), Vector3.ZERO, crawler_arch.body_height, false, true),
		MutantDamageLogic.HitZone.BODY,
		"low hit on crawler resolves as BODY instead of penalized LEGS"
	)
	assert_eq(
		MutantDamageLogic.resolve_hit_zone_from_height(Vector3(0.0, 0.70, 0.0), Vector3.ZERO, crawler_arch.body_height, false, true),
		MutantDamageLogic.HitZone.HEAD,
		"upper hit on crawler resolves as HEAD"
	)
	var dism_res: Dictionary = MutantDamageLogic.apply_melee_outcome(cr_rec, crawler_arch, true, false, false, RandomNumberGenerator.new())
	assert_false(bool(dism_res["dismembered"]), "crawler ignores dismember outcome")

	# MutantThreatLogic baseline vs endgame/night + MutantSimLogic roundtrip
	var s_base: Dictionary = MutantThreatLogic.compute_scaling(1, 1, 30, false, hcfg)
	assert_near(float(s_base["threat"]), 0.0, 0.0001, "Day 1 Lv 1 baseline threat is 0.0")
	assert_near(float(s_base["hp_mult"]), 1.0, 0.0001, "Day 1 Lv 1 HP mult is 1.0")
	assert_near(float(s_base["dmg_mult"]), 1.0, 0.0001, "Day 1 Lv 1 DMG mult is 1.0")
	assert_near(float(s_base["spd_mult"]), 1.0, 0.0001, "Day 1 Lv 1 SPD mult is 1.0")

	var s_late: Dictionary = MutantThreatLogic.compute_scaling(15, 15, 30, true, hcfg)
	assert_true(float(s_late["threat"]) > 0.5, "Day 15 Lv 15 raises hybrid threat")
	assert_true(float(s_late["hp_mult"]) > 1.5, "late/night scaling increases mutant HP")
	assert_true(float(s_late["dmg_mult"]) > 1.3, "late/night scaling increases mutant damage")
	assert_true(float(s_late["spd_mult"]) > 1.05 and float(s_late["spd_mult"]) <= hcfg.threat_spd_max_mult + 0.001, "late/night speed stays bounded")

	var base_ratios: Dictionary = MutantThreatLogic.resolve_archetype_ratios(2, 0.0, hcfg, true, true, true)
	var late_ratios: Dictionary = MutantThreatLogic.resolve_archetype_ratios(2, float(s_late["threat"]), hcfg, true, true, true)
	assert_true(float(late_ratios["tank"]) > float(base_ratios["tank"]), "higher threat increases tank spawn weight")
	assert_true(float(late_ratios["tank"]) + float(late_ratios["crawler"]) + float(late_ratios["long"]) <= 0.7501, "special ratio total remains capped at 75%")

	var sim_scaled := MutantSimLogic.new(102)
	sim_scaled.config = hcfg
	sim_scaled.register_archetype(common_arch)
	sim_scaled.set_threat_context(15, 15, 30)
	sim_scaled.set_environment_perception(MutantPerceptionLogic.PHASE_NIGHT, &"clear_haze", 1.0)
	var scaled_rec := sim_scaled.spawn_mutant(&"z_scaled", &"common", Vector3.ZERO)
	assert_true(scaled_rec.max_hp > common_arch.max_hp * 1.4, "spawned mutant applies threat and night HP scaling")
	assert_true(scaled_rec.threat_dmg_mult > 1.1, "spawned mutant records threat damage multiplier")

	var saved: Dictionary = sim_scaled.to_dict()
	var sim_restored := MutantSimLogic.new(103)
	sim_restored.config = hcfg
	sim_restored.register_archetype(common_arch)
	sim_restored.from_dict(saved)
	assert_eq(sim_restored.world_day, 15, "save/load preserves world_day threat context")
	assert_eq(sim_restored.player_level, 15, "save/load preserves player_level threat context")
	var restored_rec := sim_restored.records[&"z_scaled"] as MutantRecord
	assert_near(restored_rec.threat_dmg_mult, scaled_rec.threat_dmg_mult, 0.001, "save/load preserves mutant threat_dmg_mult")
	assert_near(restored_rec.threat_spd_mult, scaled_rec.threat_spd_mult, 0.001, "save/load preserves mutant threat_spd_mult")


func _test_environment_damage_does_not_retarget() -> void:
	var rec := MutantRecord.new()
	rec.mutant_id = &"z_env"
	rec.hp = 100.0
	rec.max_hp = 100.0
	rec.ai_state = MutantStateMachine.AiState.CHASE
	rec.target_id = &"p1"
	MutantDamageLogic.apply_damage(rec, 10.0, EntityTags.SOURCE_HIGH_WALL_COLLAPSE, Vector3(1.0, 0.0, 1.0))
	assert_eq(rec.target_id, &"p1", "a wall collapse does not steal the mutant's target")
	MutantDamageLogic.apply_damage(rec, 10.0, &"c2", Vector3(1.0, 0.0, 1.0))
	assert_eq(rec.target_id, &"c2", "an actor that hurts the mutant becomes its target")
