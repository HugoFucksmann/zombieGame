class_name CommunitySupplyLogic
extends RefCounted

## Lógica pura de suministros, medicina, botín, estadísticas aplicadas y sincronización
## de armamento sobre inventarios y registros de comunidad (sin dependencias de escena).


static func build_loadout_snapshot(inv: CharacterInventoryLogic, member_rec: Dictionary) -> Dictionary:
	var snap: Dictionary = inv.to_snapshot()
	if member_rec.has("tint_color"):
		snap["tint_color"] = member_rec["tint_color"]
	return snap


static func can_use_medicine_item(
	inv: CharacterInventoryLogic,
	member_rec: Dictionary,
	stats: Dictionary,
	is_active: bool,
	med_instance_id: StringName
) -> Dictionary:
	if inv == null or member_rec.is_empty() or not bool(member_rec.get("alive", false)):
		return {"ok": false, "notify": "", "med_preview": null, "aura_radius": 0.0}
	var med_inst: ItemInstanceLogic = inv.backpack.items.get(med_instance_id, null) as ItemInstanceLogic
	if med_inst == null:
		return {"ok": false, "notify": "", "med_preview": null, "aura_radius": 0.0}
	var med_preview: MedicineData = med_inst.get_template(inv.templates) as MedicineData
	if med_preview == null:
		return {"ok": false, "notify": "", "med_preview": null, "aura_radius": 0.0}

	var cur_hp: float = float(member_rec.get("hp", 100.0))
	var max_hp: float = float(member_rec.get("max_hp", 100.0))
	var aura_radius: float = float(stats.get("field_medic_aura_radius", 0.0))
	var can_aura_heal: bool = med_preview.supports_medic_aura and aura_radius > 0.0 and is_active
	if cur_hp >= max_hp - 0.05 and not can_aura_heal:
		return {"ok": false, "notify": "Salud ya al máximo", "med_preview": med_preview, "aura_radius": aura_radius}

	return {"ok": true, "notify": "", "med_preview": med_preview, "aura_radius": aura_radius}


static func compute_medicine_effect(
	med: MedicineData,
	stats: Dictionary,
	is_active: bool,
	aura_radius: float
) -> Dictionary:
	var heal_eff: float = float(stats.get("healing_efficiency_mult", 1.0))
	var final_heal: float = med.heal_amount * heal_eff
	var final_aura: float = aura_radius if (med.supports_medic_aura and is_active) else 0.0
	return {
		"heal": final_heal,
		"aura_radius": final_aura,
		"message": "%s usado (+%.0f HP)" % [med.display_name, final_heal],
	}


static func resolve_loot_pickup(
	inv: CharacterInventoryLogic,
	pickup_type: StringName,
	amount: int,
	item_templates: Dictionary,
	stats: Dictionary
) -> Dictionary:
	if inv == null:
		return {"added": 0, "remaining": amount, "message": ""}

	var added: int = 0
	var remaining: int = amount
	var message: String = ""

	if pickup_type == &"medkit" or pickup_type == &"med_medkit" or pickup_type == &"med_bandage" or pickup_type == &"med_painkiller":
		var med_id: StringName = &"med_medkit" if pickup_type == &"medkit" else pickup_type
		added = inv.add_item_to_backpack(med_id, amount)
		remaining = maxi(0, amount - added)
		var med_name: String = GameDataCatalog.get_item_display_name(med_id, item_templates)
		if added > 0:
			message = "+%d %s guardado en mochila" % [added, med_name]
		else:
			message = "Mochila sin espacio para %s" % med_name
	elif pickup_type == &"ammo":
		var ammo_mult: float = float(stats.get("extra_ammo_mult", 1.0))
		var final_amt: int = maxi(1, int(roundf(float(amount) * ammo_mult)))
		var w_id: StringName = inv.get_equipped_ranged_id()
		if w_id == &"":
			remaining = amount
			message = "Sin arma a distancia equipada para guardar munición"
		else:
			added = inv.add_ammo(w_id, final_amt)
			remaining = maxi(0, amount - added)
			if added > 0:
				message = "+%d Munición (%s)" % [added, GameDataCatalog.get_weapon_display_name(w_id)]
			else:
				message = "Mochila sin espacio para munición"
	elif item_templates.has(pickup_type):
		added = inv.add_item_to_backpack(pickup_type, amount)
		remaining = maxi(0, amount - added)
		var item_name: String = GameDataCatalog.get_item_display_name(pickup_type, item_templates)
		if added > 0:
			message = "+%d %s recogido" % [added, item_name]
		else:
			message = "Mochila sin espacio para %s" % item_name

	return {
		"added": added,
		"remaining": remaining,
		"message": message,
	}


static func sync_weapons_to_inventory(
	inv: CharacterInventoryLogic,
	ranged_id: StringName,
	melee_id: StringName,
	ranged_slot_idx: int = -1
) -> bool:
	if inv == null:
		return false
	var ui_dirty: bool = false
	var prev_slot: int = inv.active_ranged_slot
	if ranged_slot_idx >= 0:
		if inv.select_ranged_slot(ranged_slot_idx):
			ui_dirty = ui_dirty or (inv.active_ranged_slot != prev_slot)
		elif ranged_id != &"" and inv.equip_ranged(ranged_id):
			ui_dirty = true
	elif ranged_id != &"":
		if inv.equip_ranged(ranged_id):
			ui_dirty = ui_dirty or (inv.active_ranged_slot != prev_slot)
	if melee_id != &"" and melee_id != inv.get_equipped_melee_id():
		if inv.equip_melee(melee_id):
			ui_dirty = true
	return ui_dirty


static func apply_effective_stats(
	roster: CommunityRosterLogic,
	inv: CharacterInventoryLogic,
	char_id: StringName,
	stats: Dictionary
) -> Dictionary:
	if not roster.members.has(char_id):
		return {"valid": false, "emit_vitals": false, "rows_changed": false, "hp": 0.0, "max_hp": 0.0}

	var new_max: float = maxf(1.0, float(stats.get("max_hp", 100.0)))
	var emit_vitals: bool = false
	if not roster.is_vitals_initialized(char_id):
		roster.mark_vitals_initialized(char_id)
		roster.set_member_vitals(char_id, new_max, new_max)
		emit_vitals = true
	else:
		var old_hp: float = float(roster.members[char_id]["hp"])
		var old_max: float = float(roster.members[char_id]["max_hp"])
		var next_hp: float = clampf(old_hp + maxf(0.0, new_max - old_max), 1.0, new_max)
		roster.set_member_vitals(char_id, next_hp, new_max)

	var rows_changed: bool = false
	if inv != null:
		var prev_rows: int = inv.backpack.unlocked_rows
		var new_rows: int = inv.update_grid_capacity(int(stats.get("carry_stat_rows_bonus", 0)))
		rows_changed = (new_rows != prev_rows)

	var rec: Dictionary = roster.members[char_id]
	return {
		"valid": true,
		"emit_vitals": emit_vitals,
		"rows_changed": rows_changed,
		"hp": float(rec["hp"]),
		"max_hp": float(rec["max_hp"]),
	}
