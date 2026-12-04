class_name LoadoutSnapshotUtils
extends RefCounted

## Helpers puros para interpretar el diccionario `character_loadout_updated` sin duplicar lógica
## de índices de ranura, mods, cargadores, reservas y medicinas entre `combat/` y `community/`.


static func extract_ranged_slot_indices(loadout: Dictionary, slot_count: int) -> Array[int]:
	var out: Array[int] = []
	var raw: Variant = loadout.get("ranged_slot_indices", [])
	if raw is Array and (raw as Array).size() == slot_count and slot_count > 0:
		for v: Variant in raw as Array:
			out.append(int(v))
	else:
		for i: int in slot_count:
			out.append(i)
	return out


static func resolve_total_medicines(loadout: Dictionary, fallback: int = 0) -> int:
	return int(loadout.get("total_medicines", loadout.get("medkits", fallback)))


static func resolve_reserve_map(loadout: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var raw: Variant = loadout.get("reserve_ammo", {})
	if raw is Dictionary:
		var res_dict := raw as Dictionary
		for k: Variant in res_dict.keys():
			out[StringName(str(k))] = int(res_dict[k])
	return out


static func resolve_owned_melee_ids(loadout: Dictionary) -> Array[StringName]:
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


static func resolve_slot_mods(mods_by_slot: Dictionary, inv_slot: int, list_idx: int = -1) -> Dictionary:
	if inv_slot >= 0 and mods_by_slot.has(inv_slot):
		var raw_inv: Variant = mods_by_slot[inv_slot]
		if raw_inv is Dictionary:
			return (raw_inv as Dictionary).duplicate(true)
	if list_idx >= 0 and mods_by_slot.has(list_idx):
		var raw_list: Variant = mods_by_slot[list_idx]
		if raw_list is Dictionary:
			return (raw_list as Dictionary).duplicate(true)
	return {}


static func resolve_slot_mag_ammo(
	loadout: Dictionary,
	list_idx: int,
	weapon_id: StringName,
	fallback: int = 0
) -> int:
	var slot_mags_raw: Variant = loadout.get("slot_mag_ammo", [])
	if slot_mags_raw is Array:
		var slot_mags := slot_mags_raw as Array
		if list_idx >= 0 and list_idx < slot_mags.size():
			return int(slot_mags[list_idx])
	var mags_raw: Variant = loadout.get("mag_ammo", {})
	if mags_raw is Dictionary:
		var mags := mags_raw as Dictionary
		if mags.has(weapon_id):
			return int(mags[weapon_id])
		var str_id := String(weapon_id)
		if mags.has(str_id):
			return int(mags[str_id])
	return fallback


static func resolve_active_ranged_selection(loadout: Dictionary, resolved_weapon_id: StringName) -> Dictionary:
	var raw_weapons: Variant = loadout.get("ranged_slot_weapon_ids", [])
	var slot_weapons: Array = raw_weapons as Array if raw_weapons is Array else []
	var slot_indices: Array[int] = extract_ranged_slot_indices(loadout, slot_weapons.size())
	var active_inv_slot: int = int(loadout.get("active_ranged_slot", 0))

	var list_idx: int = slot_indices.find(active_inv_slot)
	if list_idx < 0 and resolved_weapon_id != &"":
		for i: int in slot_weapons.size():
			if StringName(str(slot_weapons[i])) == resolved_weapon_id:
				list_idx = i
				if i < slot_indices.size():
					active_inv_slot = slot_indices[i]
				break

	var mods_by_slot_raw: Variant = loadout.get("equipped_mod_ids_by_slot", {})
	var mods_by_slot: Dictionary = mods_by_slot_raw as Dictionary if mods_by_slot_raw is Dictionary else {}
	var mods: Dictionary = resolve_slot_mods(mods_by_slot, active_inv_slot, list_idx)

	var eff_stats: Dictionary = {}
	var raw_eff: Variant = loadout.get("slot_effective_stats", [])
	if raw_eff is Array:
		var slot_eff := raw_eff as Array
		if list_idx >= 0 and list_idx < slot_eff.size() and slot_eff[list_idx] is Dictionary:
			eff_stats = slot_eff[list_idx] as Dictionary

	return {
		"list_idx": list_idx,
		"inv_slot": active_inv_slot,
		"mods": mods,
		"effective_stats": eff_stats,
	}
