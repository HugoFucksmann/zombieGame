class_name InventoryWeaponsLogic
extends RefCounted

## Gestión pura de armamento equipado del personaje (2 ranuras a distancia por clase + 1 melee),
## acoplamiento de mods, munición en cargador/reserva y recarga desde mochila.

var primary_weapon: ItemInstanceLogic = null
var secondary_weapon: ItemInstanceLogic = null
var melee_weapon: ItemInstanceLogic = null
var active_ranged_slot: int = 0 # 0 = primaria, 1 = secundaria

var _class_data: CharacterClassData
var _templates: Dictionary
var _backpack: GridInventoryLogic
var _id_gen: IdGenerator


func _init(
	p_class_data: CharacterClassData,
	p_templates: Dictionary,
	p_backpack: GridInventoryLogic,
	p_id_gen: IdGenerator
) -> void:
	_class_data = p_class_data
	_templates = p_templates
	_backpack = p_backpack
	_id_gen = p_id_gen


func populate_starting_weapons() -> void:
	if _class_data == null:
		var pistol_data: RangedWeaponData = _templates.get(&"pistol", null) as RangedWeaponData
		var mag_sz: int = pistol_data.magazine_size if pistol_data != null else 15
		primary_weapon = ItemInstanceLogic.new(_id_gen.next_id(&"wpn"), &"pistol", 1, mag_sz)
		melee_weapon = ItemInstanceLogic.new(_id_gen.next_id(&"mel"), &"combat_knife", 1)
		return

	if _class_data.preferred_weapon_id != &"" and _templates.has(_class_data.preferred_weapon_id):
		var pw: RangedWeaponData = _templates[_class_data.preferred_weapon_id] as RangedWeaponData
		if pw != null:
			primary_weapon = ItemInstanceLogic.new(_id_gen.next_id(&"wpn"), pw.weapon_id, 1, pw.magazine_size)

	if _class_data.starting_secondary_id != &"" and _templates.has(_class_data.starting_secondary_id):
		var sw: RangedWeaponData = _templates[_class_data.starting_secondary_id] as RangedWeaponData
		if sw != null:
			secondary_weapon = ItemInstanceLogic.new(_id_gen.next_id(&"wpn"), sw.weapon_id, 1, sw.magazine_size)

	if _class_data.starting_melee_id != &"" and _templates.has(_class_data.starting_melee_id):
		melee_weapon = ItemInstanceLogic.new(_id_gen.next_id(&"mel"), _class_data.starting_melee_id, 1)


func get_ranged_slot(slot_idx: int) -> ItemInstanceLogic:
	return primary_weapon if slot_idx == 0 else secondary_weapon


func get_active_ranged_instance() -> ItemInstanceLogic:
	if active_ranged_slot == 1 and secondary_weapon != null:
		return secondary_weapon
	if primary_weapon != null:
		return primary_weapon
	return secondary_weapon


func get_equipped_ranged_id() -> StringName:
	var inst: ItemInstanceLogic = get_active_ranged_instance()
	return inst.item_id if inst != null else &""


func get_equipped_melee_id() -> StringName:
	return melee_weapon.item_id if melee_weapon != null else &""


