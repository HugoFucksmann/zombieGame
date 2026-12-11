class_name WorldChunkLayoutLogic
extends RefCounted

## Generador puro y determinista de geometría de obstáculos y puntos de botín por chunk.
## - Mantiene un único punto de consulta de altura (`sample_ground_y`) para facilitar relieve futuro.
## - Respeta la zona segura del campamento base y evita solapamientos entre obstáculos y cajas.

const MAT_CONCRETE: StringName = &"concrete"
const MAT_RUST: StringName = &"rust"
const MAT_WOOD: StringName = &"wood"

## Probabilidad de que una caja contenga aleación (`mat_alloy`): base + por nivel de peligro, con tope.
const ALLOY_BASE_CHANCE: float = 0.12
const ALLOY_CHANCE_PER_TIER: float = 0.10
const ALLOY_MAX_CHANCE: float = 0.50

const RARE_LOOT_POOL: Array[StringName] = [
	&"mod_red_dot",
	&"mod_suppressor",
	&"mod_grip_vertical",
	&"mod_mag_extended",
	&"mod_mag_fast",
	&"eq_body_vest",
	&"eq_head_riot",
	&"eq_feet_boots",
]


static func sample_ground_y(world_x: float, world_z: float) -> float:
	## Delegado de `WorldGround.sample_y` (core), el punto único de altura del suelo.
	return WorldGround.sample_y(world_x, world_z)


static func build_chunk_layout(
	coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int,
	base_center: Vector3 = Vector3.ZERO,
	safe_camp_radius_m: float = 36.0,
	spawn_clear_center: Vector3 = Vector3.ZERO,
	spawn_clear_radius_m: float = 0.0,
	reserved_footprints: Array[Dictionary] = [],
	skip_obstacles: bool = false,
	obstacle_mult: float = 1.0,
	loot_mult: float = 1.0,
	survivor_mult: float = 1.0
) -> Dictionary:
	var safe_size: float = maxf(16.0, chunk_size_m)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(chunk_seed) + 73

	var obstacles: Array[Dictionary] = []
	var loot_spots: Array[Dictionary] = []
	# {"pos": Vector3, "radius": float}; arranca con las zonas ocupadas por piezas fijas (ciudad).
	var placed_footprints: Array[Dictionary] = reserved_footprints.duplicate()

	var edge_margin: float = clampf(4.8, 2.0, safe_size * 0.2)
	var min_x: float = world_origin.x + edge_margin
	var max_x: float = world_origin.x + safe_size - edge_margin
	var min_z: float = world_origin.z + edge_margin
	var max_z: float = world_origin.z + safe_size - edge_margin
	var safe_clear_r: float = (safe_camp_radius_m + 3.0) if safe_camp_radius_m > 0.0 else 0.0
	var spawn_clear_r: float = maxf(0.0, spawn_clear_radius_m)

	# Los multiplicadores (tema del distrito) escalan la cuenta después de la tirada: la secuencia del rng no cambia.
	var obstacle_count: int = 0 if skip_obstacles else int(roundf(float(_obstacle_count_for_zone(zone_id, danger_tier, rng)) * maxf(0.0, obstacle_mult)))
	for i: int in obstacle_count:
		var spec: Dictionary = _pick_obstacle_spec(zone_id, rng)
		var size_vec: Vector3 = spec["size"] as Vector3
		var footprint_r: float = 0.5 * sqrt(size_vec.x * size_vec.x + size_vec.z * size_vec.z) + 1.4
		var obs_min_base: float = (safe_clear_r + footprint_r) if safe_clear_r > 0.0 else 0.0
		var obs_min_spawn: float = (spawn_clear_r + footprint_r) if spawn_clear_r > 0.0 else 0.0
		var pos: Vector3 = find_free_spot(
			rng, min_x, max_x, min_z, max_z,
			footprint_r, base_center, obs_min_base,
			placed_footprints, 10,
			spawn_clear_center, obs_min_spawn
		)
		if pos.y < -999.0:
			continue
		placed_footprints.append({"pos": pos, "radius": footprint_r})
		var yaw: float = rng.randf_range(-PI, PI)
		obstacles.append({
			"id": StringName("obs_%d_%d_%02d" % [coord.x, coord.y, i]),
			"kind": spec["kind"] as StringName,
			"climbable": bool(spec["climbable"]),
			"pos": pos,
			"size": size_vec,
			"yaw": yaw,
			"footprint_r": footprint_r,
			"material_kind": spec["material_kind"] as StringName,
		})

	var loot_raw: int = _loot_count_for_zone(zone_id, danger_tier, rng)
	var loot_count: int = 0 if loot_raw <= 0 else maxi(0, int(roundf(float(loot_raw) * maxf(0.0, loot_mult))))
	var loot_clear_r: float = 4.2
	var loot_min_base: float = (safe_clear_r + 2.5) if safe_clear_r > 0.0 else 0.0
	var loot_min_spawn: float = (spawn_clear_r + 2.5) if spawn_clear_r > 0.0 else 0.0
	for j: int in loot_count:
		var lpos: Vector3 = find_free_spot(
			rng, min_x + 1.5, max_x - 1.5, min_z + 1.5, max_z - 1.5,
			loot_clear_r, base_center, loot_min_base,
			placed_footprints, 12,
			spawn_clear_center, loot_min_spawn
		)
		if lpos.y < -999.0:
			continue
		placed_footprints.append({"pos": lpos, "radius": 5.0})
		loot_spots.append({
			"loot_key": StringName("crate_%d_%d_%02d" % [coord.x, coord.y, j]),
			"pos": lpos,
			"yaw": rng.randf_range(-PI, PI),
			"tier": maxi(1, danger_tier),
		})

	var survivor_spots: Array[Dictionary] = WorldSurvivorEncounterLogic.roll_chunk_encounters(
		coord,
		world_origin,
		safe_size,
		zone_id,
		danger_tier,
		chunk_seed,
		base_center,
		safe_clear_r,
		spawn_clear_center,
		spawn_clear_r,
		placed_footprints,
		survivor_mult
	)

	return {
		"coord": coord,
		"obstacles": obstacles,
		"loot_spots": loot_spots,
		"survivor_spots": survivor_spots,
	}


