class_name TestWorldGenerator
extends TestCaseBase

## Generador de mundo: distritos con tema, calles, manzanas, contenido por chunk independiente de la base,
## semilla por partida, perfil del chunk para mutados (zonas ocupadas y población), zonas fijas respetadas,
## suelo por manzana, multiplicadores por tema y nombres en el HUD.

## Región de prueba alrededor de la ciudad fija (chunks).
const AREA: int = 9


func run() -> void:
	_test_data_ids_exist_in_manifest()
	_test_content_ignores_base()
	_test_seed_per_game_and_save()
	_test_blockers_and_profile()
	_test_legacy_settlement_pockets()
	_test_fixed_zone_untouched()
	_test_pieces_belong_to_one_chunk_and_are_deterministic()
	_test_no_overlaps()
	_test_roads_connected()
	_test_themes_vary_with_urbanity()
	_test_ground_tiles_follow_blocks()
	_test_layout_multipliers()
	_test_region_names()
	_test_subtract_rect()


func _real_config() -> WorldStreamConfigData:
	return (load("res://data/world_stream_config.tres") as WorldStreamConfigData).duplicate() as WorldStreamConfigData


func _signature(content: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for p: Variant in content["pieces"] as Array:
		parts.append("%s@%s" % [String((p as Dictionary)["id"]), str((p as Dictionary)["pos"])])
	for o: Variant in content["obstacles"] as Array:
		parts.append("o%s@%s" % [String((o as Dictionary)["id"]), str((o as Dictionary)["pos"])])
	for l: Variant in content["loot_spots"] as Array:
		parts.append("l%s@%s" % [String((l as Dictionary)["loot_key"]), str((l as Dictionary)["pos"])])
	for r: Variant in content["roads"] as Array:
		parts.append("r%s" % str((r as Dictionary)["rect"]))
	return "|".join(parts)


## Un chunk generado (fuera de las zonas fijas) con edificios.
func _built_chunk(cfg: WorldStreamConfigData) -> Vector2i:
	var logic := WorldChunkContentLogic.new(cfg)
	for x: int in range(-AREA, AREA + 1):
		for z: int in range(-AREA, AREA + 1):
			var c := Vector2i(x, z)
			var content: Dictionary = logic.build(c)
			if bool(content["in_city"]):
				continue
			for p: Variant in content["pieces"] as Array:
				if StringName((p as Dictionary)["collision"]) == WorldCityLayoutLogic.COLLISION_SOLID:
					return c
	return Vector2i(8, 8)


func _test_data_ids_exist_in_manifest() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	assert_true(cfg.generation != null, "la config de streaming apunta al generador")
	var catalog: Dictionary = WorldChunkContentLogic.cached_catalog(cfg.generation.manifest_path)
	assert_true(catalog.size() > 100, "el catálogo del pack carga")
	var missing: PackedStringArray = PackedStringArray()
	var ids: Dictionary = {}
	for theme: WorldDistrictThemeData in cfg.generation.themes:
		assert_false(ids.has(theme.id), "id de tema único: %s" % theme.id)
		ids[theme.id] = true
		assert_true(theme.display_name != "" and not theme.recipes.is_empty(), "el tema %s tiene nombre y recetas" % theme.id)
		var pools: Array[PackedStringArray] = [theme.cars]
		for rc: WorldBlockRecipeData in theme.recipes:
			pools.append_array([rc.buildings, rc.front_props, rc.features, rc.trees, rc.props, rc.vehicles, rc.fences])
		for pool: PackedStringArray in pools:
			for id: String in pool:
				if not catalog.has(StringName(id)):
					missing.append("%s:%s" % [theme.id, id])
	assert_eq(missing.size(), 0, "todos los ids de los temas existen en el manifest %s" % str(missing))
	assert_true(cfg.generation.themes.size() >= 6, "hay variedad de temas (%d)" % cfg.generation.themes.size())


func _test_content_ignores_base() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var coord: Vector2i = _built_chunk(cfg)
	var svc := WorldChunkService.new(cfg)
	svc.streaming_enabled = false
	var before: String = _signature(svc.get_chunk_content(coord))
	assert_true(before != "", "el chunk generado tiene contenido")
	var center: Vector3 = WorldChunkGridLogic.chunk_to_world_center(coord, cfg.chunk_size_m)
	svc._on_base_zone_changed(true, center, cfg.safe_camp_radius_m)
	svc._content_cache.clear()
	var info: Dictionary = WorldRegionLogic.evaluate_chunk(coord, cfg, center, true)
	assert_eq(info["zone_id"], WorldRegionLogic.ZONE_CAMP_PERIMETER, "la región junto a la base sigue siendo campamento")
	assert_true(info["terrain_zone_id"] != WorldRegionLogic.ZONE_CAMP_PERIMETER, "pero la zona del terreno no")
	assert_eq(_signature(svc.get_chunk_content(coord)), before, "con la base puesta el chunk genera lo mismo (edificios incluidos)")
	svc.free()

	# La escena descarta lo que cae en la base sin mover lo demás.
	var terrain := WorldChunkTerrainService.new()
	terrain._base_placed = true
	terrain._base_center = center
	terrain._safe_camp_radius_m = 36.0
	assert_true(terrain._is_cleared(center + Vector3(10.0, 0.0, 0.0), 2.5), "una caja dentro de la base se descarta")
	assert_false(terrain._is_cleared(center + Vector3(60.0, 0.0, 0.0), 2.5), "una caja lejos de la base se conserva")
	terrain.set_initial_spawn_clear_zone(Vector3(500.0, 0.0, 0.0), 16.0)
	assert_true(terrain._is_cleared(Vector3(505.0, 0.0, 0.0), 3.0), "el despeje inicial también filtra")
	terrain.free()


func _test_seed_per_game_and_save() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var default_seed: int = cfg.world_seed
	var svc := WorldChunkService.new(cfg)
	svc.streaming_enabled = false
	svc.begin_new_world(4242)
	assert_eq(svc.config.world_seed, 4242, "semilla explícita para la partida")
	var coord: Vector2i = _built_chunk(svc.config)
	var with_4242: String = _signature(svc.get_chunk_content(coord))
	var saved: Dictionary = svc.export_state()
	assert_eq(int(saved.get("world_seed", -1)), 4242, "la semilla se guarda con la partida")

	svc._on_world_state_reset()
	assert_eq(svc.config.world_seed, default_seed, "reiniciar vuelve a la semilla por defecto")
	assert_true(_signature(svc.get_chunk_content(coord)) != with_4242, "otra semilla, otro mundo")
	svc.import_state(saved)
	assert_eq(svc.config.world_seed, 4242, "cargar recupera la semilla de la partida")
	assert_eq(_signature(svc.get_chunk_content(coord)), with_4242, "y el mismo mundo")

	svc.import_state({"chunks": {}})
	assert_eq(svc.config.world_seed, default_seed, "una partida sin semilla guardada usa la de la configuración")

	svc.config.random_seed_per_game = true
	var seeds: Dictionary = {}
	for _i: int in 4:
		svc.begin_new_world()
		seeds[svc.config.world_seed] = true
	assert_true(seeds.size() >= 3, "cada partida nueva sortea su semilla (%d distintas)" % seeds.size())
	svc.config.random_seed_per_game = false
	svc.begin_new_world()
	assert_eq(svc.config.world_seed, default_seed, "sin sorteo usa la semilla de la configuración")
	svc.free()

	var shared: WorldStreamConfigData = load("res://data/world_stream_config.tres") as WorldStreamConfigData
	var owned := WorldChunkService.new()
	owned.streaming_enabled = false
	owned.begin_new_world(99)
	assert_eq(shared.world_seed, default_seed, "la semilla de partida no toca el recurso compartido")
	owned.free()


func _test_blockers_and_profile() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	var coord: Vector2i = _built_chunk(cfg)
	var content: Dictionary = logic.build(coord)
	var blockers: PackedVector3Array = content["blockers"] as PackedVector3Array
	assert_true(blockers.size() > 0, "el chunk generado publica zonas ocupadas")
	var uncovered: int = 0
	for p: Variant in content["pieces"] as Array:
		var piece: Dictionary = p as Dictionary
		var mode: StringName = StringName(piece["collision"])
		if mode != WorldCityLayoutLogic.COLLISION_SOLID and mode != WorldCityLayoutLogic.COLLISION_TRUNK:
			continue
		var pos: Vector3 = piece["pos"] as Vector3
		var hit: bool = false
		for b: Vector3 in blockers:
			if Vector2(pos.x - b.x, pos.z - b.y).length() < b.z:
				hit = true
				break
		if not hit:
			uncovered += 1
	assert_eq(uncovered, 0, "todo edificio y tronco del chunk queda dentro de una zona ocupada")

	var director := MutantChunkDirectorLogic.new()
	director.set_chunk_profile(coord, blockers, 1.0)
	var b0: Vector3 = blockers[0]
	assert_true(director.is_blocked(coord, Vector3(b0.x, 0.0, b0.y)), "el centro de una zona ocupada está bloqueado")

	var hcfg := MutantHordeConfigData.new()
	hcfg.chunk_population_enabled = true
	hcfg.chunk_max_total_mutants = 500
	var sim := MutantSimLogic.new()
	var spawns: Array[Dictionary] = director.on_chunk_loaded(
		coord, content["origin"] as Vector3, cfg.chunk_size_m, WorldRegionLogic.ZONE_INDUSTRIAL, 5, int(content["chunk_seed"]), 1.0, hcfg, sim
	)
	assert_true(spawns.size() > 0, "el chunk genera mutados")
	var inside: int = 0
	for sp: Dictionary in spawns:
		if director.is_blocked(coord, sp["pos"] as Vector3):
			inside += 1
	assert_eq(inside, 0, "ningún mutado aparece dentro de una zona ocupada")
	director.on_chunk_unloaded(coord, sim)
	assert_false(director.is_blocked(coord, Vector3(b0.x, 0.0, b0.y)), "al descargar el chunk se olvidan sus zonas")

	# Multiplicador de población del distrito.
	var base_target: int = director.compute_target_population(5, 77, hcfg)
	var empty := MutantChunkDirectorLogic.new()
	empty.set_chunk_profile(Vector2i(50, 50), PackedVector3Array(), 0.0)
	var none: Array[Dictionary] = empty.on_chunk_loaded(Vector2i(50, 50), Vector3(3200.0, 0.0, 3200.0), 64.0, &"forest", 5, 77, 1.0, hcfg, MutantSimLogic.new())
	assert_eq(none.size(), 0, "población x0: el chunk no genera mutados")
	assert_true(base_target > 0, "sin multiplicador sí los genera (%d)" % base_target)
	var dense := MutantChunkDirectorLogic.new()
	dense.set_chunk_profile(Vector2i(50, 50), PackedVector3Array(), 1.5)
	assert_true(is_equal_approx(dense.population_mult(Vector2i(50, 50)), 1.5), "el director guarda el multiplicador del chunk")
	dense.reset()
	assert_true(is_equal_approx(dense.population_mult(Vector2i(50, 50)), 1.0), "reset vuelve a 1")
	assert_true(content.has("population_mult"), "el contenido lleva el multiplicador del distrito")

	# El servicio publica el perfil antes de anunciar el chunk.
	var order: Array[String] = []
	var mults: Array[float] = []
	var on_profile := func(c: Vector2i, _b: PackedVector3Array, m: float) -> void:
		order.append("profile %s" % str(c))
		mults.append(m)
	var on_loaded := func(c: Vector2i, _o: Vector3, _s: float, _z: StringName, _t: int, _sd: int, _f: bool) -> void: order.append("loaded %s" % str(c))
	EventBus.world_chunk_profile_published.connect(on_profile)
	EventBus.world_chunk_loaded.connect(on_loaded)
	var svc := WorldChunkService.new(cfg)
	svc.follow_target = null
	svc.step_streaming_now(true)
	EventBus.world_chunk_profile_published.disconnect(on_profile)
	EventBus.world_chunk_loaded.disconnect(on_loaded)
	assert_true(order.size() >= 2 and order[0].begins_with("profile") and order[1].begins_with("loaded"), "perfil antes de world_chunk_loaded")
	assert_true(not mults.is_empty() and mults[0] >= 0.0, "el perfil lleva multiplicador de población")
	svc.free()


## Sin generador (config vacía) siguen los anillos por distancia y los pueblos sueltos.
func _test_legacy_settlement_pockets() -> void:
	var cfg := WorldStreamConfigData.new()
	cfg.world_seed = 777
	assert_true(WorldDistrictLogic.for_config(cfg) == null, "sin generador no hay distritos")
	var found: int = 0
	var far_wild: int = 0
	for x: int in range(10, 40):
		for z: int in range(10, 40):
			var c := Vector2i(x, z)
			var info: Dictionary = WorldRegionLogic.evaluate_chunk(c, cfg)
			if info["zone_id"] == WorldRegionLogic.ZONE_SUBURB:
				found += 1
				assert_eq(int(info["danger_tier"]), cfg.max_danger_tier, "el peligro sigue la distancia en un pueblo lejano")
			else:
				far_wild += 1
	assert_true(found > 0 and far_wild > found, "hay pueblos sueltos lejos del origen (%d de %d chunks)" % [found, found + far_wild])
	cfg.settlement_chance = 0.0
	assert_false(WorldRegionLogic.is_settlement_chunk(Vector2i(20, 20), cfg), "sin probabilidad no hay pueblos sueltos")
	var bare := WorldChunkContentLogic.new(cfg)
	var content: Dictionary = bare.build(Vector2i(20, 20))
	assert_eq((content["pieces"] as Array).size(), 0, "sin generador ni zonas fijas no hay piezas")
	assert_eq(content["ground"], WorldChunkContentLogic.GROUND_DIRT, "y el campo es de tierra")


func _test_fixed_zone_untouched() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	logic.ensure_loaded()
	assert_true(logic.city_layout != null and logic.districts != null, "la ciudad fija y los distritos cargan")
	var fixed: Rect2 = logic.city_layout.bounds
	var city_pieces: Dictionary = {}
	for x: int in range(-AREA, AREA + 1):
		for z: int in range(-AREA, AREA + 1):
			if logic.city_layout.covers_chunk(Vector2i(x, z)):
				for p: Variant in logic.city_layout.pieces_in_chunk(Vector2i(x, z)):
					city_pieces[str((p as Dictionary)["pos"])] = true
	var intruders: int = 0
	var road_in: int = 0
	var edge_generated: int = 0
	for x: int in range(-AREA, AREA + 1):
		for z: int in range(-AREA, AREA + 1):
			var content: Dictionary = logic.build(Vector2i(x, z))
			for p: Variant in content["pieces"] as Array:
				var piece: Dictionary = p as Dictionary
				if city_pieces.has(str(piece["pos"])):
					continue
				if WorldBlockLayoutLogic.piece_rect(piece).intersects(fixed):
					intruders += 1
				elif bool(content["in_city"]):
					edge_generated += 1
			for r: Variant in content["roads"] as Array:
				if ((r as Dictionary)["rect"] as Rect2).intersects(fixed.grow(-0.01)):
					road_in += 1
	assert_eq(intruders, 0, "ninguna pieza generada pisa la ciudad fija")
	assert_eq(road_in, 0, "ninguna calle generada entra en la ciudad fija")
	assert_true(edge_generated > 0, "los chunks del borde de la ciudad se rellenan fuera de ella (%d piezas)" % edge_generated)
	var center: Vector2 = fixed.get_center()
	var info: Dictionary = WorldRegionLogic.evaluate_chunk(WorldChunkGridLogic.world_pos_to_chunk(Vector3(center.x, 0.0, center.y), cfg.chunk_size_m), cfg)
	assert_eq(info["zone_id"], WorldDistrictLogic.FIXED_REGION_ID, "el centro de la ciudad es zona fija")


func _test_pieces_belong_to_one_chunk_and_are_deterministic() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var a := WorldChunkContentLogic.new(cfg)
	var seen: Dictionary = {}
	var dup: int = 0
	var outside: int = 0
	for x: int in range(10, 16):
		for z: int in range(-3, 3):
			var content: Dictionary = a.build(Vector2i(x, z))
			var origin: Vector3 = content["origin"] as Vector3
			var rect := Rect2(origin.x, origin.z, cfg.chunk_size_m, cfg.chunk_size_m)
			for p: Variant in content["pieces"] as Array:
				var piece: Dictionary = p as Dictionary
				var pos: Vector3 = piece["pos"] as Vector3
				var key: String = "%s@%s" % [piece["id"], str(pos)]
				if seen.has(key):
					dup += 1
				seen[key] = true
				if not rect.has_point(Vector2(pos.x, pos.z)):
					outside += 1
	assert_true(seen.size() > 50, "la zona de prueba tiene piezas (%d)" % seen.size())
	assert_eq(dup, 0, "una pieza compartida por varias manzanas sale en un solo chunk")
	assert_eq(outside, 0, "cada pieza está en el chunk que la publica")

	# Otra instancia, chunks en otro orden: el mismo mundo.
	var b := WorldChunkContentLogic.new(cfg)
	var c := Vector2i(12, 1)
	b.build(Vector2i(13, 2))
	assert_eq(_signature(b.build(c)), _signature(a.build(c)), "el contenido no depende del orden de carga")


func _test_no_overlaps() -> void:
	for seed_value: int in [-1, 77]:
		_check_no_overlaps(seed_value)


func _check_no_overlaps(seed_value: int) -> void:
	var cfg: WorldStreamConfigData = _real_config()
	if seed_value >= 0:
		cfg.world_seed = seed_value
	var logic := WorldChunkContentLogic.new(cfg)
	logic.ensure_loaded()
	var solid_overlaps: int = 0
	var on_road: int = 0
	var solids: int = 0
	for x: int in range(-AREA - 4, AREA + 5):
		for z: int in range(-AREA - 4, AREA + 5):
			if logic.city_layout.covers_chunk(Vector2i(x, z)):
				continue
			var content: Dictionary = logic.build(Vector2i(x, z))
			var road_rects: Array[Rect2] = []
			for r: Variant in content["roads"] as Array:
				var rd: Dictionary = r as Dictionary
				if rd["kind"] != WorldRoadNetworkLogic.KIND_LINE:
					road_rects.append(rd["rect"] as Rect2)
			var rects: Array[Rect2] = []
			for p: Variant in content["pieces"] as Array:
				var piece: Dictionary = p as Dictionary
				if StringName(piece["collision"]) != WorldCityLayoutLogic.COLLISION_SOLID:
					continue
				solids += 1
				var pr: Rect2 = WorldBlockLayoutLogic.piece_rect(piece).grow(-0.05)
				for other: Rect2 in rects:
					if other.intersects(pr):
						solid_overlaps += 1
				rects.append(pr)
				for rr: Rect2 in road_rects:
					if rr.intersects(pr):
						on_road += 1
						break
	assert_true(solids > 100, "hay edificios generados (%d)" % solids)
	assert_eq(solid_overlaps, 0, "los edificios no se pisan entre sí (semilla %d)" % cfg.world_seed)
	assert_eq(on_road, 0, "ningún edificio pisa calzada ni acera (semilla %d)" % cfg.world_seed)


func _test_roads_connected() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	logic.ensure_loaded()
	var roads: WorldRoadNetworkLogic = logic.roads
	var dead_ends: int = 0
	var arterial_gaps: int = 0
	var checked: int = 0
	for i: int in range(-20, 20):
		for j: int in range(-20, 20):
			var e: Dictionary = roads.edge(WorldRoadNetworkLogic.AXIS_H, i, j)
			if not bool(e["exists"]):
				var mid: Vector2 = Vector2((e["a"] as Vector3).x + 32.0, (e["a"] as Vector3).z)
				var th: WorldDistrictThemeData = logic.districts.theme_at(mid.x, mid.y)
				if roads.is_main_road(WorldRoadNetworkLogic.AXIS_H, j, th) and not logic.districts.is_in_fixed_zone(mid.x, mid.y) \
						and not logic.districts.is_in_fixed_zone((e["a"] as Vector3).x, (e["a"] as Vector3).z) \
						and not logic.districts.is_in_fixed_zone((e["b"] as Vector3).x, (e["b"] as Vector3).z):
					arterial_gaps += 1
				continue
			checked += 1
			var theme: WorldDistrictThemeData = logic.districts.data.find_theme(e["theme"] as StringName)
			if bool(e["arterial"]) or theme == null or theme.allow_dead_ends:
				continue
			for node: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j)]:
				var degree: int = 0
				for other: Dictionary in [
					roads.edge(WorldRoadNetworkLogic.AXIS_H, node.x - 1, node.y), roads.edge(WorldRoadNetworkLogic.AXIS_H, node.x, node.y),
					roads.edge(WorldRoadNetworkLogic.AXIS_V, node.x, node.y - 1), roads.edge(WorldRoadNetworkLogic.AXIS_V, node.x, node.y),
				]:
					if bool(other["exists"]):
						degree += 1
				if degree <= 1 and not logic.districts.is_in_fixed_zone(roads.node_pos(node.x, node.y).x, roads.node_pos(node.x, node.y).z):
					dead_ends += 1
	assert_true(checked > 100, "hay calles en la zona (%d tramos)" % checked)
	assert_eq(arterial_gaps, 0, "las vías principales no se cortan fuera de las zonas fijas")
	assert_eq(dead_ends, 0, "sin calles sin salida en los temas que no las admiten")


