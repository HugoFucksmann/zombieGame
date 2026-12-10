class_name TestTraversalPlanner
extends TestCaseBase

## Enlaces de subida (rampas de pasarela) y contacto con objetivos en altura.

const FOOT := Vector3(10.0, 0.0, 0.0)
const TOP := Vector3(0.0, 3.5, 0.0)


func run() -> void:
	_test_waypoint_up_and_down()
	_test_same_level_and_no_links()
	_test_continues_on_ramp_when_levels_converge()
	_test_chunk_lifecycle()
	_test_elevated_target_keeps_los_point()
	_test_world_builds_links_for_footbridge()


func _logic() -> TraversalRegistry:
	var l := TraversalRegistry.new()
	l.set_chunk_links(Vector2i(0, 0), [TraversalLink.ramp(FOOT, TOP)])
	return l


func _test_waypoint_up_and_down() -> void:
	var l: TraversalRegistry = _logic()
	var target_up := Vector3(0.0, 3.5, 5.0)
	assert_eq(TraversalPlanner.waypoint(l, Vector3(20.0, 0.0, 6.0), target_up), FOOT + Vector3(TraversalPlanner.APPROACH_DIST_M, 0.0, 0.0), "desde el suelo fuera del carril: primero al punto frente a la escalera")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(14.0, 0.0, 0.3), target_up), FOOT, "dentro del carril pero lejos: se alinea con el pie")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(10.5, 0.1, 0.5), target_up), TOP, "junto al pie: hacia la cima")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(5.0, 1.8, 0.0), target_up), TOP, "ya subiendo por la rampa: sigue a la cima")
	var target_down := Vector3(30.0, 0.0, 4.0)
	assert_eq(TraversalPlanner.waypoint(l, Vector3(-3.0, 3.5, 0.0), target_down), TOP, "en la plataforma lejos de la cima: primero a la cima")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(0.5, 3.5, 0.0), target_down), FOOT + Vector3(TraversalPlanner.APPROACH_DIST_M, 0.0, 0.0), "en la cima: baja hacia la salida frente a la escalera")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(5.0, 1.8, 0.0), target_down), FOOT + Vector3(TraversalPlanner.APPROACH_DIST_M, 0.0, 0.0), "bajando por la rampa: sigue hacia la salida")


func _test_same_level_and_no_links() -> void:
	var l: TraversalRegistry = _logic()
	assert_false(TraversalPlanner.waypoint(l, Vector3(20.0, 0.0, 0.0), Vector3(30.0, 0.4, 3.0)).is_finite(), "mismo nivel: sin desvío")
	assert_false(TraversalPlanner.waypoint(TraversalRegistry.new(), Vector3(20.0, 0.0, 0.0), Vector3(0.0, 3.5, 0.0)).is_finite(), "sin enlaces: sin desvío")
	assert_false(TraversalPlanner.waypoint(l, Vector3(400.0, 0.0, 0.0), Vector3(0.0, 3.5, 0.0)).is_finite(), "enlace demasiado lejos: se ignora")
	assert_false(TraversalPlanner.waypoint(l, Vector3(20.0, 0.0, 0.0), Vector3(0.0, 9.0, 0.0)).is_finite(), "objetivo en un nivel que el enlace no alcanza")


func _test_continues_on_ramp_when_levels_converge() -> void:
	var l: TraversalRegistry = _logic()
	# Casi arriba: el objetivo ya está a menos de 1,5 m de altura pero el mutado sigue en la rampa.
	assert_eq(TraversalPlanner.waypoint(l, Vector3(2.5, 2.4, 0.0), Vector3(0.0, 3.5, 3.0)), TOP, "en la rampa no suelta el enlace al igualarse los niveles")
	assert_eq(TraversalPlanner.waypoint(l, Vector3(1.0, 3.4, 0.0), Vector3(0.0, 3.5, 3.0)), TOP, "a punto de llegar a la salida: no vuelve a bajar aunque el objetivo quede apenas más bajo")
	assert_false(TraversalPlanner.waypoint(l, Vector3(0.0, 3.5, 0.5), Vector3(0.0, 3.5, 3.0)).is_finite(), "pasada la salida: persecución normal")


func _test_chunk_lifecycle() -> void:
	var l: TraversalRegistry = _logic()
	assert_eq(l.link_count(), 1, "un enlace cargado")
	l.set_chunk_links(Vector2i(1, 0), [TraversalLink.ramp(FOOT + Vector3(100, 0, 0), TOP + Vector3(100, 0, 0))])
	assert_eq(l.link_count(), 2, "enlaces de dos chunks")
	l.clear_chunk(Vector2i(0, 0))
	assert_eq(l.link_count(), 1, "al descargar un chunk se quitan sus enlaces")
	l.set_chunk_links(Vector2i(1, 0), [])
	assert_eq(l.link_count(), 0, "lista vacía borra el chunk")


func _test_elevated_target_keeps_los_point() -> void:
	var mutant := Vector3(0.0, 0.0, 0.0)
	var eye := Vector3(0.0, 1.6, 0.0)
	var high := Vector3(4.0, 3.5, 2.0)
	var p: Vector3 = MutantPerceptionLogic.los_target_point(mutant, eye, high)
	assert_eq(p, Vector3(4.0, 1.6, 2.0), "objetivo en altura: mira a su vertical a la altura del mutado")
	var same: Vector3 = MutantPerceptionLogic.los_target_point(mutant, eye, Vector3(4.0, 0.0, 2.0))
	assert_eq(same, Vector3(4.0, MutantPerceptionLogic.TARGET_EYE_HEIGHT, 2.0), "mismo nivel: línea de visión normal")


func _test_world_builds_links_for_footbridge() -> void:
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	var proxy: WorldCityPieceProxyData = WorldCityProxyLogic.find_proxy(data.piece_proxies, &"streetsigns_v3")
	var piece: Dictionary = {"pos": Vector3(100.0, 0.0, 50.0), "yaw": 0.0, "mirror": false}
	var links: Array[TraversalLink] = WorldCityProxyLogic.traversal_links(piece, proxy)
	assert_eq(links.size(), 2, "la pasarela publica dos enlaces (uno por escalera)")
	if links.size() == 2:
		var foot: Vector3 = links[0].from_pos
		assert_true(absf(foot.x - 107.64) < 0.01 and absf(foot.z - 40.25) < 0.01 and absf(foot.y) < 0.01, "pie del enlace en coordenadas de mundo")
		assert_true(absf(links[0].to_pos.y - 3.54) < 0.01, "la cima queda a la altura de la cubierta")
	var rotated: Array[TraversalLink] = WorldCityProxyLogic.traversal_links({"pos": Vector3.ZERO, "yaw": PI * 0.5, "mirror": false}, proxy)
	var rf: Vector3 = rotated[0].from_pos
	assert_true(absf(rf.x - (-9.75)) < 0.01 or absf(rf.z - (-7.64)) < 0.01, "el giro de la pieza rota el enlace")
	assert_eq(WorldCityProxyLogic.traversal_links(piece, null).size(), 0, "sin proxy no hay enlaces")
