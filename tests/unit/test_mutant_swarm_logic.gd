class_name TestMutantSwarmLogic
extends TestCaseBase

## `MutantSpatialGridLogic` (separación y empuje de grupo) y `MutantTacticsLogic` (roles de horda,
## puntos de aproximación y quiebres laterales).


func run() -> void:
	_test_spatial_grid_ignores_far_dead_and_vaulting()
	_test_spatial_grid_separation_and_crowd()
	_test_tactics_initial_traits_are_deterministic()
	_test_tactics_non_flankers_always_front()
	_test_tactics_balances_roles_on_shared_target()
	_test_tactics_rotate_on_stuck()
	_test_tactics_approach_point()
	_test_tactics_sidestep()


func _make_rec(id: StringName, pos: Vector3, tier: SimLod.Tier = SimLod.Tier.NEAR) -> MutantRecord:
	var rec := MutantRecord.new()
	rec.mutant_id = id
	rec.position = pos
	rec.lod_tier = tier
	rec.ai_state = MutantStateMachine.AiState.CHASE
	return rec


func _archetype(can_flank: bool, can_sidestep: bool) -> MutantArchetypeData:
	var arch := MutantArchetypeData.new()
	arch.can_flank = can_flank
	arch.can_sidestep = can_sidestep
	return arch


func _test_spatial_grid_ignores_far_dead_and_vaulting() -> void:
	var grid := MutantSpatialGridLogic.new()
	var me: MutantRecord = _make_rec(&"me", Vector3.ZERO)
	var far_rec: MutantRecord = _make_rec(&"far", Vector3(0.5, 0.0, 0.0), SimLod.Tier.FAR)
	var dead_rec: MutantRecord = _make_rec(&"dead", Vector3(0.0, 0.0, 0.5))
	dead_rec.is_dead = true
	var vault_rec: MutantRecord = _make_rec(&"vault", Vector3(-0.5, 0.0, 0.0))
	vault_rec.ai_state = MutantStateMachine.AiState.VAULTING
	var records: Dictionary = {&"me": me, &"far": far_rec, &"dead": dead_rec, &"vault": vault_rec}
	grid.rebuild(records)
	var res: Dictionary = grid.query_neighborhood(me, Vector3.FORWARD, 1.5, 3.0)
	assert_eq(int(res["nearby_count"]), 0, "grid skips FAR, dead and VAULTING mutants")
	assert_true((res["separation"] as Vector3).is_zero_approx(), "no separation force from skipped mutants")


func _test_spatial_grid_separation_and_crowd() -> void:
	var grid := MutantSpatialGridLogic.new()
	var me: MutantRecord = _make_rec(&"me", Vector3.ZERO)
	var left: MutantRecord = _make_rec(&"left", Vector3(-0.6, 0.0, 0.0))
	var distant: MutantRecord = _make_rec(&"distant", Vector3(20.0, 0.0, 0.0))
	grid.rebuild({&"me": me, &"left": left, &"distant": distant})
	var res: Dictionary = grid.query_neighborhood(me, Vector3.FORWARD, 1.5, 3.0)
	assert_eq(int(res["nearby_count"]), 1, "only the close neighbour counts, not the distant one")
	var sep: Vector3 = res["separation"] as Vector3
	assert_true(sep.x > 0.0, "separation pushes away from the neighbour on the left (+X)")
	assert_near(sep.z, 0.0, 0.0001, "separation has no Z component for X-aligned neighbour")

	# Compañero detrás empujando en la misma dirección: cuenta como grupo detrás.
	var behind: MutantRecord = _make_rec(&"behind", Vector3(0.0, 0.0, 1.0))
	behind.yaw = 0.0 # mira hacia -Z, igual que el avance FORWARD
	grid.rebuild({&"me": me, &"behind": behind})
	var res2: Dictionary = grid.query_neighborhood(me, Vector3.FORWARD, 0.5, 3.0)
	assert_eq(int(res2["behind_crowd_count"]), 1, "mutant pushing from behind counts as crowd behind")

	# Dos mutados en la misma posición XZ: desempate determinista (no vector nulo, no NaN).
	var twin_a: MutantRecord = _make_rec(&"twin_a", Vector3(5.0, 0.0, 5.0))
	var twin_b: MutantRecord = _make_rec(&"twin_b", Vector3(5.0, 0.0, 5.0))
	grid.rebuild({&"twin_a": twin_a, &"twin_b": twin_b})
	var tie1: Vector3 = grid.query_neighborhood(twin_a, Vector3.ZERO, 1.0, 2.0)["separation"] as Vector3
	var tie2: Vector3 = grid.query_neighborhood(twin_a, Vector3.ZERO, 1.0, 2.0)["separation"] as Vector3
	assert_true(tie1.length() > 0.5, "coincident mutants get a non-zero tiebreak push")
	assert_eq(tie1, tie2, "coincident tiebreak is deterministic")

	grid.rebuild({}, 0.1)
	assert_near(grid.cell_size, 0.8, 0.0001, "cell size is clamped to a 0.8 m minimum")


