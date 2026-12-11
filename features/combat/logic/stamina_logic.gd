class_name StaminaLogic
extends RefCounted

## Lógica pura de resistencia (stamina) para sprint y ataques cuerpo a cuerpo.

var max_stamina: float = 100.0
var current_stamina: float = 100.0
var regen_rate: float = 22.0
var regen_delay: float = 0.85
## Fracción de stamina necesaria para volver a esprintar tras agotarla (evita un sprint a tirones).
var sprint_recover_ratio: float = 0.15
var _regen_delay_timer: float = 0.0
var _exhausted: bool = false


func _init(p_max_stamina: float = 100.0) -> void:
	max_stamina = maxf(1.0, p_max_stamina)
	current_stamina = max_stamina


func can_spend(cost: float) -> bool:
	return current_stamina >= cost


func try_spend(cost: float) -> bool:
	if cost <= 0.0:
		return true
	if current_stamina < cost:
		return false
	current_stamina = maxf(0.0, current_stamina - cost)
	_regen_delay_timer = regen_delay
	return true


func restore(amount: float) -> float:
	if amount <= 0.0 or current_stamina >= max_stamina:
		return 0.0
	var before: float = current_stamina
	current_stamina = minf(max_stamina, current_stamina + amount)
	return current_stamina - before


func step(delta: float, is_sprinting: bool, sprint_cost_per_sec: float = 18.0) -> bool:
	## Actualiza drenaje por sprint o regeneración. Devuelve true si sigue teniendo stamina para sprintar.
	if delta <= 0.0:
		return current_stamina > 0.5

	if _exhausted and current_stamina >= max_stamina * sprint_recover_ratio:
		_exhausted = false
	if is_sprinting and current_stamina > 0.0 and not _exhausted:
		current_stamina = maxf(0.0, current_stamina - sprint_cost_per_sec * delta)
		_regen_delay_timer = regen_delay
		if current_stamina <= 0.0:
			_exhausted = true
		return current_stamina > 0.0

	if _regen_delay_timer > 0.0:
		_regen_delay_timer = maxf(0.0, _regen_delay_timer - delta)
	elif current_stamina < max_stamina:
		current_stamina = minf(max_stamina, current_stamina + regen_rate * delta)

	return false
