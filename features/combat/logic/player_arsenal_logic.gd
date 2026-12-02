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
var _melee_catalog: Dictionary = {} # weapon_id -> MeleeWeaponData
var _slot_inventory_indices: Array[int] = []
var _loadout_char_id: StringName = &""


func setup(ranged_weapons: Array[RangedWeaponData], melee_weapons: Array[MeleeWeaponData]) -> void:
	## Carga las armas disponibles (modo sandbox: todas, con reserva abundante).
	melee_slots.clear()
	_melee_catalog.clear()
	for mdata: MeleeWeaponData in melee_weapons:
		if mdata != null:
			_melee_catalog[mdata.weapon_id] = mdata
			melee_slots.append(MeleeWeaponLogic.new(mdata))
	if melee_slots.is_empty():
		var melee_fallback := MeleeWeaponData.new()
		_melee_catalog[melee_fallback.weapon_id] = melee_fallback
		melee_slots.append(MeleeWeaponLogic.new(melee_fallback))

	ranged_slots.clear()
	_slot_inventory_indices.clear()
	_ranged_catalog.clear()
	for wdata: RangedWeaponData in ranged_weapons:
		if wdata != null:
			_ranged_catalog[wdata.weapon_id] = wdata
			_slot_inventory_indices.append(ranged_slots.size())
			ranged_slots.append(RangedWeaponLogic.new(wdata))
			reserve_ammo[wdata.weapon_id] = DEFAULT_RESERVE_AMMO
	if ranged_slots.is_empty():
		var fallback := RangedWeaponData.new()
		_ranged_catalog[fallback.weapon_id] = fallback
		ranged_slots.append(RangedWeaponLogic.new(fallback))
		_slot_inventory_indices.append(0)


func has_ranged_equipped() -> bool:
	return not ranged_slots.is_empty()


func active_ranged() -> RangedWeaponLogic:
	if ranged_slots.is_empty():
		return null
	active_ranged_index = clampi(active_ranged_index, 0, ranged_slots.size() - 1)
	return ranged_slots[active_ranged_index]


func active_melee() -> MeleeWeaponLogic:
	if melee_slots.is_empty():
		return null
	active_melee_index = clampi(active_melee_index, 0, melee_slots.size() - 1)
	return melee_slots[active_melee_index]


func get_reserve(weapon_id: StringName) -> int:
	return int(reserve_ammo.get(weapon_id, 0))


func set_reserve(weapon_id: StringName, amount: int) -> void:
	reserve_ammo[weapon_id] = maxi(0, amount)


func get_active_inventory_slot() -> int:
	return _get_active_inventory_slot()


func _get_active_inventory_slot() -> int:
	if ranged_slots.is_empty():
		return -1
	if active_ranged_index >= 0 and active_ranged_index < _slot_inventory_indices.size():
		return _slot_inventory_indices[active_ranged_index]
	return active_ranged_index


func get_active_mods() -> Dictionary:
	var inv_slot: int = _get_active_inventory_slot()
	if inv_slot < 0:
		return {}
	if equipped_mods_by_slot.has(inv_slot):
		return equipped_mods_by_slot[inv_slot] as Dictionary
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
	if ranged_slots.is_empty():
		return 0
	if requested_slot >= 0:
		return requested_slot if requested_slot < ranged_slots.size() else active_ranged_index
	if cycle_delta != 0 and ranged_slots.size() > 1:
		return posmod(active_ranged_index + cycle_delta, ranged_slots.size())
	return active_ranged_index


func apply_loadout(loadout: Dictionary, char_id: StringName) -> Dictionary:
	## Aplica el snapshot del inventario. Devuelve {"armor_changed": bool, "refresh_weapons": bool}.
	var allowed: Array = loadout.get("ranged_slot_weapon_ids", [])
	var slot_indices_raw: Array = loadout.get("ranged_slot_indices", [])
	var slot_indices: Array[int] = []
	if slot_indices_raw.size() == allowed.size() and not allowed.is_empty():
		for v: Variant in slot_indices_raw:
			slot_indices.append(int(v))
	else:
		for i: int in allowed.size():
			slot_indices.append(i)

	var owned_melee_ids: Array[StringName] = _resolve_owned_melee_ids(loadout)
	var slot_eff_stats: Array = loadout.get("slot_effective_stats", [])
	var new_mods_by_slot: Dictionary = loadout.get("equipped_mod_ids_by_slot", {})
	var new_armor_ids: Dictionary = loadout.get("equipped_armor_ids", {})
	var armor_changed: bool = new_armor_ids != equipped_armor_ids
	var mods_changed: bool = new_mods_by_slot != equipped_mods_by_slot
	equipped_armor_ids = new_armor_ids.duplicate(true)
	equipped_mods_by_slot = new_mods_by_slot.duplicate(true)

	var is_incremental: bool = (_loadout_char_id == char_id) and _matches_current_slots(allowed, slot_indices)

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
		var prev_melee_w: MeleeWeaponLogic = active_melee()
		var prev_melee: StringName = prev_melee_w.data.weapon_id if prev_melee_w != null else &""
		var melee_list_changed: bool = (not owned_melee_ids.is_empty()) and (not _matches_current_melee_slots(owned_melee_ids))
		if melee_list_changed:
			_rebuild_melee_slots(owned_melee_ids)
		_select_from_loadout(loadout)
		var cur_melee_w: MeleeWeaponLogic = active_melee()
		var cur_melee: StringName = cur_melee_w.data.weapon_id if cur_melee_w != null else &""
		# Añadir un arma melee a la lista no reemplaza la activa: no hace falta rehacer los visuales
		var changed: bool = mods_changed or prev_slot != active_ranged_index or prev_melee != cur_melee
		return {"armor_changed": armor_changed, "refresh_weapons": changed}

	_loadout_char_id = char_id
	if allowed.is_empty():
		ranged_slots.clear()
		_slot_inventory_indices.clear()
	else:
		_rebuild_slots(
			allowed,
			slot_indices,
			slot_eff_stats,
			loadout.get("mag_ammo", {}) as Dictionary,
			loadout.get("slot_mag_ammo", []) as Array
		)
	if not owned_melee_ids.is_empty():
		_rebuild_melee_slots(owned_melee_ids)

	active_ranged_index = 0
	active_melee_index = 0
	_select_from_loadout(loadout)
	return {"armor_changed": armor_changed, "refresh_weapons": true}


