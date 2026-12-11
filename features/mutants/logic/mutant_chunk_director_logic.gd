class_name MutantChunkDirectorLogic
extends RefCounted

## Director puro de población y reciclaje de mutados por chunks (sin nodos ni escena).
## - Calcula cuotas deterministas por semilla y nivel de peligro del chunk.
## - Evita duplicados si parte de la horda del chunk sigue viva en simulación.
## - Recicla al descargar solo mutados no alertados/muertos fuera de combate activo,
##   conservando la cuota restante para reaparecer al volver (y repuebla tras cooldown).

var _chunk_states: Dictionary = {} # String ("cx,cz") -> Dictionary
var spawn_exclusion_center: Vector3 = Vector3.ZERO
var spawn_exclusion_radius: float = 0.0
## Zonas ocupadas por chunk (edificios, coches, obstáculos), publicadas por el mundo: "cx,cz" -> PackedVector3Array
## de (centro_x, centro_z, radio). Un mutado nunca aparece dentro de una.
var _chunk_blockers: Dictionary = {}
## Multiplicador de población por chunk según el distrito ("cx,cz" -> float); 1 si no se publicó.
var _chunk_population_mult: Dictionary = {}

## Holgura alrededor de cada zona ocupada: radio de la cápsula del mutado.
const BLOCKER_CLEARANCE_M: float = 0.6


func reset() -> void:
	_chunk_states.clear()
	_chunk_blockers.clear()
	_chunk_population_mult.clear()
	spawn_exclusion_center = Vector3.ZERO
	spawn_exclusion_radius = 0.0


func set_spawn_exclusion(center: Vector3, radius_m: float) -> void:
	spawn_exclusion_center = center
	spawn_exclusion_radius = maxf(0.0, radius_m)


func clear_spawn_exclusion() -> void:
	spawn_exclusion_center = Vector3.ZERO
	spawn_exclusion_radius = 0.0


func set_chunk_blockers(coord: Vector2i, blockers: PackedVector3Array) -> void:
	if blockers.is_empty():
		_chunk_blockers.erase(chunk_key(coord))
	else:
		_chunk_blockers[chunk_key(coord)] = blockers


func clear_chunk_blockers(coord: Vector2i) -> void:
	_chunk_blockers.erase(chunk_key(coord))
	_chunk_population_mult.erase(chunk_key(coord))


## Perfil del chunk publicado por el mundo: zonas ocupadas y multiplicador de población del distrito.
func set_chunk_profile(coord: Vector2i, blockers: PackedVector3Array, population_mult: float) -> void:
	set_chunk_blockers(coord, blockers)
	if is_equal_approx(population_mult, 1.0):
		_chunk_population_mult.erase(chunk_key(coord))
	else:
		_chunk_population_mult[chunk_key(coord)] = maxf(0.0, population_mult)


func population_mult(coord: Vector2i) -> float:
	return float(_chunk_population_mult.get(chunk_key(coord), 1.0))


## ¿El punto cae dentro de una zona ocupada del chunk?
func is_blocked(coord: Vector2i, pos: Vector3) -> bool:
	var blockers: PackedVector3Array = _chunk_blockers.get(chunk_key(coord), PackedVector3Array()) as PackedVector3Array
	for b: Vector3 in blockers:
		var r: float = b.z + BLOCKER_CLEARANCE_M
		var dx: float = pos.x - b.x
		var dz: float = pos.z - b.y
		if dx * dx + dz * dz < r * r:
			return true
	return false


static func chunk_key(coord: Vector2i) -> String:
	return "%d,%d" % [coord.x, coord.y]


static func world_pos_to_chunk(world_pos: Vector3, chunk_size_m: float) -> Vector2i:
	var safe_size: float = maxf(8.0, chunk_size_m)
	return Vector2i(
		int(floorf(world_pos.x / safe_size)),
		int(floorf(world_pos.z / safe_size))
	)


