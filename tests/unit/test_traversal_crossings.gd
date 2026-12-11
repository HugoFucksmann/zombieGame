class_name TestTraversalCrossings
extends TestCaseBase

## Cruces por enlace (vault / izado): curva, planificador, ejecución en mutados y datos del mundo.

const A := Vector3(0.0, 0.0, 0.9)
const B := Vector3(0.0, 0.0, -0.9)


func run() -> void:
	_test_mantle_curve()
	_test_plan_vault_starts_near_entry()
	_test_plan_respects_ability_and_side()
	_test_plan_mantle_approach_waypoint()
	_test_sim_mutant_crosses_link()
	_test_ladder_and_drop_curves()
	_test_plan_ladder_and_drop()
	_test_sim_mutant_climbs_ladder_and_drops()
	_test_clip_keys_follow_traversal_style()
	_test_traversal_clips_exist_in_libraries()
	_test_world_publishes_authored_crossings()
	_test_investigate_uses_links_to_other_level()


func _registry(link: TraversalLink) -> TraversalRegistry:
	var r := TraversalRegistry.new()
	r.set_chunk_links(Vector2i.ZERO, [link])
	return r


func _test_mantle_curve() -> void:
	var s := Vector3(0.0, 0.0, 1.0)
	var e := Vector3(0.0, 2.0, -0.4)
	assert_true(TraversalMotion.mantle(s, e, 2.0, 0.0).is_equal_approx(s), "izado empieza en el inicio")
	assert_true(TraversalMotion.mantle(s, e, 2.0, 1.0).is_equal_approx(e), "izado termina arriba")
	var hoist: Vector3 = TraversalMotion.mantle(s, e, 2.0, TraversalMotion.MANTLE_HOIST_END)
	assert_near(hoist.y, 2.0, 0.01, "al terminar la subida está a la altura del borde")
	assert_true(absf(hoist.z - s.z) < 0.5, "la subida es casi vertical (pegado al borde)")
	var st := TraversalState.new()
	st.begin(TraversalMotion.Style.MANTLE, s, e, 2.0, 1.0)
	assert_true(st.is_graceful(), "el izado es un cruce controlado")


func _test_plan_vault_starts_near_entry() -> void:
	var link: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.VAULT, A, B, 1.5, true)
	var reg: TraversalRegistry = _registry(link)
	var target := Vector3(0.0, 0.0, -8.0)
	var plan: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.5), target, TraversalAbility.make(2.2, false, 0.0))
	assert_eq(plan["link"], link, "cerca de la entrada y objetivo del otro lado: inicia el vault")
	assert_false(bool(plan["reverse"]), "en el sentido directo")
	var back: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, 8.0), TraversalAbility.make(2.2, false, 0.0))
	assert_eq(back["link"], link, "bidireccional: también del otro lado")
	assert_true(bool(back["reverse"]), "en sentido inverso")
	var far: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 6.0), target, TraversalAbility.make(2.2, false, 0.0))
	assert_true(far["link"] == null and not (far["waypoint"] as Vector3).is_finite(), "lejos: la persecución normal lo lleva, sin desvío")


func _test_plan_respects_ability_and_side() -> void:
	var link: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.VAULT, A, B, 1.9, true)
	var reg: TraversalRegistry = _registry(link)
	assert_true(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, -8.0), TraversalAbility.make(0.9, false, 0.0))["link"] == null, "borde más alto que su capacidad: no cruza")
	assert_true(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, -8.0), TraversalAbility.make(0.0, false, 0.0))["link"] == null, "capacidad 0: no usa enlaces")
	assert_true(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.5), Vector3(0.0, 0.0, 8.0), TraversalAbility.make(2.2, false, 0.0))["link"] == null, "objetivo del mismo lado: no cruza")
	var one_way: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.VAULT, A, B, 1.5, false)
	assert_true(TraversalPlanner.plan(_registry(one_way), Vector3(0.0, 0.0, -1.5), Vector3(0.0, 0.0, 8.0), TraversalAbility.make(2.2, false, 0.0))["link"] == null, "de un solo sentido no se usa al revés")


func _test_plan_mantle_approach_waypoint() -> void:
	var low := Vector3(0.0, 0.0, 0.8)
	var up := Vector3(0.0, 2.2, -0.6)
	var link: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.MANTLE, low, up, 2.2, false)
	var reg: TraversalRegistry = _registry(link)
	var target := Vector3(0.0, 2.2, -5.0)
	var plan: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 8.0), target, TraversalAbility.make(2.6, false, 0.0))
	assert_eq(plan["waypoint"], low, "objetivo en lo alto: se acerca al pie del izado")
	var near: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.4), target, TraversalAbility.make(2.6, false, 0.0))
	assert_eq(near["link"], link, "junto al pie: inicia el izado")


