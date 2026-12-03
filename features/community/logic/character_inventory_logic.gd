class_name CharacterInventoryLogic
extends RefCounted

## Almacén y equipamiento completo de cada superviviente:
## - Coordina la mochila en grilla (GridInventoryLogic), armadura y filas (InventoryArmorLogic),
##   armas/mods/munición (InventoryWeaponsLogic), medicinas y serialización (InventorySerializationLogic).

const BASE_GRID_COLUMNS: int = 8
const BASE_GRID_ROWS: int = 4
const MAX_GRID_ROWS: int = 13

var char_id: StringName
var class_data: CharacterClassData
var templates: Dictionary = {} # item_id -> Resource
var id_gen: IdGenerator

var backpack: GridInventoryLogic
var _armor: InventoryArmorLogic
var _weapons: InventoryWeaponsLogic

var equipped_armor: Dictionary:
	get:
		return _armor.equipped_armor
	set(v):
		_armor.equipped_armor = v

var primary_weapon: ItemInstanceLogic:
	get:
		return _weapons.primary_weapon
	set(v):
		_weapons.primary_weapon = v

var secondary_weapon: ItemInstanceLogic:
	get:
		return _weapons.secondary_weapon
	set(v):
		_weapons.secondary_weapon = v

var melee_weapon: ItemInstanceLogic:
	get:
		return _weapons.melee_weapon
	set(v):
		_weapons.melee_weapon = v

var active_ranged_slot: int:
	get:
		return _weapons.active_ranged_slot
	set(v):
		_weapons.active_ranged_slot = v


func _init(
	p_char_id: StringName,
	p_class_data: CharacterClassData,
	p_templates: Dictionary = {},
	p_id_gen: IdGenerator = null,
	p_populate_starting_gear: bool = true
) -> void:
	char_id = p_char_id
	class_data = p_class_data
	id_gen = p_id_gen if p_id_gen != null else IdGenerator.new()
	templates = p_templates if not p_templates.is_empty() else GameDataCatalog.load_all_item_templates()
	backpack = GridInventoryLogic.new(BASE_GRID_COLUMNS, BASE_GRID_ROWS, MAX_GRID_ROWS)
	_armor = InventoryArmorLogic.new(backpack, templates, BASE_GRID_ROWS, MAX_GRID_ROWS)
	_weapons = InventoryWeaponsLogic.new(class_data, templates, backpack, id_gen)

	if not p_populate_starting_gear:
		_armor.refresh_backpack_rows()
		return

	if class_data != null:
		_armor.populate_starting_armor(class_data, id_gen)
		_armor.refresh_backpack_rows()
		_weapons.populate_starting_weapons()
		_populate_starting_stackables(class_data.starting_medicines)
		_populate_starting_stackables(class_data.starting_ammo)
	else:
		_weapons.populate_starting_weapons()
		_armor.refresh_backpack_rows()


func _populate_starting_stackables(entries: Dictionary) -> void:
	for key: Variant in entries.keys():
		var item_id := StringName(str(key))
		var cnt: int = int(entries[key])
		if cnt > 0:
			backpack.add_stackable(item_id, cnt, templates, id_gen)


func update_grid_capacity(carry_stat_rows_bonus: int) -> int:
	return _armor.update_grid_capacity(carry_stat_rows_bonus)


func has_overflow_rows() -> bool:
	return _armor.has_overflow_rows()


func get_equipment_modifiers() -> Dictionary:
	return _armor.get_equipment_modifiers()


func get_ranged_slot(slot_idx: int) -> ItemInstanceLogic:
	return _weapons.get_ranged_slot(slot_idx)


func get_active_ranged_instance() -> ItemInstanceLogic:
	return _weapons.get_active_ranged_instance()


func get_equipped_ranged_id() -> StringName:
	return _weapons.get_equipped_ranged_id()


func get_equipped_melee_id() -> StringName:
	return _weapons.get_equipped_melee_id()


func get_owned_melee_ids() -> Array[StringName]:
	return _weapons.get_owned_melee_ids()


func can_use_ranged(weapon_id: StringName) -> bool:
	return _weapons.can_use_ranged(weapon_id)


func can_equip_in_ranged_slot(slot_idx: int, weapon_data: RangedWeaponData) -> bool:
	return _weapons.can_equip_in_ranged_slot(slot_idx, weapon_data)


func select_ranged_slot(slot_idx: int) -> bool:
	return _weapons.select_ranged_slot(slot_idx)


func equip_ranged(weapon_id: StringName) -> bool:
	return _weapons.equip_ranged(weapon_id)


func equip_ranged_from_backpack(instance_id: StringName, slot_idx: int) -> bool:
	return _weapons.equip_ranged_from_backpack(instance_id, slot_idx)


