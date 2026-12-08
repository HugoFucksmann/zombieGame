class_name HealthLogic
extends RefCounted

## Lógica pura de salud reutilizable para cualquier entidad con vida.
## Soporta reducción de daño porcentual general (0.0 a 0.70).

const MAX_DAMAGE_REDUCTION: float = 0.70

signal changed(current_hp: float, max_hp: float)
signal died(source_id: StringName)

var max_hp: float = 100.0
var current_hp: float = 100.0
var damage_reduction: float = 0.0
var situational_damage_reduction: float = 0.0
var melee_damage_reduction: float = 0.0
var is_dead: bool = false
var invulnerable: bool = false


func _init(p_max_hp: float = 100.0, p_damage_reduction: float = 0.0) -> void:
	max_hp = maxf(1.0, p_max_hp)
	current_hp = max_hp
	damage_reduction = clampf(p_damage_reduction, 0.0, MAX_DAMAGE_REDUCTION)
	situational_damage_reduction = 0.0
	melee_damage_reduction = 0.0
	is_dead = false
	invulnerable = false


func set_damage_reduction(p_dr: float) -> void:
	damage_reduction = clampf(p_dr, 0.0, MAX_DAMAGE_REDUCTION)


func set_situational_damage_reduction(p_dr: float) -> void:
	situational_damage_reduction = clampf(p_dr, 0.0, MAX_DAMAGE_REDUCTION)


func set_melee_damage_reduction(p_dr: float) -> void:
	melee_damage_reduction = clampf(p_dr, 0.0, MAX_DAMAGE_REDUCTION)


func apply_damage(amount: float, source_id: StringName = &"", is_melee: bool = false, bypass_mitigation: bool = false) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	if invulnerable and not bypass_mitigation:
		return 0.0
	var incoming: float = amount
	if not bypass_mitigation:
		var melee_dr: float = melee_damage_reduction if is_melee else 0.0
		var total_dr: float = 1.0 - (1.0 - damage_reduction) * (1.0 - situational_damage_reduction) * (1.0 - melee_dr)
		incoming = amount * (1.0 - clampf(total_dr, 0.0, MAX_DAMAGE_REDUCTION))
	var actual: float = minf(current_hp, maxf(0.0, incoming))
	current_hp = maxf(0.0, current_hp - actual)
	changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		is_dead = true
		died.emit(source_id)
	return actual


func heal(amount: float) -> float:
	if is_dead or amount <= 0.0:
		return 0.0
	var before: float = current_hp
	current_hp = minf(max_hp, current_hp + amount)
	var gained: float = current_hp - before
	if gained > 0.0:
		changed.emit(current_hp, max_hp)
	return gained


func reset_full() -> void:
	current_hp = max_hp
	is_dead = false
	changed.emit(current_hp, max_hp)
