class_name CombatBallisticsUtils
extends RefCounted

## Utilidades y constantes físicas compartidas de balística hitscan y proyectiles en core/.
## Evita duplicar raycasts, eventos de impacto MID, perforación y parámetros de virotes entre módulos.

const HITSCAN_COLLISION_MASK: int = EntityTags.LAYER_WORLD_SOLID | EntityTags.LAYER_MUTANT | EntityTags.LAYER_TARGET_DUMMY

const CROSSBOW_BOLT_SPEED: float = 68.0
const CROSSBOW_BOLT_GRAVITY: float = 3.4
const CROSSBOW_BOLT_MAX_LIFE: float = 1.6
const CROSSBOW_BOLT_STICK_LIFE: float = 0.75
const CLOSE_RANGE_DISTANCE: float = 12.0
const POINT_BLANK_DISTANCE: float = 4.5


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


static func sample_spread_offsets(spread_rad: float, rng: RandomNumberGenerator = null) -> Vector2:
	if spread_rad <= 0.0:
		return Vector2.ZERO
	var angle: float = rng.randf_range(0.0, TAU) if rng != null else randf_range(0.0, TAU)
	var u: float = rng.randf() if rng != null else randf()
	var mag: float = sqrt(u) * spread_rad
	return Vector2(cos(angle) * mag, sin(angle) * mag)


static func compute_distance_damage_mult(
	distance: float,
	close_range_mult: float = 0.0,
	point_blank_mult: float = 0.0
) -> float:
	var bonus: float = 0.0
	if distance >= 0.0:
		if close_range_mult > 0.0 and distance <= CLOSE_RANGE_DISTANCE:
			bonus += close_range_mult
		if point_blank_mult > 0.0 and distance <= POINT_BLANK_DISTANCE:
			bonus += point_blank_mult
	return 1.0 + bonus


## Multiplicador de daño por distancia: 1 hasta `falloff.x` m, baja lineal hasta `falloff.z` en `falloff.y` m.
## Sin caída si `falloff.y <= falloff.x`.
static func range_falloff_mult(distance: float, falloff: Vector3) -> float:
	if falloff.y <= falloff.x or distance <= falloff.x:
		return 1.0
	var t: float = clampf((distance - falloff.x) / (falloff.y - falloff.x), 0.0, 1.0)
	return lerpf(1.0, clampf(falloff.z, 0.0, 1.0), t)


static func resolve_hitscan_ray(
	space_state: PhysicsDirectSpaceState3D,
	fire_origin: Vector3,
	fire_dir: Vector3,
	max_range: float,
	exclude_rids: Array[RID],
	shooter_id: StringName,
	weapon_id: StringName,
	damage: float,
	emit_mid_shot: bool = true,
	pierce_count: int = 0,
	close_range_damage_mult: float = 0.0,
	point_blank_damage_mult: float = 0.0,
	falloff: Vector3 = Vector3.ZERO
) -> Dictionary:
	var dir_norm: Vector3 = fire_dir.normalized()
	var fire_end: Vector3 = fire_origin + dir_norm * max_range
	var max_entity_hits: int = 1 + maxi(0, pierce_count)

	var local_excludes: Array[RID] = exclude_rids.duplicate()
	var cur_origin: Vector3 = fire_origin
	var hit_any: bool = false
	var hit_entity: bool = false
	var mid_hit: bool = false
	var impact_pos: Vector3 = fire_end
	var entities_hit: int = 0
	var blocked_by_geometry: bool = false

	while entities_hit < max_entity_hits:
		var hit: Dictionary = ObstacleProbeUtils.cast_ray(
			space_state, cur_origin, fire_end, local_excludes, HITSCAN_COLLISION_MASK
		)
		if hit.is_empty():
			break

		hit_any = true
		impact_pos = hit["position"] as Vector3
		var collider: Object = hit["collider"]
		var is_base_struct: bool = (collider is Node) and (collider as Node).is_in_group(EntityTags.GROUP_BASE_STRUCTURE)
		if collider == null or is_base_struct or not collider.has_meta(EntityTags.META_ENTITY_ID):
			blocked_by_geometry = true
			break

		var target_id: StringName = collider.get_meta(EntityTags.META_ENTITY_ID)
		if target_id != shooter_id:
			hit_entity = true
			entities_hit += 1
			var hit_dist: float = fire_origin.distance_to(impact_pos)
			var applied_dmg: float = damage * compute_distance_damage_mult(
				hit_dist, close_range_damage_mult, point_blank_damage_mult
			) * range_falloff_mult(hit_dist, falloff)
			EventBus.damage_requested.emit(target_id, applied_dmg, shooter_id, impact_pos, false, weapon_id)

		if entities_hit >= max_entity_hits:
			break

		var hit_rid_var: Variant = hit.get("rid", null)
		if hit_rid_var is RID:
			var hit_rid: RID = hit_rid_var as RID
			if not local_excludes.has(hit_rid):
				local_excludes.append(hit_rid)
		elif collider is CollisionObject3D:
			var co_rid: RID = (collider as CollisionObject3D).get_rid()
			if not local_excludes.has(co_rid):
				local_excludes.append(co_rid)

		cur_origin = impact_pos + dir_norm * 0.08
		if (cur_origin - fire_origin).dot(dir_norm) >= max_range:
			break

	var mid_origin: Vector3 = cur_origin if entities_hit > 0 else fire_origin
	var effective_mid_range: float = 0.0
	if entities_hit < max_entity_hits:
		if blocked_by_geometry:
			effective_mid_range = maxf(0.0, mid_origin.distance_to(impact_pos))
		else:
			effective_mid_range = maxf(0.0, max_range - fire_origin.distance_to(mid_origin))

	var remaining_hits: int = max_entity_hits - entities_hit
	if emit_mid_shot and remaining_hits > 0 and effective_mid_range > 0.0:
		var mid_state := {"hits": 0, "pos": impact_pos}
		var mid_cb := func(hit_shooter_id: StringName, mid_pos: Vector3) -> void:
			if hit_shooter_id == shooter_id:
				mid_state["hits"] = int(mid_state["hits"]) + 1
				mid_state["pos"] = mid_pos
		EventBus.mid_shot_hit.connect(mid_cb)
		EventBus.mid_hitscan_requested.emit(shooter_id, mid_origin, dir_norm, weapon_id, effective_mid_range, damage, remaining_hits)
		EventBus.mid_shot_hit.disconnect(mid_cb)
		var mid_hits: int = int(mid_state["hits"])
		if mid_hits > 0:
			mid_hit = true
			hit_any = true
			hit_entity = true
			entities_hit += mid_hits
			impact_pos = mid_state["pos"] as Vector3

	return {
		"impact_pos": impact_pos,
		"hit_any": hit_any,
		"hit_entity": hit_entity,
		"mid_hit": mid_hit,
		"entities_hit": entities_hit,
	}