func _test_tactics_initial_traits_are_deterministic() -> void:
	var cfg := MutantHordeConfigData.new()
	var arch: MutantArchetypeData = _archetype(true, true)
	var a1: MutantRecord = _make_rec(&"mut_a", Vector3.ZERO)
	var a2: MutantRecord = _make_rec(&"mut_a", Vector3.ZERO)
	MutantTacticsLogic.assign_initial_traits(a1, arch, cfg)
	MutantTacticsLogic.assign_initial_traits(a2, arch, cfg)
	assert_eq(a1.tactical_role, a2.tactical_role, "same id yields same initial role")
	assert_eq(a1.agile_dodger, a2.agile_dodger, "same id yields same agile flag")
	assert_eq(a1.sidestep_dir, a2.sidestep_dir, "same id yields same sidestep side")

	var roles: Dictionary = {}
	for i: int in 200:
		var rec: MutantRecord = _make_rec(StringName("m_%d" % i), Vector3.ZERO)
		MutantTacticsLogic.assign_initial_traits(rec, arch, cfg)
		roles[rec.tactical_role] = int(roles.get(rec.tactical_role, 0)) + 1
	assert_true(roles.size() >= 3, "200 ids spread over at least 3 tactical roles")
	assert_true(int(roles.get(MutantRecord.TacticalRole.FRONT, 0)) > 0, "some mutants take the FRONT role")


func _test_tactics_non_flankers_always_front() -> void:
	var cfg := MutantHordeConfigData.new()
	var tank: MutantArchetypeData = _archetype(false, false)
	var rec: MutantRecord = _make_rec(&"tank_1", Vector3.ZERO)
	rec.tactical_role = MutantRecord.TacticalRole.ENCIRCLE
	MutantTacticsLogic.assign_initial_traits(rec, tank, cfg)
	assert_eq(rec.tactical_role, MutantRecord.TacticalRole.FRONT, "non-flanking archetype starts as FRONT")
	assert_false(rec.agile_dodger, "non-sidestep archetype is never an agile dodger")

	rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	MutantTacticsLogic.ensure_role_for_target(rec, tank, &"p1", {}, cfg)
	assert_eq(rec.tactical_role, MutantRecord.TacticalRole.FRONT, "ensure_role keeps non-flankers in FRONT")
	assert_eq(rec.last_assigned_target_id, &"p1", "ensure_role records the assigned target")

	MutantTacticsLogic.rotate_role_on_stuck(rec, tank)
	assert_eq(rec.tactical_role, MutantRecord.TacticalRole.FRONT, "rotate_on_stuck ignores non-flankers")


