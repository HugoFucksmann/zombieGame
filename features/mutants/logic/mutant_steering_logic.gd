class_name MutantSteeringLogic
extends RefCounted

## Steering local puro: fusiona dirección objetivo, rodeo de muros con memoria,
## separación espacial, paso lateral ágil, detección de atasco y respeto a zona segura.


static func update_stuck_detector(
	rec: MutantRecord,
	dt: float,
	config: MutantHordeConfigData
) -> bool:
	if rec.stuck_escape_timer > 0.0:
		rec.stuck_escape_timer = maxf(0.0, rec.stuck_escape_timer - dt)

	if not MutantStateMachine.can_move(rec.ai_state) or rec.desired_velocity.length_squared() < 0.16:
		rec.stuck_timer = 0.0
		rec.stuck_anchor_pos = rec.position
		return false

	var progress: Dictionary = SteeringNavUtils.check_stuck_progress(
		rec.position,
		rec.stuck_anchor_pos,
		rec.stuck_timer,
		dt,
		config.stuck_timeout_sec,
		config.stuck_min_progress
	)
	rec.stuck_timer = float(progress["stuck_timer"])
	rec.stuck_anchor_pos = progress["anchor_pos"] as Vector3

	if bool(progress["stalled"]):
		var fallback_dir: float = 1.0 if (posmod(rec.mutant_id.hash(), 2) == 0) else -1.0
		rec.avoid_turn_dir = SteeringNavUtils.flip_or_pick_turn_dir(rec.avoid_turn_dir, fallback_dir)
		rec.avoid_commit_timer = maxf(rec.avoid_commit_timer, config.stuck_escape_duration)
		rec.stuck_escape_timer = config.stuck_escape_duration
		return true

	return false


