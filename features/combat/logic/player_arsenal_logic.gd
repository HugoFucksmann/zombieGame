class_name PlayerArsenalLogic
extends RefCounted

## Estado de armas del superviviente activo: ranuras a distancia y melee, arma activa, munición de
## reserva, medicinas y mods/armadura equipados. Lógica pura (sin nodos): interpreta el snapshot de
## `EventBus.character_loadout_updated` y devuelve qué debe refrescar la presentación.

const DEFAULT_RESERVE_AMMO: int = 999

var ranged_slots: Array[RangedWeaponLogic] = []
var active_ranged_index: int = 0
var melee_slots: Array[MeleeWeaponLogic] = []
var active_melee_index: int = 0
var reserve_ammo: Dictionary = {} # weapon_id -> int
var medkits: int = 2
var equipped_mods_by_slot: Dictionary = {} # slot_idx -> {mod_slot_type -> mod_id}
var equipped_armor_ids: Dictionary = {}

var _ranged_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
var _loadout_char_id: StringName = &""


func setup(ranged_weapons: Array[RangedWeaponData], melee_weapons: Array[MeleeWeaponData]) -> void:
	## Carga las armas disponibles (modo sandbox: todas, con reserva abundante).
	melee_slots.clear()
	for mdata: MeleeWeaponData in melee_weapons:
		if mdata != null:
			melee_slots.append(MeleeWeaponLogic.new(mdata))
	if melee_slots.is_empty():
		melee_slots.append(MeleeWeaponLogic.new(MeleeWeaponData.new()))

	ranged_slots.clear()
	_ranged_catalog.clear()
	for wdata: RangedWeaponData in ranged_weapons:
		if wdata != null:
			_ranged_catalog[wdata.weapon_id] = wdata
			ranged_slots.append(RangedWeaponLogic.new(wdata))
			reserve_ammo[wdata.weapon_id] = DEFAULT_RESERVE_AMMO
	if ranged_slots.is_empty():
		var fallback := RangedWeaponData.new()
		_ranged_catalog[fallback.weapon_id] = fallback
		ranged_slots.append(RangedWeaponLogic.new(fallback))


func active_ranged() -> RangedWeaponLogic:
	return ranged_slots[active_ranged_index]


func active_melee() -> MeleeWeaponLogic:
	return melee_slots[active_melee_index]


func get_reserve(weapon_id: StringName) -> int:
	return int(reserve_ammo.get(weapon_id, 0))


func set_reserve(weapon_id: StringName, amount: int) -> void:
	reserve_ammo[weapon_id] = maxi(0, amount)


func get_active_mods() -> Dictionary:
	return equipped_mods_by_slot.get(active_ranged_index, {}) as Dictionary


func active_slot_has_mod(mod_id: StringName) -> bool:
	for mod_v: Variant in get_active_mods().values():
		if StringName(str(mod_v)) == mod_id:
			return true
	return false


func invalidate_loadout() -> void:
	## Fuerza reconstrucción completa de ranuras en el próximo `apply_loadout` (p. ej. al cambiar de personaje).
	_loadout_char_id = &""


func cycle_melee() -> bool:
	if melee_slots.size() <= 1:
		return false
	active_melee_index = posmod(active_melee_index + 1, melee_slots.size())
	return true


func resolve_ranged_switch(requested_slot: int, cycle_delta: int) -> int:
	## Devuelve el índice destino según la petición (slot directo o ciclo); el actual si no hay cambio.
	if requested_slot >= 0:
		return requested_slot if requested_slot < ranged_slots.size() else active_ranged_index
	if cycle_delta != 0 and ranged_slots.size() > 1:
		return posmod(active_ranged_index + cycle_delta, ranged_slots.size())
	return active_ranged_index


