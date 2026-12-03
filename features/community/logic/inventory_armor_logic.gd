class_name InventoryArmorLogic
extends RefCounted

## Gestión pura de ranuras de ropa/armadura por zona (HEAD, BODY, LEGS, FEET),
## agregación sanitizada de modificadores y capacidad dinámica de filas de mochila.

var equipped_armor: Dictionary = {
	EquipmentData.EquipSlot.HEAD: null,
	EquipmentData.EquipSlot.BODY: null,
	EquipmentData.EquipSlot.LEGS: null,
	EquipmentData.EquipSlot.FEET: null,
}
var carry_stat_rows_bonus: int = 0

var _backpack: GridInventoryLogic
var _templates: Dictionary
var _base_rows: int
var _max_rows: int


func _init(
	p_backpack: GridInventoryLogic,
	p_templates: Dictionary,
	p_base_rows: int = 4,
	p_max_rows: int = 13
) -> void:
	_backpack = p_backpack
	_templates = p_templates
	_base_rows = p_base_rows
	_max_rows = p_max_rows


func populate_starting_armor(class_data: CharacterClassData, id_gen: IdGenerator) -> void:
	if class_data == null:
		return
	for eq_id: StringName in class_data.starting_equipment_ids:
		var eq_data: EquipmentData = _templates.get(eq_id, null) as EquipmentData
		if eq_data != null:
			equipped_armor[int(eq_data.slot)] = ItemInstanceLogic.new(id_gen.next_id(&"eq"), eq_id, 1)


func update_grid_capacity(p_carry_stat_rows_bonus: int) -> int:
	carry_stat_rows_bonus = maxi(0, p_carry_stat_rows_bonus)
	return refresh_backpack_rows()


func compute_target_rows() -> int:
	var eq_mods: Dictionary = get_equipment_modifiers()
	var total_rows: int = _base_rows + carry_stat_rows_bonus + int(roundf(float(eq_mods.get(&"carry_grid_rows_bonus", 0.0))))
	return clampi(total_rows, _base_rows, _max_rows)


func refresh_backpack_rows() -> int:
	var target_rows: int = compute_target_rows()
	var occupied_rows: int = _backpack.get_highest_occupied_row(_templates) + 1
	_backpack.set_unlocked_rows(clampi(maxi(target_rows, occupied_rows), _base_rows, _max_rows))
	return _backpack.unlocked_rows


func has_overflow_rows() -> bool:
	return (_backpack.get_highest_occupied_row(_templates) + 1) > compute_target_rows()


func get_equipment_modifiers() -> Dictionary:
	var surviving_dmg_factor: float = 1.0
	var max_hp_bonus: float = 0.0
	var max_stamina_bonus: float = 0.0
	var stamina_regen_bonus: float = 0.0
	var mobility_mult_bonus: float = 0.0
	var dodge_cooldown_mult_bonus: float = 0.0
	var carry_grid_rows_bonus: float = 0.0
	var noise_mult_bonus: float = 0.0

	for slot_key: int in equipped_armor.keys():
		var inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		if inst == null:
			continue
		var eq: EquipmentData = inst.get_template(_templates) as EquipmentData
		if eq == null:
			continue
		var clean: Dictionary = eq.get_sanitized_modifiers()
		var dr: float = clampf(float(clean.get(&"damage_reduction_pct", 0.0)), 0.0, 0.45)
		surviving_dmg_factor *= (1.0 - dr)
		max_hp_bonus += float(clean.get(&"max_hp_bonus", 0.0))
		max_stamina_bonus += float(clean.get(&"max_stamina_bonus", 0.0))
		stamina_regen_bonus += float(clean.get(&"stamina_regen_bonus", 0.0))
		mobility_mult_bonus += float(clean.get(&"mobility_mult_bonus", 0.0))
		dodge_cooldown_mult_bonus += float(clean.get(&"dodge_cooldown_mult_bonus", 0.0))
		carry_grid_rows_bonus += float(clean.get(&"carry_grid_rows_bonus", 0.0))
		noise_mult_bonus += float(clean.get(&"noise_mult_bonus", 0.0))

	return {
		&"damage_reduction_pct": clampf(1.0 - surviving_dmg_factor, 0.0, 0.70),
		&"max_hp_bonus": max_hp_bonus,
		&"max_stamina_bonus": max_stamina_bonus,
		&"stamina_regen_bonus": stamina_regen_bonus,
		&"mobility_mult_bonus": mobility_mult_bonus,
		&"dodge_cooldown_mult_bonus": dodge_cooldown_mult_bonus,
		&"carry_grid_rows_bonus": carry_grid_rows_bonus,
		&"noise_mult_bonus": noise_mult_bonus,
	}