static func roll_loot_bundle(
	chunk_seed: int,
	loot_key: StringName,
	danger_tier: int
) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(chunk_seed ^ int(loot_key.hash())) + 19
	var tier: int = maxi(1, danger_tier)
	var items: Array[Dictionary] = []

	var primary_roll: float = rng.randf()
	if primary_roll < 0.54:
		items.append({
			"item_id": &"ammo",
			"amount": rng.randi_range(6 + tier * 2, 12 + tier * 3),
		})
	elif primary_roll < 0.78:
		items.append({"item_id": &"med_bandage", "amount": rng.randi_range(1, 2)})
	elif primary_roll < 0.93:
		items.append({"item_id": &"med_painkiller", "amount": 1})
	else:
		items.append({"item_id": &"med_medkit", "amount": 1})

	var bonus_chance: float = clampf(0.18 + float(tier - 1) * 0.14, 0.18, 0.75)
	if rng.randf() < bonus_chance:
		if tier >= 2 and rng.randf() < 0.35:
			var rare_id: StringName = RARE_LOOT_POOL[rng.randi_range(0, RARE_LOOT_POOL.size() - 1)]
			items.append({"item_id": rare_id, "amount": 1})
		elif rng.randf() < 0.55:
			items.append({"item_id": &"ammo", "amount": rng.randi_range(5, 12)})
		else:
			items.append({"item_id": &"med_bandage", "amount": 1})

	# Chatarra de construcción presente de forma consistente en cajas del mundo abierto
	if rng.randf() < 0.72:
		items.append({
			"item_id": &"mat_scrap",
			"amount": rng.randi_range(3 + tier, 7 + tier * 2),
		})

	# Aleación (piezas avanzadas de base: muro alto, trampa de fuego): escasa y creciente con el peligro.
	# Se tira al final para no alterar el resto de la tirada determinista de la caja.
	var alloy_chance: float = clampf(ALLOY_BASE_CHANCE + float(tier - 1) * ALLOY_CHANCE_PER_TIER, ALLOY_BASE_CHANCE, ALLOY_MAX_CHANCE)
	if rng.randf() < alloy_chance:
		items.append({
			"item_id": &"mat_alloy",
			"amount": rng.randi_range(1, 1 + tier / 2),
		})

	return items


static func _obstacle_count_for_zone(zone_id: StringName, danger_tier: int, rng: RandomNumberGenerator) -> int:
	match zone_id:
		WorldRegionLogic.ZONE_CAMP_PERIMETER:
			return rng.randi_range(1, 3)
		WorldRegionLogic.ZONE_SUBURB:
			return rng.randi_range(5, 8)
		WorldRegionLogic.ZONE_INDUSTRIAL:
			return rng.randi_range(6, 10)
		_:
			return rng.randi_range(3, 5 + mini(2, danger_tier))


