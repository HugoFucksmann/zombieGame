class_name ObstacleProbeUtils
extends RefCounted

## Sonda física compartida de entorno:
## - Rayos frontal y diagonales a altura de cintura para rodeo de muros.
## - Detección de obstáculos etiquetados como salteables (`GROUP_VAULTABLE_OBSTACLE`)
##   con chequeo de espacio superior, piso firme y aterrizaje despejado.
## - Consulta de línea de visión (`has_line_of_sight`).

## Más bajo que la cintura real: detecta también muros bajos de ~0,5 m (con 0,55 pasaba por encima).
const DEFAULT_WAIST_Y: float = 0.30
const DEFAULT_CHEST_Y: float = 1.40
const DEFAULT_PROBE_DIST: float = 1.55
const DEFAULT_WHISKER_RAD: float = 0.56
const DEFAULT_ENV_MASK: int = EntityTags.MASK_ACTOR_MOVE_ENV
const DEFAULT_LOS_MASK: int = EntityTags.MASK_SOLID_ENV

## Altura máxima que la sonda sabe medir sobre los pies. Un escalable más alto se reporta TOO_TALL_HEIGHT.
const MAX_MEASURE_HEIGHT: float = 2.4
const TOO_TALL_HEIGHT: float = 99.0
## El rayo de altura se baja a esta distancia dentro de la cara frontal: el obstáculo debe ser más grueso.
const TOP_PROBE_INSET: float = 0.06
## Extensión lateral del obstáculo: se muestrea cada metro hasta este máximo (m) a cada lado del punto de choque.
const EXTENT_MAX: float = 6.0
const EXTENT_STEP: float = 1.0


static func probe_forward_and_vault(
	space_state: PhysicsDirectSpaceState3D,
	origin_pos: Vector3,
	fwd_dir: Vector3,
	exclude_rids: Array[RID] = [],
	probe_distance: float = DEFAULT_PROBE_DIST,
	whisker_angle_rad: float = DEFAULT_WHISKER_RAD,
	waist_y: float = DEFAULT_WAIST_Y,
	chest_y: float = DEFAULT_CHEST_Y,
	env_mask: int = DEFAULT_ENV_MASK,
	measure_extent: bool = false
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
			"extent_left": -1.0,
			"extent_right": -1.0,
			"hit_distance": -1.0,
			"is_base_structure": false,
			"structure_id": &"",
			"hit_pos": Vector3.ZERO,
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
	var extent_left: float = -1.0
	var extent_right: float = -1.0
	var hit_distance: float = -1.0
	var is_base_structure: bool = false
	var structure_id: StringName = &""
	var hit_pos: Vector3 = Vector3.ZERO

	if center_blocked:
		var front_pos: Vector3 = center_hit["position"] as Vector3
		hit_pos = front_pos
		hit_distance = Vector2(front_pos.x - origin_pos.x, front_pos.z - origin_pos.z).length()
		var collider := center_hit.get("collider") as Node
		if collider != null:
			if collider.has_meta(EntityTags.META_OBSTACLE_KIND):
				obstacle_kind = StringName(str(collider.get_meta(EntityTags.META_OBSTACLE_KIND)))
			if collider.is_in_group(EntityTags.GROUP_BASE_STRUCTURE):
				is_base_structure = true
				structure_id = collider.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			climbable = is_climbable_collider(collider)
		if climbable:
			if measure_extent:
				var extents: Vector2 = _measure_extent(space_state, center_hit, fwd, origin_waist.y, exclude_rids, env_mask)
				extent_left = extents.x
				extent_right = extents.y
			# Altura medida con un rayo desde justo sobre MAX_MEASURE_HEIGHT: si el rayo no encuentra
			# borde, el obstáculo es más alto de lo medible (o hay un voladizo) y se reporta TOO_TALL_HEIGHT.
			var top_xz: Vector3 = Vector3(hit_pos.x, 0.0, hit_pos.z) + fwd * TOP_PROBE_INSET
			var top_from := Vector3(top_xz.x, origin_pos.y + MAX_MEASURE_HEIGHT, top_xz.z)
			var top_hit: Dictionary = cast_ray(
				space_state,
				top_from,
				top_from + Vector3.DOWN * (MAX_MEASURE_HEIGHT + 0.15),
				exclude_rids,
				env_mask,
				true
			)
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
		"extent_left": extent_left,
		"extent_right": extent_right,
		# Distancia horizontal al obstáculo (m) que golpeó el rayo frontal; -1 si no hay.
		"hit_distance": hit_distance,
		"is_base_structure": is_base_structure,
		"structure_id": structure_id,
		"hit_pos": hit_pos,
	}