func _test_sim_mutant_crosses_link() -> void:
	var sim := MutantSimLogic.new(31)
	sim.register_archetype(load("res://data/mutants/common_mutant.tres") as MutantArchetypeData)
	var link: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.VAULT, A, B, 1.5, true)
	sim.traversal.set_chunk_links(Vector2i.ZERO, [link])
	var z: MutantRecord = sim.spawn_mutant(&"z_link", &"common", Vector3(0.0, 0.0, 1.6))
	z.ai_state = MutantStateMachine.AiState.CHASE
	z.target_id = &"p1"
	z.alert_timer = 6.0
	var targets: Array[Dictionary] = [{"id": &"p1", "pos": Vector3(0.0, 0.0, -9.0)}]
	var crossed: bool = false
	for _i: int in 6:
		sim.step_all(0.1, Vector3.ZERO, targets)
		if z.ai_state == MutantStateMachine.AiState.VAULTING:
			crossed = true
			break
	assert_true(crossed, "el mutado inicia el cruce del enlace")
	assert_true(z.traversal.is_graceful(), "cruce controlado (sin vuelco)")
	for _i: int in 30:
		sim.step_all(0.1, Vector3.ZERO, targets)
	assert_true(z.position.z < -0.5, "terminó del otro lado")
	assert_true(z.ai_state != MutantStateMachine.AiState.KNOCKED_DOWN, "aterriza sin derribo")


func _test_ladder_and_drop_curves() -> void:
	var base := Vector3(0.0, 0.0, 0.0)
	var top := Vector3(0.0, 4.0, -0.8)
	assert_true(TraversalMotion.ladder(base, top, 0.0).is_equal_approx(base), "escalera empieza al pie")
	assert_true(TraversalMotion.ladder(base, top, 1.0).is_equal_approx(top), "escalera termina en la salida")
	var mid: Vector3 = TraversalMotion.ladder(base, top, 0.5)
	assert_true(absf(mid.x - base.x) < 0.01 and absf(mid.z - base.z) < 0.01, "sube en vertical, sin desviarse")
	assert_true(mid.y > 1.0 and mid.y < 3.0, "a mitad de recorrido está a media altura")
	var high := Vector3(0.0, 3.0, 0.0)
	var low := Vector3(0.0, 0.0, -2.0)
	assert_true(TraversalMotion.drop(high, low, 0.0).is_equal_approx(high), "caída empieza arriba")
	assert_true(TraversalMotion.drop(high, low, 1.0).is_equal_approx(low), "caída termina abajo")
	var prev_y: float = 99.0
	var monotonic: bool = true
	for i: int in range(6, 21):
		var y: float = TraversalMotion.drop(high, low, float(i) / 20.0).y
		if y > prev_y + 0.0001:
			monotonic = false
		prev_y = y
	assert_true(monotonic, "tras el salto inicial solo desciende")


func _test_plan_ladder_and_drop() -> void:
	var foot := Vector3(0.0, 0.0, 0.5)
	var top := Vector3(0.0, 4.0, -1.0)
	var ladder: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, foot, top, 4.0, true)
	var reg: TraversalRegistry = _registry(ladder)
	var roof_target := Vector3(0.0, 4.0, -6.0)
	var can: TraversalAbility = TraversalAbility.make(2.2, true, 3.0)
	var cannot: TraversalAbility = TraversalAbility.make(2.2, false, 3.0)
	assert_eq(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 8.0), roof_target, can)["waypoint"], foot, "objetivo en el techo: va al pie de la escalera")
	assert_eq(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 0.9), roof_target, can)["link"], ladder, "pegado al pie: sube")
	assert_true(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 1.5), roof_target, can)["link"] == null, "a 1 m aún no monta")
	assert_true(TraversalPlanner.plan(reg, Vector3(0.0, 0.0, 0.9), roof_target, cannot)["link"] == null, "sin capacidad de escalera no sube")
	var down: Dictionary = TraversalPlanner.plan(reg, Vector3(0.0, 4.0, -1.2), Vector3(0.0, 0.0, 6.0), can)
	assert_eq(down["link"], ladder, "arriba y objetivo abajo: baja por la escalera")
	assert_true(bool(down["reverse"]), "en sentido inverso")
	var edge := Vector3(0.0, 3.0, 0.0)
	var land := Vector3(0.0, 0.0, 2.0)
	var drop: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.DROP, edge, land, 3.0, true)
	var dreg: TraversalRegistry = _registry(drop)
	assert_eq(TraversalPlanner.plan(dreg, Vector3(0.0, 3.0, -0.4), Vector3(0.0, 0.0, 9.0), can)["link"], drop, "se tira al borde si el objetivo está abajo")
	assert_true(TraversalPlanner.plan(dreg, Vector3(0.0, 3.0, -0.4), Vector3(0.0, 0.0, 9.0), TraversalAbility.make(2.2, true, 2.0))["link"] == null, "caída mayor que su límite: no se tira")
	assert_true(TraversalPlanner.plan(dreg, Vector3(0.0, 0.0, 2.2), Vector3(0.0, 3.0, -5.0), can)["link"] == null, "una caída no se usa hacia arriba")


