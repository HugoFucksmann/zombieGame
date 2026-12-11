class_name TestWorldCity
extends TestCaseBase

const CHUNK: float = 64.0


func run() -> void:
	_test_indexing_offset_and_skip()
	_test_collision_modes()
	_test_covers_chunk_and_reserved_neighbors()
	_test_footprint_circles_follow_yaw()
	_test_layout_respects_reserved_and_skips_obstacles()
	_test_real_city_data_and_spawn_clear()
	_test_proxy_ramps_and_carving()
	_test_real_footbridge_proxy()
	_test_collision_simplification()
	_test_tree_trunks()
	_test_block_links_from_collision()


func _manifest() -> Array:
	return [
		{"id": "bank", "family": "bank", "category": "buildings", "file": "buildings/bank.glb", "size": [30.0, 10.0, 10.0]},
		{"id": "road_a", "family": "road_a_02", "category": "roads", "file": "roads/road_a_02.glb", "size": [12.0, 0.2, 10.0]},
		{"id": "car_a", "family": "car_a", "category": "vehicles", "file": "vehicles/car_a.glb", "size": [4.7, 1.5, 2.0]},
		{"id": "streetsigns", "family": "streetsigns", "category": "props", "file": "props/streetsigns.glb", "size": [9.0, 4.8, 0.5]},
		{"id": "barrel_b001", "family": "barrel_b001", "category": "props", "file": "props/barrel_b001.glb", "size": [1.0, 1.2, 0.9]},
		{"id": "landscape", "family": "landscape", "category": "ground", "file": "ground/landscape.glb", "size": [300.0, 30.0, 120.0]},
	]


func _pieces() -> Array:
	return [
		{"v": "bank", "p": [130.0, 0.0, 90.0], "yaw": 0.0, "mir": false},
		{"v": "road_a", "p": [130.0, 0.1, 100.0], "yaw": 90.0, "mir": true},
		{"v": "landscape", "p": [0.0, 0.0, 0.0], "yaw": 0.0, "mir": false},
	]


func _test_indexing_offset_and_skip() -> void:
	var city: WorldCityLayoutLogic = WorldCityLayoutLogic.build(
		_manifest(), _pieces(), CHUNK, Vector3(-120.0, 0.0, -80.0), PackedStringArray(["landscape"])
	)
	assert_eq(city.piece_count, 2, "la familia omitida no se indexa")
	var in_origin_chunk: Array = city.pieces_in_chunk(Vector2i(0, 0))
	assert_eq(in_origin_chunk.size(), 2, "banco y calzada caen en el chunk (0,0) tras el desplazamiento")
	var bank: Dictionary = in_origin_chunk[0] as Dictionary
	assert_eq(bank["pos"] as Vector3, Vector3(10.0, 0.0, 10.0), "posición de mundo = layout + desplazamiento")
	var road: Dictionary = in_origin_chunk[1] as Dictionary
	assert_near(float(road["yaw"]), PI * 0.5, 0.0001, "yaw guardado en radianes")
	assert_true(bool(road["mirror"]), "el flag de espejo se conserva")
	assert_eq(city.pieces_in_chunk(Vector2i(5, 5)).size(), 0, "chunk lejano sin piezas")


func _test_collision_modes() -> void:
	assert_eq(WorldCityLayoutLogic.collision_mode(&"buildings", "bank"), WorldCityLayoutLogic.COLLISION_SOLID, "edificio sólido")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"houses", "house_01"), WorldCityLayoutLogic.COLLISION_SOLID, "casa sólida")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"vehicles", "car_a"), WorldCityLayoutLogic.COLLISION_CLIMBABLE, "vehículo saltable")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"props", "barrel_b001"), WorldCityLayoutLogic.COLLISION_CLIMBABLE, "barril saltable")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"props", "streetsigns"), WorldCityLayoutLogic.COLLISION_NONE, "pórtico de carteles sin colisión")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"roads", "road_a_02", 0.1), WorldCityLayoutLogic.COLLISION_NONE, "calzada plana sin colisión")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"roads", "road_c_03", 7.3), WorldCityLayoutLogic.COLLISION_SOLID, "paso a desnivel con colisión caminable")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"roads", "parking_area_c", 2.6), WorldCityLayoutLogic.COLLISION_SOLID, "rampa de estacionamiento con colisión")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"nature", "park_b"), WorldCityLayoutLogic.COLLISION_NONE, "parque sin colisión")