static func compute_move_velocity(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	desired_dir: Vector3,
	base_speed: float,
	separation: Vector3,
	sidestep_vec: Vector3,
	sensor: Dictionary,
	is_light_lod: bool,
	config: MutantHordeConfigData,
	dt: float
) -> Dictionary:
	if rec.avoid_commit_timer > 0.0:
		rec.avoid_commit_timer = maxf(0.0, rec.avoid_commit_timer - dt)
		if rec.avoid_commit_timer <= 0.0:
			rec.avoid_turn_dir = 0.0

	var flat_desired: Vector3 = MathUtils.flat_direction(desired_dir)
	if flat_desired.length_squared() < 0.001 or base_speed <= 0.01:
		return {"velocity": Vector3.ZERO, "yaw": rec.yaw, "pressing_vaultable": false}

	var right_vec := Vector3(-flat_desired.z, 0.0, flat_desired.x)
	var obstacle_steer := Vector3.ZERO
	var pressing_vaultable: bool = false

	var center_blocked: bool = bool(sensor.get("center_blocked", false))
	var left_blocked: bool = bool(sensor.get("left_blocked", false))
	var right_blocked: bool = bool(sensor.get("right_blocked", false))
	var is_vaultable: bool = bool(sensor.get("is_vaultable", false))

	# Cruzable: salteable clásico o escalable alto medido (dentro del techo duro de su arquetipo)
	var crossable: bool = is_vaultable or MutantVaultLogic.is_climb_candidate(arch, sensor)
	if arch.steps_over_obstacles and not rec.is_dismembered and center_blocked and MutantVaultLogic.is_climb_candidate(arch, sensor):
		# Pesado: rodea el obstáculo si es corto; si es largo, presiona para pasar por encima sin volcarse
		var around: float = MutantVaultLogic.step_around_dir(sensor, config)
		if around != 0.0:
			if rec.avoid_commit_timer > 0.0 and rec.avoid_turn_dir != 0.0:
				around = rec.avoid_turn_dir
			rec.avoid_turn_dir = around
			rec.avoid_commit_timer = maxf(rec.avoid_commit_timer, config.avoid_commit_duration)
			obstacle_steer = right_vec * (around * config.avoid_steer_weight * 2.0)
		elif not MutantVaultLogic.is_far_hit(sensor):
			pressing_vaultable = true
	elif crossable and center_blocked and arch.can_vault and not rec.is_dismembered:
		# Si es flanqueador y un costado está libre, intenta rodear la reja; si no, presiona contra ella
		var is_flanker: bool = (rec.tactical_role != MutantRecord.TacticalRole.FRONT)
		# Un obstáculo medio no se esquiva: todos chocan contra él y se vuelcan por encima
		# ...ni uno alto que ya alcanza (base + agilidad + pila de mutados detrás): se salta, no se rodea
		var hop_alone: bool = MutantVaultLogic.is_hoppable_alone(arch, sensor)
		var reachable: bool = float(sensor.get("barrier_height", -1.0)) <= MutantVaultLogic.climb_reach(rec, arch, rec.last_crowd_behind, config)
		if is_flanker and not hop_alone and not reachable and (not left_blocked or not right_blocked):
			var flank_dir: float = _pick_turn_dir(rec, left_blocked, right_blocked)
			rec.avoid_turn_dir = flank_dir
			rec.avoid_commit_timer = config.avoid_commit_duration * 0.75
			obstacle_steer = right_vec * (flank_dir * config.avoid_steer_weight)
		else:
			pressing_vaultable = true
	elif center_blocked or left_blocked or right_blocked:
		var turn_dir: float = _pick_turn_dir(rec, left_blocked, right_blocked)
		if center_blocked or rec.avoid_commit_timer <= 0.0:
			rec.avoid_turn_dir = turn_dir
			rec.avoid_commit_timer = config.avoid_commit_duration
		obstacle_steer = SteeringNavUtils.compute_wall_avoid_steer(
			flat_desired, center_blocked, left_blocked, right_blocked,
			rec.avoid_turn_dir, config.avoid_steer_weight, rec.stuck_escape_timer
		)
	elif rec.stuck_escape_timer > 0.0:
		obstacle_steer = SteeringNavUtils.compute_wall_avoid_steer(
			flat_desired, false, false, false,
			rec.avoid_turn_dir, config.avoid_steer_weight, rec.stuck_escape_timer
		)

	var sep_vec := Vector3(separation.x, 0.0, separation.z)
	var sep_weight: float = config.mid_separation_weight if is_light_lod else config.near_separation_weight
	var weighted_sep: Vector3 = sep_vec * sep_weight
	if is_light_lod:
		var max_sep_mag: float = config.mid_separation_max_speed_mult * 1.4
		if weighted_sep.length() > max_sep_mag:
			weighted_sep = weighted_sep.normalized() * max_sep_mag

	# Durante presión contra reja baja reducimos sidestep lateral para que el empuje sume masa
	var effective_sidestep: Vector3 = Vector3.ZERO if pressing_vaultable else sidestep_vec
	var combined: Vector3 = flat_desired + obstacle_steer + weighted_sep + effective_sidestep

	var final_dir: Vector3 = MathUtils.flat_direction(combined)
	if final_dir.length_squared() < 0.001:
		final_dir = flat_desired

	var speed_mult: float = config.sidestep_speed_mult if effective_sidestep.length_squared() > 0.01 else 1.0
	var final_vel: Vector3 = final_dir * (base_speed * speed_mult)
	if is_light_lod and final_vel.length() > base_speed * (1.0 + config.mid_separation_max_speed_mult):
		final_vel = final_vel.normalized() * (base_speed * (1.0 + config.mid_separation_max_speed_mult))

	# Al hacer paso lateral ágil sigue mirando hacia la amenaza; al rodear muro mira hacia el desvío
	var facing_dir: Vector3 = flat_desired if (effective_sidestep.length_squared() > 0.01 or pressing_vaultable) else final_dir
	var yaw: float = atan2(-facing_dir.x, -facing_dir.z)

	return {
		"velocity": final_vel,
		"yaw": yaw,
		"pressing_vaultable": pressing_vaultable,
	}


static func enforce_safe_zone_on_wander(
	rec: MutantRecord,
	vel: Vector3,
	safe_center: Vector3,
	safe_radius: float
) -> Vector3:
	if safe_radius <= 0.0 or rec.ai_state != MutantStateMachine.AiState.WANDER:
		return vel
	var from_safe := Vector3(rec.position.x - safe_center.x, 0.0, rec.position.z - safe_center.z)
	var min_safe: float = safe_radius + 1.5
	if from_safe.length_squared() <= (min_safe + 1.2) * (min_safe + 1.2):
		var out_dir: Vector3 = from_safe.normalized() if from_safe.length_squared() > 0.01 else Vector3(-sin(rec.yaw), 0.0, -cos(rec.yaw))
		var inward_proj: float = vel.dot(out_dir)
		if inward_proj < 0.0:
			var clamped: Vector3 = vel - out_dir * inward_proj + out_dir * 0.65
			return clamped
	return vel


static func _pick_turn_dir(rec: MutantRecord, left_blocked: bool, right_blocked: bool) -> float:
	var preferred: float = 1.0 if (posmod(rec.mutant_id.hash(), 2) == 0) else -1.0
	if rec.tactical_role == MutantRecord.TacticalRole.FLANK_LEFT:
		preferred = -1.0
	elif rec.tactical_role == MutantRecord.TacticalRole.FLANK_RIGHT:
		preferred = 1.0
	return SteeringNavUtils.pick_clear_turn_dir(
		left_blocked,
		right_blocked,
		rec.avoid_turn_dir,
		rec.avoid_commit_timer,
		preferred
	)
