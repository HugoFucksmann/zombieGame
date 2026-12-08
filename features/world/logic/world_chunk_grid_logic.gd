class_name WorldChunkGridLogic
extends RefCounted

## Lógica pura de grilla espacial 2D para mundo abierto por chunks.
## Gestiona conversión de coordenadas, semillas deterministas, histéresis de borde
## y colas acotadas por presupuesto para carga, cambio de LOD y descarga.

var config: WorldStreamConfigData
var active_chunks: Dictionary = {} # Vector2i -> int (SimLod.Tier)
var anchor_chunk: Vector2i = Vector2i.ZERO
var has_anchor: bool = false
var _has_pending_work: bool = false


func _init(p_config: WorldStreamConfigData = null) -> void:
	config = p_config if p_config != null else WorldStreamConfigData.new()
	reset()


func reset() -> void:
	active_chunks.clear()
	anchor_chunk = Vector2i.ZERO
	has_anchor = false
	_has_pending_work = false


static func world_pos_to_chunk(world_pos: Vector3, chunk_size_m: float) -> Vector2i:
	var safe_size: float = maxf(8.0, chunk_size_m)
	return Vector2i(
		int(floorf(world_pos.x / safe_size)),
		int(floorf(world_pos.z / safe_size))
	)


static func chunk_to_world_origin(coord: Vector2i, chunk_size_m: float) -> Vector3:
	var safe_size: float = maxf(8.0, chunk_size_m)
	return Vector3(float(coord.x) * safe_size, 0.0, float(coord.y) * safe_size)


static func chunk_to_world_center(coord: Vector2i, chunk_size_m: float) -> Vector3:
	var safe_size: float = maxf(8.0, chunk_size_m)
	return Vector3((float(coord.x) + 0.5) * safe_size, 0.0, (float(coord.y) + 0.5) * safe_size)


static func compute_chunk_seed(world_seed: int, coord: Vector2i) -> int:
	var h: int = world_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
	h = ((h >> 16) ^ h) * 45217597
	h = ((h >> 15) ^ h) * 16598013
	h = (h >> 16) ^ h
	return absi(h) + 1


static func chebyshev_distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func chunk_key(coord: Vector2i) -> String:
	return "%d,%d" % [coord.x, coord.y]


static func parse_chunk_key(raw: String) -> Vector2i:
	var parts: PackedStringArray = raw.split(",")
	if parts.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


func get_chunk_tier(coord: Vector2i) -> int:
	if active_chunks.has(coord):
		return int(active_chunks[coord])
	return -1


func get_loaded_count() -> int:
	return active_chunks.size()


func get_loaded_coords() -> Array[Vector2i]:
	var coords: Array[Vector2i] = []
	for key_var: Variant in active_chunks.keys():
		if key_var is Vector2i:
			coords.append(key_var as Vector2i)
	return coords


func update_anchor(anchor_world_pos: Vector3) -> bool:
	var safe_size: float = maxf(8.0, config.chunk_size_m)
	if not has_anchor:
		anchor_chunk = world_pos_to_chunk(anchor_world_pos, safe_size)
		has_anchor = true
		return true

	var margin: float = clampf(config.hysteresis_margin_m, 0.0, safe_size * 0.45)
	var origin: Vector3 = chunk_to_world_origin(anchor_chunk, safe_size)
	var inside_hysteresis: bool = (
		anchor_world_pos.x >= origin.x - margin
		and anchor_world_pos.x <= origin.x + safe_size + margin
		and anchor_world_pos.z >= origin.z - margin
		and anchor_world_pos.z <= origin.z + safe_size + margin
	)
	if inside_hysteresis:
		return false

	var next_chunk: Vector2i = world_pos_to_chunk(anchor_world_pos, safe_size)
	if next_chunk == anchor_chunk:
		return false
	anchor_chunk = next_chunk
	return true


