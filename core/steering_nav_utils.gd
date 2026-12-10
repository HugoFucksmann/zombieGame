class_name SteeringNavUtils
extends RefCounted

## Primitivas matemáticas puras de navegación compartidas entre módulos (mutados y acompañantes):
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


static func hash_turn_dir(id: StringName) -> float:
	return 1.0 if (posmod(id.hash(), 2) == 0) else -1.0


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


static func compute_hazard_avoid_steer(
	pos: Vector3,
	flat_desired: Vector3,
	hazards: Array[Dictionary],
	preferred_turn_dir: float,
	margin: float = 0.65,
	lookahead: float = 2.20,
	weight: float = 2.60
) -> Dictionary:
	var total_steer := Vector3.ZERO
	var inside_or_edge: bool = false
	var chosen_turn: float = preferred_turn_dir
	if hazards.is_empty():
		return {"steer": Vector3.ZERO, "inside_or_edge": false, "turn_dir": chosen_turn}

	var has_desired: bool = flat_desired.length_squared() > 0.001
	var fwd: Vector3 = flat_desired.normalized() if has_desired else Vector3.ZERO
	var right_vec := Vector3(-fwd.z, 0.0, fwd.x) if has_desired else Vector3.RIGHT
	var fallback_side: float = -1.0 if preferred_turn_dir < 0.0 else 1.0

	for hz: Dictionary in hazards:
		var hpos: Vector3 = hz.get("pos", Vector3.ZERO) as Vector3
		var half_ext: float = maxf(0.25, float(hz.get("half_extent", 1.18)))
		var pad_ext: float = half_ext + maxf(0.15, margin)
		var dx: float = pos.x - hpos.x
		var dz: float = pos.z - hpos.z
		var ax: float = absf(dx)
		var az: float = absf(dz)

		# 1. Empuje directo si está dentro o rozando el borde de la trampa
		if ax < pad_ext and az < pad_ext:
			inside_or_edge = true
			var pen_x: float = pad_ext - ax
			var pen_z: float = pad_ext - az
			var push_dir := Vector3.ZERO
			if pen_x < pen_z:
				push_dir = Vector3(1.0 if dx >= 0.0 else -1.0, 0.0, 0.0)
			else:
				push_dir = Vector3(0.0, 0.0, 1.0 if dz >= 0.0 else -1.0)
			var urgency: float = clampf(maxf(pen_x, pen_z) / maxf(0.25, margin), 0.55, 1.65)
			total_steer += push_dir * (weight * urgency)
			continue

		if not has_desired:
			continue

		# 2. Lookahead sobre el corredor de avance para rodear la trampa antes de pisarla
		var rel_to_center := Vector3(hpos.x - pos.x, 0.0, hpos.z - pos.z)
		var forward_proj: float = rel_to_center.dot(fwd)
		var outer_reach: float = lookahead + pad_ext
		if forward_proj <= -pad_ext * 0.35 or forward_proj >= outer_reach:
			continue

		# Muestreo rápido de 3 puntos hacia adelante contra el AABB ampliado
		var hits_corridor: bool = false
		for frac: float in [0.35, 0.70, 1.0]:
			var probe: Vector3 = pos + fwd * (lookahead * frac)
			if absf(probe.x - hpos.x) < pad_ext and absf(probe.z - hpos.z) < pad_ext:
				hits_corridor = true
				break
		if not hits_corridor:
			continue

		var lateral_offset: float = rel_to_center.dot(right_vec)
		var side_sign: float = (-1.0 if lateral_offset > 0.0 else 1.0) if absf(lateral_offset) > 0.12 else fallback_side
		chosen_turn = side_sign
		var proximity: float = clampf(1.0 - maxf(0.0, forward_proj - pad_ext) / maxf(0.4, lookahead), 0.35, 1.15)
		total_steer += right_vec * (side_sign * weight * proximity)
		total_steer -= fwd * (weight * 0.42 * proximity)

	return {
		"steer": total_steer,
		"inside_or_edge": inside_or_edge,
		"turn_dir": chosen_turn,
	}


static func is_point_in_hazards(
	point: Vector3,
	hazards: Array[Dictionary],
	margin: float = 0.45
) -> bool:
	for hz: Dictionary in hazards:
		var hpos: Vector3 = hz.get("pos", Vector3.ZERO) as Vector3
		if absf(point.y - hpos.y) > 1.25:
			continue
		var half_ext: float = maxf(0.25, float(hz.get("half_extent", 1.18))) + maxf(0.0, margin)
		if absf(point.x - hpos.x) <= half_ext and absf(point.z - hpos.z) <= half_ext:
			return true
	return false
