class_name WorldChunkContentLogic
extends RefCounted

## Qué hay en cada chunk: piezas (zonas fijas y manzanas generadas), calles, obstáculos, cajas, encuentros,
## suelo y zonas ocupadas. Lógica pura y determinista que depende solo de (configuración, semilla, chunk):
## no mira la base ni el punto de aparición, así el mundo es el mismo al volver o al cargar la partida. Quien
## construye la escena descarta después lo que cae dentro de la base o del despeje inicial.
## El generador (`config.generation`) reparte el mundo en distritos con tema (`WorldDistrictLogic`), traza las
## calles (`WorldRoadNetworkLogic`) y rellena las manzanas (`WorldBlockLayoutLogic`). Una manzana está centrada en
## una esquina de chunk: el chunk recalcula las cuatro que lo tocan y se queda con las piezas cuyo centro cae en él.

const GROUND_ASPHALT: StringName = &"asphalt"
const GROUND_DIRT: StringName = &"dirt"
const GROUND_GRASS: StringName = &"grass"
## Radio de la zona ocupada por el tronco de un árbol (mutados) y radio libre alrededor para cajas y obstáculos.
const TRUNK_BLOCKER_RADIUS_M: float = 0.6
const TRUNK_AVOID_RADIUS_M: float = 1.2
## La huella de un obstáculo lleva 1.4 m de holgura para separar piezas; la zona ocupada usa menos.
const OBSTACLE_BLOCKER_SHRINK_M: float = 1.0
## Suelo de una zona fija y del mundo sin generador.
const DEFAULT_GROUND_COLOR: Color = Color(0.56, 0.57, 0.55)
const DIRT_GROUND_COLOR: Color = Color(0.40, 0.37, 0.27)

## Layouts de zonas fijas y catálogos del pack leídos una vez por proceso (son de solo lectura).
static var _layout_cache: Dictionary = {}
static var _catalog_cache: Dictionary = {}

var config: WorldStreamConfigData
## Ciudad principal (la que construye `WorldCityBuilder`) y todas las zonas fijas (ciudad + extra).
var city_layout: WorldCityLayoutLogic
var fixed_layouts: Array[WorldCityLayoutLogic] = []
var districts: WorldDistrictLogic
var roads: WorldRoadNetworkLogic
var blocks: WorldBlockLayoutLogic
var catalog: Dictionary = {}
var _loaded: bool = false


func _init(p_config: WorldStreamConfigData = null) -> void:
	config = p_config if p_config != null else WorldStreamConfigData.new()


## Lee (una vez) los layouts de las zonas fijas, el catálogo del pack y arma el generador.
func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var size_m: float = maxf(8.0, config.chunk_size_m)
	city_layout = cached_city_layout(config.city, size_m) if config.city != null and config.city.enabled else null
	for zone: WorldCityData in WorldDistrictLogic.fixed_zone_datas(config):
		var layout: WorldCityLayoutLogic = cached_city_layout(zone, size_m)
		if layout != null:
			fixed_layouts.append(layout)
	districts = WorldDistrictLogic.for_config(config)
	if districts != null:
		catalog = cached_catalog(config.generation.manifest_path)
		roads = WorldRoadNetworkLogic.new(districts)
		blocks = WorldBlockLayoutLogic.new(roads, catalog)


static func cached_city_layout(data: WorldCityData, chunk_size_m: float) -> WorldCityLayoutLogic:
	if data == null:
		return null
	var id: String = data.resource_path if data.resource_path != "" else str(data.get_instance_id())
	var key: String = "%s|%.3f" % [id, chunk_size_m]
	if not _layout_cache.has(key):
		_layout_cache[key] = WorldCityLayoutLogic.load_from_data(data, chunk_size_m)
	return _layout_cache[key] as WorldCityLayoutLogic


static func cached_catalog(manifest_path: String) -> Dictionary:
	if not _catalog_cache.has(manifest_path):
		var catalog_out: Dictionary = {}
		if FileAccess.file_exists(manifest_path):
			var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
			if manifest is Array:
				catalog_out = WorldBlockLayoutLogic.build_catalog(manifest as Array)
		_catalog_cache[manifest_path] = catalog_out
	return _catalog_cache[manifest_path] as Dictionary


