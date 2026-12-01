class_name MeleeWeaponLogic
extends RefCounted

## Lógica pura de combate cuerpo a cuerpo (ataque por defecto con clic izquierdo).

var data: MeleeWeaponData
var _cooldown_timer: float = 0.0


func _init(p_data: MeleeWeaponData = null) -> void:
	data = p_data if p_data != null else MeleeWeaponData.new()


func step(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)


func can_swing(stamina: StaminaLogic) -> bool:
	if _cooldown_timer > 0.0:
		return false
	if stamina != null and not stamina.can_spend(data.stamina_cost):
		return false
	return true


func try_swing(stamina: StaminaLogic) -> bool:
	if not can_swing(stamina):
		return false
	if stamina != null:
		stamina.try_spend(data.stamina_cost)
	_cooldown_timer = maxf(0.1, data.cooldown)
	return true


func is_target_in_arc(attacker_pos: Vector3, attacker_forward: Vector3, target_pos: Vector3) -> bool:
	var to_target: Vector3 = target_pos - attacker_pos
	to_target.y = 0.0
	var dist_sq: float = to_target.length_squared()
	if dist_sq > data.attack_range * data.attack_range:
		return false
	if dist_sq <= 0.04:
		return true

	var fwd: Vector3 = MathUtils.flat_direction(attacker_forward)
	if fwd == Vector3.ZERO:
		return true
	var dir: Vector3 = to_target.normalized()
	var cos_half_arc: float = cos(deg_to_rad(data.arc_degrees * 0.5))
	return fwd.dot(dir) >= cos_half_arc
