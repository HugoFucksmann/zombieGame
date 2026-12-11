class_name WorldDistrictLogic
extends RefCounted

## Capa macro del generador: urbanidad continua y distritos con tema.
## - Urbanidad (0 campo, 1 ciudad): alta junto a las zonas fijas y en pueblos sueltos sorteados por celda,
##   con ruido de baja frecuencia que rompe los anillos. Es continua, así los temas vecinos casan entre sí.
## - Distritos: regiones de Voronoi (una semilla desplazada por celda de N×N chunks). Cada distrito toma un tema
##   según la urbanidad en su semilla; la densidad dentro del tema sigue la urbanidad local.
## Determinista por (semilla, datos, zonas fijas). Lógica pura.

const FIXED_REGION_ID: StringName = &"fixed"

var data: WorldGenerationData
var world_seed: int = 0
var chunk_size_m: float = 64.0
## Rects XZ de las zonas fijas (ya con su margen libre).
var fixed_rects: Array[Rect2] = []

var _noise: FastNoiseLite
var _district_cache: Dictionary = {} # Vector2i (celda) -> WorldDistrictThemeData
var _town_cache: Dictionary = {} # Vector2i (celda) -> Vector3 (x, z, pico) o Vector3.ZERO

## Instancias compartidas por (datos, semilla, zonas): la región y el contenido usan la misma.
static var _shared: Dictionary = {}


func _init(p_data: WorldGenerationData = null, p_seed: int = 0, p_chunk_size_m: float = 64.0, p_fixed_rects: Array[Rect2] = []) -> void:
	data = p_data if p_data != null else WorldGenerationData.new()
	world_seed = p_seed
	chunk_size_m = maxf(8.0, p_chunk_size_m)
	fixed_rects = p_fixed_rects.duplicate()
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = world_seed & 0x7fffffff
	_noise.frequency = data.noise_frequency
	_noise.fractal_octaves = 2


## Instancia de la configuración (zonas fijas leídas de sus layouts). Null si no hay generador.
static func for_config(cfg: WorldStreamConfigData) -> WorldDistrictLogic:
	if cfg == null or cfg.generation == null or not cfg.generation.enabled:
		return null
	var key: String = "%d|%d|%.2f" % [cfg.generation.get_instance_id(), cfg.world_seed, cfg.chunk_size_m]
	if _shared.has(key):
		return _shared[key] as WorldDistrictLogic
	if _shared.size() > 16:
		_shared.clear()
	var rects: Array[Rect2] = []
	for zone: WorldCityData in fixed_zone_datas(cfg):
		var layout: WorldCityLayoutLogic = WorldChunkContentLogic.cached_city_layout(zone, maxf(8.0, cfg.chunk_size_m))
		if layout != null and layout.bounds.get_area() > 0.0:
			rects.append(layout.bounds.grow(cfg.generation.fixed_zone_margin_m))
	var logic := WorldDistrictLogic.new(cfg.generation, cfg.world_seed, cfg.chunk_size_m, rects)
	_shared[key] = logic
	return logic


static func fixed_zone_datas(cfg: WorldStreamConfigData) -> Array[WorldCityData]:
	var out: Array[WorldCityData] = []
	if cfg.city != null and cfg.city.enabled:
		out.append(cfg.city)
	for zone: WorldCityData in cfg.extra_fixed_zones:
		if zone != null and zone.enabled:
			out.append(zone)
	return out


## Hash entero positivo y estable de (semilla, sal, celda).
static func hash2(seed_value: int, salt: int, cell: Vector2i) -> int:
	return WorldChunkGridLogic.compute_chunk_seed(seed_value ^ (salt * 0x9e3779b1), cell)


## Número en [0, 1) a partir de un hash.
static func unit(h: int) -> float:
	return float(h % 1000003) / 1000003.0


func is_in_fixed_zone(x: float, z: float) -> bool:
	for r: Rect2 in fixed_rects:
		if r.has_point(Vector2(x, z)):
			return true
	return false


func rect_hits_fixed_zone(rect: Rect2) -> bool:
	for r: Rect2 in fixed_rects:
		if r.intersects(rect):
			return true
	return false