func _test_sim_mutant_climbs_ladder_and_drops() -> void:
	var cfg := MutantHordeConfigData.new()
	var rec := MutantRecord.new()
	rec.position = Vector3(0.0, 0.0, 0.5)
	rec.hp = 100.0
	var ladder: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0.0, 0.0, 0.5), Vector3(0.0, 4.0, -1.0), 4.0, true)
	MutantVaultLogic.start_link_traversal(rec, ladder, false, cfg)
	assert_eq(rec.ai_state, MutantStateMachine.AiState.VAULTING, "monta la escalera")
	assert_eq(rec.traversal.style, TraversalMotion.Style.LADDER, "estilo escalera")
	var rng := RandomNumberGenerator.new()
	var guard: int = 0
	while rec.ai_state == MutantStateMachine.AiState.VAULTING and guard < 400:
		MutantVaultLogic.step_vault(rec, 0.05, rng, cfg)
		guard += 1
	assert_near(rec.position.y, 4.0, 0.01, "llega arriba")
	assert_true(rec.ai_state != MutantStateMachine.AiState.KNOCKED_DOWN, "sin derribo en la escalera")
	assert_true(guard * 0.05 > 2.5, "la trepa de 4 m no es instantánea")
	# Caída alta: daño y derribo; caída baja: nada
	var tall := MutantRecord.new()
	tall.position = Vector3(0.0, 3.0, 0.0)
	tall.hp = 100.0
	var drop: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.DROP, Vector3(0.0, 3.0, 0.0), Vector3(0.0, 0.0, 2.0), 3.0, false)
	MutantVaultLogic.start_link_traversal(tall, drop, false, cfg)
	guard = 0
	while tall.ai_state == MutantStateMachine.AiState.VAULTING and guard < 200:
		MutantVaultLogic.step_vault(tall, 0.05, rng, cfg)
		guard += 1
	assert_near(tall.position.y, 0.0, 0.01, "aterriza en el suelo")
	assert_true(tall.hp < 100.0, "una caída de 3 m hace daño")
	assert_eq(tall.ai_state, MutantStateMachine.AiState.KNOCKED_DOWN, "y derriba")
	var small := MutantRecord.new()
	small.position = Vector3(0.0, 1.0, 0.0)
	small.hp = 100.0
	var hop: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.DROP, Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.5), 1.0, false)
	MutantVaultLogic.start_link_traversal(small, hop, false, cfg)
	guard = 0
	while small.ai_state == MutantStateMachine.AiState.VAULTING and guard < 200:
		MutantVaultLogic.step_vault(small, 0.05, rng, cfg)
		guard += 1
	assert_near(small.hp, 100.0, 0.001, "una caída de 1 m no hace daño")


func _test_clip_keys_follow_traversal_style() -> void:
	var rec := MutantRecord.new()
	rec.ai_state = MutantStateMachine.AiState.VAULTING
	var cases := [
		[TraversalMotion.Style.TUMBLE, Vector3(0, 0, 0), Vector3(0, 0, 1), "tumble"],
		[TraversalMotion.Style.STEP_OVER, Vector3(0, 0, 0), Vector3(0, 0, 1), "run"],
		[TraversalMotion.Style.ARC, Vector3(0, 0, 0), Vector3(0, 0, 1), "vault"],
		[TraversalMotion.Style.MANTLE, Vector3(0, 0, 0), Vector3(0, 2, 1), "mantle"],
		[TraversalMotion.Style.LADDER, Vector3(0, 0, 0), Vector3(0, 4, 0), "ladder"],
		[TraversalMotion.Style.DROP, Vector3(0, 3, 0), Vector3(0, 0, 1), "drop"],
		[TraversalMotion.Style.DROP, Vector3(0, 1, 0), Vector3(0, 0, 1), "run"],
	]
	for c: Array in cases:
		rec.traversal.begin(c[0], c[1], c[2], 1.0, 1.0)
		assert_eq(MutantClipLogic.clip_key(rec, 0.0), c[3], "clip del cruce estilo %d" % c[0])


