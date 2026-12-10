class_name TestWorldTown
extends TestCaseBase

const CHUNK: float = 64.0


func run() -> void:
	_test_determinism_and_seed_changes_layout()
	_test_streets_are_continuous_lines()
	_test_lots_fit_chunk_and_do_not_overlap()
	_test_zones_and_disabled()
	_test_real_data_pools_exist()


func _data() -> WorldTownData:
	return load("res://data/world_town.tres") as WorldTownData


func _catalog() -> Dictionary:
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(_data().manifest_path))
	return WorldTownGeneratorLogic.build_catalog(manifest as Array)


func _gen(coord: Vector2i, zone: StringName, seed_value: int) -> Dictionary:
	var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, CHUNK)
	return WorldTownGeneratorLogic.generate_chunk(coord, origin, CHUNK, zone, seed_value, _data(), _catalog())


func _signature(gen: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for p_var: Variant in gen["pieces"] as Array:
		var p: Dictionary = p_var as Dictionary
		parts.append("%s@%s/%s" % [String(p["id"]), str(p["pos"]), str(snappedf(float(p["yaw"]), 0.01))])
	return "|".join(parts)


func _test_determinism_and_seed_changes_layout() -> void:
	var a: Dictionary = _gen(Vector2i(-8, 0), WorldRegionLogic.ZONE_INDUSTRIAL, 1234)
	var b: Dictionary = _gen(Vector2i(-8, 0), WorldRegionLogic.ZONE_INDUSTRIAL, 1234)
	assert_eq(_signature(a), _signature(b), "misma semilla y chunk -> mismo trazado")
	assert_true((a["pieces"] as Array).size() > 0, "el chunk industrial genera piezas")
	var differs: int = 0
	for s: int in range(1, 9):
		if _signature(_gen(Vector2i(-8, 0), WorldRegionLogic.ZONE_INDUSTRIAL, 1234 + s)) != _signature(a):
			differs += 1
	assert_true(differs >= 7, "otra semilla cambia el trazado (%d/8)" % differs)


func _test_streets_are_continuous_lines() -> void:
	var data: WorldTownData = _data()
	for seed_value: int in [7, 202607, 99]:
		for row: int in range(-4, 5):
			var first: Dictionary = _gen(Vector2i(-3, row), WorldRegionLogic.ZONE_INDUSTRIAL, seed_value)
			var other: Dictionary = _gen(Vector2i(5, row), WorldRegionLogic.ZONE_INDUSTRIAL, seed_value)
			assert_eq(
				_has_axis(first, WorldTownGeneratorLogic.AXIS_X),
				_has_axis(other, WorldTownGeneratorLogic.AXIS_X),
				"la calle en X de la fila %d es la misma en todos sus chunks" % row
			)
			assert_eq(_has_axis(first, WorldTownGeneratorLogic.AXIS_X), WorldTownGeneratorLogic.has_street_x(seed_value, row, data), "coincide con la regla de línea")
	var present: int = 0
	for row2: int in range(0, 200):
		if WorldTownGeneratorLogic.has_street_x(5, row2, data):
			present += 1
	assert_true(present > 140 and present < 195, "la mayoría de las líneas tienen calle (%d/200)" % present)


func _has_axis(gen: Dictionary, axis: StringName) -> bool:
	for street_var: Variant in gen["streets"] as Array:
		if StringName((street_var as Dictionary)["axis"]) == axis:
			return true
	return false


func _test_lots_fit_chunk_and_do_not_overlap() -> void:
	var bad_bounds: int = 0
	var overlaps: int = 0
	var lots: int = 0
	for cx: int in range(-10, -5):
		for cz: int in range(-3, 4):
			var coord := Vector2i(cx, cz)
			var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, CHUNK)
			var chunk_rect := Rect2(origin.x, origin.z, CHUNK, CHUNK).grow(0.01)
			var rects: Array[Rect2] = []
			for p_var: Variant in (_gen(coord, WorldRegionLogic.ZONE_INDUSTRIAL, 202607)["pieces"] as Array):
				var p: Dictionary = p_var as Dictionary
				if StringName(p["category"]) in [&"nature", &"props", &"vehicles"]:
					continue
				var r: Rect2 = WorldTownGeneratorLogic._piece_rect(p)
				lots += 1
				if not chunk_rect.encloses(r):
					bad_bounds += 1
				for other: Rect2 in rects:
					if other.intersects(r.grow(-0.05)):
						overlaps += 1
				rects.append(r)
	assert_true(lots > 20, "se generaron parcelas para revisar (%d)" % lots)
	assert_eq(bad_bounds, 0, "toda parcela queda dentro de su chunk")
	assert_eq(overlaps, 0, "las parcelas de un chunk no se solapan")


func _test_zones_and_disabled() -> void:
	var wild: Dictionary = _gen(Vector2i(30, 30), WorldRegionLogic.ZONE_WILDERNESS, 202607)
	assert_eq((wild["streets"] as Array).size(), 0, "la zona salvaje no tiene calles")
	var camp: Dictionary = _gen(Vector2i(0, 0), WorldRegionLogic.ZONE_CAMP_PERIMETER, 202607)
	assert_eq((camp["pieces"] as Array).size(), 0, "el perímetro del campamento no se urbaniza")
	var off: WorldTownData = WorldTownData.new()
	off.enabled = false
	var gen_off: Dictionary = WorldTownGeneratorLogic.generate_chunk(Vector2i(-8, 0), Vector3.ZERO, CHUNK, WorldRegionLogic.ZONE_INDUSTRIAL, 1, off, _catalog())
	assert_eq((gen_off["pieces"] as Array).size(), 0, "desactivado no genera nada")


func _test_real_data_pools_exist() -> void:
	var data: WorldTownData = _data()
	var catalog: Dictionary = _catalog()
	assert_true(data != null and not catalog.is_empty(), "datos del pueblo y manifest cargan")
	for kind: Variant in data.pools:
		for id: String in data.pools[kind] as PackedStringArray:
			assert_true(catalog.has(StringName(id)), "pool %s: '%s' existe en el manifest" % [str(kind), id])
	var cfg: WorldStreamConfigData = load("res://data/world_stream_config.tres") as WorldStreamConfigData
	assert_true(cfg != null and cfg.town == data, "la config de streaming apunta al generador de pueblos")
