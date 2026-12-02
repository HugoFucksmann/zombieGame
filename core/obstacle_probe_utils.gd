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

## Altura máxima que la sonda sabe medir sobre los pies. Un escalable más alto se reporta TOO_TALL_HEIGHT.
const MAX_MEASURE_HEIGHT: float = 2.4
const TOO_TALL_HEIGHT: float = 99.0
## El rayo de altura se baja a esta distancia dentro de la cara frontal: el obstáculo debe ser más grueso.
const TOP_PROBE_INSET: float = 0.06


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
			"climbable": false,
			"barrier_height": -1.0,
			"obstacle_kind": &"",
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
	var climbable: bool = false
	var barrier_height: float = -1.0
	var obstacle_kind: StringName = &""

	if center_blocked:
		var collider := center_hit.get("collider") as Node
		if collider != null:
			if collider.has_meta(EntityTags.META_OBSTACLE_KIND):
				obstacle_kind = StringName(str(collider.get_meta(EntityTags.META_OBSTACLE_KIND)))
			climbable = (
				collider.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
				or collider.is_in_group(EntityTags.GROUP_VAULTABLE_OBSTACLE)
			)
		if climbable:
			var hit_pos: Vector3 = center_hit["position"]
			# Altura medida con un rayo desde justo sobre MAX_MEASURE_HEIGHT: si el rayo no encuentra
			# borde, el obstáculo es más alto de lo medible (o hay un voladizo) y se reporta TOO_TALL_HEIGHT.
			var top_xz: Vector3 = Vector3(hit_pos.x, 0.0, hit_pos.z) + fwd * TOP_PROBE_INSET
			var top_from := Vector3(top_xz.x, origin_pos.y + MAX_MEASURE_HEIGHT, top_xz.z)
			var top_query := PhysicsRayQueryParameters3D.create(top_from, top_from + Vector3.DOWN * (MAX_MEASURE_HEIGHT + 0.15))
			top_query.collision_mask = env_mask
			top_query.hit_from_inside = true
			if not exclude_rids.is_empty():
				top_query.exclude = exclude_rids
			var top_hit: Dictionary = space_state.intersect_ray(top_query)
			# Un impacto en el propio origen del rayo = el punto de partida está dentro de un sólido
			# (obstáculo más alto que MAX_MEASURE_HEIGHT o voladizo): no hay borde medible.
			var started_inside: bool = (
				not top_hit.is_empty()
				and (top_hit["position"] as Vector3).distance_squared_to(top_from) < 0.0004
			)
			if top_hit.is_empty() or started_inside:
				barrier_height = TOO_TALL_HEIGHT
			else:
				barrier_top_y = float((top_hit["position"] as Vector3).y)
				barrier_height = barrier_top_y - origin_pos.y

			if barrier_height <= MAX_MEASURE_HEIGHT:
				# Compatibilidad: `is_vaultable` = escalable cuyo borde queda bajo el pecho.
				var origin_chest: Vector3 = origin_pos + Vector3(0.0, chest_y, 0.0)
				var chest_hit: Dictionary = cast_env_ray(space_state, origin_chest, origin_chest + fwd * (probe_distance + 0.15), exclude_rids, env_mask)
				is_vaultable = chest_hit.is_empty()

				# Aterrizaje: piso firme y espacio libre al otro lado, medidos desde el borde real.
				var land_start_y: float = barrier_top_y + 0.35
				var far_top := Vector3(hit_pos.x, land_start_y, hit_pos.z) + fwd * 1.15
				var floor_hit: Dictionary = cast_env_ray(space_state, far_top, far_top + Vector3.DOWN * (land_start_y - origin_pos.y + 1.0), exclude_rids, env_mask)
				if not floor_hit.is_empty():
					var candidate_land: Vector3 = floor_hit["position"]
					if absf(candidate_land.y - origin_pos.y) <= 0.75:
						vault_landing_ok = true
						landing_pos = candidate_land + Vector3(0.0, 0.05, 0.0)
						var clearance_from := Vector3(top_xz.x, barrier_top_y + 0.25, top_xz.z)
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
		"climbable": climbable,
		"barrier_height": barrier_height,
		"obstacle_kind": obstacle_kind,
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
