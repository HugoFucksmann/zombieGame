class_name WorldCityLayoutLogic
extends RefCounted

## Zona fija de ciudad: indexa por chunk las piezas del layout autorado (pack LowPoly City).
## Lógica pura (sin nodos): decide qué piezas caen en cada chunk, su tipo de colisión
## y los círculos que el generador procedural debe respetar (botín, supervivientes).

const COLLISION_NONE: StringName = &"none"
const COLLISION_SOLID: StringName = &"solid"
const COLLISION_CLIMBABLE: StringName = &"climbable"
## Solo el tronco (cilindro bajo la copa): los árboles se rodean pero la copa no estorba.
const COLLISION_TRUNK: StringName = &"trunk"

const SOLID_CATEGORIES: Array[StringName] = [&"buildings", &"houses", &"shops", &"industrial", &"farm"]
## Props bajos que sí estorban (se pueden saltar). El resto (carteles, buzones, decoración) no tiene colisión.
const CLIMBABLE_PROP_FAMILIES: Array[String] = [
	"barrel_a002", "barrel_a004", "barrel_b001", "cratebox_a001", "cratebox_a002", "cratebox_a003",
	"bench_b002", "fence_g001", "fence_o001", "cart_b001", "cart_c002", "logs_a001", "timber_a002",
	"lawn_mower_a002", "tractor_a", "tractor_b", "gate_a001",
]
## Calzadas más altas que esto (pasos a desnivel, rampas, puentes) tienen colisión caminable; las planas no.
const ELEVATED_ROAD_MIN_HEIGHT_M: float = 1.0
const FOOTPRINT_MARGIN_M: float = 1.2

## Rect XZ (mundo) que cubre las piezas con colisión y las calzadas.
var bounds: Rect2 = Rect2()
var piece_count: int = 0

var _chunk_size_m: float = 64.0
var _by_chunk: Dictionary = {} # Vector2i -> Array[Dictionary]
var _has_bounds: bool = false


## Construye el índice. `manifest`: entradas `{id, family, category, file, size:[x, alto, z]}`;
## `pieces`: `{v, p:[x, y, z], yaw (grados), mir}` con coordenadas de layout; `origin_offset` las lleva al mundo.
static func build(
	manifest: Array,
	pieces: Array,
	chunk_size_m: float,
	origin_offset: Vector3 = Vector3.ZERO,
	skip_families: PackedStringArray = PackedStringArray(),
	proxy_ids: Array[StringName] = []
) -> WorldCityLayoutLogic:
	var logic := WorldCityLayoutLogic.new()
	logic.proxy_ids = proxy_ids
	logic._chunk_size_m = maxf(8.0, chunk_size_m)
	var meta_by_id: Dictionary = {}
	for entry_var: Variant in manifest:
		var entry: Dictionary = entry_var as Dictionary
		meta_by_id[String(entry["id"])] = entry
	for piece_var: Variant in pieces:
		var raw: Dictionary = piece_var as Dictionary
		var meta: Dictionary = meta_by_id.get(String(raw["v"]), {}) as Dictionary
		if meta.is_empty() or skip_families.has(String(meta["family"])):
			continue
		logic._add_piece(raw, meta, origin_offset)
	return logic


## Lee manifest y layout desde disco y construye el índice (vacío si falta algún archivo).
static func load_from_data(data: WorldCityData, chunk_size_m: float) -> WorldCityLayoutLogic:
	if data == null or not data.enabled:
		return null
	var manifest: Variant = _read_json(data.manifest_path)
	var layout: Variant = _read_json(data.layout_path)
	if not (manifest is Array) or not (layout is Dictionary):
		return null
	var proxy_ids: Array[StringName] = []
	for proxy: WorldCityPieceProxyData in data.piece_proxies:
		if proxy != null:
			proxy_ids.append(proxy.piece_id)
	return build(
		manifest as Array,
		(layout as Dictionary).get("pieces", []) as Array,
		chunk_size_m,
		data.origin_offset,
		data.skip_families,
		proxy_ids
	)


static func _read_json(path: String) -> Variant:
	if path == "" or not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func collision_mode(category: StringName, family: String, height_m: float = 0.0) -> StringName:
	if SOLID_CATEGORIES.has(category):
		return COLLISION_SOLID
	if category == &"roads" and height_m >= ELEVATED_ROAD_MIN_HEIGHT_M:
		return COLLISION_SOLID
	if category == &"vehicles":
		return COLLISION_CLIMBABLE
	if category == &"props" and CLIMBABLE_PROP_FAMILIES.has(family):
		return COLLISION_CLIMBABLE
	if category == &"nature" and family == "tree":
		return COLLISION_TRUNK
	return COLLISION_NONE


