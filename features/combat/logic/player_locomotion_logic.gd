class_name PlayerLocomotionLogic
extends RefCounted

## Lógica pura de locomoción, postura, visibilidad de sigilo y ruido de pasos del jugador.
## Sin dependencias de nodos 3D ni escena.

const STAND_CAPSULE_HEIGHT: float = 1.75
const CROUCH_CAPSULE_HEIGHT: float = EntityTags.CAPSULE_CROUCH_HEIGHT
const SPRINT_NOISE_INTERVAL: float = 0.42
const WALK_NOISE_INTERVAL: float = 0.58
const CROUCH_NOISE_INTERVAL: float = 0.78
const SPRINT_NOISE_RADIUS: float = EntityTags.FOOTSTEP_NOISE_SPRINT
const WALK_NOISE_RADIUS: float = EntityTags.FOOTSTEP_NOISE_WALK
const CROUCH_NOISE_RADIUS: float = EntityTags.FOOTSTEP_NOISE_CROUCH
const STATIONARY_SPEED_THRESHOLD: float = 0.25
const ON_KILL_MOBILITY_DURATION: float = 4.0
const POST_DODGE_EMPOWER_DURATION: float = 6.0

var sprint_noise_timer: float = 0.0
var walk_noise_timer: float = 0.0
var on_kill_boost_timer: float = 0.0
var post_dodge_shots_remaining: int = 0
var post_dodge_timer: float = 0.0


func reset_noise_timers() -> void:
	sprint_noise_timer = 0.0
	walk_noise_timer = 0.0


func reset() -> void:
	reset_noise_timers()
	on_kill_boost_timer = 0.0
	post_dodge_shots_remaining = 0
	post_dodge_timer = 0.0


func trigger_on_kill_boost() -> void:
	on_kill_boost_timer = ON_KILL_MOBILITY_DURATION


func trigger_post_dodge_empower(shots: int) -> void:
	if shots <= 0:
		return
	post_dodge_shots_remaining = shots
	post_dodge_timer = POST_DODGE_EMPOWER_DURATION


func consume_post_dodge_empower() -> bool:
	if post_dodge_shots_remaining <= 0 or post_dodge_timer <= 0.0:
		return false
	post_dodge_shots_remaining -= 1
	if post_dodge_shots_remaining <= 0:
		post_dodge_timer = 0.0
	return true


func step_timers(delta: float) -> void:
	if delta <= 0.0:
		return
	if on_kill_boost_timer > 0.0:
		on_kill_boost_timer = maxf(0.0, on_kill_boost_timer - delta)
	if post_dodge_timer > 0.0:
		post_dodge_timer = maxf(0.0, post_dodge_timer - delta)
		if post_dodge_timer <= 0.0:
			post_dodge_shots_remaining = 0


func get_effective_mobility_mult(base_mobility_mult: float, on_kill_bonus: float) -> float:
	if on_kill_boost_timer > 0.0 and on_kill_bonus > 0.0:
		return base_mobility_mult * (1.0 + on_kill_bonus)
	return base_mobility_mult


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
	mobility_mult: float
) -> Vector3:
	var target_speed: float = base_walk_speed * mobility_mult
	if is_crouching:
		target_speed = base_crouch_speed * mobility_mult
	elif is_aiming:
		target_speed = base_aim_walk_speed * mobility_mult
	elif is_sprinting:
		target_speed = base_sprint_speed * mobility_mult
	return wish_dir * target_speed


static func compute_stealth_visibility(is_crouching: bool, is_sprinting: bool, flashlight_on: bool) -> float:
	return EntityTags.compute_stealth_visibility(is_crouching, is_sprinting, flashlight_on)


static func can_sprint(
	wants_sprint: bool,
	is_aiming: bool,
	is_crouching: bool,
	is_dodging: bool,
	is_reloading: bool,
	wish_dir: Vector3
) -> bool:
	return (
		wants_sprint
		and not is_aiming
		and not is_crouching
		and not is_dodging
		and not is_reloading
		and wish_dir.length_squared() > 0.01
	)


static func resolve_dodge_fallback_dir(cam_fwd: Vector3, visual_fwd: Vector3) -> Vector3:
	var back_cam: Vector3 = MathUtils.flat_direction(-cam_fwd)
	if back_cam != Vector3.ZERO:
		return back_cam
	var back_vis: Vector3 = MathUtils.flat_direction(-visual_fwd)
	if back_vis != Vector3.ZERO:
		return back_vis
	return Vector3.BACK


static func is_stationary(flat_speed: float, is_dodging: bool, move_axes: Vector2 = Vector2.ZERO) -> bool:
	return (not is_dodging) and flat_speed <= STATIONARY_SPEED_THRESHOLD and move_axes.length_squared() <= 0.01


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

	reset_noise_timers()
	return -1.0