func _test_themes_vary_with_urbanity() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	logic.ensure_loaded()
	var d: WorldDistrictLogic = logic.districts
	var by_theme: Dictionary = {} # id -> [suma urbanidad, n, edificios]
	for x: int in range(-24, 25, 2):
		for z: int in range(-24, 25, 2):
			var c := Vector2i(x, z)
			var center: Vector3 = WorldChunkGridLogic.chunk_to_world_center(c, cfg.chunk_size_m)
			if d.is_in_fixed_zone(center.x, center.z):
				continue
			var theme: WorldDistrictThemeData = d.theme_at(center.x, center.z)
			var content: Dictionary = logic.build(c)
			var buildings: int = 0
			for p: Variant in content["pieces"] as Array:
				if StringName((p as Dictionary)["collision"]) == WorldCityLayoutLogic.COLLISION_SOLID:
					buildings += 1
			var acc: Array = by_theme.get(theme.id, [0.0, 0, 0]) as Array
			acc[0] = float(acc[0]) + d.urbanity(center.x, center.z)
			acc[1] = int(acc[1]) + 1
			acc[2] = int(acc[2]) + buildings
			by_theme[theme.id] = acc
	assert_true(by_theme.size() >= 5, "la zona mezcla temas (%s)" % str(by_theme.keys()))
	for id: StringName in [&"downtown", &"residential", &"forest"]:
		assert_true(by_theme.has(id), "aparece el tema %s" % id)
	if by_theme.has(&"downtown") and by_theme.has(&"residential") and by_theme.has(&"forest"):
		var avg := func(id: StringName, k: int) -> float:
			var a: Array = by_theme[id] as Array
			return float(a[k]) / float(maxi(1, int(a[1])))
		assert_true(avg.call(&"downtown", 0) > avg.call(&"residential", 0), "el centro es más urbano que lo residencial")
		assert_true(avg.call(&"residential", 0) > avg.call(&"forest", 0), "lo residencial más que el bosque")
		assert_true(avg.call(&"downtown", 2) > avg.call(&"forest", 2), "el centro tiene más edificios por chunk que el bosque")
	# Determinismo y estabilidad del tema de un distrito.
	var cell: Vector2i = d.district_at(900.0, 900.0)
	assert_eq(d.district_theme(cell), d.district_theme(cell), "el tema de un distrito es estable")
	var other := WorldDistrictLogic.new(cfg.generation, cfg.world_seed, cfg.chunk_size_m, d.fixed_rects)
	assert_eq(other.theme_at(900.0, 900.0), d.theme_at(900.0, 900.0), "dos instancias dan el mismo tema")
	assert_true(_urbanity_at(d, _beside_fixed_zone(d)) > _urbanity_at(d, Vector2(6000.0, 6000.0)), "la urbanidad cae lejos de la ciudad")


