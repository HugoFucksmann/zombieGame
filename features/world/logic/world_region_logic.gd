class_name WorldRegionLogic
extends RefCounted

## Lógica pura de clasificación de zonas/biomas, nivel de peligro y presupuestos
## deterministas de generación para cada chunk del mundo abierto.
## Con generador (`config.generation`) la zona es el tema del distrito del centro del chunk (`downtown`,
## `farmland`...) o `fixed` dentro de una zona fija, y `zone_class` (suburb/industrial/wilderness) dice cómo se
## rellenan obstáculos, cajas y encuentros. Sin generador se usan anillos por distancia y pueblos sueltos.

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
	elif is_settlement_chunk(coord, cfg):
		zone_id = ZONE_SUBURB

	var terrain_zone: StringName = terrain_zone_id(zone_id, coord, cfg, world_dist_m)
	var zone_class: StringName = terrain_zone
	var mults: Dictionary = {"population_mult": 1.0, "loot_mult": 1.0, "survivor_mult": 1.0, "obstacle_mult": 1.0}
	var danger_offset: int = 0
	var districts: WorldDistrictLogic = WorldDistrictLogic.for_config(cfg)
	if districts != null:
		if districts.is_in_fixed_zone(center.x, center.z):
			terrain_zone = WorldDistrictLogic.FIXED_REGION_ID
			zone_class = ZONE_SUBURB
		else:
			var theme: WorldDistrictThemeData = districts.theme_at(center.x, center.z)
			if theme != null:
				terrain_zone = theme.id
				zone_class = StringName(theme.zone_class)
				danger_offset = theme.danger_offset
				mults = {
					"population_mult": theme.population_mult,
					"loot_mult": theme.loot_mult,
					"survivor_mult": theme.survivor_mult,
					"obstacle_mult": theme.obstacle_mult,
				}
		if zone_id != ZONE_CAMP_PERIMETER:
			zone_id = terrain_zone

	var max_tier: int = maxi(1, cfg.max_danger_tier)
	var danger_tier: int = 0
	if zone_id != ZONE_CAMP_PERIMETER:
		var span: float = maxf(size_m, cfg.industrial_radius_m - cfg.safe_camp_radius_m)
		var norm: float = clampf((world_dist_m - cfg.safe_camp_radius_m) / span, 0.0, 1.0)
		danger_tier = clampi(1 + int(roundf(norm * float(max_tier - 1))) + danger_offset, 1, max_tier)

	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed
	var mutant_budget: int = 0
	var loot_budget: int = 1
	if danger_tier > 0:
		mutant_budget = danger_tier * 3 + rng.randi_range(0, 3)
		loot_budget = clampi(1 + int(floorf(float(danger_tier) * 0.5)) + rng.randi_range(0, 2), 1, 5)

	return {
		"coord": coord,
		"terrain_zone_id": terrain_zone,
		"zone_class": zone_class,
		"population_mult": float(mults["population_mult"]),
		"loot_mult": float(mults["loot_mult"]),
		"survivor_mult": float(mults["survivor_mult"]),
		"obstacle_mult": float(mults["obstacle_mult"]),
		"origin": origin,
		"center": center,
		"chunk_size_m": size_m,
		"distance_from_base_m": base_dist_m,
		"zone_id": zone_id,
		"danger_tier": danger_tier,
		"is_safe_zone": danger_tier == 0,
		"chunk_seed": chunk_seed,
		"suggested_mutant_budget": mutant_budget,
		"suggested_loot_budget": loot_budget,
	}


## Zona del terreno (qué se construye en el chunk): la misma que la de región pero sin el perímetro de la base,
## así colocar o quitar la base no cambia el mundo generado.
static func terrain_zone_id(zone_id: StringName, coord: Vector2i, cfg: WorldStreamConfigData, world_dist_m: float) -> StringName:
	if zone_id != ZONE_CAMP_PERIMETER:
		return zone_id
	if world_dist_m <= cfg.suburb_radius_m:
		return ZONE_SUBURB
	if world_dist_m <= cfg.industrial_radius_m:
		return ZONE_INDUSTRIAL
	return ZONE_SUBURB if is_settlement_chunk(coord, cfg) else ZONE_WILDERNESS


## ¿El chunk forma parte de un pueblo suelto? Determinista por (semilla, celda); el centro del pueblo queda
## dentro de su celda con margen, así un pueblo nunca cruza a la celda vecina.
static func is_settlement_chunk(coord: Vector2i, cfg: WorldStreamConfigData) -> bool:
	var n: int = maxi(3, cfg.settlement_cell_chunks)
	if cfg.settlement_chance <= 0.0:
		return false
	var cell := Vector2i(floori(float(coord.x) / float(n)), floori(float(coord.y) / float(n)))
	var h: int = WorldChunkGridLogic.compute_chunk_seed(cfg.world_seed ^ 0x5e77, cell)
	if float(h % 10000) / 10000.0 >= cfg.settlement_chance:
		return false
	var inset: int = mini(int(ceilf(cfg.settlement_radius_chunks)), (n - 1) / 2)
	var span: int = maxi(1, n - 2 * inset)
	var center := Vector2i(cell.x * n + inset + (h / 7) % span, cell.y * n + inset + (h / 131) % span)
	var d := Vector2(coord - center)
	return d.length() <= cfg.settlement_radius_chunks