func _test_covers_chunk_and_reserved_neighbors() -> void:
	var city: WorldCityLayoutLogic = WorldCityLayoutLogic.build(_manifest(), _pieces(), CHUNK, Vector3(-120.0, 0.0, -80.0), PackedStringArray(["landscape"]))
	assert_true(city.covers_chunk(Vector2i(0, 0)), "el chunk con piezas pertenece a la ciudad")
	assert_false(city.covers_chunk(Vector2i(10, 10)), "chunk lejano fuera de la ciudad")
	# Banco (30 m de largo) centrado en x=64: pertenece al chunk (1,0) pero invade el (0,0).
	var edge_pieces: Array = [{"v": "bank", "p": [184.0, 0.0, 80.0], "yaw": 0.0, "mir": false}]
	var edge_city: WorldCityLayoutLogic = WorldCityLayoutLogic.build(_manifest(), edge_pieces, CHUNK, Vector3(-120.0, 0.0, -80.0))
	assert_eq(edge_city.pieces_in_chunk(Vector2i(1, 0)).size(), 1, "la pieza se indexa por su centro (chunk 1,0)")
	assert_eq(edge_city.pieces_in_chunk(Vector2i(0, 0)).size(), 0, "y no aparece en el chunk vecino")
	assert_false(edge_city.reserved_footprints(Vector2i(1, 0)).is_empty(), "reserva espacio en su chunk")
	assert_false(edge_city.reserved_footprints(Vector2i(0, 0)).is_empty(), "el chunk vecino ve los círculos de la pieza que cruza el borde")
	assert_true(edge_city.reserved_footprints(Vector2i(4, 4)).is_empty(), "un chunk lejano no reserva nada")


func _test_footprint_circles_follow_yaw() -> void:
	var piece: Dictionary = {"pos": Vector3(100.0, 0.0, 50.0), "yaw": 0.0, "size": Vector3(30.0, 10.0, 10.0)}
	var along_x: Array[Dictionary] = WorldCityLayoutLogic.footprint_circles(piece)
	assert_eq(along_x.size(), 3, "30 m de largo con 10 m de ancho -> 3 círculos")
	for c: Dictionary in along_x:
		assert_near((c["pos"] as Vector3).z, 50.0, 0.001, "yaw 0: círculos alineados en x")
		assert_near(float(c["radius"]), 5.0 + WorldCityLayoutLogic.FOOTPRINT_MARGIN_M, 0.001, "radio = mitad del lado corto + margen")
	piece["yaw"] = PI * 0.5
	var along_z: Array[Dictionary] = WorldCityLayoutLogic.footprint_circles(piece)
	for c: Dictionary in along_z:
		assert_near((c["pos"] as Vector3).x, 100.0, 0.001, "yaw 90: círculos alineados en z")
	var zs: Array[float] = []
	for c: Dictionary in along_z:
		zs.append((c["pos"] as Vector3).z)
	assert_true(zs.max() - zs.min() > 15.0, "los círculos cubren el largo del edificio")


func _test_layout_respects_reserved_and_skips_obstacles() -> void:
	var coord := Vector2i(3, 3)
	var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, CHUNK)
	var seed_value: int = WorldChunkGridLogic.compute_chunk_seed(1337, coord)
	var base: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(coord, origin, CHUNK, WorldRegionLogic.ZONE_SUBURB, 3, seed_value)
	assert_true((base["obstacles"] as Array).size() > 0, "sin ciudad el suburbio genera obstáculos")
	var skipped: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		coord, origin, CHUNK, WorldRegionLogic.ZONE_SUBURB, 3, seed_value,
		Vector3.ZERO, 0.0, Vector3.ZERO, 0.0, [], true
	)
	assert_eq((skipped["obstacles"] as Array).size(), 0, "en chunks de ciudad no hay obstáculos aleatorios")
	var blanket: Array[Dictionary] = [{"pos": origin + Vector3(CHUNK * 0.5, 0.0, CHUNK * 0.5), "radius": 200.0}]
	var blocked: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		coord, origin, CHUNK, WorldRegionLogic.ZONE_SUBURB, 3, seed_value,
		Vector3.ZERO, 0.0, Vector3.ZERO, 0.0, blanket, true
	)
	assert_eq((blocked["loot_spots"] as Array).size(), 0, "las zonas reservadas impiden colocar botín")
	var again: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(coord, origin, CHUNK, WorldRegionLogic.ZONE_SUBURB, 3, seed_value)
	assert_eq((again["obstacles"] as Array).size(), (base["obstacles"] as Array).size(), "sin reservas el resultado sigue siendo determinista")


