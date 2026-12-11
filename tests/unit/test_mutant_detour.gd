class_name TestMutantDetour
extends TestCaseBase

## Rodeo de obstáculos anchos por seguimiento de pared (`MutantDetourLogic`).


func run() -> void:
	_test_side_follows_goal_along_wall()
	_test_side_is_kept_around_corner()
	_test_stalls_flip_side()
	_test_exits_when_wall_left_behind()
	_test_sim_near_detours_only_on_wall_contact()


func _rec() -> MutantRecord:
	var rec := MutantRecord.new()
	rec.mutant_id = &"z_det"
	return rec


func _test_side_follows_goal_along_wall() -> void:
	var rec: MutantRecord = _rec()
	rec.wall_normal = Vector3(0.0, 0.0, 1.0) # muro al norte del mutado (normal hacia él)
	var goal := Vector3(0.4, 0.0, -1.0).normalized() # objetivo detrás del muro, algo al este
	MutantDetourLogic.start(rec, goal)
	var dir: Vector3 = MutantDetourLogic.steer(rec, goal, 0.1, true)
	assert_true(dir.x > 0.7, "rodea por el lado del muro más alineado con el objetivo (este)")
	assert_true(dir.z > -0.6, "no sigue empujando de frente contra el muro")


func _test_side_is_kept_around_corner() -> void:
	var rec: MutantRecord = _rec()
	rec.wall_normal = Vector3(0.0, 0.0, 1.0)
	var goal := Vector3(0.0, 0.0, -1.0)
	MutantDetourLogic.start(rec, Vector3(0.3, 0.0, -1.0))
	var first: Vector3 = MutantDetourLogic.tangent(rec.wall_normal, rec.detour_side)
	# Dobla la esquina este del obstáculo: ahora toca la cara este (normal hacia +x)
	rec.wall_normal = Vector3(1.0, 0.0, 0.0)
	var dir: Vector3 = MutantDetourLogic.steer(rec, goal, 0.1, true)
	assert_true(first.x > 0.9, "primero va hacia el este a lo largo de la cara sur")
	assert_true(dir.z < -0.7, "tras la esquina sigue por el mismo lado: hacia el norte, por la cara este")


func _test_stalls_flip_side() -> void:
	var rec: MutantRecord = _rec()
	rec.wall_normal = Vector3(0.0, 0.0, 1.0)
	MutantDetourLogic.on_stalled(rec, Vector3(0.3, 0.0, -1.0))
	var side: float = rec.detour_side
	MutantDetourLogic.on_stalled(rec, Vector3(0.3, 0.0, -1.0))
	assert_near(rec.detour_side, side, 0.001, "un atasco más no cambia de lado")
	MutantDetourLogic.on_stalled(rec, Vector3(0.3, 0.0, -1.0))
	assert_near(rec.detour_side, -side, 0.001, "atascos repetidos (esquina cerrada): prueba el otro lado")
	assert_true(rec.detour_timer > MutantDetourLogic.DURATION_SEC, "y le da más tiempo")


func _test_exits_when_wall_left_behind() -> void:
	var rec: MutantRecord = _rec()
	rec.wall_normal = Vector3(0.0, 0.0, 1.0)
	MutantDetourLogic.start(rec, Vector3(0.3, 0.0, -1.0))
	rec.wall_normal = Vector3.ZERO
	var goal := Vector3(0.0, 0.0, -1.0)
	var corner: Vector3 = Vector3.ZERO
	for _i: int in 6:
		corner = MutantDetourLogic.steer(rec, goal, 0.1, true)
	assert_true(MutantDetourLogic.is_active(rec), "sin contacto pero con el objetivo detrás del muro: sigue rodeando")
	assert_true(corner.z < -0.3, "y se curva hacia el muro para doblar su esquina")
	rec.wall_normal = Vector3(1.0, 0.0, 0.0) # dobló la esquina: toca la cara lateral
	MutantDetourLogic.steer(rec, goal, 0.1, true)
	rec.wall_normal = Vector3.ZERO
	for _i: int in 6:
		MutantDetourLogic.steer(rec, goal, 0.1, true)
	assert_false(MutantDetourLogic.is_active(rec), "pasada la cara lateral (objetivo ya no detrás): vuelve al objetivo")
	assert_true(rec.detour_memory_timer > 0.0, "recuerda el lado por si choca otra cara")
	var light: MutantRecord = _rec()
	MutantDetourLogic.start(light, goal)
	for _i: int in 6:
		MutantDetourLogic.steer(light, goal, 0.1, false)
	assert_true(MutantDetourLogic.is_active(light), "sin física (MID) el rodeo dura su temporizador")


func _test_sim_near_detours_only_on_wall_contact() -> void:
	var sim := MutantSimLogic.new(77)
	sim.register_archetype(load("res://data/mutants/common_mutant.tres") as MutantArchetypeData)
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.0, -20.0)}]
	var crowd: MutantRecord = sim.spawn_mutant(&"z_crowd", &"common", Vector3(0.0, 0.0, 0.0))
	var walled: MutantRecord = sim.spawn_mutant(&"z_wall", &"common", Vector3(30.0, 0.0, 0.0))
	targets.append({"id": &"p2", "pos": Vector3(30.0, 0.0, -20.0)})
	for pair: Array in [[crowd, &"p1"], [walled, &"p2"]]:
		var rec: MutantRecord = pair[0]
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.target_id = pair[1]
		rec.alert_timer = 30.0
		rec.awareness = 1.0
	for _i: int in 20:
		walled.wall_normal = Vector3(0.0, 0.0, 1.0) # en NEAR lo escribe el cuerpo físico al chocar
		sim.step_all(0.1, Vector3(15.0, 0.0, 0.0), targets)
	assert_false(MutantDetourLogic.is_active(crowd), "atascado sin tocar muro (multitud): no rodea")
	assert_true(MutantDetourLogic.is_active(walled), "atascado contra un muro: rodea")
	assert_true(absf(walled.desired_velocity.z) < absf(walled.desired_velocity.x) * 0.5, "y camina a lo largo del muro (no contra él)")