static func _loot_count_for_zone(zone_id: StringName, danger_tier: int, rng: RandomNumberGenerator) -> int:
	if zone_id == WorldRegionLogic.ZONE_CAMP_PERIMETER or danger_tier <= 0:
		return 0
	match zone_id:
		WorldRegionLogic.ZONE_INDUSTRIAL:
			return rng.randi_range(2, 4)
		WorldRegionLogic.ZONE_SUBURB:
			return rng.randi_range(1, 3)
		_:
			return rng.randi_range(1, 2)


static func _pick_obstacle_spec(zone_id: StringName, rng: RandomNumberGenerator) -> Dictionary:
	var roll: float = rng.randf()
	match zone_id:
		WorldRegionLogic.ZONE_INDUSTRIAL:
			if roll < 0.36:
				return {"kind": EntityTags.OBSTACLE_KIND_WALL, "climbable": false, "size": Vector3(5.8, 2.7, 2.4), "material_kind": MAT_RUST}
			if roll < 0.58:
				return {"kind": EntityTags.OBSTACLE_KIND_WALL, "climbable": false, "size": Vector3(4.2, 1.9, 0.75), "material_kind": MAT_CONCRETE}
			if roll < 0.80:
				return {"kind": EntityTags.OBSTACLE_KIND_FENCE, "climbable": true, "size": Vector3(5.6, 0.96, 0.28), "material_kind": MAT_RUST}
			return {"kind": EntityTags.OBSTACLE_KIND_BARRICADE, "climbable": true, "size": Vector3(3.0, 0.72, 0.55), "material_kind": MAT_WOOD}
		WorldRegionLogic.ZONE_SUBURB:
			if roll < 0.28:
				return {"kind": EntityTags.OBSTACLE_KIND_WALL, "climbable": false, "size": Vector3(4.2, 1.95, 0.7), "material_kind": MAT_CONCRETE}
			if roll < 0.56:
				return {"kind": EntityTags.OBSTACLE_KIND_FENCE, "climbable": true, "size": Vector3(5.4, 0.96, 0.28), "material_kind": MAT_RUST}
			if roll < 0.80:
				return {"kind": EntityTags.OBSTACLE_KIND_VEHICLE, "climbable": true, "size": Vector3(4.1, 1.38, 1.85), "material_kind": MAT_RUST}
			return {"kind": EntityTags.OBSTACLE_KIND_BARRICADE, "climbable": true, "size": Vector3(3.2, 0.62, 0.50), "material_kind": MAT_WOOD}
		_:
			if roll < 0.35:
				return {"kind": EntityTags.OBSTACLE_KIND_BARRICADE, "climbable": true, "size": Vector3(3.2, 0.65, 0.55), "material_kind": MAT_WOOD}
			if roll < 0.65:
				return {"kind": EntityTags.OBSTACLE_KIND_VEHICLE, "climbable": true, "size": Vector3(4.0, 1.36, 1.85), "material_kind": MAT_RUST}
			return {"kind": EntityTags.OBSTACLE_KIND_WALL, "climbable": false, "size": Vector3(3.6, 1.85, 0.85), "material_kind": MAT_CONCRETE}


static func find_free_spot(
	rng: RandomNumberGenerator,
	min_x: float,
	max_x: float,
	min_z: float,
	max_z: float,
	footprint_radius: float,
	base_center: Vector3,
	min_base_dist: float,
	placed_footprints: Array[Dictionary],
	attempts: int,
	extra_clear_center: Vector3 = Vector3.ZERO,
	extra_min_dist: float = 0.0
) -> Vector3:
	if min_x >= max_x or min_z >= max_z:
		return Vector3(0.0, -1000.0, 0.0)
	var base_r_sq: float = min_base_dist * min_base_dist
	var extra_r_sq: float = extra_min_dist * extra_min_dist
	for _a: int in attempts:
		var px: float = rng.randf_range(min_x, max_x)
		var pz: float = rng.randf_range(min_z, max_z)
		var cand := Vector3(px, sample_ground_y(px, pz), pz)
		if min_base_dist > 0.0 and SimLod.flat_distance_sq(cand, base_center) < base_r_sq:
			continue
		if extra_min_dist > 0.0 and SimLod.flat_distance_sq(cand, extra_clear_center) < extra_r_sq:
			continue
		var overlaps: bool = false
		for fp: Dictionary in placed_footprints:
			var other_pos: Vector3 = fp["pos"] as Vector3
			var min_sep: float = footprint_radius + float(fp["radius"])
			if SimLod.flat_distance_sq(cand, other_pos) < min_sep * min_sep:
				overlaps = true
				break
		if not overlaps:
			return cand
	return Vector3(0.0, -1000.0, 0.0)
