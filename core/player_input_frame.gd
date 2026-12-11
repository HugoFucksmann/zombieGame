class_name PlayerInputFrame
extends RefCounted

## Instantánea de entrada del jugador desacoplada de Input/UI.
## Permite ejecutar la lógica de movimiento/combate igual en local, en tests y en red (servidor autoritativo).

var move_axes: Vector2 = Vector2.ZERO
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var sprint: bool = false
var aim: bool = false
var primary_pressed: bool = false
var primary_held: bool = false
var reload_pressed: bool = false
var weapon_slot_requested: int = -1 # -1 sin cambio, 0..N ranura específica
var weapon_cycle_delta: int = 0 # +1 siguiente arma a distancia
var melee_cycle_pressed: bool = false
var use_medkit_pressed: bool = false
var dodge_pressed: bool = false
var shove_pressed: bool = false
var crouch_pressed: bool = false
var interact_pressed: bool = false
var flashlight_pressed: bool = false


func sanitize() -> PlayerInputFrame:
	if not is_finite(move_axes.x) or not is_finite(move_axes.y):
		move_axes = Vector2.ZERO
	elif move_axes.length_squared() > 1.0:
		move_axes = move_axes.normalized()

	if not is_finite(look_yaw):
		look_yaw = 0.0
	if not is_finite(look_pitch):
		look_pitch = 0.0
	weapon_cycle_delta = clampi(weapon_cycle_delta, -1, 1)
	return self


func to_dict() -> Dictionary:
	return {
		"mx": move_axes.x,
		"my": move_axes.y,
		"yaw": look_yaw,
		"pitch": look_pitch,
		"sprint": sprint,
		"aim": aim,
		"prim_p": primary_pressed,
		"prim_h": primary_held,
		"reload": reload_pressed,
		"w_slot": weapon_slot_requested,
		"w_cycle": weapon_cycle_delta,
		"m_cycle": melee_cycle_pressed,
		"medkit": use_medkit_pressed,
		"dodge": dodge_pressed,
		"shove": shove_pressed,
		"crouch": crouch_pressed,
		"interact": interact_pressed,
		"light": flashlight_pressed,
	}


static func from_dict(data: Dictionary) -> PlayerInputFrame:
	var frame := PlayerInputFrame.new()
	frame.move_axes = Vector2(float(data.get("mx", 0.0)), float(data.get("my", 0.0)))
	frame.look_yaw = float(data.get("yaw", 0.0))
	frame.look_pitch = float(data.get("pitch", 0.0))
	frame.sprint = bool(data.get("sprint", false))
	frame.aim = bool(data.get("aim", false))
	frame.primary_pressed = bool(data.get("prim_p", false))
	frame.primary_held = bool(data.get("prim_h", false))
	frame.reload_pressed = bool(data.get("reload", false))
	frame.weapon_slot_requested = int(data.get("w_slot", -1))
	frame.weapon_cycle_delta = int(data.get("w_cycle", 0))
	frame.melee_cycle_pressed = bool(data.get("m_cycle", false))
	frame.use_medkit_pressed = bool(data.get("medkit", false))
	frame.dodge_pressed = bool(data.get("dodge", false))
	frame.shove_pressed = bool(data.get("shove", false))
	frame.crouch_pressed = bool(data.get("crouch", false))
	frame.interact_pressed = bool(data.get("interact", false))
	frame.flashlight_pressed = bool(data.get("light", false))
	return frame.sanitize()
