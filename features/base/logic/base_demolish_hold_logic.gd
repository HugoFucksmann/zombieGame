class_name BaseDemolishHoldLogic
extends RefCounted

## Temporizador puro de "mantener para demoler/recoger" sobre una estructura objetivo.

const DURATION: float = 1.0

var active: bool = false
var structure_id: StringName = &""
var elapsed: float = 0.0


func start(target_id: StringName) -> void:
	active = true
	structure_id = target_id
	elapsed = 0.0


func reset() -> void:
	active = false
	structure_id = &""
	elapsed = 0.0


## Acumula tiempo y devuelve `true` al completar la duración.
func advance(delta: float) -> bool:
	elapsed += maxf(0.0, delta)
	return elapsed >= DURATION


func progress() -> float:
	return clampf(elapsed / DURATION, 0.0, 1.0)


func snapshot() -> Dictionary:
	if not active:
		return {"active": false, "structure_id": &"", "progress": 0.0}
	return {"active": true, "structure_id": structure_id, "progress": progress()}