func _test_real_city_data_and_spawn_clear() -> void:
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	assert_true(data != null, "data/world_city.tres carga como WorldCityData")
	if data == null:
		return
	assert_true(data.palette != null, "la ciudad tiene paleta asignada")
	var cfg: WorldStreamConfigData = load("res://data/world_stream_config.tres") as WorldStreamConfigData
	assert_true(cfg != null and cfg.city == data, "la config de streaming apunta a la ciudad")
	var city: WorldCityLayoutLogic = WorldCityLayoutLogic.load_from_data(data, CHUNK)
	assert_true(city != null, "el layout real se carga desde disco")
	if city == null:
		return
	assert_true(city.piece_count > 2500, "el layout real trae miles de piezas (%d)" % city.piece_count)
	assert_true(city.covers_chunk(Vector2i(0, 0)), "el chunk de aparición pertenece a la ciudad")
	var spawn_blocked: bool = false
	for circle: Dictionary in city.reserved_footprints(Vector2i(0, 0)):
		var c: Vector3 = circle["pos"] as Vector3
		if Vector2(c.x, c.z).length() < float(circle["radius"]) + 12.0:
			spawn_blocked = true
	assert_false(spawn_blocked, "el punto de aparición (0,0) queda despejado de edificios")
	var sp: Vector3 = data.player_spawn
	var sp_chunk: Vector2i = WorldChunkGridLogic.world_pos_to_chunk(sp, CHUNK)
	var sp_blocked: bool = false
	for circle2: Dictionary in city.reserved_footprints(sp_chunk):
		var c2: Vector3 = circle2["pos"] as Vector3
		if Vector2(c2.x - sp.x, c2.z - sp.z).length() < float(circle2["radius"]) + 3.0:
			sp_blocked = true
	assert_false(sp_blocked, "la aparición del jugador queda despejada de edificios")
	for coord_x: int in range(-3, 4):
		for coord_z: int in range(-3, 4):
			for piece_var: Variant in city.pieces_in_chunk(Vector2i(coord_x, coord_z)):
				var piece: Dictionary = piece_var as Dictionary
				assert_true(ResourceLoader.exists("%s/%s" % [data.models_dir, String(piece["file"])]), "existe el modelo %s" % String(piece["file"]))


func _test_proxy_ramps_and_carving() -> void:
	var ramp := WorldCityRampData.new()
	ramp.foot = Vector3(8.0, 0.0, 0.0)
	ramp.top = Vector3(2.0, 3.6, 0.0)
	ramp.width = 1.0
	ramp.thickness = 0.3
	assert_true(WorldCityProxyLogic.ramp_slope_deg(ramp) < 45.0, "la rampa queda bajo el ángulo máximo de suelo")
	var box: Dictionary = WorldCityProxyLogic.ramp_box(ramp, false)
	var xf: Transform3D = box["transform"] as Transform3D
	assert_true(xf.basis.y.y > 0.0, "el eje 'arriba' de la rampa apunta hacia arriba")
	# La superficie caminable (cara superior) pasa por foot y top.
	var half_y: float = (box["size"] as Vector3).y * 0.5
	var surf_at_top: Vector3 = xf * Vector3(0.0, half_y, 0.0)
	var mid: Vector3 = (ramp.foot + ramp.top) * 0.5
	assert_true(absf(surf_at_top.y) > 0.0 and surf_at_top.distance_to(mid) < 0.31, "la cara superior pasa por la línea pie-cima")
	var mirrored_box: Dictionary = WorldCityProxyLogic.ramp_box(ramp, true)
	assert_true(((mirrored_box["transform"] as Transform3D).origin.x) < 0.0, "espejar invierte la rampa en X")
	var carve: Array[AABB] = [AABB(Vector3(1, 3, -1), Vector3(2, 2, 2))]
	assert_true(WorldCityProxyLogic.is_carved(Vector3(1.5, 4, 0), Vector3(2.5, 4, 0), Vector3(2, 4, 0.5), carve, false), "triángulo dentro de la caja se recorta")
	assert_true(not WorldCityProxyLogic.is_carved(Vector3(8, 4, 0), Vector3(9, 4, 0), Vector3(8, 5, 0), carve, false), "triángulo fuera se conserva")
	assert_true(WorldCityProxyLogic.is_carved(Vector3(-1.5, 4, 0), Vector3(-2.5, 4, 0), Vector3(-2, 4, 0.5), carve, true), "la caja se espeja con la pieza")


