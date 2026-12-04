class_name CombatBallisticsUtils
extends RefCounted

## Utilidades y constantes físicas compartidas de balística hitscan y proyectiles en core/.
## Evita duplicar raycasts, eventos de impacto MID y parámetros físicos de virotes entre módulos.

const HITSCAN_COLLISION_MASK: int = 1 | 4 | 8

const CROSSBOW_BOLT_SPEED: float = 68.0
const CROSSBOW_BOLT_GRAVITY: float = 3.4
const CROSSBOW_BOLT_MAX_LIFE: float = 1.6
const CROSSBOW_BOLT_STICK_LIFE: float = 0.75


static func compute_gravity_compensated_direction(
	origin: Vector3,
	target_point: Vector3,
	speed: float = CROSSBOW_BOLT_SPEED,
	gravity: float = CROSSBOW_BOLT_GRAVITY
) -> Vector3:
	var dist: float = origin.distance_to(target_point)
	var safe_speed: float = maxf(1.0, speed)
	var flight_t: float = dist / safe_speed
	var compensated_pt: Vector3 = target_point + Vector3(0.0, 0.5 * gravity * flight_t * flight_t, 0.0)
	var delta: Vector3 = compensated_pt - origin
	return delta.normalized() if delta.length_squared() > 0.00001 else Vector3.FORWARD


static func add_spread_jitter(
	direction: Vector3,
	spread_rad: float,
	jitter_scale: float = 1.0,
	min_jitter: float = 0.0,
	y_scale: float = 0.5,
	rng: RandomNumberGenerator = null
) -> Vector3:
	var jit: float = maxf(min_jitter, tan(maxf(0.0, spread_rad)) * jitter_scale)
	var jx: float = rng.randf_range(-jit, jit) if rng != null else randf_range(-jit, jit)
	var jy: float = rng.randf_range(-jit * y_scale, jit * y_scale) if rng != null else randf_range(-jit * y_scale, jit * y_scale)
	var jz: float = rng.randf_range(-jit, jit) if rng != null else randf_range(-jit, jit)
	var out: Vector3 = direction + Vector3(jx, jy, jz)
	return out.normalized() if out.length_squared() > 0.00001 else direction.normalized()


static func resolve_hitscan_ray(
	space_state: PhysicsDirectSpaceState3D,
	fire_origin: Vector3,
	fire_dir: Vector3,
	max_range: float,
	exclude_rids: Array[RID],
	shooter_id: StringName,
	weapon_id: StringName,
	damage: float,
	emit_mid_shot: bool = true
) -> Dictionary:
	var dir_norm: Vector3 = fire_dir.normalized()
	var fire_end: Vector3 = fire_origin + dir_norm * max_range
	var hit: Dictionary = ObstacleProbeUtils.cast_ray(
		space_state, fire_origin, fire_end, exclude_rids, HITSCAN_COLLISION_MASK
	)

	var hit_any: bool = not hit.is_empty()
	var hit_entity: bool = false
	var mid_hit: bool = false
	var impact_pos: Vector3 = fire_end
	var effective_mid_range: float = max_range

	if hit_any:
		impact_pos = hit["position"] as Vector3
		effective_mid_range = fire_origin.distance_to(impact_pos)
		var collider: Object = hit["collider"]
		if collider != null and collider.has_meta(EntityTags.META_ENTITY_ID):
			var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
			if target_id != shooter_id:
				hit_entity = true
				EventBus.damage_requested.emit(target_id, damage, shooter_id, impact_pos, false)

	if emit_mid_shot and not hit_entity and effective_mid_range > 0.0:
		var mid_state := {"hit": false, "pos": impact_pos}
		var mid_cb := func(hit_shooter_id: StringName, mid_pos: Vector3) -> void:
			if hit_shooter_id == shooter_id:
				mid_state["hit"] = true
				mid_state["pos"] = mid_pos
		EventBus.mid_shot_hit.connect(mid_cb)
		EventBus.shot_fired.emit(shooter_id, fire_origin, dir_norm, weapon_id, effective_mid_range, damage)
		EventBus.mid_shot_hit.disconnect(mid_cb)
		if bool(mid_state["hit"]):
			mid_hit = true
			hit_any = true
			hit_entity = true
			impact_pos = mid_state["pos"] as Vector3

	return {
		"impact_pos": impact_pos,
		"hit_any": hit_any,
		"hit_entity": hit_entity,
		"mid_hit": mid_hit,
	}
