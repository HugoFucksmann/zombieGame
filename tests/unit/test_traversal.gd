class_name TestTraversal
extends TestCaseBase

## Núcleo común de cruces cinemáticos (`core/traversal`).


func run() -> void:
	_test_curves_hit_endpoints()
	_test_state_lifecycle()
	_test_state_save_roundtrip()


func _test_curves_hit_endpoints() -> void:
	var a := Vector3(0.0, 0.0, 0.0)
	var b := Vector3(0.0, 1.0, -3.0)
	for style: TraversalMotion.Style in [TraversalMotion.Style.ARC, TraversalMotion.Style.STEP_OVER, TraversalMotion.Style.TUMBLE]:
		assert_true(TraversalMotion.position_at(style, a, b, 1.8, 0.0).is_equal_approx(a), "estilo %d empieza en el inicio" % style)
		assert_true(TraversalMotion.position_at(style, a, b, 1.8, 1.0).is_equal_approx(b), "estilo %d termina en el destino" % style)
	var mid: Vector3 = TraversalMotion.arc(a, Vector3(0.0, 0.0, -2.0), 1.5, 0.5)
	assert_near(mid.y, 1.5, 0.01, "el arco alcanza su cima a mitad")


func _test_state_lifecycle() -> void:
	var s := TraversalState.new()
	assert_false(s.is_active(), "sin cruce activo al crear")
	s.begin(TraversalMotion.Style.STEP_OVER, Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.0, 1.0)
	assert_true(s.is_active(), "activo tras begin")
	assert_true(s.is_graceful(), "STEP_OVER es erguido")
	assert_false(s.step(0.4), "a 0.4 s sigue en curso")
	assert_true(s.position().y > 0.2, "sube sobre el borde")
	assert_true(s.step(0.7), "termina al completar la duración")
	s.clear()
	assert_false(s.is_active(), "clear lo desactiva")


func _test_state_save_roundtrip() -> void:
	var s := TraversalState.new()
	s.begin(TraversalMotion.Style.TUMBLE, Vector3(1, 0, 2), Vector3(1, 0, 4), 1.1, 1.2)
	s.progress = 0.4
	var r := TraversalState.new()
	r.from_dict(s.to_dict(), 0.0)
	assert_true(r.start.is_equal_approx(s.start) and r.end.is_equal_approx(s.end), "extremos restaurados")
	assert_near(r.progress, 0.4, 0.001, "progreso restaurado")
	assert_near(r.duration, 1.2, 0.001, "duración restaurada")
	assert_false(r.is_graceful(), "estilo restaurado (vuelco)")