func _test_tactics_balances_roles_on_shared_target() -> void:
	var cfg := MutantHordeConfigData.new()
	var arch: MutantArchetypeData = _archetype(true, false)
	var records: Dictionary = {}
	# Ocho mutados ya persiguen al mismo objetivo, todos en FRONT.
	for i: int in 8:
		var other: MutantRecord = _make_rec(StringName("front_%d" % i), Vector3.ZERO)
		other.target_id = &"p1"
		other.tactical_role = MutantRecord.TacticalRole.FRONT
		records[other.mutant_id] = other
	var newcomer: MutantRecord = _make_rec(&"newcomer", Vector3.ZERO)
	newcomer.sidestep_timer = 1.0
	newcomer.barrier_pressure_timer = 1.0
	records[newcomer.mutant_id] = newcomer
	MutantTacticsLogic.ensure_role_for_target(newcomer, arch, &"p1", records, cfg)
	assert_true(newcomer.tactical_role != MutantRecord.TacticalRole.FRONT, "newcomer avoids the saturated FRONT role")
	assert_eq(newcomer.last_assigned_target_id, &"p1", "target assignment is stored")
	assert_near(newcomer.sidestep_timer, 0.0, 0.0001, "new target resets sidestep timer")
	assert_near(newcomer.barrier_pressure_timer, 0.0, 0.0001, "new target resets barrier pressure timer")

	var role_before: MutantRecord.TacticalRole = newcomer.tactical_role
	MutantTacticsLogic.ensure_role_for_target(newcomer, arch, &"p1", records, cfg)
	assert_eq(newcomer.tactical_role, role_before, "same target does not reshuffle the role")

	var idle: MutantRecord = _make_rec(&"idle", Vector3.ZERO)
	idle.tactical_role = MutantRecord.TacticalRole.ENCIRCLE
	MutantTacticsLogic.ensure_role_for_target(idle, arch, &"", records, cfg)
	assert_eq(idle.tactical_role, MutantRecord.TacticalRole.ENCIRCLE, "empty target id leaves the role untouched")


func _test_tactics_rotate_on_stuck() -> void:
	var arch: MutantArchetypeData = _archetype(true, false)
	var rec: MutantRecord = _make_rec(&"stuck", Vector3.ZERO)
	rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	MutantTacticsLogic.rotate_role_on_stuck(rec, arch)
	assert_eq(rec.tactical_role, MutantRecord.TacticalRole.FLANK_RIGHT, "FLANK_LEFT rotates to FLANK_RIGHT")
	MutantTacticsLogic.rotate_role_on_stuck(rec, arch)
	assert_eq(rec.tactical_role, MutantRecord.TacticalRole.FLANK_LEFT, "FLANK_RIGHT rotates back to FLANK_LEFT")
	rec.tactical_role = MutantRecord.TacticalRole.FRONT
	MutantTacticsLogic.rotate_role_on_stuck(rec, arch)
	assert_true(
		rec.tactical_role == MutantRecord.TacticalRole.FLANK_LEFT or rec.tactical_role == MutantRecord.TacticalRole.FLANK_RIGHT,
		"stuck FRONT mutant switches to a flank"
	)


func _test_tactics_approach_point() -> void:
	var cfg := MutantHordeConfigData.new()
	var arch: MutantArchetypeData = _archetype(true, false)
	var target := Vector3(0.0, 0.0, -20.0)
	var rec: MutantRecord = _make_rec(&"flanker", Vector3(0.0, 0.0, 0.0))

	rec.tactical_role = MutantRecord.TacticalRole.FRONT
	assert_eq(MutantTacticsLogic.compute_approach_point(rec, arch, target, cfg), target, "FRONT heads straight for the target")

	rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	var left_pt: Vector3 = MutantTacticsLogic.compute_approach_point(rec, arch, target, cfg)
	rec.tactical_role = MutantRecord.TacticalRole.FLANK_RIGHT
	var right_pt: Vector3 = MutantTacticsLogic.compute_approach_point(rec, arch, target, cfg)
	assert_true(left_pt.x * right_pt.x < 0.0, "left and right flankers aim at opposite sides of the target")
	assert_true(left_pt.distance_to(target) > 0.5, "flanker aims at an orbit offset, not the target itself")

	rec.is_dismembered = true
	assert_eq(MutantTacticsLogic.compute_approach_point(rec, arch, target, cfg), target, "dismembered mutants stop flanking")
	rec.is_dismembered = false

	var close_rec: MutantRecord = _make_rec(&"close", target + Vector3(0.0, 0.0, 0.5))
	close_rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	assert_eq(MutantTacticsLogic.compute_approach_point(close_rec, arch, target, cfg), target, "flanker collapses onto the target at close range")


