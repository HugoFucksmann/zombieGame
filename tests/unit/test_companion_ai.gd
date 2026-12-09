class_name TestCompanionAi
extends TestCaseBase


func run() -> void:
	_test_config_resource_loads_and_weapon_bands()
	_test_shared_steering_nav_utils()
	_test_state_machine_hysteresis_kiting_and_melee()
	_test_threat_scoring_leader_defense_and_los()
	_test_threat_scoring_attacker_priority_and_shared_targets()
	_test_tactical_movement_and_friendly_fire_sidestep()
	_test_companion_steering_separation_stuck_and_vault()
	_test_stealth_order_and_companion_stat_parity()
	_test_companion_hazard_avoidance_and_slow()


func _test_config_resource_loads_and_weapon_bands() -> void:
	var cfg := load("res://data/companion_ai_config.tres") as CompanionAiConfigData
	assert_true(cfg != null, "companion_ai_config.tres loads as CompanionAiConfigData")
	if cfg == null:
		cfg = CompanionAiConfigData.new()

	var sniper_band: Dictionary = cfg.get_weapon_band(RangedWeaponData.WeaponCategory.SNIPER, 90.0)
	var shotgun_band: Dictionary = cfg.get_weapon_band(RangedWeaponData.WeaponCategory.SHOTGUN, 18.0)
	assert_true(float(sniper_band["engage_range"]) > 25.0, "sniper engage range breaks old 19m cap")
	assert_true(float(sniper_band["ideal_dist"]) > float(shotgun_band["ideal_dist"]), "sniper keeps greater ideal distance than shotgun")
	assert_true(float(sniper_band["kite_enter_dist"]) > float(shotgun_band["kite_enter_dist"]), "sniper kites earlier than shotgun")


func _test_shared_steering_nav_utils() -> void:
	var turn: float = SteeringNavUtils.pick_clear_turn_dir(true, false, 0.0, 0.0, -1.0)
	assert_near(turn, 1.0, 0.001, "avoids blocked left by steering right")

	var res1: Dictionary = SteeringNavUtils.check_stuck_progress(Vector3(0.05, 0.0, 0.0), Vector3.ZERO, 0.6, 0.5, 1.0, 0.4)
	assert_true(bool(res1["stalled"]), "detects stall when movement < min_progress after timeout")
	assert_near(float(res1["stuck_timer"]), 0.0, 0.001, "resets stuck timer after evaluation")

	var flipped: float = SteeringNavUtils.flip_or_pick_turn_dir(1.0, 1.0)
	assert_near(flipped, -1.0, 0.001, "flips committed detour side on stall")

	var peak_y: float = SteeringNavUtils.compute_vault_peak_y(0.0, 0.0, 1.0, 0.55)
	var mid_pos: Vector3 = SteeringNavUtils.compute_vault_arc_position(Vector3.ZERO, Vector3(0.0, 0.0, 2.0), peak_y, 0.5)
	assert_true(mid_pos.y > 1.2, "vault arc midpoint rises cleanly above barrier top")
	assert_near(mid_pos.z, 1.0, 0.01, "vault arc midpoint reaches horizontal halfway")

	var sep: Vector3 = SteeringNavUtils.compute_separation_from_points(Vector3.ZERO, [Vector3(0.5, 0.0, 0.0)], 1.6)
	assert_true(sep.x < -0.2, "separation pushes away from nearby ally on XZ")


func _test_state_machine_hysteresis_kiting_and_melee() -> void:
	var cfg := CompanionAiConfigData.new()
	var state: CompanionStateMachine.AiState = CompanionStateMachine.AiState.COMBAT_RANGED

	# Entra a kiting al bajar del umbral kite_enter (6.5)
	state = CompanionStateMachine.resolve_next_state(
		state, true, 6.2, true, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.KITING, "enters KITING below kite_enter_dist")

	# Se mantiene en KITING dentro del margen de histéresis (6.5 .. 8.5)
	state = CompanionStateMachine.resolve_next_state(
		state, true, 7.2, true, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.KITING, "hysteresis holds KITING inside exit margin")

	# Sale a COMBAT_RANGED solo superado kite_exit y con commit_timer == 0
	state = CompanionStateMachine.resolve_next_state(
		state, true, 9.0, true, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.COMBAT_RANGED, "exits KITING back to COMBAT_RANGED past margin")

	# Entra a melee cerca del mutado y mantiene histéresis antes de volver a distancia
	state = CompanionStateMachine.resolve_next_state(
		state, true, 2.0, true, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.COMBAT_MELEE, "enters COMBAT_MELEE within melee_enter")
	state = CompanionStateMachine.resolve_next_state(
		state, true, 2.9, true, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.COMBAT_MELEE, "hysteresis holds COMBAT_MELEE inside melee exit margin")

	# Sin munición ni reserva fuerza COMBAT_MELEE aunque esté lejos
	state = CompanionStateMachine.resolve_next_state(
		CompanionStateMachine.AiState.COMBAT_RANGED, true, 12.0, true, true, 0, 0, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_FOLLOW, cfg
	)
	assert_eq(state, CompanionStateMachine.AiState.COMBAT_MELEE, "switches to melee push when completely out of ammo")

	# Orden HOLD sin amenaza pasa a HOLD_POSITION
	var hold_state: CompanionStateMachine.AiState = CompanionStateMachine.resolve_next_state(
		CompanionStateMachine.AiState.FOLLOW, false, INF, false, true, 5, 20, false, 1.8, 6.5, 45.0, 0.0, EntityTags.ORDER_HOLD, cfg
	)
	assert_eq(hold_state, CompanionStateMachine.AiState.HOLD_POSITION, "respects HOLD order when no threat")


