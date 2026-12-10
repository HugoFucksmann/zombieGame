class_name PlayerCombatSaveLogic
extends RefCounted

## Serialización pura del estado en escena del jugador (posición, orientación de cámara/cuerpo,
## postura, linterna, cooldown de esquive y vitales por personaje). Sin dependencias de escena.


static func export_state(
	entity_id: StringName,
	global_position: Vector3,
	body_yaw: float,
	camera_yaw: float,
	camera_pitch: float,
	is_crouching: bool,
	flashlight_on: bool,
	stamina: StaminaLogic,
	dodge: DodgeLogic,
	health: HealthLogic,
	roster_state: PlayerRosterStateLogic
) -> Dictionary:
	return {
		"entity_id": String(entity_id),
		"position": [global_position.x, global_position.y, global_position.z],
		"body_yaw": body_yaw,
		"camera_yaw": camera_yaw,
		"camera_pitch": camera_pitch,
		"is_crouching": is_crouching,
		"flashlight_on": flashlight_on,
		"stamina": stamina.current_stamina,
		"dodge_cooldown_remaining": dodge.cooldown_remaining,
		"char_vitals": roster_state.export_char_vitals(entity_id, health, stamina),
	}


static func apply_import_state(
	data: Dictionary,
	entity_id: StringName,
	min_pitch_deg: float,
	max_pitch_deg: float,
	stamina: StaminaLogic,
	dodge: DodgeLogic,
	health: HealthLogic,
	roster_state: PlayerRosterStateLogic
) -> Dictionary:
	var has_position: bool = false
	var target_pos: Vector3 = Vector3(0.0, 0.1, 0.0)
	var pos_raw: Variant = data.get("position", [0.0, 0.1, 0.0])
	if pos_raw is Array and (pos_raw as Array).size() >= 3:
		var pa := pos_raw as Array
		target_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		has_position = true

	dodge.active_timer = 0.0
	dodge.cooldown_remaining = maxf(0.0, float(data.get("dodge_cooldown_remaining", 0.0)))

	var is_crouching: bool = bool(data.get("is_crouching", false))
	var flashlight_on: bool = bool(data.get("flashlight_on", true))
	var body_yaw: float = float(data.get("body_yaw", 0.0))
	var camera_yaw: float = float(data.get("camera_yaw", 0.0))
	var camera_pitch: float = clampf(
		float(data.get("camera_pitch", -1.134)),
		deg_to_rad(min_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)

	var emit_vitals: bool = roster_state.import_char_vitals(
		data.get("char_vitals", {}), entity_id, health, stamina
	)
	if not emit_vitals and data.has("stamina") and stamina != null:
		stamina.current_stamina = clampf(
			float(data.get("stamina", stamina.max_stamina)), 0.0, stamina.max_stamina
		)

	return {
		"has_position": has_position,
		"position": target_pos,
		"body_yaw": body_yaw,
		"camera_yaw": camera_yaw,
		"camera_pitch": camera_pitch,
		"is_crouching": is_crouching,
		"flashlight_on": flashlight_on,
		"emit_vitals": emit_vitals,
	}
