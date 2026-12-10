class_name TestWeaponModelFit
extends TestCaseBase


func run() -> void:
	_test_firearm_points_muzzle_to_negative_z()
	_test_flip_inverts_direction()
	_test_melee_heavy_end_goes_forward()
	_test_up_axis_and_scale()
	_test_degenerate_aabb()
	_test_registry_without_override()
	_test_principal_axes_straighten_diagonal_model()


func _fit_firearm(centroid_x: float, flip: bool = false) -> Transform3D:
	# Arma de 1 m a lo largo de X, 0.2 de alto (Y) y 0.1 de ancho (Z)
	var aabb := AABB(Vector3(-0.5, -0.1, -0.05), Vector3(1.0, 0.2, 0.1))
	return WeaponModelFitLogic.compute_fit(aabb, Vector3(centroid_x, 0.0, 0.0), 0.8, 0.25, false, flip)


func _test_firearm_points_muzzle_to_negative_z() -> void:
	# Centroide hacia +X (culata pesada): la boca queda en el extremo -X
	var xf: Transform3D = _fit_firearm(0.2)
	var muzzle: Vector3 = xf * Vector3(-0.5, 0.0, 0.0)
	var rear: Vector3 = xf * Vector3(0.5, 0.0, 0.0)
	assert_near(muzzle.z, -0.6, 0.001, "boca a 75% del largo hacia -Z")
	assert_near(rear.z, 0.2, 0.001, "culata a 25% hacia +Z")
	assert_near(WeaponModelFitLogic.muzzle_distance(0.8, 0.25), 0.6, 0.001, "distancia a la boca")


func _test_flip_inverts_direction() -> void:
	var xf: Transform3D = _fit_firearm(0.2, true)
	assert_true((xf * Vector3(0.5, 0.0, 0.0)).z < 0.0, "con flip la boca pasa al extremo +X")


func _test_melee_heavy_end_goes_forward() -> void:
	var aabb := AABB(Vector3(-0.5, -0.1, -0.05), Vector3(1.0, 0.2, 0.1))
	var xf: Transform3D = WeaponModelFitLogic.compute_fit(aabb, Vector3(0.3, 0.0, 0.0), 1.0, 0.1, true)
	assert_true((xf * Vector3(0.5, 0.0, 0.0)).z < 0.0, "la cabeza pesada apunta hacia -Z")
	assert_near((xf * Vector3(-0.5, 0.0, 0.0)).z, 0.1, 0.001, "el mango queda cerca del origen")


func _test_up_axis_and_scale() -> void:
	var xf: Transform3D = _fit_firearm(0.2)
	var top: Vector3 = xf * Vector3(0.0, 0.1, 0.0)
	var bottom: Vector3 = xf * Vector3(0.0, -0.1, 0.0)
	assert_true(top.y > bottom.y, "el eje de mayor extensión restante queda hacia arriba")
	assert_near(top.y - bottom.y, 0.16, 0.001, "escala uniforme (0.8 m / 1 m)")
	assert_true(xf.basis.determinant() > 0.0, "no refleja el modelo")


func _test_degenerate_aabb() -> void:
	var xf: Transform3D = WeaponModelFitLogic.compute_fit(AABB(), Vector3.ZERO, 1.0)
	assert_eq(xf, Transform3D.IDENTITY, "AABB vacío devuelve identidad")


func _test_registry_without_override() -> void:
	WeaponModelRegistry.clear_all()
	assert_false(WeaponModelRegistry.has_override(&"pistol"), "sin override por defecto")
	assert_true(WeaponModelRegistry.build_for(&"pistol") == null, "sin override no construye modelo")
	WeaponModelRegistry.set_override(&"pistol", {"path": "res://no_existe.glb", "length": 0.2})
	assert_true(WeaponModelRegistry.build_for(&"pistol") == null, "ruta inexistente no rompe")
	assert_near(WeaponModelRegistry.get_muzzle_z(&"pistol"), -0.14, 0.001, "muzzle_z derivado del spec")
	WeaponModelRegistry.clear_all()


func _test_principal_axes_straighten_diagonal_model() -> void:
	# Barra de 1 m tumbada a 45° en el plano XY, 0.1 de alto y 0.02 de espesor en Z
	var diag: Vector3 = Vector3(1.0, 1.0, 0.0).normalized()
	var side: Vector3 = Vector3(-1.0, 1.0, 0.0).normalized()
	var pts := PackedVector3Array()
	for i: int in 11:
		for j: int in 3:
			for k: int in 2:
				pts.append(diag * (float(i) / 10.0 - 0.5) + side * (float(j) - 1.0) * 0.05 + Vector3(0.0, 0.0, float(k) * 0.02))
	var basis: Basis = WeaponModelFitLogic.principal_axes(pts)
	assert_near(absf(basis.x.dot(diag)), 1.0, 0.001, "el eje principal sigue la dirección larga")
	assert_near(absf(basis.y.dot(side)), 1.0, 0.001, "el segundo eje es el del alto")
	assert_true(basis.determinant() > 0.0, "la base es diestra (no refleja)")
	var aligned: Vector3 = basis.transposed() * (diag * 0.5)
	assert_near(absf(aligned.x), 0.5, 0.001, "tras alinear, el largo queda sobre X")
	assert_eq(WeaponModelFitLogic.principal_axes(PackedVector3Array()), Basis.IDENTITY, "sin puntos devuelve la identidad")