func _test_threat_scoring_leader_defense_and_los() -> void:
	var cfg := CompanionAiConfigData.new()
	var self_pos := Vector3(0.0, 0.0, 0.0)
	var leader_pos := Vector3(0.0, 0.0, 6.0)
	var candidates: Array[Dictionary] = [
		{"id": &"z_wall", "pos": Vector3(0.0, 0.0, -3.5), "has_los": false},
		{"id": &"z_leader_threat", "pos": Vector3(1.0, 0.0, 7.5), "has_los": true},
	]
	var winner: Dictionary = CompanionTacticsLogic.select_best_threat(
		self_pos, leader_pos, candidates, &"", 40.0, cfg
	)
	assert_eq(winner.get("id", &""), &"z_leader_threat", "prioritizes mutant with clear LOS threatening leader over closer blocked mutant")


func _test_threat_scoring_attacker_priority_and_shared_targets() -> void:
	var cfg := CompanionAiConfigData.new()
	var self_pos := Vector3.ZERO
	var leader_pos := Vector3(0.0, 0.0, 20.0)
	# Un atacante algo más lejos gana a un perseguidor más cercano
	var cands: Array[Dictionary] = [
		{"id": &"z_chaser", "pos": Vector3(0.0, 0.0, -6.0), "has_los": true},
		{"id": &"z_attacker", "pos": Vector3(0.0, 0.0, -9.0), "has_los": true, "is_attacking": true},
	]
	var w1: Dictionary = CompanionTacticsLogic.select_best_threat(self_pos, leader_pos, cands, &"", 40.0, cfg)
	assert_eq(w1.get("id", &""), &"z_attacker", "attacking mutant is prioritized over a closer chaser")

	# Si otros compañeros ya fijaron al más cercano, se reparte hacia otro de distancia parecida
	var cands2: Array[Dictionary] = [
		{"id": &"z_a", "pos": Vector3(0.0, 0.0, -6.0), "has_los": true, "claimed_by": 2},
		{"id": &"z_b", "pos": Vector3(4.0, 0.0, -6.0), "has_los": true, "claimed_by": 0},
	]
	var w2: Dictionary = CompanionTacticsLogic.select_best_threat(self_pos, leader_pos, cands2, &"", 40.0, cfg)
	assert_eq(w2.get("id", &""), &"z_b", "spreads targets away from mutants already claimed by allies")
	# El propio objetivo fijado no se penaliza (no cambia de blanco por culpa de sí mismo)
	var w3: Dictionary = CompanionTacticsLogic.select_best_threat(self_pos, leader_pos, cands2, &"z_a", 40.0, cfg)
	assert_eq(w3.get("id", &""), &"z_a", "keeps its own current target despite claims")