func get_owned_melee_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	if melee_weapon != null and melee_weapon.item_id != &"":
		ids.append(melee_weapon.item_id)
	for inst: ItemInstanceLogic in _backpack.items.values():
		if inst != null and inst.is_melee_weapon(_templates) and inst.item_id != &"" and not ids.has(inst.item_id):
			ids.append(inst.item_id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids


func can_use_ranged(weapon_id: StringName) -> bool:
	var wdata: RangedWeaponData = _templates.get(weapon_id, null) as RangedWeaponData
	if wdata == null:
		return false
	if _class_data == null:
		return true
	return _class_data.allows_ranged_category(int(wdata.category))


func can_equip_in_ranged_slot(slot_idx: int, weapon_data: RangedWeaponData) -> bool:
	if weapon_data == null:
		return false
	if _class_data == null:
		return true
	if slot_idx == 0:
		return _class_data.allows_primary_category(int(weapon_data.category))
	if slot_idx == 1:
		return _class_data.allows_secondary_category(int(weapon_data.category))
	return false


func select_ranged_slot(slot_idx: int) -> bool:
	if slot_idx == 0 and primary_weapon != null:
		active_ranged_slot = 0
		return true
	if slot_idx == 1 and secondary_weapon != null:
		active_ranged_slot = 1
		return true
	return false


func equip_ranged(weapon_id: StringName) -> bool:
	if primary_weapon != null and primary_weapon.item_id == weapon_id:
		active_ranged_slot = 0
		return true
	if secondary_weapon != null and secondary_weapon.item_id == weapon_id:
		active_ranged_slot = 1
		return true
	if not can_use_ranged(weapon_id):
		return false
	var inst: ItemInstanceLogic = _backpack.find_first_instance_by_id(weapon_id)
	if inst != null:
		var wdata: RangedWeaponData = inst.get_template(_templates) as RangedWeaponData
		var target_slot: int = 0 if can_equip_in_ranged_slot(0, wdata) else 1
		if equip_ranged_from_backpack(inst.instance_id, target_slot):
			active_ranged_slot = target_slot
			return true
	return false


func equip_ranged_from_backpack(instance_id: StringName, slot_idx: int) -> bool:
	if slot_idx != 0 and slot_idx != 1:
		return false
	var inst: ItemInstanceLogic = _backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	var wdata: RangedWeaponData = inst.get_template(_templates) as RangedWeaponData
	if not can_equip_in_ranged_slot(slot_idx, wdata):
		return false

	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = _backpack.remove_item(instance_id, _templates)
	if removed == null:
		return false

	var current_equipped: ItemInstanceLogic = primary_weapon if slot_idx == 0 else secondary_weapon
	if current_equipped != null:
		if not _backpack.add_item(current_equipped, _templates, prev_pos):
			if not _backpack.add_item(current_equipped, _templates):
				_backpack.add_item(removed, _templates, prev_pos)
				return false

	if slot_idx == 0:
		primary_weapon = removed
	else:
		secondary_weapon = removed
	if get_ranged_slot(active_ranged_slot) == null:
		active_ranged_slot = slot_idx
	return true


func unequip_ranged_slot(slot_idx: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	var current: ItemInstanceLogic = get_ranged_slot(slot_idx)
	if current == null:
		return false
	if not _backpack.add_item(current, _templates, preferred_pos):
		return false
	if slot_idx == 0:
		primary_weapon = null
		if secondary_weapon != null:
			active_ranged_slot = 1
	else:
		secondary_weapon = null
		active_ranged_slot = 0
	return true


func swap_ranged_slots() -> bool:
	if primary_weapon == null and secondary_weapon == null:
		return false
	var p_data: RangedWeaponData = primary_weapon.get_template(_templates) as RangedWeaponData if primary_weapon != null else null
	var s_data: RangedWeaponData = secondary_weapon.get_template(_templates) as RangedWeaponData if secondary_weapon != null else null
	if p_data != null and not can_equip_in_ranged_slot(1, p_data):
		return false
	if s_data != null and not can_equip_in_ranged_slot(0, s_data):
		return false
	var tmp: ItemInstanceLogic = primary_weapon
	primary_weapon = secondary_weapon
	secondary_weapon = tmp
	if active_ranged_slot == 0 and primary_weapon == null and secondary_weapon != null:
		active_ranged_slot = 1
	elif active_ranged_slot == 1 and secondary_weapon == null and primary_weapon != null:
		active_ranged_slot = 0
	return true


func equip_melee(melee_id: StringName) -> bool:
	if melee_weapon != null and melee_weapon.item_id == melee_id:
		return false
	var inst: ItemInstanceLogic = _backpack.find_first_instance_by_id(melee_id)
	if inst != null:
		return equip_melee_from_backpack(inst.instance_id)
	return false


func equip_melee_from_backpack(instance_id: StringName) -> bool:
	var inst: ItemInstanceLogic = _backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null or not inst.is_melee_weapon(_templates):
		return false
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = _backpack.remove_item(instance_id, _templates)
	if removed == null:
		return false
	if melee_weapon != null:
		if not _backpack.add_item(melee_weapon, _templates, prev_pos):
			if not _backpack.add_item(melee_weapon, _templates):
				_backpack.add_item(removed, _templates, prev_pos)
				return false
	melee_weapon = removed
	return true


func attach_mod_to_ranged_slot(slot_idx: int, mod_instance_id: StringName) -> bool:
	var weapon_inst: ItemInstanceLogic = get_ranged_slot(slot_idx)
	var mod_inst: ItemInstanceLogic = _backpack.items.get(mod_instance_id, null) as ItemInstanceLogic
	if weapon_inst == null or mod_inst == null:
		return false
	if not weapon_inst.can_attach_mod(mod_inst, _templates):
		return false

	var prev_pos: Vector2i = mod_inst.grid_pos
	var removed: ItemInstanceLogic = _backpack.remove_item(mod_instance_id, _templates)
	if removed == null:
		return false

	var res: Dictionary = weapon_inst.attach_mod(removed, _templates)
	if not bool(res["attached"]):
		_backpack.add_item(removed, _templates, prev_pos)
		return false

	var displaced: ItemInstanceLogic = res["displaced"] as ItemInstanceLogic
	if displaced != null:
		if not _backpack.add_item(displaced, _templates, prev_pos):
			if not _backpack.add_item(displaced, _templates):
				var mdata: WeaponModData = removed.get_template(_templates) as WeaponModData
				weapon_inst.detach_mod(int(mdata.slot_type))
				weapon_inst.attach_mod(displaced, _templates)
				_backpack.add_item(removed, _templates, prev_pos)
				return false
	_reconcile_mag_after_mod_change(weapon_inst)
	return true


func detach_mod_from_ranged_slot(slot_idx: int, mod_slot_type: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	var weapon_inst: ItemInstanceLogic = get_ranged_slot(slot_idx)
	if weapon_inst == null:
		return false
	var mod_inst: ItemInstanceLogic = weapon_inst.detach_mod(mod_slot_type)
	if mod_inst == null:
		return false
	if _backpack.add_item(mod_inst, _templates, preferred_pos):
		_reconcile_mag_after_mod_change(weapon_inst)
		return true
	weapon_inst.attach_mod(mod_inst, _templates)
	return false


func _reconcile_mag_after_mod_change(weapon_inst: ItemInstanceLogic) -> void:
	if weapon_inst == null:
		return
	var eff: Dictionary = weapon_inst.compute_effective_ranged_stats(_templates, false)
	var new_cap: int = maxi(1, int(eff.get("magazine_size", 1)))
	if weapon_inst.mag_ammo > new_cap:
		var overflow: int = weapon_inst.mag_ammo - new_cap
		weapon_inst.mag_ammo = new_cap
		add_ammo(weapon_inst.item_id, overflow)


func get_effective_weapon_stats(slot_idx: int, is_stationary: bool = false) -> Dictionary:
	var weapon_inst: ItemInstanceLogic = get_ranged_slot(slot_idx)
	if weapon_inst == null:
		return {}
	return weapon_inst.compute_effective_ranged_stats(_templates, is_stationary)


func get_ammo_item_id_for_weapon(weapon_id: StringName) -> StringName:
	var wdata: RangedWeaponData = _templates.get(weapon_id, null) as RangedWeaponData
	if wdata != null and wdata.ammo_item_id != &"":
		return wdata.ammo_item_id
	return &""


func get_mag(weapon_id: StringName) -> int:
	var active_inst: ItemInstanceLogic = get_active_ranged_instance()
	if active_inst != null and active_inst.item_id == weapon_id:
		return active_inst.mag_ammo
	if primary_weapon != null and primary_weapon.item_id == weapon_id:
		return primary_weapon.mag_ammo
	if secondary_weapon != null and secondary_weapon.item_id == weapon_id:
		return secondary_weapon.mag_ammo
	return 0


func get_reserve(weapon_id: StringName) -> int:
	var ammo_id: StringName = get_ammo_item_id_for_weapon(weapon_id)
	if ammo_id == &"":
		return 0
	return _backpack.get_total_count(ammo_id)


func sync_ammo(weapon_id: StringName, p_mag: int, p_reserve: int) -> void:
	var active_inst: ItemInstanceLogic = get_active_ranged_instance()
	if active_inst != null and active_inst.item_id == weapon_id:
		active_inst.mag_ammo = maxi(0, p_mag)
	elif primary_weapon != null and primary_weapon.item_id == weapon_id:
		primary_weapon.mag_ammo = maxi(0, p_mag)
	elif secondary_weapon != null and secondary_weapon.item_id == weapon_id:
		secondary_weapon.mag_ammo = maxi(0, p_mag)

	var ammo_id: StringName = get_ammo_item_id_for_weapon(weapon_id)
	if ammo_id == &"":
		return
	var current_res: int = _backpack.get_total_count(ammo_id)
	var target_res: int = maxi(0, p_reserve)
	if target_res < current_res:
		_backpack.consume_item_quantity(ammo_id, current_res - target_res, _templates)
	elif target_res > current_res:
		_backpack.add_stackable(ammo_id, target_res - current_res, _templates, _id_gen)


func reload_from_reserve(weapon_id: StringName, mag_capacity: int) -> Dictionary:
	var target_inst: ItemInstanceLogic = get_active_ranged_instance()
	if target_inst == null or target_inst.item_id != weapon_id:
		target_inst = null
		if primary_weapon != null and primary_weapon.item_id == weapon_id:
			target_inst = primary_weapon
		elif secondary_weapon != null and secondary_weapon.item_id == weapon_id:
			target_inst = secondary_weapon
	if target_inst == null:
		return {"loaded": 0, "mag": 0, "reserve": get_reserve(weapon_id)}

	var ammo_id: StringName = get_ammo_item_id_for_weapon(weapon_id)
	var cur_mag: int = target_inst.mag_ammo
	var needed: int = maxi(0, mag_capacity - cur_mag)
	var loaded: int = _backpack.consume_item_quantity(ammo_id, needed, _templates) if ammo_id != &"" else 0
	target_inst.mag_ammo = cur_mag + loaded
	return {
		"loaded": loaded,
		"mag": target_inst.mag_ammo,
		"reserve": get_reserve(weapon_id),
	}


func add_ammo(weapon_id: StringName, amount: int) -> int:
	var ammo_id: StringName = get_ammo_item_id_for_weapon(weapon_id)
	if ammo_id == &"" or amount <= 0:
		return 0
	return _backpack.add_stackable(ammo_id, amount, _templates, _id_gen)


func apply_from_dict(data: Dictionary) -> void:
	primary_weapon = null
	secondary_weapon = null
	melee_weapon = null
	var prim_raw: Variant = data.get("primary_weapon", {})
	if prim_raw is Dictionary and not (prim_raw as Dictionary).is_empty():
		var prim_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(prim_raw as Dictionary)
		if prim_inst != null and prim_inst.is_ranged_weapon(_templates):
			primary_weapon = prim_inst

	var sec_raw: Variant = data.get("secondary_weapon", {})
	if sec_raw is Dictionary and not (sec_raw as Dictionary).is_empty():
		var sec_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(sec_raw as Dictionary)
		if sec_inst != null and sec_inst.is_ranged_weapon(_templates):
			secondary_weapon = sec_inst

	var mel_raw: Variant = data.get("melee_weapon", {})
	if mel_raw is Dictionary and not (mel_raw as Dictionary).is_empty():
		var mel_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(mel_raw as Dictionary)
		if mel_inst != null and mel_inst.is_melee_weapon(_templates):
			melee_weapon = mel_inst

	active_ranged_slot = clampi(int(data.get("active_ranged_slot", 0)), 0, 1)
	if get_ranged_slot(active_ranged_slot) == null:
		if primary_weapon != null:
			active_ranged_slot = 0
		elif secondary_weapon != null:
			active_ranged_slot = 1