static func compute_target_population(
	danger_tier: int,
	chunk_seed: int,
	config: MutantHordeConfigData
) -> int:
	if danger_tier <= 0:
		return 0
	var cfg: MutantHordeConfigData = config if config != null else MutantHordeConfigData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(chunk_seed) + 1
	var target: int = cfg.chunk_base_mutant_count + danger_tier * cfg.chunk_mutants_per_danger_tier + rng.randi_range(-1, 2)
	return maxi(1, target)


func get_chunk_state(coord: Vector2i) -> Dictionary:
	var key: String = chunk_key(coord)
	if _chunk_states.has(key):
		return (_chunk_states[key] as Dictionary).duplicate(true)
	return {}


func on_chunk_loaded(
	coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int,
	total_world_hours: float,
	config: MutantHordeConfigData,
	sim: MutantSimLogic,
	threat_factor: float = 0.0
) -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	var cfg: MutantHordeConfigData = config if config != null else MutantHordeConfigData.new()
	if not cfg.chunk_population_enabled or sim == null:
		return spawns

	var key: String = chunk_key(coord)
	var safe_size: float = maxf(8.0, chunk_size_m)
	var st: Dictionary = _get_or_create_state(key, coord, world_origin, safe_size, zone_id, danger_tier, chunk_seed)
	st["loaded"] = true
	st["world_origin"] = world_origin
	st["chunk_size_m"] = safe_size
	st["zone_id"] = zone_id
	st["danger_tier"] = danger_tier
	st["chunk_seed"] = chunk_seed

	if danger_tier <= 0:
		st["initialized"] = true
		st["remaining_quota"] = 0
		st["last_populated_hours"] = total_world_hours
		return spawns

	var target_pop: int = int(roundf(float(compute_target_population(danger_tier, chunk_seed, cfg)) * population_mult(coord)))
	if not bool(st["initialized"]):
		st["initialized"] = true
		st["remaining_quota"] = target_pop
		st["last_populated_hours"] = total_world_hours
	elif cfg.chunk_respawn_hours > 0.0:
		var elapsed_h: float = total_world_hours - float(st.get("last_populated_hours", total_world_hours))
		if elapsed_h >= cfg.chunk_respawn_hours:
			st["remaining_quota"] = maxi(int(st["remaining_quota"]), target_pop)
			st["last_populated_hours"] = total_world_hours

	var remaining_quota: int = maxi(0, int(st["remaining_quota"]))
	var alive_stats: Dictionary = _count_alive(sim, key)
	var alive_for_chunk: int = int(alive_stats["chunk_alive"])
	var total_alive: int = int(alive_stats["total_alive"])
	var needed: int = maxi(0, remaining_quota - alive_for_chunk)
	var global_headroom: int = maxi(0, cfg.chunk_max_total_mutants - total_alive)
	var to_spawn: int = mini(needed, global_headroom)
	if to_spawn <= 0:
		return spawns

	var margin: float = clampf(cfg.chunk_spawn_edge_margin_m, 1.0, safe_size * 0.25)
	var min_x: float = world_origin.x + margin
	var max_x: float = world_origin.x + safe_size - margin
	var min_z: float = world_origin.z + margin
	var max_z: float = world_origin.z + safe_size - margin
	var safe_r: float = maxf(0.0, sim.safe_zone_radius)
	var safe_r_sq: float = (safe_r + 2.0) * (safe_r + 2.0) if safe_r > 0.0 else 0.0
	var excl_r: float = maxf(0.0, spawn_exclusion_radius)
	var excl_r_sq: float = excl_r * excl_r if excl_r > 0.0 else 0.0

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(chunk_seed ^ (int(roundf(total_world_hours * 10.0)) * 7919) ^ (alive_for_chunk * 1009)) + 1

	var skipped_safe: int = 0
	for _i: int in to_spawn:
		var chosen_pos := Vector3.ZERO
		var valid: bool = false
		var rejected_by_safe: bool = false
		for _attempt: int in 16:
			var cx: float = rng.randf_range(min_x, max_x)
			var cz: float = rng.randf_range(min_z, max_z)
			var cand := Vector3(cx, WorldGround.sample_y(cx, cz) + 0.05, cz)
			var in_safe: bool = safe_r_sq > 0.0 and SimLod.flat_distance_sq(cand, sim.safe_zone_center) < safe_r_sq
			var in_spawn_excl: bool = excl_r_sq > 0.0 and SimLod.flat_distance_sq(cand, spawn_exclusion_center) < excl_r_sq
			if not in_safe and not in_spawn_excl and not is_blocked(coord, cand):
				chosen_pos = cand
				valid = true
				break
			if in_safe:
				rejected_by_safe = true
		if not valid:
			if rejected_by_safe:
				skipped_safe += 1
			continue

		spawns.append({
			"pos": chosen_pos,
			"archetype_id": _pick_archetype_id(danger_tier, cfg, rng, sim, threat_factor),
			"chunk_key": key,
		})

	if skipped_safe > 0:
		st["remaining_quota"] = maxi(0, remaining_quota - skipped_safe)
	if not spawns.is_empty():
		st["last_populated_hours"] = total_world_hours
	return spawns