func _test_tactical_movement_and_friendly_fire_sidestep() -> void:
	var cfg := CompanionAiConfigData.new()
	var kite_plan: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		CompanionStateMachine.AiState.KITING,
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 4.0),
		Basis.IDENTITY,
		Vector3(-2.0, 0.0, 2.0),
		Vector3.ZERO,
		Vector3(0.0, 0.0, -3.0),
		true,
		11.0,
		4.8,
		false,
		1.0,
		1.0,
		EntityTags.ORDER_FOLLOW,
		cfg
	)
	var kite_dir: Vector3 = kite_plan["desired_dir"] as Vector3
	assert_true(kite_dir.z > 0.3, "kiting retreats away from mutant in front (-Z -> +Z)")

	var ff_plan: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		CompanionStateMachine.AiState.COMBAT_RANGED,
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 4.0),
		Basis.IDENTITY,
		Vector3(-2.0, 0.0, 2.0),
		Vector3.ZERO,
		Vector3(0.0, 0.0, -11.0),
		true,
		11.0,
		4.8,
		true,
		1.0,
		1.0,
		EntityTags.ORDER_FOLLOW,
		cfg
	)
	var ff_dir: Vector3 = ff_plan["desired_dir"] as Vector3
	assert_true(absf(ff_dir.x) > 0.5, "friendly-fire obstruction triggers lateral sidestep before shooting")

	# Con orden HOLD, incluso si el líder se aleja a 30m durante combate, el acompañante se ancla a hold_pos
	var hold_combat_plan: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		CompanionStateMachine.AiState.COMBAT_RANGED,
		Vector3(8.0, 0.0, 0.0),
		Vector3(35.0, 0.0, 0.0),
		Basis.IDENTITY,
		Vector3(-2.0, 0.0, 2.0),
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, -10.0),
		true,
		11.0,
		4.8,
		false,
		1.0,
		1.0,
		EntityTags.ORDER_HOLD,
		cfg
	)
	assert_true((hold_combat_plan["desired_dir"] as Vector3).x < -0.5, "HOLD order anchors ranged combat back toward hold_pos rather than chasing distant leader")


func _test_companion_steering_separation_stuck_and_vault() -> void:
	var cfg := CompanionAiConfigData.new()
	var steering := CompanionSteeringLogic.new()
	steering.reset_navigation(Vector3.ZERO)

	# 1. Separación respecto al otro acompañante
	var sep_res: Dictionary = steering.compute_move_velocity(
		Vector3.ZERO, Vector3.ZERO, 5.0, Vector3(0.0, 0.0, 6.0), [Vector3(0.6, 0.0, 0.0)],
		{"center_blocked": false, "left_blocked": false, "right_blocked": false}, &"comp_1", true, cfg
	)
	assert_true((sep_res["velocity"] as Vector3).x < -0.5, "companion separates laterally from sibling companion")

	# 2. Rodeo de muro
	var wall_res: Dictionary = steering.compute_move_velocity(
		Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 5.0, Vector3(0.0, 0.0, 6.0), [],
		{"center_blocked": true, "left_blocked": true, "right_blocked": false, "is_vaultable": false}, &"comp_1", true, cfg
	)
	var wall_vel: Vector3 = wall_res["velocity"] as Vector3
	assert_true(wall_vel.x > 1.0, "steers right around wall when center and left are blocked")

	# 3. Salto sobre cerca salteable despejada
	var vault_req: Dictionary = steering.compute_move_velocity(
		Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 5.0, Vector3(0.0, 0.0, 6.0), [],
		{
			"center_blocked": true, "left_blocked": false, "right_blocked": false,
			"is_vaultable": true, "vault_landing_ok": true, "landing_free": true,
			"landing_pos": Vector3(0.0, 0.0, -2.0), "barrier_top_y": 1.0
		},
		&"comp_1", true, cfg
	)
	assert_true(bool(vault_req["wants_vault"]), "requests vault over clear low fence")

	steering.start_vault(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.0, cfg)
	var mid_step: Dictionary = steering.step_vault(cfg.vault_duration * 0.5, cfg)
	assert_false(bool(mid_step["finished"]), "vault mid-step is still airborne")
	assert_true((mid_step["position"] as Vector3).y > 1.2, "companion rises smoothly above fence height")
	var end_step: Dictionary = steering.step_vault(cfg.vault_duration * 0.6, cfg)
	assert_true(bool(end_step["finished"]), "vault finishes cleanly at landing_pos")
	assert_near((end_step["position"] as Vector3).z, -2.0, 0.01, "vault lands on target side")

	# 4. Detección de atasco
	steering.stuck_anchor_pos = Vector3.ZERO
	steering.stuck_timer = cfg.stuck_timeout_sec - 0.05
	var stalled: bool = steering.update_stuck_detector(Vector3(0.05, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), true, &"comp_1", cfg, 0.1)
	assert_true(stalled, "detects companion stuck stall and activates escape")
	assert_true(steering.stuck_escape_timer > 0.0, "sets escape detour timer after stall")


