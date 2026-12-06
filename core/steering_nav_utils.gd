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


static func compute_vault_peak_y(
	start_y: float,
	end_y: float,
	barrier_top_y: float,
	arc_height: float
) -> float:
	return maxf(start_y, maxf(end_y, barrier_top_y)) + arc_height


## Fracciones del progreso (0..1) del vuelco: choque -> remonte hasta el borde -> vuelco y caída.
const TUMBLE_IMPACT_END: float = 0.20
const TUMBLE_TOP_END: float = 0.50
## Fracción del recorrido horizontal recorrida al estar sobre el borde.
const TUMBLE_TOP_REACH: float = 0.52


## Trayectoria de "chocar, pasar y caer" sobre un obstáculo (sin salto balístico):
## 1) choque: se frena y rebota un poco hacia atrás, 2) remonte: sube lento hasta el borde,
## 3) vuelco: cruza el borde y 4) cae con aceleración de gravedad hasta el aterrizaje.
static func compute_tumble_position(
	start_pos: Vector3,
	end_pos: Vector3,
	barrier_top_y: float,
	progress: float
) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var top_y: float = maxf(barrier_top_y + 0.12, maxf(start_pos.y, end_pos.y))
	var h: float
	var y: float
	if t < TUMBLE_IMPACT_END:
		h = -0.05 * sin(t / TUMBLE_IMPACT_END * PI)
		y = start_pos.y
	elif t < TUMBLE_TOP_END:
		var u: float = (t - TUMBLE_IMPACT_END) / (TUMBLE_TOP_END - TUMBLE_IMPACT_END)
		h = TUMBLE_TOP_REACH * (u * u * (3.0 - 2.0 * u))
		y = lerpf(start_pos.y, top_y, 1.0 - pow(1.0 - u, 2.0))
	else:
		var u2: float = (t - TUMBLE_TOP_END) / (1.0 - TUMBLE_TOP_END)
		h = lerpf(TUMBLE_TOP_REACH, 1.0, 1.0 - pow(1.0 - u2, 1.5))
		y = lerpf(top_y, end_pos.y, u2 * u2)
	var xz: Vector3 = start_pos.lerp(end_pos, h)
	return Vector3(xz.x, y, xz.z)


## Paso por encima de un obstáculo de un zombi pesado: sube sin prisa hasta el borde, lo cruza y baja
## hasta el suelo sin rebote ni caída (a diferencia de `compute_tumble_position`).
static func compute_step_over_position(
	start_pos: Vector3,
	end_pos: Vector3,
	barrier_top_y: float,
	progress: float
) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var peak_y: float = maxf(barrier_top_y + 0.05, maxf(start_pos.y, end_pos.y))
	var rise: float = smoothstep(0.0, 0.38, t)
	var drop: float = smoothstep(0.62, 1.0, t)
	var y: float = lerpf(start_pos.y, peak_y, rise)
	y = lerpf(y, end_pos.y, drop)
	var h: float = smoothstep(0.12, 0.88, t)
	var xz: Vector3 = start_pos.lerp(end_pos, h)
	return Vector3(xz.x, y, xz.z)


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