func _urbanity_at(d: WorldDistrictLogic, p: Vector2) -> float:
	return d.urbanity(p.x, p.y)


func _beside_fixed_zone(d: WorldDistrictLogic) -> Vector2:
	var r: Rect2 = d.fixed_rects[0]
	return Vector2(r.end.x + 20.0, r.get_center().y)


func _test_ground_tiles_follow_blocks() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	var content: Dictionary = logic.build(Vector2i(14, 3))
	var tiles: Array = content["ground_tiles"] as Array
	assert_eq(tiles.size(), 4, "cuatro cuadrantes de suelo")
	var area: float = 0.0
	for t: Variant in tiles:
		var tile: Dictionary = t as Dictionary
		area += (tile["rect"] as Rect2).get_area()
		var r: Rect2 = tile["rect"] as Rect2
		var bi: int = floori(r.get_center().x / cfg.chunk_size_m - 0.5)
		var bj: int = floori(r.get_center().y / cfg.chunk_size_m - 0.5)
		var theme: WorldDistrictThemeData = logic.blocks.block_info(bi, bj)["theme"] as WorldDistrictThemeData
		assert_true((tile["color"] as Color).is_equal_approx(theme.ground_color), "el cuadrante toma el suelo de su manzana")
	assert_true(is_equal_approx(area, cfg.chunk_size_m * cfg.chunk_size_m), "los cuadrantes cubren el chunk")
	assert_eq(WorldChunkLayoutLogic.sample_ground_y(12.0, -7.0), WorldGround.sample_y(12.0, -7.0), "el generador usa la altura de core")
	for p: Variant in content["pieces"] as Array:
		var pos: Vector3 = (p as Dictionary)["pos"] as Vector3
		if not is_equal_approx(pos.y, WorldGround.sample_y(pos.x, pos.z)):
			assert_true(false, "pieza fuera del suelo en %s" % str(pos))
			return