func build(coord: Vector2i) -> Dictionary:
	ensure_loaded()
	var info: Dictionary = WorldRegionLogic.evaluate_chunk(coord, config)
	var zone_id: StringName = info["terrain_zone_id"] as StringName
	var zone_class: StringName = info["zone_class"] as StringName
	var danger_tier: int = int(info["danger_tier"])
	var chunk_seed: int = int(info["chunk_seed"])
	var origin: Vector3 = info["origin"] as Vector3
	var size_m: float = float(info["chunk_size_m"])
	var chunk_rect := Rect2(origin.x, origin.z, size_m, size_m)

	var pieces: Array = []
	var reserved: Array[Dictionary] = []
	var trunks: Array[Dictionary] = []
	var in_city: bool = false
	for layout: WorldCityLayoutLogic in fixed_layouts:
		if layout.covers_chunk(coord):
			in_city = true
			pieces.append_array(layout.pieces_in_chunk(coord))
			reserved.append_array(layout.reserved_footprints(coord))
	for p_var: Variant in pieces:
		var fixed_piece: Dictionary = p_var as Dictionary
		if StringName(fixed_piece["collision"]) == WorldCityLayoutLogic.COLLISION_TRUNK:
			trunks.append({"pos": fixed_piece["pos"], "radius": TRUNK_BLOCKER_RADIUS_M})

	var roads_out: Array[Dictionary] = []
	var generated: int = 0
	if blocks != null:
		for bi: int in [coord.x - 1, coord.x]:
			for bj: int in [coord.y - 1, coord.y]:
				for p_var: Variant in blocks.pieces(bi, bj):
					var piece: Dictionary = p_var as Dictionary
					var pos: Vector3 = piece["pos"] as Vector3
					if _owns(chunk_rect, pos):
						pieces.append(piece)
						generated += 1
					_add_footprints(piece, chunk_rect, reserved, trunks)
		roads_out = roads.draw_rects(coord, chunk_rect)

	var avoid: Array[Dictionary] = reserved.duplicate()
	for t: Dictionary in trunks:
		avoid.append({"pos": t["pos"], "radius": TRUNK_AVOID_RADIUS_M})
	avoid.append_array(road_circles(roads_out))
	# Un chunk entero de zona fija no lleva obstáculos sueltos (la ciudad ya está diseñada).
	var skip_obstacles: bool = in_city and generated == 0
	var layout_out: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		coord, origin, size_m, zone_class, danger_tier, chunk_seed,
		Vector3.ZERO, 0.0, Vector3.ZERO, 0.0, avoid, skip_obstacles,
		float(info["obstacle_mult"]), float(info["loot_mult"]), float(info["survivor_mult"])
	)
	var ground: Dictionary = _ground(info, in_city, origin, size_m)
	return {
		"coord": coord,
		"origin": origin,
		"chunk_size_m": size_m,
		"zone_id": zone_id,
		"zone_class": zone_class,
		"danger_tier": danger_tier,
		"chunk_seed": chunk_seed,
		"in_city": in_city,
		"population_mult": float(info["population_mult"]),
		"ground": ground["kind"],
		"ground_color": ground["color"],
		"ground_tiles": _ground_tiles(coord, chunk_rect, ground),
		"pieces": pieces,
		"roads": roads_out,
		"reserved": reserved,
		"obstacles": layout_out["obstacles"],
		"loot_spots": layout_out["loot_spots"],
		"survivor_spots": layout_out["survivor_spots"],
		"blockers": _blockers(chunk_rect, reserved, trunks, layout_out["obstacles"] as Array),
	}


## El chunk es dueño de las piezas cuyo centro cae en él (borde inferior incluido, superior excluido).
static func _owns(chunk_rect: Rect2, pos: Vector3) -> bool:
	return pos.x >= chunk_rect.position.x and pos.x < chunk_rect.end.x \
		and pos.z >= chunk_rect.position.y and pos.z < chunk_rect.end.y


## Huellas de una pieza generada que tocan el chunk: sólidas y escalables por círculos, árboles por tronco.
static func _add_footprints(piece: Dictionary, chunk_rect: Rect2, reserved: Array[Dictionary], trunks: Array[Dictionary]) -> void:
	var mode: StringName = StringName(piece["collision"])
	if mode == WorldCityLayoutLogic.COLLISION_NONE:
		return
	if mode == WorldCityLayoutLogic.COLLISION_TRUNK:
		var tp: Vector3 = piece["pos"] as Vector3
		if chunk_rect.grow(TRUNK_AVOID_RADIUS_M).has_point(Vector2(tp.x, tp.z)):
			trunks.append({"pos": tp, "radius": TRUNK_BLOCKER_RADIUS_M})
		return
	for circle: Dictionary in WorldCityLayoutLogic.footprint_circles(piece):
		var c: Vector3 = circle["pos"] as Vector3
		if chunk_rect.grow(float(circle["radius"])).has_point(Vector2(c.x, c.z)):
			reserved.append(circle)


