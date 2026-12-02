class_name ZombieLightMoveBlocker
extends RefCounted

## Los zombis MID/FAR no tienen colisión física: un rayo a la altura del pecho corrige su avance contra muros.
## Los obstáculos salteables (vallas, barricadas) se consideran cruzables: los NEAR los cruzan con física.

const MARGIN: float = 0.45
const RAY_HEIGHT: float = 0.9
const ENV_MASK: int = 1


## Devuelve la posición alcanzable al ir de `from_pos` a `to_pos` (se detiene antes del muro y desliza a lo largo de él).
static func resolve(space_state: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(to_pos.x - from_pos.x, 0.0, to_pos.z - from_pos.z)
	if space_state == null or flat.length_squared() < 0.0001:
		return to_pos
	var dir: Vector3 = flat.normalized()
	var hit: Dictionary = _cast(space_state, from_pos, from_pos + flat + dir * MARGIN)
	if hit.is_empty() or _is_crossable(hit):
		return to_pos

	var hit_pos: Vector3 = hit["position"] as Vector3
	var normal: Vector3 = hit["normal"] as Vector3
	normal.y = 0.0
	var stop := Vector3(hit_pos.x, from_pos.y, hit_pos.z) - dir * MARGIN
	# No retroceder si ya estaba pegado al muro
	if (stop - from_pos).dot(dir) < 0.0:
		stop = from_pos
	if normal.length_squared() > 0.001:
		var n: Vector3 = normal.normalized()
		var remaining := Vector3(to_pos.x - stop.x, 0.0, to_pos.z - stop.z)
		var slide: Vector3 = remaining - n * remaining.dot(n)
		if slide.length_squared() > 0.0001:
			var slide_end: Vector3 = stop + slide
			var hit2: Dictionary = _cast(space_state, stop, slide_end + slide.normalized() * MARGIN)
			if hit2.is_empty() or _is_crossable(hit2):
				return Vector3(slide_end.x, to_pos.y, slide_end.z)
	return Vector3(stop.x, to_pos.y, stop.z)


static func _cast(space_state: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var up := Vector3(0.0, RAY_HEIGHT, 0.0)
	return ObstacleProbeUtils.cast_env_ray(space_state, a + up, b + up, [], ENV_MASK)


static func _is_crossable(hit: Dictionary) -> bool:
	var collider: Node = hit.get("collider", null) as Node
	return collider != null and (
		collider.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
		or collider.is_in_group(EntityTags.GROUP_VAULTABLE_OBSTACLE)
	)
