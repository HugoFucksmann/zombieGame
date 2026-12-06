class_name MeleeWeaponLogic
extends RefCounted

## Lógica de combate cuerpo a cuerpo ligada a `MeleeWeaponData` y `StaminaLogic`:
## delega arco, enfriamiento y tiradas especiales al núcleo compartido `MeleeCombatUtils`.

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
	var cost: float = MeleeCombatUtils.compute_stamina_cost(data.stamina_cost, stamina_cost_mult)
	if stamina != null and not stamina.can_spend(cost):
		return false
	return true


func try_swing(stamina: StaminaLogic, speed_mult: float = 1.0, stamina_cost_mult: float = 1.0) -> bool:
	if not can_swing(stamina, stamina_cost_mult):
		return false
	var cost: float = MeleeCombatUtils.compute_stamina_cost(data.stamina_cost, stamina_cost_mult)
	if stamina != null:
		stamina.try_spend(cost)
	_cooldown_timer = MeleeCombatUtils.compute_swing_cooldown(data.cooldown, speed_mult, 0.1)
	return true


func is_target_in_arc(
	attacker_pos: Vector3,
	attacker_forward: Vector3,
	target_pos: Vector3,
	arc_mult: float = 1.0
) -> bool:
	var effective_arc: float = minf(360.0, data.arc_degrees * clampf(arc_mult, 0.5, 2.5))
	return MeleeCombatUtils.is_target_in_arc(
		attacker_pos, attacker_forward, target_pos, data.attack_range, effective_arc
	)


func roll_special_outcomes(
	dismember_bonus: float = 0.0,
	knockdown_bonus: float = 0.0,
	instant_kill_bonus: float = 0.0,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	return MeleeCombatUtils.roll_special_outcomes(
		data.dismember_chance,
		data.knockdown_chance,
		data.instant_kill_chance,
		dismember_bonus,
		knockdown_bonus,
		instant_kill_bonus,
		rng
	)
