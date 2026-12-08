class_name WorldRegionLogic
extends RefCounted

## Lógica pura de clasificación de zonas/biomas, nivel de peligro y presupuestos
## deterministas de generación para cada chunk del mundo abierto.

const ZONE_CAMP_PERIMETER: StringName = &"camp_perimeter"
const ZONE_SUBURB: StringName = &"suburb"
const ZONE_INDUSTRIAL: StringName = &"industrial"
const ZONE_WILDERNESS: StringName = &"wilderness"


static func evaluate_chunk(
	coord: Vector2i,
	config: WorldStreamConfigData,
	base_center: Vector3 = Vector3.ZERO,
	has_active_base: bool = false
) -> Dictionary:
	var cfg: WorldStreamConfigData = config if config != null else WorldStreamConfigData.new()
	var size_m: float = maxf(8.0, cfg.chunk_size_m)
	var origin: Vector3 = WorldChunkGridLogic.chunk_to_world_origin(coord, size_m)
	var center: Vector3 = WorldChunkGridLogic.chunk_to_world_center(coord, size_m)
	var world_dist_m: float = sqrt(SimLod.flat_distance_sq(center, Vector3.ZERO))
	var base_dist_m: float = sqrt(SimLod.flat_distance_sq(center, base_center)) if has_active_base else world_dist_m
	var chunk_seed: int = WorldChunkGridLogic.compute_chunk_seed(cfg.world_seed, coord)

	var zone_id: StringName = ZONE_WILDERNESS
	if has_active_base and base_dist_m <= cfg.safe_camp_radius_m + size_m * 0.5:
		zone_id = ZONE_CAMP_PERIMETER
	elif world_dist_m <= cfg.suburb_radius_m:
		zone_id = ZONE_SUBURB
	elif world_dist_m <= cfg.industrial_radius_m:
		zone_id = ZONE_INDUSTRIAL

	var max_tier: int = maxi(1, cfg.max_danger_tier)
	var danger_tier: int = 0
	if zone_id != ZONE_CAMP_PERIMETER:
		var span: float = maxf(size_m, cfg.industrial_radius_m - cfg.safe_camp_radius_m)
		var norm: float = clampf((world_dist_m - cfg.safe_camp_radius_m) / span, 0.0, 1.0)
		danger_tier = clampi(1 + int(roundf(norm * float(max_tier - 1))), 1, max_tier)

	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed
	var zombie_budget: int = 0
	var loot_budget: int = 1
	if danger_tier > 0:
		zombie_budget = danger_tier * 3 + rng.randi_range(0, 3)
		loot_budget = clampi(1 + int(floorf(float(danger_tier) * 0.5)) + rng.randi_range(0, 2), 1, 5)

	return {
		"coord": coord,
		"origin": origin,
		"center": center,
		"chunk_size_m": size_m,
		"distance_from_base_m": base_dist_m,
		"zone_id": zone_id,
		"danger_tier": danger_tier,
		"is_safe_zone": danger_tier == 0,
		"chunk_seed": chunk_seed,
		"suggested_zombie_budget": zombie_budget,
		"suggested_loot_budget": loot_budget,
	}