## Ruta del archivo de colisión horneada de un modelo (`buildings/bank.glb` -> `<dir>/bank.res`).
static func baked_collision_path(collision_dir: String, file: String) -> String:
	return "%s/%s.res" % [collision_dir.trim_suffix("/"), file.get_file().get_basename()]


func chunk_size_m() -> float:
	return _chunk_size_m


func pieces_in_chunk(coord: Vector2i) -> Array:
	return _by_chunk.get(coord, []) as Array


## true si el chunk solapa la ciudad: ahí manda el layout autorado y no se genera relleno aleatorio.
func covers_chunk(coord: Vector2i) -> bool:
	if not _has_bounds:
		return false
	var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, _chunk_size_m)
	return bounds.intersects(Rect2(origin.x, origin.z, _chunk_size_m, _chunk_size_m))


## Círculos `{pos: Vector3, radius: float}` de piezas con colisión que tocan el chunk (incluye las de chunks vecinos).
func reserved_footprints(coord: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, _chunk_size_m)
	var rect := Rect2(origin.x, origin.z, _chunk_size_m, _chunk_size_m)
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			for piece_var: Variant in pieces_in_chunk(coord + Vector2i(dx, dz)):
				var piece: Dictionary = piece_var as Dictionary
				var piece_mode: StringName = StringName(piece["collision"])
				if piece_mode == COLLISION_NONE or piece_mode == COLLISION_TRUNK:
					continue
				for circle: Dictionary in footprint_circles(piece):
					var c: Vector3 = circle["pos"] as Vector3
					var r: float = float(circle["radius"])
					if rect.grow(r).has_point(Vector2(c.x, c.z)):
						out.append(circle)
	return out


## Cubre el rectángulo de la pieza con círculos a lo largo de su lado largo.
static func footprint_circles(piece: Dictionary) -> Array[Dictionary]:
	var size: Vector3 = piece["size"] as Vector3
	var pos: Vector3 = piece["pos"] as Vector3
	var yaw: float = float(piece["yaw"])
	var short_side: float = minf(size.x, size.z)
	var long_side: float = maxf(size.x, size.z)
	var radius: float = short_side * 0.5 + FOOTPRINT_MARGIN_M
	# Eje local x -> (cos, 0, -sin); eje local z -> (sin, 0, cos) tras girar `yaw` sobre Y.
	var axis_local: Vector3 = Vector3.RIGHT if size.x >= size.z else Vector3.BACK
	var axis: Vector3 = axis_local.rotated(Vector3.UP, yaw)
	var step: float = maxf(1.0, short_side)
	var count: int = maxi(1, int(ceilf(long_side / step)))
	var out: Array[Dictionary] = []
	for i: int in count:
		var t: float = (float(i) + 0.5) / float(count) - 0.5
		out.append({"pos": pos + axis * (t * long_side), "radius": radius})
	return out


## Piezas con colisión especial (rampas/puertas): cuentan como sólidas aunque su categoría no lo sea.
var proxy_ids: Array[StringName] = []


func _add_piece(raw: Dictionary, meta: Dictionary, origin_offset: Vector3) -> void:
	var p: Array = raw["p"] as Array
	var pos := Vector3(float(p[0]), float(p[1]), float(p[2])) + origin_offset
	var s: Array = meta["size"] as Array
	var category := StringName(String(meta["category"]))
	var family: String = String(meta["family"])
	var mode: StringName = collision_mode(category, family, float(s[1]))
	# Una pieza con proxy tiene colisión aunque su categoría no la tenga; si ya es escalable se respeta.
	if proxy_ids.has(StringName(String(meta["id"]))) and (mode == COLLISION_NONE or mode == COLLISION_TRUNK):
		mode = COLLISION_SOLID
	var piece: Dictionary = {
		"id": StringName(String(meta["id"])),
		"file": String(meta["file"]),
		"category": category,
		"pos": pos,
		"yaw": deg_to_rad(float(raw["yaw"])),
		"mirror": bool(raw.get("mir", false)),
		"size": Vector3(float(s[0]), float(s[1]), float(s[2])),
		"collision": mode,
	}
	var coord: Vector2i = WorldChunkGridLogic.world_pos_to_chunk(pos, _chunk_size_m)
	if not _by_chunk.has(coord):
		_by_chunk[coord] = []
	(_by_chunk[coord] as Array).append(piece)
	piece_count += 1
	if (mode != COLLISION_NONE and mode != COLLISION_TRUNK) or category == &"roads":
		var half := Vector2(float((piece["size"] as Vector3).x), float((piece["size"] as Vector3).z)) * 0.5
		var rect := Rect2(Vector2(pos.x, pos.z) - half, half * 2.0)
		bounds = rect if not _has_bounds else bounds.merge(rect)
		_has_bounds = true