func _ground(info: Dictionary, in_city: bool, origin: Vector3, size_m: float) -> Dictionary:
	if districts != null:
		var center := Vector2(origin.x + size_m * 0.5, origin.z + size_m * 0.5)
		if in_city and districts.is_in_fixed_zone(center.x, center.y):
			return {"kind": GROUND_ASPHALT, "color": DEFAULT_GROUND_COLOR}
		var theme: WorldDistrictThemeData = districts.theme_at(center.x, center.y)
		if theme != null:
			return {"kind": StringName(theme.ground), "color": theme.ground_color}
	var zone_class: StringName = info["zone_class"] as StringName
	if in_city or zone_class != WorldRegionLogic.ZONE_WILDERNESS:
		return {"kind": GROUND_ASPHALT, "color": DEFAULT_GROUND_COLOR}
	return {"kind": GROUND_DIRT, "color": DIRT_GROUND_COLOR}


## Suelo en cuatro cuadrantes, uno por manzana que toca el chunk (la manzana (cx-1, cz-1) cubre el cuadrante
## noroeste...), así el color del suelo sigue al tema de cada manzana y no salta a mitad de una. Cuadrante dentro
## de una zona fija o sin generador: el suelo del chunk.
func _ground_tiles(coord: Vector2i, chunk_rect: Rect2, chunk_ground: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var half: Vector2 = chunk_rect.size * 0.5
	for qx: int in 2:
		for qz: int in 2:
			var r := Rect2(chunk_rect.position + Vector2(float(qx) * half.x, float(qz) * half.y), half)
			var kind: StringName = chunk_ground["kind"] as StringName
			var color: Color = chunk_ground["color"] as Color
			if blocks != null:
				var c: Vector2 = r.get_center()
				if districts.is_in_fixed_zone(c.x, c.y):
					kind = GROUND_ASPHALT
					color = DEFAULT_GROUND_COLOR
				else:
					var theme: WorldDistrictThemeData = blocks.block_info(coord.x - 1 + qx, coord.y - 1 + qz)["theme"] as WorldDistrictThemeData
					if theme != null:
						kind = StringName(theme.ground)
						color = theme.ground_color
			out.append({"rect": r, "kind": kind, "color": color})
	return out


## Zonas ocupadas que tocan el chunk, como (centro_x, centro_z, radio): piezas con colisión, troncos y obstáculos.
static func _blockers(chunk_rect: Rect2, reserved: Array[Dictionary], trunks: Array[Dictionary], obstacles: Array) -> PackedVector3Array:
	var circles: Array[Dictionary] = reserved.duplicate()
	circles.append_array(trunks)
	for obs_var: Variant in obstacles:
		var obs: Dictionary = obs_var as Dictionary
		circles.append({"pos": obs["pos"], "radius": maxf(0.5, float(obs["footprint_r"]) - OBSTACLE_BLOCKER_SHRINK_M)})
	var out := PackedVector3Array()
	for c: Dictionary in circles:
		var p: Vector3 = c["pos"] as Vector3
		var r: float = float(c["radius"])
		if chunk_rect.grow(r).has_point(Vector2(p.x, p.z)):
			out.append(Vector3(p.x, p.z, r))
	return out


## Círculos que cubren la calzada (asfalto o tierra) de los rects de calle, para que el relleno al azar no caiga
## encima. Las aceras y líneas quedan dentro de la calzada o pegadas a ella.
static func road_circles(road_rects: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in road_rects:
		var kind: StringName = item["kind"] as StringName
		if kind == WorldRoadNetworkLogic.KIND_LINE:
			continue
		var r: Rect2 = item["rect"] as Rect2
		var along_x: bool = r.size.x >= r.size.y
		var radius: float = (r.size.y if along_x else r.size.x) * 0.5
		if radius < 0.3:
			continue
		var length: float = r.size.x if along_x else r.size.y
		var count: int = maxi(1, int(ceilf(length / radius)))
		var c: Vector2 = r.get_center()
		for i: int in count + 1:
			var t: float = float(i) / float(count) - 0.5
			var p: Vector2 = c + (Vector2(t * length, 0.0) if along_x else Vector2(0.0, t * length))
			out.append({"pos": Vector3(p.x, 0.0, p.y), "radius": radius})
	return out