func _test_traversal_clips_exist_in_libraries() -> void:
	var creature: AnimationLibrary = ClipMotionDriver.load_library("creature")
	var loose: AnimationLibrary = ClipMotionDriver.load_library("loose")
	assert_true(creature != null and creature.has_animation(&"mutant_jump_wall") and creature.has_animation(&"mutant_jump_wall2") and creature.has_animation(&"zombie_fall_land"), "clips de salto y caída en creature")
	assert_true(loose != null and loose.has_animation(&"climbing_ladder"), "clip de escalera en loose")
	if loose != null and loose.has_animation(&"climbing_ladder"):
		var a: Animation = loose.get_animation(&"climbing_ladder")
		assert_eq(a.loop_mode, Animation.LOOP_LINEAR, "la escalera es cíclica")
		assert_true(float(a.get_meta("climb_speed", 0.0)) > 0.1, "guarda su velocidad de subida original")


func _test_world_publishes_authored_crossings() -> void:
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	var proxy: WorldCityPieceProxyData = WorldCityProxyLogic.find_proxy(data.piece_proxies, &"fence_g001")
	assert_true(proxy != null and not proxy.crossings.is_empty(), "la valla tiene cruces autorados")
	var piece: Dictionary = {"pos": Vector3(10.0, 0.0, 20.0), "yaw": PI * 0.5, "mirror": false}
	var links: Array[TraversalLink] = WorldCityProxyLogic.traversal_links(piece, proxy)
	assert_eq(links.size(), proxy.crossings.size(), "un enlace por cruce")
	assert_eq(links[0].kind, TraversalLink.Kind.VAULT, "tipo vault")
	assert_near(links[0].edge_y, 1.92, 0.001, "altura del borde en mundo")
	assert_true(absf(links[0].from_pos.x - links[0].to_pos.x) > 1.0, "el giro de la pieza rota el sentido del cruce")


func _test_investigate_uses_links_to_other_level() -> void:
	var sim := MutantSimLogic.new(41)
	sim.register_archetype(load("res://data/mutants/common_mutant.tres") as MutantArchetypeData)
	var ladder: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0.0, 0.0, 0.5), Vector3(0.0, 4.0, -0.6), 4.0, true)
	sim.traversal.set_chunk_links(Vector2i.ZERO, [ladder])
	var targets: Array[Dictionary] = []
	# Lejos del pie: camina hacia la escalera (en NEAR la posición la integra el cuerpo físico; aquí se mira la intención)
	var far_z: MutantRecord = sim.spawn_mutant(&"z_inv_far", &"common", Vector3(0.0, 0.0, 4.0))
	far_z.ai_state = MutantStateMachine.AiState.INVESTIGATE
	far_z.investigate_pos = Vector3(0.0, 4.0, -1.0)  # en planta a 5 m, pero arriba
	far_z.investigate_timer = 20.0
	sim.step_all(0.1, Vector3.ZERO, targets)
	assert_true(far_z.desired_velocity.z < -0.1, "investigando un punto en otro nivel, va hacia el pie de la escalera")
	sim.remove_mutant(&"z_inv_far")
	# Al pie: sube y, al terminar, sigue investigando
	var z: MutantRecord = sim.spawn_mutant(&"z_inv", &"common", Vector3(0.0, 0.0, 0.9))
	z.ai_state = MutantStateMachine.AiState.INVESTIGATE
	z.investigate_pos = Vector3(0.0, 4.0, -1.5)
	z.investigate_timer = 20.0
	var climbed: bool = false
	for _i: int in 80:
		sim.step_all(0.1, Vector3.ZERO, targets)
		if z.ai_state == MutantStateMachine.AiState.VAULTING:
			climbed = true
		if climbed and z.ai_state != MutantStateMachine.AiState.VAULTING:
			break
	assert_true(climbed, "al pie, usa la escalera para llegar al punto de arriba")
	assert_near(z.position.y, 4.0, 0.1, "llega arriba")
	assert_eq(z.ai_state, MutantStateMachine.AiState.INVESTIGATE, "tras el cruce sigue investigando (no se pone a vagar)")