func _test_stealth_order_and_companion_stat_parity() -> void:
	var cfg := CompanionAiConfigData.new()

	# 1) ORDER_STEALTH con arma ruidosa contiene fuego a media distancia pero dispara/kitea cerca y defiende en melee
	var stealth_hold_fire: CompanionStateMachine.AiState = CompanionStateMachine.resolve_next_state(
		CompanionStateMachine.AiState.FOLLOW, true, 16.0, true, true, 10, 20, false, 1.8, 4.8, 35.0, 0.0, EntityTags.ORDER_STEALTH, cfg, false
	)
	assert_eq(stealth_hold_fire, CompanionStateMachine.AiState.FOLLOW, "stealth order holds fire with loud firearm at medium range")

	var stealth_silent_shot: CompanionStateMachine.AiState = CompanionStateMachine.resolve_next_state(
		CompanionStateMachine.AiState.FOLLOW, true, 16.0, true, true, 10, 20, false, 1.8, 4.8, 35.0, 0.0, EntityTags.ORDER_STEALTH, cfg, true
	)
	assert_eq(stealth_silent_shot, CompanionStateMachine.AiState.COMBAT_RANGED, "stealth order allows ranged engagement with quiet weapon")

	var stealth_melee_def: CompanionStateMachine.AiState = CompanionStateMachine.resolve_next_state(
		CompanionStateMachine.AiState.FOLLOW, true, 4.0, true, true, 10, 20, false, 1.8, 4.8, 35.0, 0.0, EntityTags.ORDER_STEALTH, cfg, false
	)
	assert_eq(stealth_melee_def, CompanionStateMachine.AiState.COMBAT_MELEE, "stealth order engages close melee within stealth_self_defense_margin")

	# 2) Movimiento táctico en sigilo activa postura agachada y velocidad reducida cerca del líder
	var stealth_move: Dictionary = CompanionTacticsLogic.compute_tactical_movement(
		CompanionStateMachine.AiState.FOLLOW,
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 1.0),
		Basis.IDENTITY,
		Vector3(-2.0, 0.0, 2.0),
		Vector3.ZERO,
		Vector3.ZERO,
		false,
		11.0,
		4.8,
		false,
		1.0,
		1.0,
		EntityTags.ORDER_STEALTH,
		cfg
	)
	assert_true(bool(stealth_move.get("is_crouching", false)), "stealth follow sets crouch posture near leader")
	assert_false(bool(stealth_move.get("is_sprinting", true)), "stealth follow does not sprint near leader")
	assert_near(float(stealth_move["speed_mult"]), cfg.stealth_speed_mult, 0.001, "stealth follow applies stealth_speed_mult")

	# 3) CompanionCombatExecutor aplica mobility_mult, spread_mult, noise_mult, melee_speed_mult y clasifica armas silenciosas
	var exec := CompanionCombatExecutor.new()
	exec.apply_stats({
		"mobility_mult": 1.15,
		"spread_mult": 0.65,
		"noise_mult": 0.50,
		"melee_speed_mult": 1.35,
	}, 90.0, 100.0)
	assert_near(exec.mobility_mult, 1.15, 0.001, "applies mobility_mult stat")
	assert_near(exec.spread_mult, 0.65, 0.001, "applies spread_mult stat")
	assert_near(exec.noise_mult, 0.50, 0.001, "applies noise_mult stat")
	assert_near(exec.melee_speed_mult, 1.35, 0.001, "applies melee_speed_mult stat")

	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	exec.ranged_data = ranged_map.get(&"crossbow", null) as RangedWeaponData
	exec.eff_noise_radius = exec.ranged_data.noise_radius
	assert_true(exec.is_quiet_weapon(cfg.quiet_weapon_noise_threshold), "crossbow qualifies as quiet weapon")

	exec.ranged_data = ranged_map.get(&"pistol", null) as RangedWeaponData
	exec.eff_noise_radius = 28.0
	assert_true(exec.is_quiet_weapon(cfg.quiet_weapon_noise_threshold), "suppressed noise_mult makes pistol quiet below threshold")
	exec.noise_mult = 1.0
	assert_false(exec.is_quiet_weapon(cfg.quiet_weapon_noise_threshold), "unsuppressed pistol is loud")

	# 4) CompanionCombatExecutor limpia ranged_data cuando el loadout llega sin arma a distancia
	exec.load_catalogs()
	exec.apply_loadout({
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [11],
		"reserve_ammo": {&"pistol": 22},
	}, {})
	assert_true(exec.ranged_data != null and exec.mag_ammo == 11, "companion executor equips pistol with ammo")
	exec.apply_loadout({
		"equipped_ranged_id": &"",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [],
		"ranged_slot_indices": [],
		"slot_mag_ammo": [],
		"reserve_ammo": {},
	}, {})
	assert_true(exec.ranged_data == null, "companion executor clears ranged_data when unarmed")
	assert_eq(exec.mag_ammo, 0, "companion executor zeroes mag_ammo when unarmed")
	assert_eq(exec.reserve_ammo, 0, "companion executor zeroes reserve_ammo when unarmed")

	# 5) CompanionCombatExecutor recarga cargador completo sin consumir reserva ni mutar inventario vía character_ammo_sync
	var sync_state := {"count": 0}
	var on_ammo_sync := func(_cid: StringName, _wid: StringName, _mag: int, _res: int) -> void:
		sync_state["count"] = int(sync_state["count"]) + 1
	EventBus.character_ammo_sync.connect(on_ammo_sync)

	exec.apply_loadout({
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [0],
		"slot_effective_stats": [{"magazine_size": 16, "reload_time": 0.4}],
		"reserve_ammo": {&"pistol": 6},
	}, {})
	assert_true(exec.try_start_reload(), "companion starts reload even without touching reserve")
	exec.tick_timers(&"comp_reload", 0.5)
	assert_false(exec.is_reloading, "companion finishes reload after timer expires")
	assert_eq(exec.mag_ammo, 16, "companion loads full magazine without consuming reserve")
	assert_eq(exec.reserve_ammo, 6, "companion keeps character reserve_ammo untouched after reload")

	exec.reserve_ammo = 0
	exec.mag_ammo = 0
	assert_true(exec.try_start_reload(), "companion reloads even when character backpack reserve is 0")
	exec.tick_timers(&"comp_reload", 0.5)
	assert_eq(exec.mag_ammo, 16, "companion refills full magazine with zero reserve")
	assert_eq(int(sync_state["count"]), 0, "companion reload never emits character_ammo_sync to real inventory")
	EventBus.character_ammo_sync.disconnect(on_ammo_sync)


