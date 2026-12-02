class_name DodgeLogic
extends RefCounted

## Lógica pura de esquive / paso rápido táctico:
## - No consume stamina; usa su propio cooldown gobernado por el stat Cooldown de esquive y equipo.

var cooldown_duration: float = 2.4
var dodge_duration: float = 0.22
var dodge_speed: float = 13.5

var cooldown_remaining: float = 0.0
var active_timer: float = 0.0
var dodge_direction: Vector3 = Vector3.ZERO


func can_dodge() -> bool:
	return cooldown_remaining <= 0.0 and active_timer <= 0.0


func is_dodging() -> bool:
	return active_timer > 0.0


func is_evading_damage() -> bool:
	return active_timer > 0.0


func try_start_dodge(wish_dir: Vector3, fallback_dir: Vector3, p_cooldown: float = -1.0) -> bool:
	if not can_dodge():
		return false
	if p_cooldown > 0.0:
		cooldown_duration = p_cooldown
	var dir := Vector3(wish_dir.x, 0.0, wish_dir.z)
	if dir.length_squared() < 0.001:
		dir = Vector3(fallback_dir.x, 0.0, fallback_dir.z)
	if dir.length_squared() < 0.001:
		dir = Vector3.FORWARD
	dodge_direction = dir.normalized()
	active_timer = dodge_duration
	cooldown_remaining = maxf(0.4, cooldown_duration)
	return true


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	if active_timer > 0.0:
		active_timer = maxf(0.0, active_timer - delta)
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
