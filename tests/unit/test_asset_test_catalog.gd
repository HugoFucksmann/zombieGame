class_name TestAssetTestCatalog
extends TestCaseBase


func run() -> void:
	_test_firearm_templates()
	_test_melee_templates()
	_test_display_scale()
	_test_pack_rows()
	_test_exclusions()


func _test_firearm_templates() -> void:
	assert_eq(AssetTestCatalogLogic.firearm_spec("colt_m1911")["template"], &"pistol", "m1911 es pistola")
	assert_eq(AssetTestCatalogLogic.firearm_spec("heckler_koch_mp5")["template"], &"smg", "mp5 es subfusil")
	assert_eq(AssetTestCatalogLogic.firearm_spec("low-poly_benelli_m4")["template"], &"shotgun", "benelli es escopeta")
	assert_eq(AssetTestCatalogLogic.firearm_spec("ar10_prototype_1")["template"], &"sniper", "ar10 es sniper")
	assert_eq(AssetTestCatalogLogic.firearm_spec("hk_g36")["template"], &"assault_rifle", "g36 cae en rifle")
	assert_eq(AssetTestCatalogLogic.firearm_spec("RPG7")["template"], &"crossbow", "mayúsculas no importan")


func _test_melee_templates() -> void:
	assert_eq(AssetTestCatalogLogic.melee_spec("ka-bar_knife")["template"], &"combat_knife", "cuchillo")
	assert_eq(AssetTestCatalogLogic.melee_spec("tactical_axe")["template"], &"fire_axe", "hacha")
	assert_true(bool(AssetTestCatalogLogic.melee_spec("sledgehammer")["heavy_forward"]), "maza: cabeza pesada adelante")
	assert_eq(AssetTestCatalogLogic.melee_spec("police_baton_-_3d_asset")["template"], &"spiked_bat", "bastón")
	assert_eq(AssetTestCatalogLogic.melee_spec("algo_raro")["template"], &"crowbar", "fallback a palanca")


func _test_display_scale() -> void:
	assert_near(AssetTestCatalogLogic.display_scale("accesorio_arma", Vector3(3.0, 1.0, 1.0)), 0.1, 0.0001, "accesorio a 0.30 m")
	assert_near(AssetTestCatalogLogic.display_scale("mutado", Vector3(1.0, 4.0, 1.0)), 0.475, 0.0001, "mutado a 1.9 m de alto")
	assert_near(AssetTestCatalogLogic.display_scale("prop", Vector3(1.0, 1.0, 1.0)), 1.0, 0.0001, "prop dentro del rango queda nativo")
	assert_near(AssetTestCatalogLogic.display_scale("prop", Vector3(100.0, 1.0, 1.0)), 0.035, 0.0001, "prop enorme se reduce")
	assert_near(AssetTestCatalogLogic.display_scale("prop", Vector3(0.01, 0.01, 0.01)), 40.0, 0.0001, "prop diminuto se agranda")
	assert_near(AssetTestCatalogLogic.display_scale("vehiculo", Vector3(2.0, 1.0, 9.0), "killer_bmw"), 4.6 / 9.0, 0.0001, "auto a 4.6 m")
	assert_near(AssetTestCatalogLogic.display_scale("vehiculo", Vector3(2.0, 1.0, 9.0), "m1083_mtv_truck"), 7.5 / 9.0, 0.0001, "camión a 7.5 m")
	assert_near(AssetTestCatalogLogic.display_scale("prop", Vector3.ZERO), 1.0, 0.0001, "AABB vacío no divide por cero")


func _test_pack_rows() -> void:
	var widths := PackedFloat32Array([2.0, 2.0, 2.0, 2.0])
	var pts: Array[Vector2] = AssetTestCatalogLogic.pack_rows(widths, 1.0, 7.0)
	assert_eq(pts.size(), 4, "un punto por elemento")
	assert_eq(int(pts[0].y), 0, "los dos primeros en la fila 0")
	assert_eq(int(pts[1].y), 0, "los dos primeros en la fila 0 (b)")
	assert_eq(int(pts[2].y), 1, "los siguientes saltan a la fila 1")
	assert_near(pts[0].x + pts[1].x, 0.0, 0.0001, "fila centrada en x = 0")
	assert_near(pts[1].x - pts[0].x, 3.0, 0.0001, "separación = ancho + gap")
	assert_eq(AssetTestCatalogLogic.pack_rows(PackedFloat32Array(), 1.0, 5.0).size(), 0, "lista vacía")
	var wide: Array[Vector2] = AssetTestCatalogLogic.pack_rows(PackedFloat32Array([20.0, 20.0]), 1.0, 5.0)
	assert_eq(int(wide[1].y), 1, "elemento más ancho que la fila ocupa su propia fila")


func _test_exclusions() -> void:
	assert_true(AssetTestCatalogLogic.is_excluded("low_poly_guns"), "pack multi-arma excluido")
	assert_false(AssetTestCatalogLogic.is_excluded("hk_g36"), "arma normal no se excluye")
