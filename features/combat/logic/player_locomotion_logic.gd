class_name PlayerLocomotionLogic
extends RefCounted

## Lógica pura de locomoción, postura, visibilidad de sigilo y ruido de pasos del jugador.
## Sin dependencias de nodos 3D ni escena.

const STAND_CAPSULE_HEIGHT: float = 1.75
const CROUCH_CAPSULE_HEIGHT: float = 1.18
const SPRINT_NOISE_INTERVAL: float = 0.42
const WALK_NOISE_INTERVAL: float = 0.58
const CROUCH_NOISE_INTERVAL: float = 0.78
const SPRINT_NOISE_RADIUS: float = 11.0
const WALK_NOISE_RADIUS: float = 4.2
const CROUCH_NOISE_RADIUS: float = 1.4

var sprint_noise_timer: float = 0.0
var walk_noise_timer: float = 0.0


func reset() -> void:
	sprint_noise_timer = 0.0
	walk_noise_timer = 0.0


static func compute_wish_dir(cam_fwd: Vector3, cam_right: Vector3, move_axes: Vector2) -> Vector3:
	var wish_dir: Vector3 = cam_right * move_axes.x - cam_fwd * move_axes.y
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()
	return wish_dir


static func compute_target_velocity(
	wish_dir: Vector3,
	is_crouching: bool,
	is_aiming: bool,
	is_sprinting: bool,
	base_walk_speed: float,
	base_crouch_speed: float,
	base_aim_walk_speed: float,
	base_sprint_speed: float,
	walk_speed_mult: float,
	sprint_speed_mult: float
) -> Vector3:
	var target_speed: float = base_walk_speed * walk_speed_mult
	if is_crouching:
		target_speed = base_crouch_speed * walk_speed_mult
	elif is_aiming:
		target_speed = base_aim_walk_speed * walk_speed_mult
	elif is_sprinting:
		target_speed = base_sprint_speed * sprint_speed_mult
	return wish_dir * target_speed


static func compute_stealth_visibility(is_crouching: bool, is_sprinting: bool, flashlight_on: bool) -> float:
	if is_crouching:
		return 0.78 if flashlight_on else 0.55
	return 1.12 if (is_sprinting or flashlight_on) else 1.0


static func compute_dodge_ready_ratio(dodge: DodgeLogic) -> float:
	if dodge == null or dodge.can_dodge():
		return 1.0
	return clampf(1.0 - dodge.cooldown_remaining / maxf(0.1, dodge.cooldown_duration), 0.0, 0.99)


func step_footstep_noise(
	delta: float,
	is_sprinting: bool,
	flat_speed: float,
	is_dodging: bool,
	is_crouching: bool,
	noise_mult: float
) -> float:
	## Actualiza temporizadores de pasos y devuelve el radio de ruido a emitir (> 0) o -1 si no toca.
	if is_sprinting:
		walk_noise_timer = 0.0
		sprint_noise_timer -= delta
		if sprint_noise_timer <= 0.0:
			sprint_noise_timer = SPRINT_NOISE_INTERVAL
			return SPRINT_NOISE_RADIUS * noise_mult
		return -1.0

	if flat_speed > 0.8 and not is_dodging:
		sprint_noise_timer = 0.0
		walk_noise_timer -= delta
		if walk_noise_timer <= 0.0:
			walk_noise_timer = CROUCH_NOISE_INTERVAL if is_crouching else WALK_NOISE_INTERVAL
			var base_radius: float = CROUCH_NOISE_RADIUS if is_crouching else WALK_NOISE_RADIUS
			return base_radius * noise_mult
		return -1.0

	reset()
	return -1.0
