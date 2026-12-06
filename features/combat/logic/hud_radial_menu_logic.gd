class_name HudRadialMenuLogic
extends RefCounted

## Construcción pura de categorías y enrutamiento de comandos de la rueda radial táctica.
## Sin dependencias de UI ni Texturas; las vistas resuelven iconos a partir de `weapon_id`/`icon_id`.


static func map_player_command(action_id: StringName) -> StringName:
	match action_id:
		&"ranged_slot", &"melee_cycle", &"reload", &"use_medkit", &"toggle_flashlight", &"toggle_crouch":
			return action_id
		_:
			return &""


static func build_categories(
	arsenal: Dictionary,
	companions: Array[Dictionary],
	active_order: StringName,
	stash_in_range: bool,
	cached_medkits: int,
	cached_flashlight: bool,
	cached_crouching: bool
) -> Array[Dictionary]:
	var ranged_list: Array = arsenal.get("ranged", []) as Array
	var medkits: int = int(arsenal.get("medkits", cached_medkits))
	var light_on: bool = bool(arsenal.get("flashlight_on", cached_flashlight))
	var crouch_on: bool = bool(arsenal.get("is_crouching", cached_crouching))
	var melee_count: int = int(arsenal.get("melee_count", 1))
	var melee_id: StringName = StringName(str(arsenal.get("melee_id", &"")))
	var melee_name: String = str(arsenal.get("melee_name", "Cuerpo a cuerpo"))

	var weapons_items: Array[Dictionary] = []
	for slot_v: Variant in ranged_list:
		var slot: Dictionary = slot_v as Dictionary
		var wid := StringName(str(slot.get("weapon_id", &"")))
		var ammo: int = int(slot.get("ammo", 0))
		var reserve: int = int(slot.get("reserve", 0))
		weapons_items.append({
			"id": &"ranged_slot",
			"payload": int(slot.get("slot_idx", 0)),
			"label": str(slot.get("name", "Arma")),
			"badge": "%d/%d" % [ammo, reserve],
			"weapon_id": wid,
			"icon_id": &"slot_ranged",
			"enabled": true,
			"active": bool(slot.get("active", false)),
		})
	weapons_items.append({
		"id": &"reload",
		"payload": 0,
		"label": "Recargar",
		"badge": "R",
		"icon_id": &"action_reset",
		"enabled": not ranged_list.is_empty(),
		"active": false,
	})
	if melee_count > 1:
		weapons_items.append({
			"id": &"melee_cycle",
			"payload": 0,
			"label": "Melee: %s" % melee_name,
			"badge": "V",
			"weapon_id": melee_id,
			"icon_id": &"slot_melee",
			"enabled": true,
			"active": false,
		})

	var tactical_items: Array[Dictionary] = [
		{
			"id": &"use_medkit",
			"payload": 0,
			"label": "Botiquín",
			"badge": "×%d" % medkits,
			"icon_id": &"action_heal",
			"enabled": medkits > 0,
			"active": false,
		},
		{
			"id": &"toggle_flashlight",
			"payload": 0,
			"label": "Linterna",
			"badge": "ON" if light_on else "OFF",
			"icon_id": &"stance_flashlight",
			"enabled": true,
			"active": light_on,
		},
		{
			"id": &"toggle_crouch",
			"payload": 0,
			"label": "Sigilo",
			"badge": "ON" if crouch_on else "OFF",
			"icon_id": &"stance_crouch" if crouch_on else &"stance_stand",
			"enabled": true,
			"active": crouch_on,
		},
	]

	var squad_items: Array[Dictionary] = [
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_FOLLOW,
			"label": "Seguir",
			"badge": "G",
			"icon_id": &"order_follow",
			"enabled": true,
			"active": active_order == EntityTags.ORDER_FOLLOW,
		},
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_HOLD,
			"label": "Mantener",
			"badge": "",
			"icon_id": &"order_hold",
			"enabled": true,
			"active": active_order == EntityTags.ORDER_HOLD,
		},
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_STEALTH,
			"label": "Sigilo escuadrón",
			"badge": "",
			"icon_id": &"order_stealth",
			"enabled": true,
			"active": active_order == EntityTags.ORDER_STEALTH,
		},
	]
	if companions.is_empty():
		squad_items.append({
			"id": &"switch_companion",
			"payload": &"",
			"label": "Cambiar compañero",
			"badge": "F",
			"icon_id": &"switch_char",
			"enabled": false,
			"active": false,
		})
	else:
		for comp: Dictionary in companions:
			var cid := StringName(str(comp.get("id", &"")))
			var cname: String = str(comp.get("name", "Compañero"))
			squad_items.append({
				"id": &"switch_companion",
				"payload": cid,
				"label": "Controlar: %s" % cname,
				"badge": "F",
				"icon_id": &"switch_char",
				"enabled": true,
				"active": false,
			})

	var system_items: Array[Dictionary] = [
		{
			"id": &"open_inventory",
			"payload": 0,
			"label": "Inventario",
			"badge": "I",
			"icon_id": &"tab_inventory",
			"enabled": true,
			"active": false,
		},
		{
			"id": &"open_community",
			"payload": 0,
			"label": "Comunidad",
			"badge": "C",
			"icon_id": &"tab_community",
			"enabled": true,
			"active": false,
		},
		{
			"id": &"interact_stash",
			"payload": 0,
			"label": "Alijo de base",
			"badge": "E",
			"icon_id": &"slot_stash",
			"enabled": stash_in_range,
			"active": false,
		},
		{
			"id": &"quick_save",
			"payload": 0,
			"label": "Guardar rápido",
			"badge": "F5",
			"icon_id": &"action_save",
			"enabled": true,
			"active": false,
		},
	]

	return [
		{"id": &"weapons", "title": "ARMAS", "icon_id": &"slot_ranged", "items": weapons_items},
		{"id": &"tactical", "title": "TÁCTICO", "icon_id": &"action_heal", "items": tactical_items},
		{"id": &"squad", "title": "ESCUADRÓN", "icon_id": &"tab_community", "items": squad_items},
		{"id": &"system", "title": "GESTIÓN", "icon_id": &"tab_inventory", "items": system_items},
	]