## Urbanidad en un punto del mundo, en [0, 1].
func urbanity(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var u: float = 0.0
	if fixed_rects.is_empty():
		u = _falloff(p.length(), data.fixed_zone_influence_m) * data.fixed_zone_urbanity
	for r: Rect2 in fixed_rects:
		u = maxf(u, _falloff(_dist_to_rect(p, r), data.fixed_zone_influence_m) * data.fixed_zone_urbanity)
	u = maxf(u, _town_urbanity(p))
	u += _noise.get_noise_2d(x, z) * data.noise_amplitude
	return clampf(u, 0.0, 1.0)


static func _falloff(d: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	var t: float = clampf(1.0 - d / radius, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _dist_to_rect(p: Vector2, r: Rect2) -> float:
	var dx: float = maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dz: float = maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return sqrt(dx * dx + dz * dz)


func _town_urbanity(p: Vector2) -> float:
	var cell_m: float = float(maxi(2, data.town_cell_chunks)) * chunk_size_m
	var base := Vector2i(floori(p.x / cell_m), floori(p.y / cell_m))
	var best: float = 0.0
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var town: Vector3 = _town_in_cell(base + Vector2i(dx, dz), cell_m)
			if town.z <= 0.0:
				continue
			var d: float = p.distance_to(Vector2(town.x, town.y))
			best = maxf(best, _falloff(d, data.town_radius_m) * town.z)
	return best


## Pueblo de la celda como (x, z, pico), o pico 0 si la celda no tiene. Nunca dentro de una zona fija.
func _town_in_cell(cell: Vector2i, cell_m: float) -> Vector3:
	if _town_cache.has(cell):
		return _town_cache[cell] as Vector3
	var out := Vector3.ZERO
	var h: int = hash2(world_seed, 31, cell)
	if unit(h) < data.town_chance:
		var inset: float = minf(data.town_radius_m * 0.5, cell_m * 0.3)
		var x: float = float(cell.x) * cell_m + inset + unit(hash2(world_seed, 32, cell)) * (cell_m - 2.0 * inset)
		var z: float = float(cell.y) * cell_m + inset + unit(hash2(world_seed, 33, cell)) * (cell_m - 2.0 * inset)
		if not is_in_fixed_zone(x, z):
			out = Vector3(x, z, data.town_peak_urbanity * (0.85 + 0.15 * unit(hash2(world_seed, 34, cell))))
	_town_cache[cell] = out
	return out


## Semilla (punto del mundo) del distrito de una celda.
func district_seed_point(cell: Vector2i) -> Vector2:
	var cell_m: float = float(maxi(1, data.district_cell_chunks)) * chunk_size_m
	var j: float = data.district_jitter
	var ox: float = 0.5 + (unit(hash2(world_seed, 11, cell)) - 0.5) * j
	var oz: float = 0.5 + (unit(hash2(world_seed, 12, cell)) - 0.5) * j
	return Vector2((float(cell.x) + ox) * cell_m, (float(cell.y) + oz) * cell_m)


## Celda del distrito al que pertenece un punto (semilla más cercana).
func district_at(x: float, z: float) -> Vector2i:
	var cell_m: float = float(maxi(1, data.district_cell_chunks)) * chunk_size_m
	var base := Vector2i(floori(x / cell_m), floori(z / cell_m))
	var p := Vector2(x, z)
	var best: Vector2i = base
	var best_d: float = INF
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var c: Vector2i = base + Vector2i(dx, dz)
			var d: float = p.distance_squared_to(district_seed_point(c))
			if d < best_d:
				best_d = d
				best = c
	return best


func district_theme(cell: Vector2i) -> WorldDistrictThemeData:
	if _district_cache.has(cell):
		return _district_cache[cell] as WorldDistrictThemeData
	var sp: Vector2 = district_seed_point(cell)
	var theme: WorldDistrictThemeData = pick_theme(urbanity(sp.x, sp.y), unit(hash2(world_seed, 13, cell)))
	_district_cache[cell] = theme
	return theme


## Tema con peso entre los que admiten la urbanidad `u`; si ninguno, el de rango más cercano.
func pick_theme(u: float, roll: float) -> WorldDistrictThemeData:
	var total: float = 0.0
	for t: WorldDistrictThemeData in data.themes:
		if t != null and u >= t.urbanity_min and u <= t.urbanity_max:
			total += maxf(0.0, t.weight)
	if total > 0.0:
		var acc: float = roll * total
		for t: WorldDistrictThemeData in data.themes:
			if t != null and u >= t.urbanity_min and u <= t.urbanity_max:
				acc -= maxf(0.0, t.weight)
				if acc <= 0.0:
					return t
	var nearest: WorldDistrictThemeData = null
	var nearest_d: float = INF
	for t: WorldDistrictThemeData in data.themes:
		if t == null:
			continue
		var d: float = maxf(t.urbanity_min - u, u - t.urbanity_max)
		if d < nearest_d:
			nearest_d = d
			nearest = t
	return nearest


func theme_at(x: float, z: float) -> WorldDistrictThemeData:
	return district_theme(district_at(x, z))


## Densidad del punto dentro del rango de urbanidad de su tema (0 borde ralo, 1 lo más denso).
func density_at(x: float, z: float, theme: WorldDistrictThemeData) -> float:
	if theme == null:
		return 0.5
	var span: float = maxf(0.01, theme.urbanity_max - theme.urbanity_min)
	return clampf((urbanity(x, z) - theme.urbanity_min) / span, 0.0, 1.0)
