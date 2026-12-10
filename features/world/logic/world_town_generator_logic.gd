class_name WorldTownGeneratorLogic
extends RefCounted

## Generador determinista de pueblos por semilla para las zonas urbanas fuera de la ciudad fija.
## Cada chunk tiene dos calles que lo cruzan por el centro (una en X y otra en Z) y cuatro parcelas, una por
## cuadrante. Que una línea de calle exista depende solo de (semilla, fila/columna), así que las calles son
## continuas entre chunks. Lógica pura: devuelve datos en el mismo formato que las piezas de la ciudad fija.

const KIND_RESIDENTIAL: StringName = &"residential"
const KIND_COMMERCIAL: StringName = &"commercial"
const KIND_INDUSTRIAL: StringName = &"industrial"
const KIND_PARK: StringName = &"park"
const KIND_YARD: StringName = &"yard"
const LOT_FIT_ATTEMPTS: int = 8
const TREE_MARGIN_M: float = 2.5
const AXIS_X: StringName = &"x"
const AXIS_Z: StringName = &"z"


## Índice id -> entrada del manifest (`{id, family, category, file, size}`).
static func build_catalog(manifest: Array) -> Dictionary:
	var catalog: Dictionary = {}
	for entry_var: Variant in manifest:
		var entry: Dictionary = entry_var as Dictionary
		catalog[StringName(String(entry["id"]))] = entry
	return catalog