func equip_from_backpack(instance_id: StringName) -> bool:
	var inst: ItemInstanceLogic = _backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	var eq: EquipmentData = inst.get_template(_templates) as EquipmentData
	if eq == null:
		return false
	var slot_key: int = int(eq.slot)
	var prev_target_rows: int = compute_target_rows()
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = _backpack.remove_item(instance_id, _templates)
	if removed == null:
		return false

	var prev_eq: ItemInstanceLogic = equipped_armor.get(slot_key, null) as ItemInstanceLogic
	if prev_eq != null:
		if not _backpack.add_item(prev_eq, _templates, prev_pos):
			if not _backpack.add_item(prev_eq, _templates):
				_backpack.add_item(removed, _templates, prev_pos)
				return false

	equipped_armor[slot_key] = removed
	var new_rows: int = compute_target_rows()
	var needed_rows: int = _backpack.get_highest_occupied_row(_templates) + 1
	if new_rows < prev_target_rows and new_rows < needed_rows:
		equipped_armor[slot_key] = prev_eq
		if prev_eq != null:
			_backpack.remove_item(prev_eq.instance_id, _templates)
		_backpack.add_item(removed, _templates, prev_pos)
		refresh_backpack_rows()
		return false
	refresh_backpack_rows()
	return true


func unequip(slot_key: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	var current: ItemInstanceLogic = equipped_armor.get(slot_key, null) as ItemInstanceLogic
	if current == null:
		return false
	var prev_target_rows: int = compute_target_rows()
	equipped_armor[slot_key] = null
	var next_rows: int = compute_target_rows()
	var prev_rows: int = _backpack.unlocked_rows
	var needed_rows: int = _backpack.get_highest_occupied_row(_templates) + 1
	if next_rows < prev_target_rows and needed_rows > next_rows:
		equipped_armor[slot_key] = current
		_backpack.set_unlocked_rows(prev_rows)
		return false
	_backpack.set_unlocked_rows(maxi(next_rows, needed_rows))
	if not _backpack.add_item(current, _templates, preferred_pos):
		equipped_armor[slot_key] = current
		_backpack.set_unlocked_rows(prev_rows)
		return false
	refresh_backpack_rows()
	return true


func build_id_summary() -> Dictionary:
	var summary: Dictionary = {}
	for slot_key: int in equipped_armor.keys():
		var eq_inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		summary[slot_key] = eq_inst.item_id if eq_inst != null else &""
	return summary


func to_dict() -> Dictionary:
	var armor_dict: Dictionary = {}
	for slot_key: int in equipped_armor.keys():
		var eq_inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		armor_dict[str(slot_key)] = eq_inst.to_dict() if eq_inst != null else {}
	return armor_dict


func apply_from_dict(armor_raw: Variant, p_carry_bonus: int) -> void:
	carry_stat_rows_bonus = maxi(0, p_carry_bonus)
	for slot_key: int in equipped_armor.keys():
		equipped_armor[slot_key] = null
	if armor_raw is Dictionary:
		var armor_dict := armor_raw as Dictionary
		for slot_key_var: Variant in armor_dict.keys():
			var slot_idx: int = int(str(slot_key_var))
			if not equipped_armor.has(slot_idx):
				continue
			var eq_raw: Variant = armor_dict[slot_key_var]
			if eq_raw is Dictionary and not (eq_raw as Dictionary).is_empty():
				var eq_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(eq_raw as Dictionary)
				if eq_inst != null and eq_inst.is_equipment(_templates):
					equipped_armor[slot_idx] = eq_inst
