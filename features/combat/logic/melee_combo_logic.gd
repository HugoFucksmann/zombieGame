class_name MeleeComboLogic
extends RefCounted

## Estado de los golpes cuerpo a cuerpo del jugador: combo de tres golpes (`MeleeSwingClips.COMBO`), empujón y el
## instante de impacto de cada golpe (el daño se resuelve entonces, no al hacer clic). Sin nodos: lo consume
## `PlayerWeaponCoordinator`.

## Fracción final del golpe en la que un clic queda guardado para encadenar el siguiente.
const QUEUE_WINDOW_FRACTION: float = 0.55

var step: int = -1
var swing: StringName = &""
var is_shove: bool = false
var swing_total: float = 0.0
var swing_remaining: float = 0.0
var impact_remaining: float = -1.0
var grace_remaining: float = 0.0
var queued: bool = false


func is_swinging() -> bool:
	return swing_remaining > 0.0


## 1 al empezar el golpe → 0 al terminar (contrato `melee_swing_t` de los visuales).
func swing_t() -> float:
	if swing_remaining <= 0.0 or swing_total <= 0.0:
		return 0.0
	return swing_remaining / swing_total


## Clic durante un golpe: se guarda para encadenar si ya pasó el tramo inicial.
func try_queue() -> bool:
	if not is_swinging() or is_shove:
		return false
	if swing_remaining <= swing_total * QUEUE_WINDOW_FRACTION:
		queued = true
	return queued


## Empieza el siguiente golpe del combo (o el primero si pasó la gracia). Devuelve el paso del combo.
func begin_swing(weapon_cooldown: float, speed_mult: float = 1.0) -> int:
	var chained: bool = grace_remaining > 0.0 or (is_swinging() and queued)
	step = posmod(step + 1, MeleeSwingClips.COMBO.size()) if chained and step >= 0 else 0
	swing = MeleeSwingClips.combo_swing(step)
	is_shove = false
	var duration: float = MeleeSwingClips.swing_duration(step, weapon_cooldown / maxf(speed_mult, 0.1))
	_start(duration, MeleeSwingClips.impact_fraction(swing))
	return step


func begin_shove() -> void:
	step = -1
	swing = MeleeSwingClips.SWING_KICK
	is_shove = true
	_start(MeleeSwingClips.KICK_DURATION_SEC, MeleeSwingClips.impact_fraction(swing))


## Avanza el reloj. `impact` = este frame llega el golpe; `finished` = terminó; `chain` = había un clic guardado
## y toca empezar el siguiente golpe del combo.
func advance(delta: float) -> Dictionary:
	var out: Dictionary = {"impact": false, "finished": false, "chain": false}
	if swing_remaining <= 0.0:
		if grace_remaining > 0.0:
			grace_remaining = maxf(0.0, grace_remaining - delta)
			if grace_remaining <= 0.0:
				step = -1
		return out
	swing_remaining = maxf(0.0, swing_remaining - delta)
	if impact_remaining >= 0.0:
		impact_remaining -= delta
		if impact_remaining <= 0.0:
			impact_remaining = -1.0
			out["impact"] = true
	if swing_remaining <= 0.0:
		out["finished"] = true
		out["chain"] = queued and not is_shove
		queued = false
		grace_remaining = 0.0 if is_shove else MeleeSwingClips.COMBO_GRACE_SEC
	return out


func reset() -> void:
	step = -1
	swing = &""
	is_shove = false
	swing_total = 0.0
	swing_remaining = 0.0
	impact_remaining = -1.0
	grace_remaining = 0.0
	queued = false


func _start(duration: float, impact_frac: float) -> void:
	swing_total = maxf(duration, 0.05)
	swing_remaining = swing_total
	impact_remaining = swing_total * impact_frac
	grace_remaining = 0.0
	queued = false
