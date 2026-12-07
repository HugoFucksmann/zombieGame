class_name CompanionSteeringLogic
extends RefCounted

## Navegación local de acompañantes:
## - Reutiliza SteeringNavUtils para rodeo de muros con memoria, atasco, separación y arco de salto.
## - Gestiona ciclo de salto sobre rejas bajas y casos límite (aborto o cancelación por muerte).

var avoid_turn_dir: float = 0.0
var avoid_commit_timer: float = 0.0
var stuck_timer: float = 0.0
var stuck_anchor_pos: Vector3 = Vector3.ZERO
var stuck_escape_timer: float = 0.0

var vault_start: Vector3 = Vector3.ZERO
var vault_end: Vector3 = Vector3.ZERO
var vault_peak_y: float = 0.0
var vault_progress: float = 0.0
var vault_duration: float = 0.48
var vault_cooldown_timer: float = 0.0


func reset_navigation(anchor_pos: Vector3) -> void:
	avoid_turn_dir = 0.0
	avoid_commit_timer = 0.0
	stuck_timer = 0.0
	stuck_anchor_pos = anchor_pos
	stuck_escape_timer = 0.0
	vault_progress = 0.0
	vault_cooldown_timer = 0.0


func tick_cooldowns(dt: float) -> void:
	if avoid_commit_timer > 0.0:
		avoid_commit_timer = maxf(0.0, avoid_commit_timer - dt)
		if avoid_commit_timer <= 0.0:
			avoid_turn_dir = 0.0
	if stuck_escape_timer > 0.0:
		stuck_escape_timer = maxf(0.0, stuck_escape_timer - dt)
	if vault_cooldown_timer > 0.0:
		vault_cooldown_timer = maxf(0.0, vault_cooldown_timer - dt)


func update_stuck_detector(
	pos: Vector3,
	desired_dir: Vector3,
	can_move: bool,
	char_id: StringName,
	config: CompanionAiConfigData,
	dt: float
) -> bool:
	if not can_move or desired_dir.length_squared() < 0.04:
		stuck_timer = 0.0
		stuck_anchor_pos = pos
		return false

	var progress: Dictionary = SteeringNavUtils.check_stuck_progress(
		pos,
		stuck_anchor_pos,
		stuck_timer,
		dt,
		config.stuck_timeout_sec,
		config.stuck_min_progress
	)
	stuck_timer = float(progress["stuck_timer"])
	stuck_anchor_pos = progress["anchor_pos"] as Vector3

	if bool(progress["stalled"]):
		var fallback: float = SteeringNavUtils.hash_turn_dir(char_id)
		avoid_turn_dir = SteeringNavUtils.flip_or_pick_turn_dir(avoid_turn_dir, fallback)
		avoid_commit_timer = maxf(avoid_commit_timer, config.stuck_escape_duration)
		stuck_escape_timer = config.stuck_escape_duration
		return true

	return false