func _test_layout_multipliers() -> void:
	var o := Vector3(640.0, 0.0, 640.0)
	var base: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(Vector2i(10, 10), o, 64.0, WorldRegionLogic.ZONE_INDUSTRIAL, 4, 991)
	assert_true((base["obstacles"] as Array).size() > 0 and (base["loot_spots"] as Array).size() > 0, "sin multiplicadores hay obstáculos y cajas")
	var none: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		Vector2i(10, 10), o, 64.0, WorldRegionLogic.ZONE_INDUSTRIAL, 4, 991, Vector3.ZERO, 36.0, Vector3.ZERO, 0.0, [], false, 0.0, 0.0, 0.0
	)
	assert_eq((none["obstacles"] as Array).size(), 0, "obstacle_mult 0: sin obstáculos")
	assert_eq((none["loot_spots"] as Array).size(), 0, "loot_mult 0: sin cajas")
	assert_eq((none["survivor_spots"] as Array).size(), 0, "survivor_mult 0: sin encuentros")
	var double: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		Vector2i(10, 10), o, 64.0, WorldRegionLogic.ZONE_INDUSTRIAL, 4, 991, Vector3.ZERO, 36.0, Vector3.ZERO, 0.0, [], false, 2.0, 2.0, 1.0
	)
	assert_true((double["obstacles"] as Array).size() > (base["obstacles"] as Array).size(), "obstacle_mult 2: más obstáculos")