## Cuánto se prolonga el obstáculo a la izquierda (x) y a la derecha (y) del punto de choque, en metros
## (muestreo cada `EXTENT_STEP` hasta `EXTENT_MAX`; un valor > EXTENT_MAX significa "sigue más allá").
## Izquierda/derecha son relativas a la dirección de avance.
static func _measure_extent(
	space_state: PhysicsDirectSpaceState3D,
	center_hit: Dictionary,
	fwd: Vector3,
	ray_y: float,
	exclude_rids: Array[RID],
	env_mask: int
) -> Vector2:
	var hit_pos: Vector3 = center_hit["position"] as Vector3
	var normal: Vector3 = center_hit["normal"] as Vector3
	normal.y = 0.0
	if normal.length_squared() < 0.001:
		normal = -fwd
	normal = normal.normalized()
	var tangent := Vector3(-normal.z, 0.0, normal.x)
	var right_vec := Vector3(-fwd.z, 0.0, fwd.x)
	if tangent.dot(right_vec) < 0.0:
		tangent = -tangent
	var result := Vector2.ZERO
	for side_idx: int in 2:
		var sign_dir: float = 1.0 if side_idx == 1 else -1.0
		var extent: float = 0.0
		var d: float = EXTENT_STEP
		while d <= EXTENT_MAX + 0.001:
			var base: Vector3 = Vector3(hit_pos.x, ray_y, hit_pos.z) + tangent * sign_dir * d
			var probe_hit: Dictionary = cast_env_ray(space_state, base + normal * 0.6, base - normal * 0.35, exclude_rids, env_mask)
			if probe_hit.is_empty():
				break
			extent = d
			d += EXTENT_STEP
		if extent >= EXTENT_MAX - 0.001:
			extent = EXTENT_MAX + 1.0
		if side_idx == 1:
			result.y = extent
		else:
			result.x = extent
	return result


static func is_climbable_collider(collider: Object) -> bool:
	var node := collider as Node
	if node == null:
		return false
	return (
		node.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
		or node.is_in_group(EntityTags.GROUP_VAULTABLE_OBSTACLE)
	)


static func has_line_of_sight(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	exclude_rids: Array[RID] = [],
	env_mask: int = DEFAULT_LOS_MASK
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
	return cast_ray(space_state, from_pos, to_pos, exclude_rids, env_mask, false)


static func cast_ray(
	space_state: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	exclude_rids: Array[RID] = [],
	collision_mask: int = DEFAULT_ENV_MASK,
	hit_from_inside: bool = false
) -> Dictionary:
	if space_state == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collision_mask = collision_mask
	query.hit_from_inside = hit_from_inside
	if not exclude_rids.is_empty():
		query.exclude = exclude_rids
	return space_state.intersect_ray(query)


static func get_camera_center_ray(vp: Viewport) -> Dictionary:
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return {
			"ok": false,
			"origin": Vector3.ZERO,
			"dir": Vector3.FORWARD,
			"space_state": null,
		}
	var center: Vector2 = vp.get_visible_rect().size * 0.5
	var origin: Vector3 = cam.project_ray_origin(center)
	var dir: Vector3 = cam.project_ray_normal(center)
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
	else:
		dir = Vector3.FORWARD
	var world_3d: World3D = cam.get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state if world_3d != null else null
	return {
		"ok": true,
		"origin": origin,
		"dir": dir,
		"space_state": space_state,
	}


static func cast_camera_center_ray(
	vp: Viewport,
	max_distance: float,
	collision_mask: int = DEFAULT_ENV_MASK,
	exclude_rids: Array[RID] = [],
	collide_with_areas: bool = true
) -> Dictionary:
	var ray_info: Dictionary = get_camera_center_ray(vp)
	var space_state: PhysicsDirectSpaceState3D = ray_info["space_state"] as PhysicsDirectSpaceState3D
	if not bool(ray_info["ok"]) or space_state == null or max_distance <= 0.0:
		return {"ray": ray_info, "hit": {}}
	var origin: Vector3 = ray_info["origin"] as Vector3
	var dir: Vector3 = ray_info["dir"] as Vector3
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_distance, collision_mask)
	query.collide_with_areas = collide_with_areas
	if not exclude_rids.is_empty():
		query.exclude = exclude_rids
	return {
		"ray": ray_info,
		"hit": space_state.intersect_ray(query),
	}