func _test_tactics_sidestep() -> void:
	var cfg := MutantHordeConfigData.new()
	var arch: MutantArchetypeData = _archetype(true, true)
	var rec: MutantRecord = _make_rec(&"dodger", Vector3.ZERO)
	rec.agile_dodger = true
	var mid_dist: float = (cfg.sidestep_trigger_min_dist + cfg.sidestep_trigger_max_dist) * 0.5
	var dir := Vector3(0.0, 0.0, -1.0)

	var out: Vector3 = MutantTacticsLogic.step_agile_sidestep(rec, arch, dir, mid_dist, 0.016, true, {}, cfg)
	assert_true(rec.sidestep_timer > 0.0, "aimed-at agile mutant in band starts a sidestep")
	assert_true(rec.sidestep_cooldown > 0.0, "sidestep arms its cooldown")
	assert_true(out.length() > 0.0, "active sidestep outputs a lateral vector")
	assert_near(absf(out.dot(dir)), 0.0, 0.0001, "sidestep vector is perpendicular to the approach direction")

	var blocked_rec: MutantRecord = _make_rec(&"blocked", Vector3.ZERO)
	blocked_rec.agile_dodger = true
	MutantTacticsLogic.step_agile_sidestep(blocked_rec, arch, dir, mid_dist, 0.016, true, {"left_blocked": true, "right_blocked": true}, cfg)
	assert_near(blocked_rec.sidestep_timer, 0.0, 0.0001, "no sidestep when both sides are blocked")

	var right_blocked: MutantRecord = _make_rec(&"rb", Vector3.ZERO)
	right_blocked.agile_dodger = true
	MutantTacticsLogic.step_agile_sidestep(right_blocked, arch, dir, mid_dist, 0.016, true, {"right_blocked": true}, cfg)
	assert_eq(right_blocked.sidestep_dir, -1.0, "right side blocked forces a leftward sidestep")

	var far_rec: MutantRecord = _make_rec(&"far", Vector3.ZERO)
	far_rec.agile_dodger = true
	MutantTacticsLogic.step_agile_sidestep(far_rec, arch, dir, cfg.sidestep_trigger_max_dist + 10.0, 0.016, true, {}, cfg)
	assert_near(far_rec.sidestep_timer, 0.0, 0.0001, "no sidestep outside the trigger band")

	var heavy: MutantArchetypeData = _archetype(false, false)
	var heavy_rec: MutantRecord = _make_rec(&"heavy", Vector3.ZERO)
	heavy_rec.agile_dodger = true
	var heavy_out: Vector3 = MutantTacticsLogic.step_agile_sidestep(heavy_rec, heavy, dir, mid_dist, 0.016, true, {}, cfg)
	assert_true(heavy_out.is_zero_approx(), "archetypes without can_sidestep never sidestep")

	# El cooldown decrece con el tiempo.
	rec.sidestep_timer = 0.0
	rec.sidestep_cooldown = 1.0
	MutantTacticsLogic.step_agile_sidestep(rec, arch, dir, mid_dist, 0.4, false, {}, cfg)
	assert_near(rec.sidestep_cooldown, 0.6, 0.0001, "sidestep cooldown ticks down by dt")