func _test_real_footbridge_proxy() -> void:
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	var proxy: WorldCityPieceProxyData = WorldCityProxyLogic.find_proxy(data.piece_proxies, &"streetsigns_v3")
	assert_true(proxy != null, "la pasarela tiene proxy de colisión")
	if proxy == null:
		return
	assert_eq(proxy.ramps.size(), 4, "pasarela: 2 rampas + 2 remates")
	for ramp: WorldCityRampData in proxy.ramps:
		assert_true(WorldCityProxyLogic.ramp_slope_deg(ramp) < 45.0, "rampa de la pasarela transitable")
	var logic: WorldCityLayoutLogic = WorldCityLayoutLogic.load_from_data(data, CHUNK)
	assert_true(logic != null and logic.proxy_ids.has(&"streetsigns_v3"), "el índice marca la pasarela como sólida")


func _test_collision_simplification() -> void:
	var tri_big: PackedVector3Array = PackedVector3Array([Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, 4)])
	var tri_small: PackedVector3Array = PackedVector3Array([Vector3(0, 0, 0), Vector3(0.1, 0, 0), Vector3(0, 0, 0.1)])
	var kept: PackedVector3Array = WorldMeshCollisionBuilder.drop_small_faces(tri_big + tri_small, 0.2)
	assert_eq(kept.size(), 3, "se descartan los triángulos pequeños y se conserva el grande")
	assert_eq(WorldMeshCollisionBuilder.drop_small_faces(tri_big + tri_small, 0.0).size(), 6, "umbral 0 no descarta nada")
	var mirrored: PackedVector3Array = WorldMeshCollisionBuilder.mirror_faces(tri_big)
	assert_eq(mirrored[0].x, -0.0, "espejar niega X")
	assert_eq(mirrored[1], tri_big[2] * Vector3(-1, 1, 1), "espejar invierte el orden de los vértices")
	assert_eq(
		WorldCityLayoutLogic.baked_collision_path("res://x/collision/", "buildings/bank.glb"),
		"res://x/collision/bank.res",
		"ruta de colisión horneada por nombre de modelo"
	)
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	assert_true(ResourceLoader.exists(WorldCityLayoutLogic.baked_collision_path(data.collision_dir, "buildings/bank.glb")), "el banco tiene colisión horneada")