func on_chunk_lod_changed(coord: Vector2i, lod_tier: int) -> void:
	var key: String = chunk_key(coord)
	if _chunk_states.has(key):
		(_chunk_states[key] as Dictionary)["lod_tier"] = lod_tier


func on_chunk_unloaded(
	coord: Vector2i,
	sim: MutantSimLogic,
	near_active_ids: Dictionary = {}
) -> Array[StringName]:
	var to_remove: Array[StringName] = []
	var key: String = chunk_key(coord)
	_chunk_blockers.erase(key)
	_chunk_population_mult.erase(key)
	var chunk_size_m: float = 64.0
	if _chunk_states.has(key):
		var st: Dictionary = _chunk_states[key] as Dictionary
		st["loaded"] = false
		chunk_size_m = maxf(8.0, float(st.get("chunk_size_m", 64.0)))

	if sim == null:
		return to_remove

	for z_id_var: Variant in sim.records.keys():
		var z_id: StringName = z_id_var as StringName
		var rec: MutantRecord = sim.records[z_id] as MutantRecord
		if rec == null:
			continue

		var cur_coord: Vector2i = world_pos_to_chunk(rec.position, chunk_size_m)
		var cur_key: String = chunk_key(cur_coord)
		var cur_chunk_loaded: bool = _is_chunk_loaded(cur_key)

		if rec.is_dead:
			if not near_active_ids.has(z_id) and (cur_coord == coord or (rec.spawn_chunk_key == key and not cur_chunk_loaded)):
				to_remove.append(z_id)
			continue

		# Nunca reciclar mutados en NEAR físico o activamente alertados/persiguiendo
		if near_active_ids.has(z_id) or rec.lod_tier == SimLod.Tier.NEAR or rec.is_alerted():
			continue

		if cur_coord == coord or (rec.spawn_chunk_key == key and not cur_chunk_loaded):
			to_remove.append(z_id)

	return to_remove


func on_mutant_died(rec: MutantRecord, total_world_hours: float) -> void:
	if rec == null or rec.spawn_chunk_key.is_empty():
		return
	if not _chunk_states.has(rec.spawn_chunk_key):
		return
	var st: Dictionary = _chunk_states[rec.spawn_chunk_key] as Dictionary
	var prev_q: int = maxi(0, int(st.get("remaining_quota", 0)))
	if prev_q > 0:
		st["remaining_quota"] = prev_q - 1
		if prev_q - 1 == 0:
			st["last_populated_hours"] = total_world_hours


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in _chunk_states.keys():
		var st: Dictionary = _chunk_states[k] as Dictionary
		var coord: Vector2i = st["coord"] as Vector2i
		var origin: Vector3 = st["world_origin"] as Vector3
		out[str(k)] = {
			"coord": [coord.x, coord.y],
			"world_origin": [origin.x, origin.y, origin.z],
			"chunk_size_m": float(st["chunk_size_m"]),
			"zone_id": String(st["zone_id"]),
			"danger_tier": int(st["danger_tier"]),
			"chunk_seed": int(st["chunk_seed"]),
			"lod_tier": int(st["lod_tier"]),
			"remaining_quota": int(st["remaining_quota"]),
			"last_populated_hours": float(st["last_populated_hours"]),
			"initialized": bool(st["initialized"]),
		}
	return {"chunks": out}


