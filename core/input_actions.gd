class_name InputActions
extends RefCounted

## Nombres canónicos de acciones de entrada, registro en InputMap y lectura local a PlayerInputFrame.

const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACKWARD: StringName = &"move_backward"
const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const SPRINT: StringName = &"sprint"
const AIM: StringName = &"aim"
const PRIMARY_ATTACK: StringName = &"primary_attack"
const RELOAD: StringName = &"reload"
const WEAPON_NEXT: StringName = &"weapon_next"
const MELEE_NEXT: StringName = &"melee_next"
const WEAPON_SLOT_1: StringName = &"weapon_slot_1"
const WEAPON_SLOT_2: StringName = &"weapon_slot_2"
const WEAPON_SLOT_3: StringName = &"weapon_slot_3"
const WEAPON_SLOT_4: StringName = &"weapon_slot_4"
const WEAPON_SLOT_5: StringName = &"weapon_slot_5"
const WEAPON_SLOT_6: StringName = &"weapon_slot_6"
const WEAPON_SLOT_7: StringName = &"weapon_slot_7"
const WEAPON_SLOT_8: StringName = &"weapon_slot_8"
const WEAPON_SLOT_9: StringName = &"weapon_slot_9"
const SWITCH_COMPANION: StringName = &"switch_companion"
const COMPANION_ORDER_CYCLE: StringName = &"companion_order_cycle"
const TOGGLE_INVENTORY: StringName = &"toggle_inventory"
const INTERACT: StringName = &"interact"
const TOGGLE_COMMUNITY_UI: StringName = &"toggle_community_ui"
const TOGGLE_MOUSE: StringName = &"toggle_mouse"
const USE_MEDKIT: StringName = &"use_medkit"
const DODGE: StringName = &"dodge"
## Empujón / patada: aparta mutados de delante y, si te muerden, ayuda a zafarte.
const SHOVE: StringName = &"shove"
const CROUCH: StringName = &"crouch"
const TOGGLE_FLASHLIGHT: StringName = &"toggle_flashlight"
const QUICK_SAVE: StringName = &"quick_save"
const QUICK_LOAD: StringName = &"quick_load"
const RADIAL_WHEEL: StringName = &"radial_wheel"
const TOGGLE_BUILD_MODE: StringName = &"toggle_build_mode"
const BUILD_ROTATE: StringName = &"build_rotate"
const BUILD_DEMOLISH: StringName = &"build_demolish"


static func ensure_registered() -> void:
	_ensure_key(MOVE_FORWARD, [KEY_W, KEY_UP])
	_ensure_key(MOVE_BACKWARD, [KEY_S, KEY_DOWN])
	_ensure_key(MOVE_LEFT, [KEY_A, KEY_LEFT])
	_ensure_key(MOVE_RIGHT, [KEY_D, KEY_RIGHT])
	_ensure_key(SPRINT, [KEY_SHIFT])
	_ensure_key(RELOAD, [KEY_R])
	_ensure_key(WEAPON_NEXT, [KEY_TAB])
	_ensure_key(MELEE_NEXT, [KEY_V])
	_ensure_key(WEAPON_SLOT_1, [KEY_1])
	_ensure_key(WEAPON_SLOT_2, [KEY_2])
	_ensure_key(WEAPON_SLOT_3, [KEY_3])
	_ensure_key(WEAPON_SLOT_4, [KEY_4])
	_ensure_key(WEAPON_SLOT_5, [KEY_5])
	_ensure_key(WEAPON_SLOT_6, [KEY_6])
	_ensure_key(WEAPON_SLOT_7, [KEY_7])
	_ensure_key(WEAPON_SLOT_8, [KEY_8])
	_ensure_key(WEAPON_SLOT_9, [KEY_9])
	_ensure_key(SWITCH_COMPANION, [KEY_F])
	_ensure_key(COMPANION_ORDER_CYCLE, [KEY_G])
	_ensure_key(TOGGLE_INVENTORY, [KEY_I])
	_ensure_key(INTERACT, [KEY_E])
	_ensure_key(TOGGLE_COMMUNITY_UI, [KEY_C])
	_ensure_key(TOGGLE_MOUSE, [KEY_ESCAPE])
	_ensure_key(USE_MEDKIT, [KEY_H])
	_ensure_key(DODGE, [KEY_SPACE])
	_ensure_key(SHOVE, [KEY_X])
	_ensure_key(CROUCH, [KEY_CTRL])
	_ensure_key(TOGGLE_FLASHLIGHT, [KEY_T])
	_ensure_key(QUICK_SAVE, [KEY_F5])
	_ensure_key(QUICK_LOAD, [KEY_F9])
	_ensure_key(TOGGLE_BUILD_MODE, [KEY_B])
	_ensure_key(BUILD_ROTATE, [KEY_R])
	_ensure_key(BUILD_DEMOLISH, [KEY_X])

	_ensure_mouse(PRIMARY_ATTACK, MOUSE_BUTTON_LEFT)
	_ensure_mouse(AIM, MOUSE_BUTTON_RIGHT)
	_ensure_radial_wheel_bindings()


