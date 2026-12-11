class_name MeleeSwingClips
extends RefCounted

## Golpes cuerpo a cuerpo con clips reales (`pro_melee`, del Pro Melee Axe Pack de Mixamo). Cada golpe usa solo una
## ventana del clip (`start`..`end`, segundos) y `impact` es el instante en que el arma llega (pico de velocidad de la
## mano, medido sobre el esqueleto). Lo comparten la animación (`ClipMotionDriver`) y la resolución de daño (combat y
## acompañantes) para que el golpe dañe justo cuando se ve.

const LIB: String = "pro_melee"
const SWING_HORIZONTAL: StringName = &"melee_horizontal"
const SWING_BACKHAND: StringName = &"melee_backhand"
const SWING_DOWNWARD: StringName = &"melee_downward"
const SWING_KICK: StringName = &"melee_kick"

const WINDOWS: Dictionary = {
	SWING_HORIZONTAL: {"start": 0.30, "impact": 0.95, "end": 1.32},
	SWING_BACKHAND: {"start": 0.45, "impact": 1.02, "end": 1.42},
	SWING_DOWNWARD: {"start": 0.22, "impact": 0.82, "end": 1.16},
	SWING_KICK: {"start": 0.24, "impact": 0.56, "end": 0.92},
}
## Cadena de combo: horizontal → revés → descendente (el último pega más fuerte y derriba más).
const COMBO: Array[StringName] = [SWING_HORIZONTAL, SWING_BACKHAND, SWING_DOWNWARD]
const COMBO_DAMAGE_MULT: Array[float] = [1.0, 1.0, 1.35]
## Bonus de probabilidad de derribo del último golpe del combo.
const FINISHER_KNOCKDOWN_BONUS: float = 0.25
## Tiempo tras terminar un golpe en que el siguiente clic continúa el combo.
const COMBO_GRACE_SEC: float = 0.45
## Límites de duración de un golpe (el enfriamiento del arma define la duración dentro de este rango).
const MIN_SWING_SEC: float = 0.40
const MAX_SWING_SEC: float = 0.95
const FINISHER_DURATION_MULT: float = 1.18
const KICK_DURATION_SEC: float = 0.48
## Id de "arma" del empujón en los eventos de daño, y su retroceso (los mutados lo leen al aplicar el empuje).
const SHOVE_WEAPON_ID: StringName = &"shove"
const SHOVE_KNOCKBACK: float = 7.5
const SHOVE_STAMINA_COST: float = 12.0


static func clip_path(swing: StringName) -> StringName:
	return StringName("%s/%s" % [LIB, swing])


static func has_window(swing: StringName) -> bool:
	return WINDOWS.has(swing)


static func combo_swing(step: int) -> StringName:
	return COMBO[posmod(step, COMBO.size())]


static func combo_damage_mult(step: int) -> float:
	return COMBO_DAMAGE_MULT[posmod(step, COMBO.size())]


static func combo_knockdown_bonus(step: int) -> float:
	return FINISHER_KNOCKDOWN_BONUS if posmod(step, COMBO.size()) == COMBO.size() - 1 else 0.0


## Duración total del golpe `step` del combo para un arma con enfriamiento `weapon_cooldown`.
static func swing_duration(step: int, weapon_cooldown: float) -> float:
	var d: float = clampf(weapon_cooldown, MIN_SWING_SEC, MAX_SWING_SEC)
	if posmod(step, COMBO.size()) == COMBO.size() - 1:
		d *= FINISHER_DURATION_MULT
	return d


## Fracción (0..1) de la duración del golpe en la que llega el impacto.
static func impact_fraction(swing: StringName) -> float:
	var w: Dictionary = WINDOWS.get(swing, WINDOWS[SWING_HORIZONTAL]) as Dictionary
	var span: float = float(w["end"]) - float(w["start"])
	return clampf((float(w["impact"]) - float(w["start"])) / maxf(span, 0.01), 0.05, 0.95)


## Velocidad de reproducción para que la ventana del clip dure `duration` segundos.
static func playback_speed(swing: StringName, duration: float) -> float:
	var w: Dictionary = WINDOWS.get(swing, WINDOWS[SWING_HORIZONTAL]) as Dictionary
	return (float(w["end"]) - float(w["start"])) / maxf(duration, 0.05)


static func window_start(swing: StringName) -> float:
	var w: Dictionary = WINDOWS.get(swing, WINDOWS[SWING_HORIZONTAL]) as Dictionary
	return float(w["start"])