func compute_move_velocity(
	pos: Vector3,
	desired_dir: Vector3,
	base_speed: float,
	leader_pos: Vector3,
	other_companion_positions: Array[Vector3],
	sensor: Dictionary,
	char_id: StringName,
	can_vault_now: bool,
	config: CompanionAiConfigData,
	hazards: Array[Dictionary] = []
) -> Dictionary:
	var sep_leader: Vector3 = SteeringNavUtils.compute_separation_from_points(pos, [leader_pos], config.leader_separation_radius)
	var sep_allies: Vector3 = SteeringNavUtils.compute_separation_from_points(pos, other_companion_positions, config.ally_separation_radius)
	var separation: Vector3 = (sep_leader + sep_allies) * config.separation_weight

	var flat_desired: Vector3 = MathUtils.flat_direction(desired_dir)
	var fallback_turn: float = SteeringNavUtils.hash_turn_dir(char_id)
	var preferred_turn: float = avoid_turn_dir if (avoid_commit_timer > 0.0 and absf(avoid_turn_dir) > 0.5) else fallback_turn
	var hazard_res: Dictionary = SteeringNavUtils.compute_hazard_avoid_steer(
		pos,
		flat_desired,
		hazards,
		preferred_turn,
		config.trap_avoid_margin,
		config.trap_avoid_lookahead,
		config.trap_avoid_weight
	)
	var hazard_steer: Vector3 = hazard_res["steer"] as Vector3
	var hazard_inside: bool = bool(hazard_res["inside_or_edge"])

	if flat_desired.length_squared() < 0.001 or base_speed <= 0.01:
		if hazard_inside and hazard_steer.length_squared() > 0.001:
			var escape_dir: Vector3 = MathUtils.flat_direction(hazard_steer + separation * 0.35)
			return {
				"velocity": escape_dir * maxf(base_speed, 4.2),
				"wants_vault": false,
			}
		var idle_vel: Vector3 = separation * (base_speed * 0.45)
		return {
			"velocity": Vector3(idle_vel.x, 0.0, idle_vel.z),
			"wants_vault": false,
		}

	var center_blocked: bool = bool(sensor.get("center_blocked", false))
	var left_blocked: bool = bool(sensor.get("left_blocked", false))
	var right_blocked: bool = bool(sensor.get("right_blocked", false))
	var is_vaultable: bool = bool(sensor.get("is_vaultable", false))
	var vault_landing_ok: bool = bool(sensor.get("vault_landing_ok", false))
	var landing_free: bool = bool(sensor.get("landing_free", false))

	var vault_land_pos: Vector3 = sensor.get("landing_pos", pos) as Vector3
	var vault_lands_in_hazard: bool = SteeringNavUtils.is_point_in_hazards(vault_land_pos, hazards, 0.45)

	if can_vault_now and vault_cooldown_timer <= 0.0 and is_vaultable and center_blocked and vault_landing_ok and landing_free and not vault_lands_in_hazard:
		return {
			"velocity": Vector3.ZERO,
			"wants_vault": true,
		}

	var obstacle_steer := Vector3.ZERO
	if center_blocked or left_blocked or right_blocked:
		var turn_dir: float = SteeringNavUtils.pick_clear_turn_dir(
			left_blocked, right_blocked, avoid_turn_dir, avoid_commit_timer, fallback_turn
		)
		if center_blocked or avoid_commit_timer <= 0.0:
			avoid_turn_dir = turn_dir
			avoid_commit_timer = config.avoid_commit_duration
		obstacle_steer = SteeringNavUtils.compute_wall_avoid_steer(
			flat_desired, center_blocked, left_blocked, right_blocked,
			avoid_turn_dir, config.avoid_steer_weight, stuck_escape_timer
		)
	elif stuck_escape_timer > 0.0:
		obstacle_steer = SteeringNavUtils.compute_wall_avoid_steer(
			flat_desired, false, false, false,
			avoid_turn_dir, config.avoid_steer_weight, stuck_escape_timer
		)

	if hazard_steer.length_squared() > 0.01 and avoid_commit_timer <= 0.0:
		avoid_turn_dir = float(hazard_res["turn_dir"])
		avoid_commit_timer = config.avoid_commit_duration * 0.75

	var combined: Vector3 = flat_desired + obstacle_steer + hazard_steer + separation
	var final_dir: Vector3 = MathUtils.flat_direction(combined)
	if final_dir.length_squared() < 0.001:
		final_dir = MathUtils.flat_direction(hazard_steer) if hazard_steer.length_squared() > 0.001 else flat_desired

	return {
		"velocity": final_dir * base_speed,
		"wants_vault": false,
	}


func start_vault(pos: Vector3, landing_pos: Vector3, barrier_top_y: float, config: CompanionAiConfigData) -> float:
	vault_start = pos
	vault_end = landing_pos
	vault_peak_y = SteeringNavUtils.compute_vault_peak_y(pos.y, landing_pos.y, barrier_top_y, config.vault_arc_height)
	vault_progress = 0.0
	vault_duration = maxf(0.20, config.vault_duration)
	var dir: Vector3 = MathUtils.flat_direction(landing_pos - pos)
	return atan2(-dir.x, -dir.z) if dir.length_squared() > 0.001 else 0.0


func step_vault(dt: float, config: CompanionAiConfigData) -> Dictionary:
	var dur: float = maxf(0.20, vault_duration)
	vault_progress = minf(1.0, vault_progress + dt / dur)
	var pos: Vector3 = SteeringNavUtils.compute_vault_arc_position(vault_start, vault_end, vault_peak_y, vault_progress)
	var finished: bool = (vault_progress >= 1.0)
	if finished:
		pos = vault_end
		vault_progress = 0.0
		vault_cooldown_timer = config.vault_cooldown_sec
	return {
		"finished": finished,
		"position": pos,
	}


func cancel_vault() -> void:
	vault_progress = 0.0
	vault_duration = 0.0
