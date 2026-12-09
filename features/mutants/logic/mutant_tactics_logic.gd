class_name MutantTacticsLogic
extends RefCounted

## Gestión de roles tácticos de horda por objetivo (frente, flancos, retaguardia),
## reasignación dinámica en multi-objetivo y quiebres laterales para infectados ágiles.


static func assign_initial_traits(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	config: MutantHordeConfigData
) -> void:
	rec.agile_dodger = arch.can_sidestep and (_hash_unit(rec.mutant_id, 17) < config.agile_dodger_ratio)
	rec.sidestep_dir = 1.0 if (posmod(rec.mutant_id.hash(), 2) == 0) else -1.0
	if not arch.can_flank:
		rec.tactical_role = MutantRecord.TacticalRole.FRONT
		return
	var r: float = _hash_unit(rec.mutant_id, 53)
	var front_cut: float = config.front_ratio
	var left_cut: float = front_cut + config.flank_ratio * 0.5
	var right_cut: float = front_cut + config.flank_ratio
	if r < front_cut:
		rec.tactical_role = MutantRecord.TacticalRole.FRONT
	elif r < left_cut:
		rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
	elif r < right_cut:
		rec.tactical_role = MutantRecord.TacticalRole.FLANK_RIGHT
	else:
		rec.tactical_role = MutantRecord.TacticalRole.ENCIRCLE


static func ensure_role_for_target(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	target_id: StringName,
	records: Dictionary,
	config: MutantHordeConfigData
) -> void:
	if not arch.can_flank:
		rec.tactical_role = MutantRecord.TacticalRole.FRONT
		rec.last_assigned_target_id = target_id
		return
	if target_id == &"":
		return
	if rec.last_assigned_target_id == target_id:
		return

	rec.last_assigned_target_id = target_id
	rec.sidestep_timer = 0.0
	rec.barrier_pressure_timer = 0.0

	# Equilibrar roles entre los mutados vivos que persiguen al mismo objetivo
	var counts: Dictionary = {
		MutantRecord.TacticalRole.FRONT: 0,
		MutantRecord.TacticalRole.FLANK_LEFT: 0,
		MutantRecord.TacticalRole.FLANK_RIGHT: 0,
		MutantRecord.TacticalRole.ENCIRCLE: 0,
	}
	var total_on_target: int = 0
	for other_var: Variant in records.values():
		var other := other_var as MutantRecord
		if other == null or other.is_dead or other == rec:
			continue
		if other.target_id == target_id:
			var r_val: int = int(other.tactical_role)
			counts[r_val] = int(counts.get(r_val, 0)) + 1
			total_on_target += 1

	var norm: float = float(maxi(1, total_on_target + 1))
	var targets_pct: Dictionary = {
		MutantRecord.TacticalRole.FRONT: maxf(0.05, config.front_ratio),
		MutantRecord.TacticalRole.FLANK_LEFT: maxf(0.05, config.flank_ratio * 0.5),
		MutantRecord.TacticalRole.FLANK_RIGHT: maxf(0.05, config.flank_ratio * 0.5),
		MutantRecord.TacticalRole.ENCIRCLE: maxf(0.05, config.encircle_ratio),
	}

	var best_role: MutantRecord.TacticalRole = MutantRecord.TacticalRole.FRONT
	var best_deficit: float = -INF
	var tie_bias: float = _hash_unit(rec.mutant_id, 91) * 0.02
	for role_key: int in [
		MutantRecord.TacticalRole.FRONT,
		MutantRecord.TacticalRole.FLANK_LEFT,
		MutantRecord.TacticalRole.FLANK_RIGHT,
		MutantRecord.TacticalRole.ENCIRCLE,
	]:
		var desired_count: float = float(targets_pct[role_key]) * norm
		var deficit: float = desired_count - float(counts.get(role_key, 0))
		if role_key == int(rec.tactical_role):
			deficit += tie_bias
		if deficit > best_deficit:
			best_deficit = deficit
			best_role = role_key as MutantRecord.TacticalRole

	rec.tactical_role = best_role