func unequip_ranged_slot(slot_idx: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _weapons.unequip_ranged_slot(slot_idx, preferred_pos)


func swap_ranged_slots() -> bool:
	return _weapons.swap_ranged_slots()


func equip_melee(melee_id: StringName) -> bool:
	return _weapons.equip_melee(melee_id)


func equip_melee_from_backpack(instance_id: StringName) -> bool:
	return _weapons.equip_melee_from_backpack(instance_id)


func equip_armor_from_backpack(instance_id: StringName) -> bool:
	return _armor.equip_from_backpack(instance_id)


func unequip_armor(slot_key: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _armor.unequip(slot_key, preferred_pos)


func attach_mod_to_ranged_slot(slot_idx: int, mod_instance_id: StringName) -> bool:
	return _weapons.attach_mod_to_ranged_slot(slot_idx, mod_instance_id)


func detach_mod_from_ranged_slot(slot_idx: int, mod_slot_type: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	return _weapons.detach_mod_from_ranged_slot(slot_idx, mod_slot_type, preferred_pos)


func get_effective_weapon_stats(slot_idx: int, is_stationary: bool = false) -> Dictionary:
	return _weapons.get_effective_weapon_stats(slot_idx, is_stationary)


func get_ammo_item_id_for_weapon(weapon_id: StringName) -> StringName:
	return _weapons.get_ammo_item_id_for_weapon(weapon_id)


func get_mag(weapon_id: StringName) -> int:
	return _weapons.get_mag(weapon_id)


func get_reserve(weapon_id: StringName) -> int:
	return _weapons.get_reserve(weapon_id)


func sync_ammo(weapon_id: StringName, p_mag: int, p_reserve: int) -> void:
	_weapons.sync_ammo(weapon_id, p_mag, p_reserve)


func reload_from_reserve(weapon_id: StringName, mag_capacity: int) -> Dictionary:
	return _weapons.reload_from_reserve(weapon_id, mag_capacity)


func add_ammo(weapon_id: StringName, amount: int) -> int:
	return _weapons.add_ammo(weapon_id, amount)


func add_item_to_backpack(item_id: StringName, count: int = 1) -> int:
	if count <= 0 or not templates.has(item_id):
		return 0
	var tmpl: Resource = templates[item_id] as Resource
	var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
	if max_stack > 1:
		return backpack.add_stackable(item_id, count, templates, id_gen)
	var added: int = 0
	for _i: int in count:
		var mag: int = (tmpl as RangedWeaponData).magazine_size if tmpl is RangedWeaponData else 0
		var inst := ItemInstanceLogic.new(id_gen.next_id(&"itm"), item_id, 1, mag)
		if backpack.add_item(inst, templates):
			added += 1
		else:
			break
	return added


func get_medicine_counts() -> Dictionary:
	return {
		&"med_bandage": backpack.get_total_count(&"med_bandage"),
		&"med_painkiller": backpack.get_total_count(&"med_painkiller"),
		&"med_medkit": backpack.get_total_count(&"med_medkit"),
	}


func get_total_medicine_count() -> int:
	var total: int = 0
	for inst: ItemInstanceLogic in backpack.items.values():
		if inst.is_medicine(templates):
			total += inst.stack_count
	return total


func consume_medicine(preferred_med_id: StringName = &"") -> MedicineData:
	var search_order: Array[StringName] = []
	if preferred_med_id != &"":
		search_order.append(preferred_med_id)
	for fallback_id: StringName in [&"med_bandage", &"med_painkiller", &"med_medkit"]:
		if not search_order.has(fallback_id):
			search_order.append(fallback_id)

	for mid: StringName in search_order:
		if backpack.get_total_count(mid) > 0:
			var consumed: int = backpack.consume_item_quantity(mid, 1, templates)
			if consumed > 0:
				return templates.get(mid, null) as MedicineData
	return null


func consume_medicine_instance(instance_id: StringName) -> MedicineData:
	var inst: ItemInstanceLogic = backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return null
	var med: MedicineData = inst.get_template(templates) as MedicineData
	if med == null:
		return null
	inst.stack_count -= 1
	if inst.stack_count <= 0:
		backpack.remove_item(instance_id, templates)
	return med


func to_snapshot() -> Dictionary:
	return InventorySerializationLogic.build_snapshot(
		char_id, backpack, templates, _armor, _weapons, get_medicine_counts(), get_total_medicine_count()
	)


func to_dict() -> Dictionary:
	return InventorySerializationLogic.to_dict(char_id, class_data, backpack, _armor, _weapons)


static func from_dict(
	data: Dictionary,
	p_class_data: CharacterClassData,
	p_templates: Dictionary = {},
	p_id_gen: IdGenerator = null
) -> CharacterInventoryLogic:
	var cid := StringName(str(data.get("char_id", "")))
	var inv := CharacterInventoryLogic.new(cid, p_class_data, p_templates, p_id_gen, false)
	InventorySerializationLogic.apply_from_dict(data, inv.backpack, inv.templates, inv._armor, inv._weapons)
	return inv