static func read_local_frame(look_yaw: float, look_pitch: float, allow_combat_input: bool = true) -> PlayerInputFrame:
	var frame := PlayerInputFrame.new()
	if allow_combat_input:
		frame.move_axes = Input.get_vector(MOVE_LEFT, MOVE_RIGHT, MOVE_FORWARD, MOVE_BACKWARD)
		frame.look_yaw = look_yaw
		frame.look_pitch = look_pitch
		frame.sprint = Input.is_action_pressed(SPRINT)
		frame.aim = Input.is_action_pressed(AIM)
		frame.primary_pressed = Input.is_action_just_pressed(PRIMARY_ATTACK)
		frame.primary_held = Input.is_action_pressed(PRIMARY_ATTACK)
		frame.reload_pressed = Input.is_action_just_pressed(RELOAD)
		frame.melee_cycle_pressed = Input.is_action_just_pressed(MELEE_NEXT)
		frame.use_medkit_pressed = Input.is_action_just_pressed(USE_MEDKIT)
		frame.dodge_pressed = Input.is_action_just_pressed(DODGE)
		frame.shove_pressed = Input.is_action_just_pressed(SHOVE)
		frame.crouch_pressed = Input.is_action_just_pressed(CROUCH)
		frame.interact_pressed = Input.is_action_just_pressed(INTERACT)
		frame.flashlight_pressed = Input.is_action_just_pressed(TOGGLE_FLASHLIGHT)
		var slot_actions: Array[StringName] = [
			WEAPON_SLOT_1,
			WEAPON_SLOT_2,
			WEAPON_SLOT_3,
			WEAPON_SLOT_4,
			WEAPON_SLOT_5,
			WEAPON_SLOT_6,
		]
		for i: int in slot_actions.size():
			if Input.is_action_just_pressed(slot_actions[i]):
				frame.weapon_slot_requested = i
				break
		if frame.weapon_slot_requested == -1 and Input.is_action_just_pressed(WEAPON_NEXT):
			frame.weapon_cycle_delta = 1
	else:
		frame.look_yaw = look_yaw
		frame.look_pitch = look_pitch
	return frame.sanitize()


static func _ensure_key(action_name: StringName, keycodes: Array[int]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	if InputMap.action_get_events(action_name).is_empty():
		for code: int in keycodes:
			var ev := InputEventKey.new()
			ev.physical_keycode = code as Key
			InputMap.action_add_event(action_name, ev)


static func _ensure_mouse(action_name: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	if InputMap.action_get_events(action_name).is_empty():
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		InputMap.action_add_event(action_name, ev)


static func _ensure_radial_wheel_bindings() -> void:
	if not InputMap.has_action(RADIAL_WHEEL):
		InputMap.add_action(RADIAL_WHEEL)
	if InputMap.action_get_events(RADIAL_WHEEL).is_empty():
		var ev_k := InputEventKey.new()
		ev_k.physical_keycode = KEY_Q
		InputMap.action_add_event(RADIAL_WHEEL, ev_k)
		var ev_m := InputEventMouseButton.new()
		ev_m.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event(RADIAL_WHEEL, ev_m)