static func rotate_role_on_stuck(rec: MutantRecord, arch: MutantArchetypeData) -> void:
	if not arch.can_flank:
		return
	match rec.tactical_role:
		MutantRecord.TacticalRole.FLANK_LEFT:
			rec.tactical_role = MutantRecord.TacticalRole.FLANK_RIGHT
		MutantRecord.TacticalRole.FLANK_RIGHT:
			rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT
		MutantRecord.TacticalRole.ENCIRCLE:
			rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT if (posmod(rec.mutant_id.hash(), 2) == 0) else MutantRecord.TacticalRole.FLANK_RIGHT
		MutantRecord.TacticalRole.FRONT:
			rec.tactical_role = MutantRecord.TacticalRole.FLANK_LEFT if (posmod(rec.mutant_id.hash(), 2) == 0) else MutantRecord.TacticalRole.FLANK_RIGHT


static func compute_approach_point(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	target_pos: Vector3,
	config: MutantHordeConfigData
) -> Vector3:
	if not arch.can_flank or rec.is_dismembered or rec.tactical_role == MutantRecord.TacticalRole.FRONT:
		return target_pos

	var from_target := Vector3(rec.position.x - target_pos.x, 0.0, rec.position.z - target_pos.z)
	var dist: float = from_target.length()
	if dist <= config.close_collapse_distance or dist < 0.05:
		return target_pos

	var radial_dir: Vector3 = from_target / dist
	var collapse_span: float = maxf(2.0, config.close_collapse_distance + 5.5)
	var blend: float = clampf((dist - config.close_collapse_distance) / (collapse_span - config.close_collapse_distance), 0.0, 1.0)
	var angle_rad: float = 0.0
	var max_offset: float = config.flank_orbit_max_offset

	match rec.tactical_role:
		MutantRecord.TacticalRole.FLANK_LEFT:
			angle_rad = deg_to_rad(config.flank_angle_deg)
		MutantRecord.TacticalRole.FLANK_RIGHT:
			angle_rad = -deg_to_rad(config.flank_angle_deg)
		MutantRecord.TacticalRole.ENCIRCLE:
			var side_sign: float = 1.0 if (posmod(rec.mutant_id.hash(), 2) == 0) else -1.0
			angle_rad = deg_to_rad(config.encircle_angle_deg) * side_sign
			max_offset = config.encircle_orbit_max_offset

	var orbit_dir: Vector3 = radial_dir.rotated(Vector3.UP, angle_rad)
	var orbit_radius: float = minf(max_offset, dist * 0.58) * blend
	return target_pos + orbit_dir * orbit_radius


static func step_agile_sidestep(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	to_target_dir: Vector3,
	dist: float,
	dt: float,
	is_aimed_at: bool,
	sensor: Dictionary,
	config: MutantHordeConfigData
) -> Vector3:
	if rec.sidestep_cooldown > 0.0:
		rec.sidestep_cooldown = maxf(0.0, rec.sidestep_cooldown - dt)

	if not arch.can_sidestep or not rec.agile_dodger or rec.is_dismembered:
		rec.sidestep_timer = 0.0
		return Vector3.ZERO

	if rec.sidestep_timer <= 0.0 and rec.sidestep_cooldown <= 0.0:
		var in_band: bool = (dist >= config.sidestep_trigger_min_dist and dist <= config.sidestep_trigger_max_dist)
		var autonomous_juke: bool = (dist <= config.sidestep_trigger_max_dist * 0.62)
		if in_band and (is_aimed_at or autonomous_juke):
			var left_blocked: bool = bool(sensor.get("left_blocked", false))
			var right_blocked: bool = bool(sensor.get("right_blocked", false))
			if not (left_blocked and right_blocked):
				if left_blocked:
					rec.sidestep_dir = 1.0
				elif right_blocked:
					rec.sidestep_dir = -1.0
				else:
					rec.sidestep_dir = -rec.sidestep_dir
				rec.sidestep_timer = config.sidestep_duration
				rec.sidestep_cooldown = config.sidestep_cooldown

	if rec.sidestep_timer > 0.0:
		rec.sidestep_timer = maxf(0.0, rec.sidestep_timer - dt)
		var flat_dir: Vector3 = MathUtils.flat_direction(to_target_dir)
		if flat_dir.length_squared() > 0.001:
			# Vector perpendicular en XZ (+dir derecha, -dir izquierda)
			var right_vec := Vector3(-flat_dir.z, 0.0, flat_dir.x)
			return right_vec * (rec.sidestep_dir * config.sidestep_lateral_weight)

	return Vector3.ZERO


static func _hash_unit(id_val: StringName, salt: int) -> float:
	var h: int = id_val.hash() ^ (salt * 48611)
	return float(posmod(h, 1000)) / 1000.0
