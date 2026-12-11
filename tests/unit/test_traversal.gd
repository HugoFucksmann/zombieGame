class_name TestTraversal
extends TestCaseBase

## Núcleo común de cruces cinemáticos (`core/traversal`).


func run() -> void:
	_test_curves_hit_endpoints()
	_test_state_lifecycle()
	_test_state_save_roundtrip()
	_test_registry_spatial_height_queries()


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
	for style: TraversalMotion.Style in [TraversalMotion.Style.ARC, TraversalMotion.Style.MANTLE, TraversalMotion.Style.LADDER, TraversalMotion.Style.DROP]:
		var src := TraversalState.new()
		src.begin(style, Vector3.ZERO, Vector3(0.0, 2.0, -1.0), 2.0, 1.0)
		var dst := TraversalState.new()
		dst.from_dict(src.to_dict(), 0.0)
		assert_eq(int(dst.style), int(style), "estilo %d sobrevive al guardado" % style)
	var legacy := TraversalState.new()
	legacy.from_dict({"vault_graceful": true, "vault_duration": 1.0}, 0.0)
	assert_eq(int(legacy.style), int(TraversalMotion.Style.STEP_OVER), "guardado antiguo sin estilo: erguido")


## Las consultas de altura usan la rejilla espacial y dan lo mismo que recorrer todo, también en bordes de celda.
func _test_registry_spatial_height_queries() -> void:
	var reg := TraversalRegistry.new()
	var cell: float = TraversalRegistry.CELL_M
	# Cubierta girada 45° que cruza la frontera de celda x = CELL_M; rampa que cruza dos celdas
	var deck := TraversalSurface.make(Vector3(cell, 3.0, 4.0), Vector2(10.0, 4.0), PI * 0.25)
	var far_deck := TraversalSurface.make(Vector3(cell * 20.0, 6.0, cell * 20.0), Vector2(6.0, 6.0))
	var ramp := TraversalLink.ramp(Vector3(cell - 6.0, 0.0, -10.0), Vector3(cell + 6.0, 3.0, -10.0))
	reg.set_chunk(Vector2i.ZERO, [ramp], [deck, far_deck])
	var probes: Array[Vector3] = [
		Vector3(cell - 0.5, 3.0, 4.0), Vector3(cell + 0.5, 3.0, 4.0), Vector3(cell + 3.0, 3.0, 7.0),
		Vector3(cell - 3.4, 3.0, 0.6), Vector3(cell * 20.0 + 2.0, 6.0, cell * 20.0 - 2.0), Vector3(50.0, 3.0, 50.0),
	]
	for p: Vector3 in probes:
		var expected_id: int = -1
		var best_dy: float = TraversalRegistry.ON_SURFACE_TOL_M
		var all_s: Array[TraversalSurface] = reg.surfaces()
		for i: int in all_s.size():
			var dy: float = absf(p.y - all_s[i].height())
			if dy <= best_dy and all_s[i].contains_xz(p, TraversalRegistry.SURFACE_EDGE_MARGIN_M):
				best_dy = dy
				expected_id = i
		assert_eq(reg.surface_at(p), expected_id, "surface_at via grid matches brute force at %s" % str(p))
	assert_true(reg.surface_at(Vector3(cell + 0.5, 3.0, 4.0)) >= 0, "rotated deck found across a cell border")
	assert_near(reg.support_height(Vector3(cell + 0.5, 2.6, 4.0)), 3.0, 0.01, "support_height finds deck from neighbour cell")
	var mid_ramp_h: float = reg.support_height(Vector3(cell + 0.1, 1.2, -10.0))
	assert_true(mid_ramp_h > 1.0 and mid_ramp_h < 2.0, "support_height follows ramp that spans two cells")
	assert_near(reg.support_height(Vector3(cell - 5.0, 0.0, -10.0)), lerpf(0.0, 3.0, 1.0 / 12.0), 0.05, "ramp foot height in first cell")
	assert_near(reg.support_height(Vector3(50.0, 0.0, 50.0), 0.0), 0.0, 0.001, "empty cell falls back to ground")
