class_name ObstacleProbeUtils
extends RefCounted

## Sonda física compartida de entorno:
## - Rayos frontal y diagonales a altura de cintura para rodeo de muros.
## - Detección de obstáculos etiquetados como salteables (`GROUP_VAULTABLE_OBSTACLE`)
##   con chequeo de espacio superior, piso firme y aterrizaje despejado.
## - Consulta de línea de visión (`has_line_of_sight`).

const DEFAULT_WAIST_Y: float = 0.55
const DEFAULT_CHEST_Y: float = 1.40
const DEFAULT_PROBE_DIST: float = 1.55
const DEFAULT_WHISKER_RAD: float = 0.56
const DEFAULT_ENV_MASK: int = 1


static func probe_forward_and_vault(
	space_state: PhysicsDirectSpaceState3D,
	origin_pos: Vector3,
	fwd_dir: Vector3,
	exclude_rids: Array[RID] = [],
	probe_distance: float = DEFAULT_PROBE_DIST,
	whisker_angle_rad: float = DEFAULT_WHISKER_RAD,
	waist_y: float = DEFAULT_WAIST_Y,
	chest_y: float = DEFAULT_CHEST_Y,
	env_mask: int = DEFAULT_ENV_MASK
) -> Dictionary:
	var fwd: Vector3 = MathUtils.flat_direction(fwd_dir)
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD

	if space_state == null:
		return {
			"center_blocked": false,
			"left_blocked": false,
			"right_blocked": false,
			"is_vaultable": false,
			"vault_landing_ok": false,
			"landing_free": false,
			"landing_pos": origin_pos + fwd * 1.45,
			"barrier_top_y": origin_pos.y + 1.05,
		}

	var origin_waist: Vector3 = origin_pos + Vector3(0.0, waist_y, 0.0)
	var center_hit: Dictionary = cast_env_ray(space_state, origin_waist, origin_waist + fwd * probe_distance, exclude_rids, env_mask)
	var left_dir: Vector3 = fwd.rotated(Vector3.UP, whisker_angle_rad)
	var right_dir: Vector3 = fwd.rotated(Vector3.UP, -whisker_angle_rad)
	var left_hit: Dictionary = cast_env_ray(space_state, origin_waist, origin_waist + left_dir * (probe_distance * 0.95), exclude_rids, env_mask)
	var right_hit: Dictionary = cast_env_ray(space_state, origin_waist, origin_waist + right_dir * (probe_distance * 0.95), exclude_rids, env_mask)

	var center_blocked: bool = not center_hit.is_empty()
	var left_blocked: bool = not left_hit.is_empty()
	var right_blocked: bool = not right_hit.is_empty()

	var is_vaultable: bool = false
	var vault_landing_ok: bool = false
	var landing_free: bool = false
	var landing_pos: Vector3 = origin_pos + fwd * 1.45
	var barrier_top_y: float = origin_pos.y + 1.05

	if center_blocked:
		var collider := center_hit.get("collider") as Node
		var tagged_vaultable: bool = (collider != null and collider.is_in_group(EntityTags.GROUP_VAULTABLE_OBSTACLE))
		if tagged_vaultable:
			var origin_chest: Vector3 = origin_pos + Vector3(0.0, chest_y, 0.0)
			var chest_hit: Dictionary = cast_env_ray(space_state, origin_chest, origin_chest + fwd * (probe_distance + 0.15), exclude_rids, env_mask)
			if chest_hit.is_empty():
				is_vaultable = true
				var hit_pos: Vector3 = center_hit["position"]
				var top_probe_start: Vector3 = Vector3(hit_pos.x, origin_pos.y + chest_y, hit_pos.z) + fwd * 0.18
				var top_hit: Dictionary = cast_env_ray(space_state, top_probe_start, top_probe_start + Vector3.DOWN * 1.55, exclude_rids, env_mask)
				if not top_hit.is_empty():
					barrier_top_y = float((top_hit["position"] as Vector3).y)

				var far_top := Vector3(hit_pos.x, origin_pos.y + chest_y, hit_pos.z) + fwd * 1.15
				var floor_hit: Dictionary = cast_env_ray(space_state, far_top, far_top + Vector3.DOWN * 2.40, exclude_rids, env_mask)
				if not floor_hit.is_empty():
					var candidate_land: Vector3 = floor_hit["position"]
					if absf(candidate_land.y - origin_pos.y) <= 0.75:
						vault_landing_ok = true
						landing_pos = candidate_land + Vector3(0.0, 0.05, 0.0)
						var clearance_from: Vector3 = top_probe_start + Vector3(0.0, 0.25, 0.0)
						var clearance_to: Vector3 = landing_pos + Vector3(0.0, 0.85, 0.0) + fwd * 0.35
						var land_block: Dictionary = cast_env_ray(space_state, clearance_from, clearance_to, exclude_rids, env_mask)
						landing_free = land_block.is_empty()

	return {
		"center_blocked": center_blocked,
		"left_blocked": left_blocked,
		"right_blocked": right_blocked,
		"is_vaultable": is_vaultable,
		"vault_landing_ok": vault_landing_ok,
		"landing_free": landing_free,
		"landing_pos": landing_pos,
		"barrier_top_y": barrier_top_y,
	}


static func has_line_of_sight(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	exclude_rids: Array[RID] = [],
	env_mask: int = DEFAULT_ENV_MASK
) -> bool:
	if space_state == null:
		return true
	return cast_env_ray(space_state, from_pos, to_pos, exclude_rids, env_mask).is_empty()


static func cast_env_ray(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	exclude_rids: Array[RID] = [],
	env_mask: int = DEFAULT_ENV_MASK
) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collision_mask = env_mask
	if not exclude_rids.is_empty():
		query.exclude = exclude_rids
	return space_state.intersect_ray(query)
