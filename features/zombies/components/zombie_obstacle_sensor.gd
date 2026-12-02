class_name ZombieObstacleSensor
extends RefCounted

## Sonda física escalonada para zombis NEAR.
## Mantiene un presupuesto fijo de rayos por frame y distingue muros altos
## de rejas/barricadas bajas salteables mediante grupo + altura libre + aterrizaje seguro.

const WAIST_RAY_Y: float = 0.55
const CHEST_RAY_Y: float = 1.40
const PROBE_DISTANCE: float = 1.55
const WHISKER_ANGLE_RAD: float = 0.56 # ~32 grados
const ENV_COLLISION_MASK: int = 1

var _round_robin_cursor: int = 0


func sample_batch(
	space_state: PhysicsDirectSpaceState3D,
	active_actors: Dictionary,
	records: Dictionary,
	max_probes_per_frame: int
) -> Dictionary:
	var sensor_map: Dictionary = {}
	if space_state == null or active_actors.is_empty():
		return sensor_map

	var keys: Array = active_actors.keys()
	var total: int = keys.size()
	var budget: int = mini(total, maxi(1, max_probes_per_frame))
	if _round_robin_cursor >= total:
		_round_robin_cursor = 0

	var checked: int = 0
	var steps: int = 0
	while checked < budget and steps < total:
		var idx: int = (_round_robin_cursor + steps) % total
		steps += 1
		var z_id: StringName = keys[idx] as StringName
		var rec: ZombieRecord = records.get(z_id, null) as ZombieRecord
		if rec == null or rec.is_dead:
			continue
		if not ZombieStateMachine.can_move(rec.ai_state):
			continue
		sensor_map[z_id] = probe_record(space_state, rec)
		checked += 1

	_round_robin_cursor = (_round_robin_cursor + steps) % maxi(1, total)
	return sensor_map


static func probe_record(space_state: PhysicsDirectSpaceState3D, rec: ZombieRecord) -> Dictionary:
	var fwd := Vector3(-sin(rec.yaw), 0.0, -cos(rec.yaw))
	if rec.desired_velocity.length_squared() > 0.04:
		var vel_dir: Vector3 = MathUtils.flat_direction(rec.desired_velocity)
		if vel_dir.length_squared() > 0.01:
			fwd = vel_dir

	var origin_waist: Vector3 = rec.position + Vector3(0.0, WAIST_RAY_Y, 0.0)
	var center_hit: Dictionary = _cast_ray(space_state, origin_waist, origin_waist + fwd * PROBE_DISTANCE)
	var left_dir: Vector3 = fwd.rotated(Vector3.UP, WHISKER_ANGLE_RAD)
	var right_dir: Vector3 = fwd.rotated(Vector3.UP, -WHISKER_ANGLE_RAD)
	var left_hit: Dictionary = _cast_ray(space_state, origin_waist, origin_waist + left_dir * (PROBE_DISTANCE * 0.95))
	var right_hit: Dictionary = _cast_ray(space_state, origin_waist, origin_waist + right_dir * (PROBE_DISTANCE * 0.95))

	var center_blocked: bool = not center_hit.is_empty()
	var left_blocked: bool = not left_hit.is_empty()
	var right_blocked: bool = not right_hit.is_empty()

	var is_vaultable: bool = false
	var vault_landing_ok: bool = false
	var landing_free: bool = false
	var landing_pos: Vector3 = rec.position + fwd * 1.45
	var barrier_top_y: float = rec.position.y + 1.05

	if center_blocked:
		var collider := center_hit.get("collider") as Node
		var tagged_vaultable: bool = (collider != null and collider.is_in_group(EntityTags.GROUP_VAULTABLE_OBSTACLE))
		if tagged_vaultable:
			var origin_chest: Vector3 = rec.position + Vector3(0.0, CHEST_RAY_Y, 0.0)
			var chest_hit: Dictionary = _cast_ray(space_state, origin_chest, origin_chest + fwd * (PROBE_DISTANCE + 0.15))
			if chest_hit.is_empty():
				is_vaultable = true
				var hit_pos: Vector3 = center_hit["position"]
				# Medir altura superior de la barrera
				var top_probe_start: Vector3 = Vector3(hit_pos.x, rec.position.y + CHEST_RAY_Y, hit_pos.z) + fwd * 0.18
				var top_hit: Dictionary = _cast_ray(space_state, top_probe_start, top_probe_start + Vector3.DOWN * 1.55)
				if not top_hit.is_empty():
					barrier_top_y = float((top_hit["position"] as Vector3).y)

				# Medir piso firme y espacio despejado al otro lado de la reja
				var far_top := Vector3(hit_pos.x, rec.position.y + CHEST_RAY_Y, hit_pos.z) + fwd * 1.15
				var floor_hit: Dictionary = _cast_ray(space_state, far_top, far_top + Vector3.DOWN * 2.40)
				if not floor_hit.is_empty():
					var candidate_land: Vector3 = floor_hit["position"]
					if absf(candidate_land.y - rec.position.y) <= 0.75:
						vault_landing_ok = true
						landing_pos = candidate_land + Vector3(0.0, 0.05, 0.0)
						# Verificar que el volumen de aterrizaje no esté bloqueado por otro muro
						var clearance_from: Vector3 = top_probe_start + Vector3(0.0, 0.25, 0.0)
						var clearance_to: Vector3 = landing_pos + Vector3(0.0, 0.85, 0.0) + fwd * 0.35
						var land_block: Dictionary = _cast_ray(space_state, clearance_from, clearance_to)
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


static func _cast_ray(space_state: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collision_mask = ENV_COLLISION_MASK
	return space_state.intersect_ray(query)
