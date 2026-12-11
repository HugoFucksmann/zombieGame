class_name GrabStruggleLogic
extends RefCounted

## Forcejeo del jugador mientras un mutado lo muerde: cada clic, empujón o esquive suma al medidor, que baja solo
## con el tiempo. Al llenarse, el jugador se zafa. Lógica pura: el controlador la alimenta con el input y publica
## `grab_break_requested`.

const PRESS_GAIN: float = 0.2
const SHOVE_GAIN: float = 0.34
const DECAY_PER_SEC: float = 0.22
## Tras zafarse, no puede volver a ser agarrado de inmediato (lo gestiona el mutado con su enfriamiento) y queda
## invulnerable este tiempo para salir del cuerpo a cuerpo.
const BREAK_GRACE_SEC: float = 0.6

var grabbed_by: StringName = &""
var mutant_position: Vector3 = Vector3.ZERO
var meter: float = 0.0
var elapsed: float = 0.0


func is_grabbed() -> bool:
	return grabbed_by != &""


func begin(mutant_id: StringName, mutant_pos: Vector3) -> void:
	grabbed_by = mutant_id
	mutant_position = mutant_pos
	meter = 0.0
	elapsed = 0.0


## Termina el agarre si lo hacía `mutant_id` (vacío = cualquiera). Devuelve si terminó.
func end(mutant_id: StringName = &"") -> bool:
	if grabbed_by == &"" or (mutant_id != &"" and mutant_id != grabbed_by):
		return false
	grabbed_by = &""
	meter = 0.0
	elapsed = 0.0
	return true


## Suma forcejeo. Devuelve true si el medidor se llenó (toca zafarse).
func add(amount: float) -> bool:
	if not is_grabbed():
		return false
	meter = minf(1.0, meter + maxf(0.0, amount))
	return meter >= 1.0


## Avanza el tiempo: el medidor baja. `presses` = pulsaciones de forcejeo este frame, `shove` = empujón pulsado.
## Devuelve true si el jugador se zafa este frame.
func step(delta: float, presses: int, shove: bool) -> bool:
	if not is_grabbed():
		return false
	elapsed += delta
	meter = maxf(0.0, meter - DECAY_PER_SEC * delta)
	var gain: float = PRESS_GAIN * float(maxi(0, presses)) + (SHOVE_GAIN if shove else 0.0)
	return add(gain) if gain > 0.0 else false


## Dirección plana desde el jugador hacia el mordedor (hacia donde empuja al zafarse).
func push_direction(player_pos: Vector3) -> Vector3:
	var d := Vector3(mutant_position.x - player_pos.x, 0.0, mutant_position.z - player_pos.z)
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.FORWARD
