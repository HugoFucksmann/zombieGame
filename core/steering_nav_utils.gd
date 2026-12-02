class_name SteeringNavUtils
extends RefCounted

## Primitivas matemáticas puras de navegación compartidas entre módulos (zombis y acompañantes):
## - Selección de desvío lateral ante muros con memoria de giro.
## - Detección de atasco por progreso espacial mínimo.
## - Separación suave entre agentes y arco cinemático de salto sobre rejas.


static func pick_clear_turn_dir(
	left_blocked: bool,
	right_blocked: bool,
	current_turn_dir: float,
	commit_timer: float,
	preferred_turn_dir: float
) -> float:
	if left_blocked and not right_blocked:
		return 1.0
	if right_blocked and not left_blocked:
		return -1.0
	if commit_timer > 0.0 and absf(current_turn_dir) > 0.5:
		return current_turn_dir
	return -1.0 if preferred_turn_dir < 0.0 else 1.0


static func compute_wall_avoid_steer(
	flat_desired: Vector3,
	center_blocked: bool,
	left_blocked: bool,
	right_blocked: bool,
	turn_dir: float,
	steer_weight: float,
	stuck_escape_timer: float
) -> Vector3:
	var right_vec := Vector3(-flat_desired.z, 0.0, flat_desired.x)
	if center_blocked or left_blocked or right_blocked:
		var strength: float = steer_weight if center_blocked else (steer_weight * 0.65)
		return right_vec * (turn_dir * strength)
	if stuck_escape_timer > 0.0 and absf(turn_dir) > 0.1:
		return right_vec * (turn_dir * steer_weight * 0.85)
	return Vector3.ZERO


static func check_stuck_progress(
	pos: Vector3,
	anchor_pos: Vector3,
	stuck_timer: float,
	dt: float,
	timeout_sec: float,
	min_progress: float
) -> Dictionary:
	var next_timer: float = stuck_timer + dt
	if next_timer < timeout_sec:
		return {
			"stalled": false,
			"stuck_timer": next_timer,
			"anchor_pos": anchor_pos,
		}

	var moved_sq: float = SimLod.flat_distance_sq(pos, anchor_pos)
	var stalled: bool = moved_sq < (min_progress * min_progress)
	return {
		"stalled": stalled,
		"stuck_timer": 0.0,
		"anchor_pos": pos,
	}


static func flip_or_pick_turn_dir(current_turn_dir: float, fallback_dir: float) -> float:
	if absf(current_turn_dir) > 0.5:
		return -current_turn_dir
	return -1.0 if fallback_dir < 0.0 else 1.0


static func compute_separation_from_points(
	pos: Vector3,
	other_positions: Array[Vector3],
	min_dist: float
) -> Vector3:
	if min_dist <= 0.01 or other_positions.is_empty():
		return Vector3.ZERO
	var sep := Vector3.ZERO
	var min_sq: float = min_dist * min_dist
	for other: Vector3 in other_positions:
		var diff := Vector3(pos.x - other.x, 0.0, pos.z - other.z)
		var d_sq: float = diff.length_squared()
		if d_sq >= min_sq:
			continue
		if d_sq <= 0.0004:
			sep += Vector3(0.8, 0.0, 0.6)
			continue
		var d: float = sqrt(d_sq)
		var push: float = (min_dist - d) / min_dist
		sep += (diff / d) * (push * push * 1.45)
	return sep


static func compute_vault_peak_y(
	start_y: float,
	end_y: float,
	barrier_top_y: float,
	arc_height: float
) -> float:
	return maxf(start_y, maxf(end_y, barrier_top_y)) + arc_height


static func compute_vault_arc_position(
	start_pos: Vector3,
	end_pos: Vector3,
	peak_y: float,
	progress: float
) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var xz: Vector3 = start_pos.lerp(end_pos, t)
	var base_y: float = lerpf(start_pos.y, end_pos.y, t)
	var arc_lift: float = maxf(0.0, peak_y - base_y) * sin(t * PI)
	return Vector3(xz.x, base_y + arc_lift, xz.z)
