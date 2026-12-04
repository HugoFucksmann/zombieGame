class_name MeleeCombatUtils
extends RefCounted

## Funciones puras compartidas de combate cuerpo a cuerpo en core/ (arco, costo de stamina,
## cooldown y tirada de desenlaces especiales) sin dependencias de Resources de `data/`.


static func compute_stamina_cost(base_cost: float, stamina_cost_mult: float = 1.0) -> float:
	return base_cost * clampf(stamina_cost_mult, 0.25, 1.5)


static func compute_swing_cooldown(
	base_cooldown: float,
	speed_mult: float = 1.0,
	min_cooldown: float = 0.1
) -> float:
	return maxf(min_cooldown, base_cooldown / maxf(0.4, speed_mult))


static func is_target_in_arc(
	attacker_pos: Vector3,
	attacker_forward: Vector3,
	target_pos: Vector3,
	attack_range: float,
	arc_degrees: float
) -> bool:
	var to_target: Vector3 = target_pos - attacker_pos
	to_target.y = 0.0
	var dist_sq: float = to_target.length_squared()
	if dist_sq > attack_range * attack_range:
		return false
	if dist_sq <= 0.04:
		return true

	var fwd: Vector3 = MathUtils.flat_direction(attacker_forward)
	if fwd == Vector3.ZERO:
		return true
	var dir: Vector3 = to_target.normalized()
	var cos_half_arc: float = cos(deg_to_rad(arc_degrees * 0.5))
	return fwd.dot(dir) >= cos_half_arc


static func roll_special_outcomes(
	base_dismember: float,
	base_knockdown: float,
	base_instant_kill: float,
	dismember_bonus: float = 0.0,
	knockdown_bonus: float = 0.0,
	instant_kill_bonus: float = 0.0,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var r_inst: float = rng.randf() if rng != null else randf()
	var r_dism: float = rng.randf() if rng != null else randf()
	var r_knock: float = rng.randf() if rng != null else randf()

	var inst_chance: float = clampf(base_instant_kill + instant_kill_bonus, 0.0, 0.95)
	var dism_chance: float = clampf(base_dismember + dismember_bonus, 0.0, 0.95)
	var knock_chance: float = clampf(base_knockdown + knockdown_bonus, 0.0, 0.95)

	return {
		"instant_kill": r_inst < inst_chance,
		"dismembered": r_dism < dism_chance,
		"knocked_down": r_knock < knock_chance,
	}
