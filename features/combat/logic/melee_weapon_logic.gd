class_name MeleeWeaponLogic
extends RefCounted

## Lógica pura de combate cuerpo a cuerpo:
## enfriamiento, gasto de stamina, arco frontal y tirada de desmembramiento, derribo y muerte instantánea.

var data: MeleeWeaponData
var _cooldown_timer: float = 0.0


func _init(p_data: MeleeWeaponData = null) -> void:
	data = p_data if p_data != null else MeleeWeaponData.new()


func step(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)


func can_swing(stamina: StaminaLogic, stamina_cost_mult: float = 1.0) -> bool:
	if _cooldown_timer > 0.0:
		return false
	var cost: float = data.stamina_cost * clampf(stamina_cost_mult, 0.25, 1.5)
	if stamina != null and not stamina.can_spend(cost):
		return false
	return true


func try_swing(stamina: StaminaLogic, speed_mult: float = 1.0, stamina_cost_mult: float = 1.0) -> bool:
	if not can_swing(stamina, stamina_cost_mult):
		return false
	var cost: float = data.stamina_cost * clampf(stamina_cost_mult, 0.25, 1.5)
	if stamina != null:
		stamina.try_spend(cost)
	_cooldown_timer = maxf(0.1, data.cooldown / maxf(0.4, speed_mult))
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


func roll_special_outcomes(
	dismember_bonus: float = 0.0,
	knockdown_bonus: float = 0.0,
	instant_kill_bonus: float = 0.0,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var r_inst: float = rng.randf() if rng != null else randf()
	var r_dism: float = rng.randf() if rng != null else randf()
	var r_knock: float = rng.randf() if rng != null else randf()

	var inst_chance: float = clampf(data.instant_kill_chance + instant_kill_bonus, 0.0, 0.95)
	var dism_chance: float = clampf(data.dismember_chance + dismember_bonus, 0.0, 0.95)
	var knock_chance: float = clampf(data.knockdown_chance + knockdown_bonus, 0.0, 0.95)

	return {
		"instant_kill": r_inst < inst_chance,
		"dismembered": r_dism < dism_chance,
		"knocked_down": r_knock < knock_chance,
	}
