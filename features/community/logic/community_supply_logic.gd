class_name CommunitySupplyLogic
extends RefCounted

## Lógica pura de suministros, medicina, botín, estadísticas aplicadas y sincronización
## de armamento sobre inventarios y registros de comunidad (sin dependencias de escena).


static func build_loadout_snapshot(inv: CharacterInventoryLogic, member_rec: Dictionary) -> Dictionary:
	var snap: Dictionary = inv.to_snapshot()
	if member_rec.has("tint_color"):
		snap["tint_color"] = member_rec["tint_color"]
	if member_rec.has("skin_id"):
		snap["skin_id"] = member_rec["skin_id"]
	return snap


static func can_use_medicine_item(
	inv: CharacterInventoryLogic,
	member_rec: Dictionary,
	med_instance_id: StringName
) -> Dictionary:
	if inv == null or member_rec.is_empty() or not bool(member_rec.get("alive", false)):
		return {"ok": false, "notify": "", "med_preview": null}
	var med_inst: ItemInstanceLogic = inv.backpack.items.get(med_instance_id, null) as ItemInstanceLogic
	if med_inst == null:
		return {"ok": false, "notify": "", "med_preview": null}
	var med_preview: MedicineData = med_inst.get_template(inv.templates) as MedicineData
	if med_preview == null:
		return {"ok": false, "notify": "", "med_preview": null}

	var cur_hp: float = float(member_rec.get("hp", 100.0))
	var max_hp: float = float(member_rec.get("max_hp", 100.0))
	if cur_hp >= max_hp - 0.05:
		return {"ok": false, "notify": "Salud ya al máximo", "med_preview": med_preview}

	return {"ok": true, "notify": "", "med_preview": med_preview}


static func compute_medicine_effect(
	med: MedicineData,
	stats: Dictionary
) -> Dictionary:
	var base_power: float = float(stats.get("base_heal_power", 0.0))
	var heal_eff: float = float(stats.get("healing_efficiency_mult", 1.0))
	var final_heal: float = (med.heal_amount + base_power) * heal_eff
	return {
		"heal": final_heal,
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
			if added >= final_amt:
				remaining = 0
			elif added <= 0:
				remaining = amount
			else:
				var unadded_ratio: float = float(final_amt - added) / float(final_amt)
				remaining = clampi(int(roundf(float(amount) * unadded_ratio)), 1, amount)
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


static func get_available_supply_count(
	inv: CharacterInventoryLogic,
	base_stash: BaseStashLogic,
	item_id: StringName,
	include_base_stash: bool
) -> int:
	var total: int = 0
	if inv != null:
		total += inv.backpack.get_total_count(item_id)
	if include_base_stash and base_stash != null:
		total += base_stash.grid.get_total_count(item_id)
	return total


static func consume_supply_quantity(
	inv: CharacterInventoryLogic,
	base_stash: BaseStashLogic,
	item_id: StringName,
	amount: int,
	include_base_stash: bool,
	item_templates: Dictionary = {}
) -> Dictionary:
	if amount <= 0:
		return {"ok": true, "consumed": 0, "from_backpack": 0, "from_stash": 0}
	var available: int = get_available_supply_count(inv, base_stash, item_id, include_base_stash)
	if available < amount:
		return {"ok": false, "consumed": 0, "from_backpack": 0, "from_stash": 0}

	var tmpls: Dictionary = item_templates if not item_templates.is_empty() else (inv.templates if inv != null else {})
	var remaining: int = amount
	var from_stash: int = 0
	var from_backpack: int = 0

	if include_base_stash and base_stash != null and remaining > 0:
		from_stash = base_stash.grid.consume_item_quantity(item_id, remaining, tmpls)
		remaining -= from_stash

	if inv != null and remaining > 0:
		from_backpack = inv.backpack.consume_item_quantity(item_id, remaining, inv.templates)
		remaining -= from_backpack

	return {
		"ok": remaining <= 0,
		"consumed": from_stash + from_backpack,
		"from_backpack": from_backpack,
		"from_stash": from_stash,
	}