func _resolve_owned_melee_ids(loadout: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	if loadout.has("melee_slot_weapon_ids"):
		var raw: Variant = loadout["melee_slot_weapon_ids"]
		if raw is Array:
			for v: Variant in raw as Array:
				var wid := StringName(str(v))
				if wid != &"" and not result.has(wid):
					result.append(wid)
	elif loadout.has("equipped_melee_id"):
		var eq_id := StringName(str(loadout["equipped_melee_id"]))
		if eq_id != &"":
			result.append(eq_id)
	return result


func _rebuild_melee_slots(owned_ids: Array[StringName]) -> void:
	melee_slots.clear()
	for wid: StringName in owned_ids:
		var mdata: MeleeWeaponData = _melee_catalog.get(wid, null) as MeleeWeaponData
		if mdata != null:
			melee_slots.append(MeleeWeaponLogic.new(mdata))
	if melee_slots.is_empty():
		var fallback: MeleeWeaponData = _melee_catalog.get(&"combat_knife", null) as MeleeWeaponData
		melee_slots.append(MeleeWeaponLogic.new(fallback if fallback != null else MeleeWeaponData.new()))
	active_melee_index = clampi(active_melee_index, 0, melee_slots.size() - 1)


func _matches_current_melee_slots(owned_ids: Array[StringName]) -> bool:
	if owned_ids.size() != melee_slots.size():
		return false
	for i: int in owned_ids.size():
		if owned_ids[i] != melee_slots[i].data.weapon_id:
			return false
	return true


func _rebuild_slots(allowed: Array, slot_indices: Array[int], slot_eff_stats: Array, mags: Dictionary, slot_mags: Array) -> void:
	ranged_slots.clear()
	_slot_inventory_indices.clear()
	for i: int in allowed.size():
		var wid := StringName(str(allowed[i]))
		var wdata: RangedWeaponData = _ranged_catalog.get(wid, null) as RangedWeaponData
		if wdata == null:
			continue
		var wl := RangedWeaponLogic.new(wdata)
		if i < slot_eff_stats.size() and slot_eff_stats[i] is Dictionary:
			wl.apply_mod_stats(slot_eff_stats[i] as Dictionary)
		if i < slot_mags.size():
			wl.current_ammo = clampi(int(slot_mags[i]), 0, wl.effective_magazine_size)
		elif mags.has(wid):
			wl.current_ammo = clampi(int(mags[wid]), 0, wl.effective_magazine_size)
		ranged_slots.append(wl)
		_slot_inventory_indices.append(slot_indices[i] if i < slot_indices.size() else i)
	if ranged_slots.is_empty():
		ranged_slots.append(RangedWeaponLogic.new(RangedWeaponData.new()))
		_slot_inventory_indices.append(0)


func _matches_current_slots(allowed: Array, slot_indices: Array[int]) -> bool:
	if allowed.size() != ranged_slots.size():
		return false
	if slot_indices.size() != _slot_inventory_indices.size():
		return false
	for i: int in allowed.size():
		if StringName(str(allowed[i])) != ranged_slots[i].data.weapon_id:
			return false
		if slot_indices[i] != _slot_inventory_indices[i]:
			return false
	return true


func _select_from_loadout(loadout: Dictionary) -> void:
	if loadout.has("active_ranged_slot"):
		var target_inv_slot: int = int(loadout["active_ranged_slot"])
		var mapped_idx: int = _slot_inventory_indices.find(target_inv_slot)
		if mapped_idx >= 0 and mapped_idx < ranged_slots.size():
			active_ranged_index = mapped_idx
		elif loadout.has("equipped_ranged_id"):
			_select_ranged_by_id(StringName(str(loadout["equipped_ranged_id"])))
	elif loadout.has("equipped_ranged_id"):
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