func _test_companion_hazard_avoidance_and_slow() -> void:
	var cfg := CompanionAiConfigData.new()
	var steering := CompanionSteeringLogic.new()
	steering.reset_navigation(Vector3.ZERO)

	var hazards: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.0, -2.5), "half_extent": 1.18, "radius": 1.62},
	]

	# 1. Al caminar directo hacia unos pinchos (-Z), desvía lateralmente para rodearlos
	var approach_res: Dictionary = steering.compute_move_velocity(
		Vector3(0.0, 0.0, 0.2),
		Vector3(0.0, 0.0, -1.0),
		5.0,
		Vector3(0.0, 0.0, -8.0),
		[],
		{"center_blocked": false, "left_blocked": false, "right_blocked": false},
		&"comp_haz",
		true,
		cfg,
		hazards
	)
	var approach_vel: Vector3 = approach_res["velocity"] as Vector3
	assert_true(absf(approach_vel.x) > 1.5, "companion steers laterally around upcoming spike trap")

	# 2. Incluso estando quieto (desired_dir = ZERO) si queda parado encima/borde de la trampa, sale de ella
	var stand_on_trap_res: Dictionary = steering.compute_move_velocity(
		Vector3(0.3, 0.0, -2.5),
		Vector3.ZERO,
		5.0,
		Vector3(5.0, 0.0, 0.0),
		[],
		{"center_blocked": false, "left_blocked": false, "right_blocked": false},
		&"comp_haz",
		true,
		cfg,
		hazards
	)
	var escape_vel: Vector3 = stand_on_trap_res["velocity"] as Vector3
	assert_true(escape_vel.length() > 1.0, "idle companion actively steps off trap when overlapping hazard")

	# 3. No salta sobre una valla si el punto de aterrizaje cae encima de pinchos
	var vault_onto_trap: Dictionary = steering.compute_move_velocity(
		Vector3(0.0, 0.0, -0.5),
		Vector3(0.0, 0.0, -1.0),
		5.0,
		Vector3(0.0, 0.0, -8.0),
		[],
		{
			"center_blocked": true, "left_blocked": false, "right_blocked": false,
			"is_vaultable": true, "vault_landing_ok": true, "landing_free": true,
			"landing_pos": Vector3(0.0, 0.0, -2.5), "barrier_top_y": 1.0
		},
		&"comp_haz",
		true,
		cfg,
		hazards
	)
	assert_false(bool(vault_onto_trap["wants_vault"]), "suppresses vault when landing point overlaps spike trap")
	assert_true((vault_onto_trap["velocity"] as Vector3).length() > 1.0, "falls back to detour velocity instead of freezing on suppressed vault")