func apply_loadout(loadout: Dictionary, char_id: StringName) -> Dictionary:
	## Aplica el snapshot del inventario. Devuelve {"armor_changed": bool, "refresh_weapons": bool}.
	var allowed: Array = loadout.get("ranged_slot_weapon_ids", loadout.get("allowed_ranged_ids", []))
	var slot_eff_stats: Array = loadout.get("slot_effective_stats", [])
	var new_mods_by_slot: Dictionary = loadout.get("equipped_mod_ids_by_slot", {})
	var new_armor_ids: Dictionary = loadout.get("equipped_armor_ids", {})
	var armor_changed: bool = new_armor_ids != equipped_armor_ids
	var mods_changed: bool = new_mods_by_slot != equipped_mods_by_slot
	equipped_armor_ids = new_armor_ids.duplicate(true)
	equipped_mods_by_slot = new_mods_by_slot.duplicate(true)

	var is_incremental: bool = (_loadout_char_id == char_id) and _matches_current_slots(allowed)

	reserve_ammo.clear()
	var res_dict: Dictionary = loadout.get("reserve_ammo", {})
	for k: Variant in res_dict.keys():
		reserve_ammo[StringName(str(k))] = int(res_dict[k])

	medkits = int(loadout.get("total_medicines", loadout.get("medkits", medkits)))

	if is_incremental:
		for i: int in mini(ranged_slots.size(), slot_eff_stats.size()):
			if slot_eff_stats[i] is Dictionary:
				ranged_slots[i].apply_mod_stats(slot_eff_stats[i] as Dictionary)
		var prev_slot: int = active_ranged_index
		var prev_melee: StringName = active_melee().data.weapon_id
		_select_from_loadout(loadout)
		var changed: bool = mods_changed or prev_slot != active_ranged_index or prev_melee != active_melee().data.weapon_id
		return {"armor_changed": armor_changed, "refresh_weapons": changed}

	_loadout_char_id = char_id
	if not allowed.is_empty():
		_rebuild_slots(allowed, slot_eff_stats, loadout.get("mag_ammo", {}) as Dictionary)

	active_ranged_index = 0
	_select_from_loadout(loadout)
	return {"armor_changed": armor_changed, "refresh_weapons": true}


func _rebuild_slots(allowed: Array, slot_eff_stats: Array, mags: Dictionary) -> void:
	ranged_slots.clear()
	for i: int in allowed.size():
		var wid := StringName(str(allowed[i]))
		var wdata: RangedWeaponData = _ranged_catalog.get(wid, null) as RangedWeaponData
		if wdata == null:
			continue
		var wl := RangedWeaponLogic.new(wdata)
		if i < slot_eff_stats.size() and slot_eff_stats[i] is Dictionary:
			wl.apply_mod_stats(slot_eff_stats[i] as Dictionary)
		if mags.has(wid):
			wl.current_ammo = int(mags[wid])
		ranged_slots.append(wl)
	if ranged_slots.is_empty():
		ranged_slots.append(RangedWeaponLogic.new(RangedWeaponData.new()))


func _matches_current_slots(allowed: Array) -> bool:
	if allowed.is_empty() or allowed.size() != ranged_slots.size():
		return false
	for i: int in allowed.size():
		if StringName(str(allowed[i])) != ranged_slots[i].data.weapon_id:
			return false
	return true


func _select_from_loadout(loadout: Dictionary) -> void:
	if loadout.has("equipped_ranged_id"):
		_select_ranged_by_id(StringName(str(loadout["equipped_ranged_id"])))
	if loadout.has("equipped_melee_id"):
		_select_melee_by_id(StringName(str(loadout["equipped_melee_id"])))


func _select_ranged_by_id(weapon_id: StringName) -> void:
	for i: int in ranged_slots.size():
		if ranged_slots[i].data.weapon_id == weapon_id:
			active_ranged_index = i
			return


func _select_melee_by_id(weapon_id: StringName) -> void:
	for i: int in melee_slots.size():
		if melee_slots[i].data.weapon_id == weapon_id:
			active_melee_index = i
			return