## Mezcla determinista de enteros (estable entre plataformas).
static func mix(a: int, b: int) -> int:
	var h: int = (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return h & 0x7fffffff


## ¿Existe la calle en X de la fila `row` (coordenada Z de chunk)? Igual para toda la fila.
static func has_street_x(world_seed: int, row: int, data: WorldTownData) -> bool:
	return _line_roll(world_seed, 1, row) < data.street_chance


## ¿Existe la calle en Z de la columna `col` (coordenada X de chunk)?
static func has_street_z(world_seed: int, col: int, data: WorldTownData) -> bool:
	return _line_roll(world_seed, 2, col) < data.street_chance


static func _line_roll(world_seed: int, axis: int, index: int) -> float:
	return float(mix(mix(world_seed, axis), index) % 10000) / 10000.0


## Genera calles, piezas y círculos reservados del chunk. Vacío si la zona no es urbana o no hay datos.
static func generate_chunk(
	coord: Vector2i,
	origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	world_seed: int,
	data: WorldTownData,
	catalog: Dictionary
) -> Dictionary:
	var result: Dictionary = {"pieces": [], "streets": [], "footprints": []}
	if data == null or not data.enabled or catalog.is_empty():
		return result
	var weights: Dictionary
	if zone_id == WorldRegionLogic.ZONE_SUBURB:
		weights = data.suburb_weights
	elif zone_id == WorldRegionLogic.ZONE_INDUSTRIAL:
		weights = data.industrial_weights
	elif zone_id == WorldRegionLogic.ZONE_WILDERNESS:
		weights = data.wilderness_weights
	else:
		return result
	var urban: bool = zone_id != WorldRegionLogic.ZONE_WILDERNESS
	var street_x: bool = urban and has_street_x(world_seed, coord.y, data)
	var street_z: bool = urban and has_street_z(world_seed, coord.x, data)
	var half: float = chunk_size_m * 0.5
	var road_w: float = data.road_width_m
	if street_x:
		(result["streets"] as Array).append({
			"axis": AXIS_X, "width": road_w,
			"a": origin + Vector3(0.0, 0.0, half), "b": origin + Vector3(chunk_size_m, 0.0, half),
		})
	if street_z:
		(result["streets"] as Array).append({
			"axis": AXIS_Z, "width": road_w,
			"a": origin + Vector3(half, 0.0, 0.0), "b": origin + Vector3(half, 0.0, chunk_size_m),
		})
	var quad: float = (chunk_size_m - road_w) * 0.5
	for qx: int in 2:
		for qz: int in 2:
			var rng := RandomNumberGenerator.new()
			rng.seed = mix(mix(world_seed, coord.x * 7919 + coord.y * 104729), qx * 2 + qz + 11)
			var x0: float = 0.0 if qx == 0 else half + road_w * 0.5
			var z0: float = 0.0 if qz == 0 else half + road_w * 0.5
			var kind: StringName = _pick_kind(weights, rng)
			var face: StringName = _face_axis(street_x, street_z)
			var lot_rect: Rect2 = Rect2()
			if kind != KIND_PARK:
				var pool: PackedStringArray = _pool(data, kind)
				var piece: Dictionary = _place_lot(pool, catalog, rng, qx, qz, x0, z0, quad, face, origin)
				if not piece.is_empty():
					(result["pieces"] as Array).append(piece)
					(result["footprints"] as Array).append_array(WorldCityLayoutLogic.footprint_circles(piece))
					lot_rect = _piece_rect(piece)
			var tree_count: int = rng.randi_range(5, 8) if kind == KIND_PARK else rng.randi_range(0, 2)
			_scatter(result["pieces"] as Array, _pool(data, &"trees"), catalog, rng, tree_count, Rect2(origin.x + x0, origin.z + z0, quad, quad), lot_rect, TREE_MARGIN_M, origin.y)
			if kind == KIND_YARD:
				_scatter(result["pieces"] as Array, _pool(data, &"props"), catalog, rng, rng.randi_range(2, 4), Rect2(origin.x + x0, origin.z + z0, quad, quad), lot_rect, 1.5, origin.y)
	_place_cars(result, data, catalog, origin, chunk_size_m, street_x, street_z, coord, world_seed)
	return result


static func _pool(data: WorldTownData, kind: StringName) -> PackedStringArray:
	var raw: Variant = data.pools.get(kind, PackedStringArray())
	return raw as PackedStringArray if raw is PackedStringArray else PackedStringArray()


static func _pick_kind(weights: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	for k: Variant in weights:
		total += float(weights[k])
	if total <= 0.0:
		return KIND_YARD
	var roll: float = rng.randf() * total
	for k: Variant in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return StringName(k)
	return KIND_YARD


## Eje hacia el que miran las parcelas: la calle en X si existe, si no la calle en Z, si no el eje Z.
static func _face_axis(street_x: bool, street_z: bool) -> StringName:
	if street_x or not street_z:
		return AXIS_Z
	return AXIS_X


## Elige una pieza que quepa en el cuadrante y la ancla al borde de la calle, con el frente (+Z local) hacia ella.
static func _place_lot(
	pool: PackedStringArray, catalog: Dictionary, rng: RandomNumberGenerator,
	qx: int, qz: int, x0: float, z0: float, quad: float, face: StringName, origin: Vector3
) -> Dictionary:
	if pool.is_empty():
		return {}
	var yaw: float
	if face == AXIS_Z:
		yaw = 0.0 if qz == 0 else PI
	else:
		yaw = PI * 0.5 if qx == 0 else -PI * 0.5
	var swapped: bool = face == AXIS_X
	for _attempt: int in LOT_FIT_ATTEMPTS:
		var id: StringName = StringName(pool[rng.randi() % pool.size()])
		var entry: Dictionary = catalog.get(id, {}) as Dictionary
		if entry.is_empty():
			continue
		var s: Array = entry["size"] as Array
		var ex: float = float(s[2]) if swapped else float(s[0])
		var ez: float = float(s[0]) if swapped else float(s[2])
		if ex > quad or ez > quad:
			continue
		var cx: float = x0 + quad * 0.5
		var cz: float = z0 + quad * 0.5
		if face == AXIS_Z:
			cz = z0 + quad - ez * 0.5 if qz == 0 else z0 + ez * 0.5
		else:
			cx = x0 + quad - ex * 0.5 if qx == 0 else x0 + ex * 0.5
		return _make_piece(entry, Vector3(origin.x + cx, origin.y, origin.z + cz), yaw, rng.randf() < 0.5)
	return {}


static func _make_piece(entry: Dictionary, pos: Vector3, yaw: float, mirror: bool) -> Dictionary:
	var s: Array = entry["size"] as Array
	return {
		"id": StringName(String(entry["id"])),
		"file": String(entry["file"]),
		"category": StringName(String(entry["category"])),
		"pos": pos,
		"yaw": yaw,
		"mirror": mirror,
		"size": Vector3(float(s[0]), float(s[1]), float(s[2])),
		"collision": WorldCityLayoutLogic.collision_mode(
			StringName(String(entry["category"])), String(entry["family"]), float(s[1])
		),
	}


## Rectángulo XZ que ocupa una pieza ya girada (los giros son múltiplos de 90°).
static func _piece_rect(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"] as Vector3
	var pos: Vector3 = piece["pos"] as Vector3
	var quarter: bool = absf(sin(float(piece["yaw"]))) > 0.5
	var ex: float = size.z if quarter else size.x
	var ez: float = size.x if quarter else size.z
	return Rect2(pos.x - ex * 0.5, pos.z - ez * 0.5, ex, ez)


## Reparte piezas pequeñas (árboles, props) dentro del cuadrante sin pisar la parcela.
static func _scatter(
	out: Array, pool: PackedStringArray, catalog: Dictionary, rng: RandomNumberGenerator,
	count: int, area: Rect2, avoid: Rect2, inset: float, ground_y: float
) -> void:
	if pool.is_empty() or count <= 0:
		return
	var inner: Rect2 = area.grow(-inset)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var avoid_grown: Rect2 = avoid.grow(1.0) if avoid.size != Vector2.ZERO else avoid
	for _i: int in count:
		for _try: int in 6:
			var p := Vector2(inner.position.x + rng.randf() * inner.size.x, inner.position.y + rng.randf() * inner.size.y)
			if avoid_grown.size != Vector2.ZERO and avoid_grown.has_point(p):
				continue
			var entry: Dictionary = catalog.get(StringName(pool[rng.randi() % pool.size()]), {}) as Dictionary
			if entry.is_empty():
				break
			out.append(_make_piece(entry, Vector3(p.x, ground_y, p.y), rng.randf() * TAU, false))
			break


## Autos sueltos sobre las calles (carril desplazado de la línea central, lejos del cruce).
static func _place_cars(
	result: Dictionary, data: WorldTownData, catalog: Dictionary, origin: Vector3,
	chunk_size_m: float, street_x: bool, street_z: bool, coord: Vector2i, world_seed: int
) -> void:
	var pool: PackedStringArray = _pool(data, &"cars")
	if pool.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = mix(mix(world_seed, coord.x * 31 + coord.y * 17), 997)
	var half: float = chunk_size_m * 0.5
	var lane: float = data.road_width_m * 0.25
	for axis: StringName in [AXIS_X, AXIS_Z]:
		if (axis == AXIS_X and not street_x) or (axis == AXIS_Z and not street_z):
			continue
		if rng.randf() > 0.6:
			continue
		var along: float = (rng.randf() - 0.5) * (chunk_size_m - 24.0)
		along += 12.0 if along >= 0.0 else -12.0
		var side: float = lane if rng.randf() < 0.5 else -lane
		var entry: Dictionary = catalog.get(StringName(pool[rng.randi() % pool.size()]), {}) as Dictionary
		if entry.is_empty():
			continue
		var pos: Vector3
		var yaw: float
		if axis == AXIS_X:
			pos = origin + Vector3(half + along, 0.0, half + side)
			yaw = 0.0 if side > 0.0 else PI
		else:
			pos = origin + Vector3(half + side, 0.0, half + along)
			yaw = -PI * 0.5 if side > 0.0 else PI * 0.5
		(result["pieces"] as Array).append(_make_piece(entry, pos, yaw, false))
