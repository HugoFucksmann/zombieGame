class_name PlayerGrabHandler
extends RefCounted

## Mordidas al jugador activo: escucha `mutant_grab_started/ended`, lleva el forcejeo (`GrabStruggleLogic`), avisa
## en el HUD y, al llenarse el medidor, pide a los mutados soltar (`grab_break_requested`).
## El controlador lo consulta cada frame: mientras `is_grabbed()` el jugador no se mueve ni ataca.

const PROMPT_KEY: StringName = &"grab"
const METER_SEGMENTS: int = 8

var struggle: GrabStruggleLogic = GrabStruggleLogic.new()
## Invulnerabilidad breve tras zafarse.
var grace_remaining: float = 0.0
var _last_prompt: String = ""


func is_grabbed() -> bool:
	return struggle.is_grabbed()


func on_grab_started(mutant_id: StringName, target_id: StringName, mutant_pos: Vector3, my_id: StringName, visual: HumanoidActorVisual3D) -> void:
	if target_id != my_id:
		return
	struggle.begin(mutant_id, mutant_pos)
	if visual != null:
		visual.set_grabbed(true)
	_update_prompt()


func on_grab_ended(mutant_id: StringName, target_id: StringName, my_id: StringName, visual: HumanoidActorVisual3D) -> void:
	if target_id != my_id:
		return
	if struggle.end(mutant_id):
		_finish(visual)


## Paso del frame mientras está agarrado. Devuelve true si este frame se zafó.
func step(delta: float, frame: PlayerInputFrame, my_id: StringName, player_pos: Vector3, visual: HumanoidActorVisual3D) -> bool:
	grace_remaining = maxf(0.0, grace_remaining - delta)
	if not struggle.is_grabbed():
		return false
	var presses: int = (1 if frame.primary_pressed else 0) + (1 if frame.dodge_pressed else 0) + (1 if frame.interact_pressed else 0)
	if not struggle.step(delta, presses, frame.shove_pressed):
		_update_prompt()
		return false
	var push: Vector3 = struggle.push_direction(player_pos)
	struggle.end()
	grace_remaining = GrabStruggleLogic.BREAK_GRACE_SEC
	EventBus.grab_break_requested.emit(my_id, push)
	_finish(visual)
	return true


## Corta el agarre sin pedir nada a los mutados (cambio de personaje, muerte, reinicio del mundo).
func reset(visual: HumanoidActorVisual3D) -> void:
	grace_remaining = 0.0
	if struggle.end():
		_finish(visual)
	elif visual != null:
		visual.set_grabbed(false)


func _finish(visual: HumanoidActorVisual3D) -> void:
	if visual != null:
		visual.set_grabbed(false)
	_last_prompt = ""
	EventBus.interact_prompt_changed.emit(PROMPT_KEY, "")


func _update_prompt() -> void:
	var filled: int = clampi(int(round(struggle.meter * METER_SEGMENTS)), 0, METER_SEGMENTS)
	var text: String = "¡TE MUERDE! Forcejea [Clic / X]  %s%s" % ["■".repeat(filled), "□".repeat(METER_SEGMENTS - filled)]
	if text == _last_prompt:
		return
	_last_prompt = text
	EventBus.interact_prompt_changed.emit(PROMPT_KEY, text)