func _test_region_names() -> void:
	var cfg: WorldStreamConfigData = _real_config()
	var logic := WorldChunkContentLogic.new(cfg)
	var content: Dictionary = logic.build(Vector2i(20, 20))
	var theme: WorldDistrictThemeData = cfg.generation.find_theme(content["zone_id"] as StringName)
	assert_true(theme != null, "la zona de un chunk generado es un tema (%s)" % content["zone_id"])
	assert_eq(
		[WorldRegionLogic.ZONE_SUBURB, WorldRegionLogic.ZONE_INDUSTRIAL, WorldRegionLogic.ZONE_WILDERNESS].has(content["zone_class"]), true,
		"y su clase de zona es una de las del juego"
	)
	assert_eq(HudWorldClockLabel.format_region_label(&"downtown", 3), "Centro · P3", "el HUD nombra el distrito")
	assert_eq(HudWorldClockLabel.format_region_label(&"fixed", 2), "Ciudad · P2", "y la zona fija")
	assert_eq(HudWorldClockLabel.format_region_label(&"suburb", 2), "Suburbio · P2", "las zonas por anillos siguen igual")
	var info: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(20, 20), cfg)
	var t: WorldDistrictThemeData = cfg.generation.find_theme(info["zone_id"] as StringName)
	assert_true(is_equal_approx(float(info["population_mult"]), t.population_mult), "la región lleva los multiplicadores del tema")


func _test_subtract_rect() -> void:
	var r := Rect2(0.0, 0.0, 10.0, 4.0)
	assert_eq(WorldRoadNetworkLogic.subtract_rect(r, Rect2(20.0, 0.0, 5.0, 5.0)).size(), 1, "sin cruce queda entero")
	var cut: Array[Rect2] = WorldRoadNetworkLogic.subtract_rect(r, Rect2(4.0, -1.0, 2.0, 6.0))
	var area: float = 0.0
	for p: Rect2 in cut:
		area += p.get_area()
	assert_true(is_equal_approx(area, 32.0), "un corte en medio deja el área sin el hueco")
	assert_eq(WorldRoadNetworkLogic.subtract_rect(r, Rect2(-1.0, -1.0, 20.0, 20.0)).size(), 0, "tapado entero desaparece")
