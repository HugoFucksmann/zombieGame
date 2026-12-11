class_name CombatCameraLogic
extends RefCounted

## Lógica pura de cámara alta y lejana (isométrica, sin horizonte):
## - Exploración / melee: tercera persona cercana detrás del personaje.
## - Apuntado (clic derecho): zoom sobre el hombro más cerca y desplazamiento lateral según el arma.

var explore_fov: float = 40.0
var explore_distance: float = 18.0
var explore_lateral_offset: float = 0.0
var explore_height_offset: float = 0.5

var aim_fov: float = 40.0
var aim_distance: float = 18.0
var aim_lateral_offset: float = 0.0
var aim_height_offset: float = 0.5

var blend_speed: float = 12.0
var aim_alpha: float = 0.0
var crouch_alpha: float = 0.0
var sprint_alpha: float = 0.0
var crouch_height_drop: float = 0.44
var sprint_fov_bonus: float = 4.2
var bob_phase: float = 0.0
var bob_strength: float = 0.0

var recoil_pitch: float = 0.0
var recoil_decay: float = 11.0
## Temblor por impactos (0..1): sube con golpes, daño y disparos fuertes y baja solo. El desplazamiento crece con
## el cuadrado del trauma para que los golpes leves apenas muevan la cámara.
var trauma: float = 0.0
var trauma_decay: float = 2.2
var shake_max_offset: float = 0.32
var _shake_time: float = 0.0

var _current_aim_fov: float = 40.0
var _current_aim_distance: float = 18.0
var _current_aim_lateral: float = 0.0
var _current_aim_height: float = 0.5


func apply_weapon_profile(weapon: RangedWeaponData, effective_aim_fov: float = -1.0) -> void:
	if weapon == null:
		return
	aim_fov = clampf(effective_aim_fov, 16.0, 75.0) if effective_aim_fov > 0.0 else weapon.aim_fov
	aim_distance = weapon.aim_distance
	aim_lateral_offset = weapon.aim_lateral_offset
	aim_height_offset = weapon.aim_height_offset


func step(
	delta: float,
	is_aiming: bool,
	is_crouching: bool = false,
	flat_speed: float = 0.0,
	is_sprinting: bool = false
) -> void:
	var target_alpha: float = 1.0 if is_aiming else 0.0
	aim_alpha = MathUtils.damp_float(aim_alpha, target_alpha, blend_speed, delta)
	crouch_alpha = MathUtils.damp_float(crouch_alpha, 1.0 if is_crouching else 0.0, 11.0, delta)
	sprint_alpha = MathUtils.damp_float(sprint_alpha, 1.0 if (is_sprinting and not is_aiming) else 0.0, 8.0, delta)

	_current_aim_fov = MathUtils.damp_float(_current_aim_fov, aim_fov, blend_speed, delta)
	_current_aim_distance = MathUtils.damp_float(_current_aim_distance, aim_distance, blend_speed, delta)
	_current_aim_lateral = MathUtils.damp_float(_current_aim_lateral, aim_lateral_offset, blend_speed, delta)
	_current_aim_height = MathUtils.damp_float(_current_aim_height, aim_height_offset, blend_speed, delta)

	var move_ratio: float = clampf(flat_speed / 6.0, 0.0, 1.35)
	if move_ratio > 0.06:
		bob_phase += delta * (11.5 if is_sprinting else (7.0 if is_crouching else 9.0))
	bob_strength = MathUtils.damp_float(bob_strength, move_ratio, 10.0, delta)

	if recoil_pitch > 0.0:
		recoil_pitch = maxf(0.0, recoil_pitch - recoil_decay * delta * maxf(0.35, recoil_pitch))
	_shake_time += delta
	trauma = maxf(0.0, trauma - trauma_decay * delta)


func add_recoil(amount: float) -> void:
	recoil_pitch = minf(0.22, recoil_pitch + amount * 0.024)


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + maxf(0.0, amount), 0.0, 1.0)


## Desplazamiento local de la cámara por temblor (ruido de senos desfasados, sin aleatoriedad por frame).
func get_shake_offset() -> Vector3:
	if trauma <= 0.001:
		return Vector3.ZERO
	var amp: float = trauma * trauma * shake_max_offset
	var t: float = _shake_time
	return Vector3(
		(sin(t * 37.0) * 0.6 + sin(t * 61.0 + 1.3) * 0.4) * amp,
		(sin(t * 43.0 + 2.1) * 0.6 + sin(t * 71.0 + 0.4) * 0.4) * amp,
		0.0
	)


func get_fov() -> float:
	return lerpf(explore_fov, _current_aim_fov, aim_alpha) + sprint_fov_bonus * sprint_alpha * (1.0 - aim_alpha)


func get_distance() -> float:
	return lerpf(explore_distance, _current_aim_distance, aim_alpha)


func get_lateral_offset() -> float:
	return lerpf(explore_lateral_offset, _current_aim_lateral, aim_alpha)


func get_height_offset() -> float:
	return lerpf(explore_height_offset, _current_aim_height, aim_alpha) - crouch_height_drop * crouch_alpha


func get_bob_offset() -> Vector3:
	if bob_strength <= 0.01:
		return Vector3.ZERO
	var aim_attenuation: float = 1.0 - aim_alpha * 0.80
	var crouch_attenuation: float = 1.0 - crouch_alpha * 0.35
	var amp: float = 0.032 * bob_strength * aim_attenuation * crouch_attenuation
	return Vector3(
		cos(bob_phase * 0.5) * amp * 0.65,
		absf(sin(bob_phase)) * amp,
		0.0
	)
