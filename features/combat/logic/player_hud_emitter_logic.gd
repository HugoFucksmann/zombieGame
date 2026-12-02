class_name PlayerHudEmitterLogic
extends RefCounted

## Control de frecuencia y diffing para snapshots de HUD y postura del jugador.
## Evita emitir eventos redundantes cada frame cuando los valores visibles no cambian.

const HEARTBEAT_SEC: float = 0.25

var _hud_key: Array = []
var _stance_key: Array = []
var _heartbeat: float = 0.0


func reset() -> void:
	_hud_key.clear()
	_stance_key.clear()
	_heartbeat = 0.0


func force_next_emit() -> void:
	_hud_key.clear()
	_stance_key.clear()
	_heartbeat = HEARTBEAT_SEC


func evaluate_updates(hud_key: Array, stance_key: Array, delta: float = 0.0) -> Dictionary:
	_heartbeat += maxf(0.0, delta)
	var force: bool = _heartbeat >= HEARTBEAT_SEC
	var emit_hud: bool = force or (hud_key != _hud_key)
	if emit_hud:
		_hud_key = hud_key
	var emit_stance: bool = force or (stance_key != _stance_key)
	if emit_stance:
		_stance_key = stance_key
	if force:
		_heartbeat = 0.0
	return {
		"emit_hud": emit_hud,
		"emit_stance": emit_stance,
	}