static func prepare_ranged_shot_params(
	runtime: RangedWeaponRuntime,
	stats: CombatStatsSnapshot,
	category: int,
	base_pellets: int,
	is_stationary: bool = false,
	damage_scale: float = 1.0,
	extra_damage_bonus: float = 0.0,
	min_spread_deg: float = 0.02
) -> Dictionary:
	var empower_bonus: float = maxf(0.0, extra_damage_bonus)
	if stats.post_reload_damage_mult > 0.0 and runtime.consume_post_reload_empower():
		empower_bonus += stats.post_reload_damage_mult
	if stats.low_mag_damage_mult > 0.0 and runtime.is_low_mag_before_fired():
		empower_bonus += stats.low_mag_damage_mult
	var dmg_mult: float = stats.get_ranged_damage_mult(category, is_stationary) * (1.0 + empower_bonus)
	var shot_damage: float = runtime.effective_damage * dmg_mult * maxf(0.0, damage_scale)
	return {
		"damage": shot_damage,
		"max_range": runtime.effective_max_range,
		"pellet_count": maxi(1, base_pellets + stats.get_pellets_bonus(category)),
		"pierce_count": stats.get_pierce_count(category),
		"spread_rad": runtime.get_spread_rad(stats.get_spread_mult(category), min_spread_deg, is_stationary),
	}


static func emit_shot_fired(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	max_range: float,
	damage: float,
	pierce_count: int = 0
) -> void:
	EventBus.shot_fired.emit(
		shooter_id,
		origin,
		direction,
		weapon_id,
		max_range,
		damage,
		1 + maxi(0, pierce_count)
	)


static func dispatch_projectile_shot(
	shooter_id: StringName,
	origin: Vector3,
	direction: Vector3,
	weapon_id: StringName,
	damage: float,
	max_range: float,
	pierce_count: int,
	exclude_rids: Array[RID]
) -> void:
	emit_shot_fired(shooter_id, origin, direction, weapon_id, max_range, damage, pierce_count)
	EventBus.projectile_spawn_requested.emit(
		shooter_id,
		origin,
		direction,
		weapon_id,
		damage,
		max_range,
		exclude_rids
	)


static func fire_hitscan_pellet(
	space_state: PhysicsDirectSpaceState3D,
	fire_origin: Vector3,
	fire_dir: Vector3,
	shot_params: Dictionary,
	exclude_rids: Array[RID],
	shooter_id: StringName,
	weapon_id: StringName,
	stats: CombatStatsSnapshot,
	emit_shot_event: bool = false
) -> Dictionary:
	var max_range: float = float(shot_params["max_range"])
	var shot_damage: float = float(shot_params["damage"])
	var pierce_count: int = int(shot_params["pierce_count"])
	if emit_shot_event:
		emit_shot_fired(shooter_id, fire_origin, fire_dir, weapon_id, max_range, shot_damage, pierce_count)
	return resolve_hitscan_ray(
		space_state,
		fire_origin,
		fire_dir,
		max_range,
		exclude_rids,
		shooter_id,
		weapon_id,
		shot_damage,
		true,
		pierce_count,
		stats.close_range_damage_mult,
		stats.point_blank_damage_mult,
		shot_params.get("falloff", Vector3.ZERO) as Vector3
	)

