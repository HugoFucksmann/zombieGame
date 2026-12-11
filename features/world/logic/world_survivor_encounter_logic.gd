class_name WorldSurvivorEncounterLogic
extends RefCounted

## Generador determinista y máquina de estados pura para encuentros de supervivientes
## rescatables en chunks del mundo abierto (`features/world/`).
## - No depende de `community/` ni `progression/`; produce perfiles puros serializables.

const RESULT_IDLE: StringName = &"idle"
const RESULT_RESCUING: StringName = &"rescuing"
const RESULT_CANCELLED: StringName = &"cancelled"
const RESULT_COMPLETED: StringName = &"completed"
const RESULT_RESOLVED: StringName = &"resolved"
const RESULT_COMMUNITY_FULL: StringName = &"community_full"

const SURVIVOR_NAMES: Array[String] = [
	"Mateo",
	"Lucía",
	"Valeria",
	"Tomás",
	"Sofía",
	"Bruno",
	"Camila",
	"Dante",
	"Nora",
	"León",
	"Alma",
	"Gael",
]

const STARTER_MELEE_POOL: Array[StringName] = [
	&"combat_knife",
	&"crowbar",
	&"spiked_bat",
	&"machete",
]

var rescue_duration_sec: float = 1.6
var progress_sec: float = 0.0
var is_resolved: bool = false
var profile: Dictionary = {}


func configure(
	p_profile: Dictionary,
	already_resolved: bool,
	p_rescue_duration_sec: float = 1.6
) -> void:
	rescue_duration_sec = maxf(0.1, p_rescue_duration_sec)
	progress_sec = 0.0
	is_resolved = already_resolved
	profile = p_profile.duplicate(true)


func get_progress_ratio() -> float:
	if is_resolved:
		return 1.0
	return clampf(progress_sec / maxf(0.01, rescue_duration_sec), 0.0, 1.0)


func step_interaction(
	delta: float,
	is_holding_interact: bool,
	can_interact: bool,
	can_recruit: bool
) -> StringName:
	if is_resolved:
		progress_sec = 0.0
		return RESULT_RESOLVED

	if not can_recruit:
		progress_sec = 0.0
		return RESULT_COMMUNITY_FULL

	if can_interact and is_holding_interact:
		progress_sec = minf(rescue_duration_sec, progress_sec + maxf(0.0, delta))
		if progress_sec >= rescue_duration_sec:
			is_resolved = true
			return RESULT_COMPLETED
		return RESULT_RESCUING

	if progress_sec > 0.0:
		progress_sec = 0.0
		return RESULT_CANCELLED
	return RESULT_IDLE


static func roll_chunk_encounters(
	coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int,
	base_center: Vector3,
	safe_clear_r: float,
	spawn_clear_center: Vector3,
	spawn_clear_r: float,
	placed_footprints: Array[Dictionary],
	chance_mult: float = 1.0
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if zone_id == WorldRegionLogic.ZONE_CAMP_PERIMETER or danger_tier <= 0:
		return out

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(chunk_seed) + 419
	var chance: float = clampf(0.28 + float(mini(danger_tier, 4)) * 0.05, 0.25, 0.50) * maxf(0.0, chance_mult)
	if rng.randf() >= chance:
		return out

	var safe_size: float = maxf(16.0, chunk_size_m)
	var edge_margin: float = clampf(6.5, 2.5, safe_size * 0.25)
	var min_x: float = world_origin.x + edge_margin
	var max_x: float = world_origin.x + safe_size - edge_margin
	var min_z: float = world_origin.z + edge_margin
	var max_z: float = world_origin.z + safe_size - edge_margin
	var surv_clear_r: float = 3.2
	var surv_min_base: float = (safe_clear_r + 3.0) if safe_clear_r > 0.0 else 0.0
	var surv_min_spawn: float = (spawn_clear_r + 3.0) if spawn_clear_r > 0.0 else 0.0

	var pos: Vector3 = WorldChunkLayoutLogic.find_free_spot(
		rng, min_x, max_x, min_z, max_z,
		surv_clear_r, base_center, surv_min_base,
		placed_footprints, 12,
		spawn_clear_center, surv_min_spawn
	)
	if pos.y < -999.0:
		return out

	placed_footprints.append({"pos": pos, "radius": 3.8})
	var enc_key := StringName("surv_%d_%d_00" % [coord.x, coord.y])
	var skins: Array[StringName] = GameDataCatalog.get_skin_ids()
	var skin_id: StringName = skins[rng.randi_range(0, skins.size() - 1)] if not skins.is_empty() else GameDataCatalog.DEFAULT_SKIN_ID
	var tint: Color = GameDataCatalog.get_skin_tint(skin_id)
	var surv_name: String = SURVIVOR_NAMES[rng.randi_range(0, SURVIVOR_NAMES.size() - 1)]
	var melee_id: StringName = STARTER_MELEE_POOL[rng.randi_range(0, STARTER_MELEE_POOL.size() - 1)]
	var yaw: float = rng.randf_range(-PI, PI)

	out.append({
		"encounter_key": enc_key,
		"pos": pos,
		"yaw": yaw,
		"profile": {
			"encounter_key": enc_key,
			"seed": absi(chunk_seed ^ int(enc_key.hash())) + 313,
			"name": surv_name,
			"skin_id": skin_id,
			"tint_color": tint,
			"melee_id": melee_id,
			"danger_tier": danger_tier,
		},
	})
	return out