func from_dict(data: Dictionary) -> void:
	_chunk_states.clear()
	var raw_chunks: Variant = data.get("chunks", {})
	if not (raw_chunks is Dictionary):
		return
	var cd := raw_chunks as Dictionary
	for k_var: Variant in cd.keys():
		var item_var: Variant = cd[k_var]
		if not (item_var is Dictionary):
			continue
		var item := item_var as Dictionary
		var c_arr: Variant = item.get("coord", [0, 0])
		var coord := Vector2i.ZERO
		if c_arr is Array and (c_arr as Array).size() >= 2:
			var ca := c_arr as Array
			coord = Vector2i(int(ca[0]), int(ca[1]))
		var origin: Vector3 = MathUtils.array_to_vec3(item.get("world_origin", []))
		var key: String = str(k_var)
		_chunk_states[key] = {
			"coord": coord,
			"loaded": false,
			"lod_tier": int(item.get("lod_tier", int(SimLod.Tier.MID))),
			"chunk_size_m": maxf(8.0, float(item.get("chunk_size_m", 64.0))),
			"world_origin": origin,
			"zone_id": StringName(str(item.get("zone_id", "wilderness"))),
			"danger_tier": maxi(0, int(item.get("danger_tier", 1))),
			"chunk_seed": int(item.get("chunk_seed", 1)),
			"remaining_quota": maxi(0, int(item.get("remaining_quota", 0))),
			"last_populated_hours": float(item.get("last_populated_hours", 0.0)),
			"initialized": bool(item.get("initialized", false)),
		}


func _is_chunk_loaded(key: String) -> bool:
	if not _chunk_states.has(key):
		return false
	return bool((_chunk_states[key] as Dictionary).get("loaded", false))


func _count_alive(sim: MutantSimLogic, target_chunk_key: String) -> Dictionary:
	var total_alive: int = 0
	var chunk_alive: int = 0
	for rec_var: Variant in sim.records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead:
			continue
		total_alive += 1
		if rec.spawn_chunk_key == target_chunk_key:
			chunk_alive += 1
	return {
		"total_alive": total_alive,
		"chunk_alive": chunk_alive,
	}


func _get_or_create_state(
	key: String,
	coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int
) -> Dictionary:
	if not _chunk_states.has(key):
		_chunk_states[key] = {
			"coord": coord,
			"loaded": false,
			"lod_tier": int(SimLod.Tier.MID),
			"chunk_size_m": chunk_size_m,
			"world_origin": world_origin,
			"zone_id": zone_id,
			"danger_tier": danger_tier,
			"chunk_seed": chunk_seed,
			"remaining_quota": 0,
			"last_populated_hours": 0.0,
			"initialized": false,
		}
	return _chunk_states[key] as Dictionary


static func _pick_archetype_id(
	danger_tier: int,
	cfg: MutantHordeConfigData,
	rng: RandomNumberGenerator,
	sim: MutantSimLogic,
	threat_factor: float = 0.0
) -> StringName:
	var ratios: Dictionary = MutantThreatLogic.resolve_archetype_ratios(
		danger_tier,
		threat_factor,
		cfg,
		sim.archetypes.has(&"tank"),
		sim.archetypes.has(&"crawler"),
		sim.archetypes.has(&"long")
	)
	var tank_r: float = float(ratios.get("tank", 0.0))
	var crawler_r: float = float(ratios.get("crawler", 0.0))
	var long_r: float = float(ratios.get("long", 0.0))
	var roll: float = rng.randf()
	if roll < tank_r:
		return &"tank"
	roll -= tank_r
	if roll < crawler_r:
		return &"crawler"
	roll -= crawler_r
	if roll < long_r:
		return &"long"
	return &"common"
