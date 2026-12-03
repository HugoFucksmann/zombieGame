class_name InventorySerializationLogic
extends RefCounted

## Serialización pura y generación de snapshots de loadout para CharacterInventoryLogic.


static func build_snapshot(
	char_id: StringName,
	backpack: GridInventoryLogic,
	templates: Dictionary,
	armor: InventoryArmorLogic,
	weapons: InventoryWeaponsLogic,
	medicine_counts: Dictionary,
	total_medicines: int
) -> Dictionary:
	var ranged_slots_ids: Array[StringName] = []
	var ranged_slot_indices: Array[int] = []
	var slot_mag_ammo: Array[int] = []
	var mags_by_weapon: Dictionary = {}
	var reserve_by_weapon: Dictionary = {}
	var slot_eff_stats: Array[Dictionary] = []
	var mod_ids_by_slot: Dictionary = {}

	var slot_idx: int = 0
	for inst: ItemInstanceLogic in [weapons.primary_weapon, weapons.secondary_weapon]:
		if inst != null:
			ranged_slots_ids.append(inst.item_id)
			ranged_slot_indices.append(slot_idx)
			slot_mag_ammo.append(inst.mag_ammo)
			mags_by_weapon[inst.item_id] = inst.mag_ammo
			reserve_by_weapon[inst.item_id] = weapons.get_reserve(inst.item_id)
			slot_eff_stats.append(inst.compute_effective_ranged_stats(templates, false))
			var slot_mods: Dictionary = {}
			for m_slot: Variant in inst.installed_mods.keys():
				var m_inst: ItemInstanceLogic = inst.installed_mods[m_slot] as ItemInstanceLogic
				if m_inst != null:
					slot_mods[int(m_slot)] = m_inst.item_id
			mod_ids_by_slot[slot_idx] = slot_mods
		slot_idx += 1

	return {
		"char_id": char_id,
		"equipped_ranged_id": weapons.get_equipped_ranged_id(),
		"equipped_melee_id": weapons.get_equipped_melee_id(),
		"melee_slot_weapon_ids": weapons.get_owned_melee_ids(),
		"active_ranged_slot": weapons.active_ranged_slot,
		"ranged_slot_weapon_ids": ranged_slots_ids,
		"ranged_slot_indices": ranged_slot_indices,
		"slot_mag_ammo": slot_mag_ammo,
		"slot_effective_stats": slot_eff_stats,
		"equipped_mod_ids_by_slot": mod_ids_by_slot,
		"mag_ammo": mags_by_weapon,
		"reserve_ammo": reserve_by_weapon,
		"equipped_armor_ids": armor.build_id_summary(),
		"equipment_modifiers": armor.get_equipment_modifiers(),
		"medicine_counts": medicine_counts,
		"total_medicines": total_medicines,
		"grid_columns": backpack.columns,
		"grid_unlocked_rows": backpack.unlocked_rows,
		"grid_max_rows": backpack.max_rows,
	}


static func to_dict(
	char_id: StringName,
	class_data: CharacterClassData,
	backpack: GridInventoryLogic,
	armor: InventoryArmorLogic,
	weapons: InventoryWeaponsLogic
) -> Dictionary:
	return {
		"char_id": String(char_id),
		"class_id": String(class_data.class_id) if class_data != null else "",
		"active_ranged_slot": weapons.active_ranged_slot,
		"carry_stat_rows_bonus": armor.carry_stat_rows_bonus,
		"equipped_armor": armor.to_dict(),
		"primary_weapon": weapons.primary_weapon.to_dict() if weapons.primary_weapon != null else {},
		"secondary_weapon": weapons.secondary_weapon.to_dict() if weapons.secondary_weapon != null else {},
		"melee_weapon": weapons.melee_weapon.to_dict() if weapons.melee_weapon != null else {},
		"backpack": backpack.to_dict(),
	}


static func apply_from_dict(
	data: Dictionary,
	backpack: GridInventoryLogic,
	templates: Dictionary,
	armor: InventoryArmorLogic,
	weapons: InventoryWeaponsLogic
) -> void:
	var carry_bonus: int = maxi(0, int(data.get("carry_stat_rows_bonus", 0)))
	armor.apply_from_dict(data.get("equipped_armor", {}), carry_bonus)
	weapons.apply_from_dict(data)

	var bp_raw: Variant = data.get("backpack", {})
	if bp_raw is Dictionary:
		backpack.from_dict(bp_raw as Dictionary, templates)
	armor.refresh_backpack_rows()