func step_streaming(anchor_world_pos: Vector3, force_full_step: bool = false) -> Dictionary:
	var anchor_changed: bool = update_anchor(anchor_world_pos)
	if not force_full_step and not anchor_changed and not _has_pending_work:
		return {
			"anchor_changed": false,
			"anchor_chunk": anchor_chunk,
			"loaded": [],
			"tier_changed": [],
			"unloaded": [],
		}
	var safe_size: float = maxf(8.0, config.chunk_size_m)
	var near_r: int = maxi(0, config.near_chunk_radius)
	var far_r: int = maxi(near_r, config.far_chunk_radius)

	var desired: Dictionary = {} # Vector2i -> int (SimLod.Tier)
	for dx: int in range(-far_r, far_r + 1):
		for dz: int in range(-far_r, far_r + 1):
			var c := Vector2i(anchor_chunk.x + dx, anchor_chunk.y + dz)
			var cheb: int = maxi(absi(dx), absi(dz))
			var tier: int = int(SimLod.Tier.NEAR) if cheb <= near_r else int(SimLod.Tier.MID)
			desired[c] = tier

	# 1) Descargar chunks fuera del anillo deseado (los más lejanos primero)
	var unload_candidates: Array[Dictionary] = []
	for existing_var: Variant in active_chunks.keys():
		var c: Vector2i = existing_var as Vector2i
		if not desired.has(c):
			var c_center: Vector3 = chunk_to_world_center(c, safe_size)
			unload_candidates.append({
				"coord": c,
				"dist_sq": SimLod.flat_distance_sq(c_center, anchor_world_pos),
			})
	unload_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) > float(b["dist_sq"])
	)

	var unload_budget: int = unload_candidates.size() if force_full_step else maxi(1, config.max_unloads_per_step)
	var unloaded: Array[Vector2i] = []
	for i: int in mini(unload_budget, unload_candidates.size()):
		var uc: Vector2i = unload_candidates[i]["coord"] as Vector2i
		active_chunks.erase(uc)
		unloaded.append(uc)

	# 2) Transicionar LOD en chunks ya cargados
	var tier_changed: Array[Dictionary] = []
	for existing_var: Variant in active_chunks.keys():
		var c: Vector2i = existing_var as Vector2i
		var want_tier: int = int(desired.get(c, active_chunks[c]))
		var cur_tier: int = int(active_chunks[c])
		if want_tier != cur_tier:
			active_chunks[c] = want_tier
			tier_changed.append({
				"coord": c,
				"tier": want_tier,
			})

	# 3) Cargar nuevos chunks ordenados del más cercano al más lejano
	var load_candidates: Array[Dictionary] = []
	for desired_var: Variant in desired.keys():
		var c: Vector2i = desired_var as Vector2i
		if active_chunks.has(c):
			continue
		var c_center: Vector3 = chunk_to_world_center(c, safe_size)
		load_candidates.append({
			"coord": c,
			"tier": int(desired[c]),
			"dist_sq": SimLod.flat_distance_sq(c_center, anchor_world_pos),
			"center": c_center,
		})
	load_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var load_budget: int = load_candidates.size() if force_full_step else maxi(1, config.max_loads_per_step)
	var loaded: Array[Dictionary] = []
	for i: int in mini(load_budget, load_candidates.size()):
		var cand: Dictionary = load_candidates[i]
		var c: Vector2i = cand["coord"] as Vector2i
		var tier: int = int(cand["tier"])
		active_chunks[c] = tier
		loaded.append({
			"coord": c,
			"tier": tier,
			"origin": chunk_to_world_origin(c, safe_size),
			"center": cand["center"] as Vector3,
			"chunk_size_m": safe_size,
			"seed": compute_chunk_seed(config.world_seed, c),
		})

	_has_pending_work = (unloaded.size() < unload_candidates.size()) or (loaded.size() < load_candidates.size())

	return {
		"anchor_changed": anchor_changed,
		"anchor_chunk": anchor_chunk,
		"loaded": loaded,
		"tier_changed": tier_changed,
		"unloaded": unloaded,
	}