func _test_tree_trunks() -> void:
	assert_eq(WorldCityLayoutLogic.collision_mode(&"nature", "tree", 7.0), WorldCityLayoutLogic.COLLISION_TRUNK, "los árboles solo colisionan por el tronco")
	assert_eq(WorldCityLayoutLogic.collision_mode(&"nature", "park_a", 3.9), WorldCityLayoutLogic.COLLISION_NONE, "parques y plantas siguen sin colisión")
	var manifest: Array = [
		{"id": "tree_x", "family": "tree", "category": "nature", "file": "nature/tree_x.glb", "size": [4.0, 7.0, 4.0]},
	]
	var pieces: Array = [{"v": "tree_x", "p": [10.0, 0.0, 10.0], "yaw": 0.0, "mir": false}]
	var city: WorldCityLayoutLogic = WorldCityLayoutLogic.build(manifest, pieces, CHUNK)
	assert_eq(city.reserved_footprints(Vector2i(0, 0)).size(), 0, "los troncos no reservan círculos (botín y supervivientes pueden estar bajo la copa)")
	var good: Node3D = (load("res://assets/models/city/nature/tree_v2.glb") as PackedScene).instantiate() as Node3D
	var trunk: Dictionary = WorldMeshCollisionBuilder.find_trunk(good)
	good.free()
	assert_false(trunk.is_empty(), "tree_v2 tiene tronco")
	if not trunk.is_empty():
		var r: float = float(trunk["radius"])
		assert_true(r >= 0.2 and r <= 0.8, "radio de tronco razonable (%.2f)" % r)
	var bush: Node3D = (load("res://assets/models/city/nature/tree_v146.glb") as PackedScene).instantiate() as Node3D
	var bush_trunk: Dictionary = WorldMeshCollisionBuilder.find_trunk(bush)
	bush.free()
	assert_true(bush_trunk.is_empty(), "un seto ancho (tree_v146) no cuenta como tronco")


func _box_faces(size: Vector3, center: Vector3) -> PackedVector3Array:
	var mesh := BoxMesh.new()
	mesh.size = size
	var out := PackedVector3Array()
	for v: Vector3 in mesh.get_faces():
		out.append(v + center)
	return out


func _test_block_links_from_collision() -> void:
	# "Coche": cuerpo de 0,9 m y techo hasta 1,5 m en el centro
	var faces: PackedVector3Array = _box_faces(Vector3(2.0, 0.9, 4.4), Vector3(0.0, 0.45, 0.0))
	faces.append_array(_box_faces(Vector3(1.8, 0.6, 2.0), Vector3(0.0, 1.2, 0.0)))
	var links: Array[TraversalLink] = WorldCityBlockLogic.local_links(faces)
	var sides: Dictionary = {}
	var heights: Dictionary = {}
	for l: TraversalLink in links:
		assert_true(l.survivors_only, "city block links are for survivors only (mutants vault them with their sensor)")
		if l.kind == TraversalLink.Kind.MANTLE:
			var out := Vector3(l.from_pos.x, 0.0, l.from_pos.z)
			sides[Vector2i(signi(roundi(out.x)), 0) if absf(out.x) > 1.2 else Vector2i(0, signi(roundi(out.z)))] = true
			heights[snappedf(l.to_pos.y, 0.1)] = true
	assert_eq(sides.size(), 4, "a car can be climbed from its 4 sides")
	assert_true(heights.has(1.5) and heights.has(0.9), "landing on the real surface: roof in the middle, hood at the ends")
	var world: Array[TraversalLink] = WorldCityBlockLogic.to_world(links, Vector3(10.0, 0.0, 5.0), PI * 0.5)
	assert_eq(world.size(), links.size(), "world copies")
	assert_true(world[0].from_pos.distance_to(Vector3(10.0, 0.0, 5.0) + links[0].from_pos.rotated(Vector3.UP, PI * 0.5)) < 0.001, "moved and turned with the piece")
	assert_true(WorldCityBlockLogic.local_links(_box_faces(Vector3(2.0, 0.3, 2.0), Vector3(0.0, 0.15, 0.0))).is_empty(), "a low slab gets no links")
	# Coche real del pack (colisión horneada)
	var city: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	var car := (load("%s/vehicles/car_j.glb" % city.models_dir) as PackedScene).instantiate() as Node3D
	if car != null:
		var car_faces: PackedVector3Array = WorldMeshCollisionBuilder.collect_faces(car, false)
		car.free()
		assert_true(WorldMeshCollisionBuilder.hull_shape(car_faces, Vector3.ONE) is ConvexPolygonShape3D, "climbable pieces collide as a closed hull (standable roof)")
		var real: Array[TraversalLink] = WorldCityBlockLogic.local_links(car_faces)
		assert_true(real.size() >= 8, "the real car_j gets climb/drop links (%d)" % real.size())
		for l: TraversalLink in real:
			var top: float = l.to_pos.y if l.kind == TraversalLink.Kind.MANTLE else l.from_pos.y
			assert_true(top > 0.45 and top < 1.7, "car_j top between hood and roof (%.2f)" % top)
