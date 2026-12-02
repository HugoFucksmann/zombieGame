class_name CharacterInventoryLogic
extends RefCounted

## Almacén y equipamiento completo de cada superviviente:
## - 4 slots de ropa/armadura por zona (Cabeza, Cuerpo, Piernas, Pies).
## - 2 slots de armas a distancia restringidos por categoría según clase (Primaria + Secundaria) + 1 Melee sin mods.
## - Mochila en grilla estilo Diablo 2 (sin rotación) con filas dinámicas por Capacidad de Carga.
## - Munición (1 tipo por categoría), 3 tipos de medicina y mods de armas acoplables libremente desde el inventario.

const BASE_GRID_COLUMNS: int = 8
const BASE_GRID_ROWS: int = 4
const MAX_GRID_ROWS: int = 8

var char_id: StringName
var class_data: CharacterClassData
var templates: Dictionary = {} # item_id -> Resource
var id_gen: IdGenerator

var equipped_armor: Dictionary = {
	EquipmentData.EquipSlot.HEAD: null,
	EquipmentData.EquipSlot.BODY: null,
	EquipmentData.EquipSlot.LEGS: null,
	EquipmentData.EquipSlot.FEET: null,
}

var primary_weapon: ItemInstanceLogic = null
var secondary_weapon: ItemInstanceLogic = null
var melee_weapon: ItemInstanceLogic = null
var active_ranged_slot: int = 0 # 0 = primaria, 1 = secundaria

var backpack: GridInventoryLogic
var _carry_stat_rows_bonus: int = 0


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

	if not p_populate_starting_gear:
		_refresh_backpack_rows()
		return

	if class_data != null:
		# Equipo inicial por zona
		for eq_id: StringName in class_data.starting_equipment_ids:
			var eq_data: EquipmentData = templates.get(eq_id, null) as EquipmentData
			if eq_data != null:
				equipped_armor[int(eq_data.slot)] = ItemInstanceLogic.new(id_gen.next_id(&"eq"), eq_id, 1)

		_refresh_backpack_rows()

		# Armas iniciales
		if class_data.preferred_weapon_id != &"" and templates.has(class_data.preferred_weapon_id):
			var pw: RangedWeaponData = templates[class_data.preferred_weapon_id] as RangedWeaponData
			if pw != null:
				primary_weapon = ItemInstanceLogic.new(id_gen.next_id(&"wpn"), pw.weapon_id, 1, pw.magazine_size)

		if class_data.starting_secondary_id != &"" and templates.has(class_data.starting_secondary_id):
			var sw: RangedWeaponData = templates[class_data.starting_secondary_id] as RangedWeaponData
			if sw != null:
				secondary_weapon = ItemInstanceLogic.new(id_gen.next_id(&"wpn"), sw.weapon_id, 1, sw.magazine_size)

		if class_data.starting_melee_id != &"" and templates.has(class_data.starting_melee_id):
			melee_weapon = ItemInstanceLogic.new(id_gen.next_id(&"mel"), class_data.starting_melee_id, 1)

		# Medicinas iniciales en grilla
		for med_key: Variant in class_data.starting_medicines.keys():
			var med_id := StringName(str(med_key))
			var cnt: int = int(class_data.starting_medicines[med_key])
			if cnt > 0:
				backpack.add_stackable(med_id, cnt, templates, id_gen)

		# Munición inicial en grilla
		for ammo_key: Variant in class_data.starting_ammo.keys():
			var ammo_id := StringName(str(ammo_key))
			var cnt: int = int(class_data.starting_ammo[ammo_key])
			if cnt > 0:
				backpack.add_stackable(ammo_id, cnt, templates, id_gen)
	else:
		var pistol_data: RangedWeaponData = templates.get(&"pistol", null) as RangedWeaponData
		var mag_sz: int = pistol_data.magazine_size if pistol_data != null else 15
		primary_weapon = ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"pistol", 1, mag_sz)
		melee_weapon = ItemInstanceLogic.new(id_gen.next_id(&"mel"), &"combat_knife", 1)
		_refresh_backpack_rows()


func update_grid_capacity(carry_stat_rows_bonus: int) -> int:
	_carry_stat_rows_bonus = carry_stat_rows_bonus
	return _refresh_backpack_rows()


func _refresh_backpack_rows() -> int:
	var eq_mods: Dictionary = get_equipment_modifiers()
	var total_rows: int = BASE_GRID_ROWS + _carry_stat_rows_bonus + int(roundf(float(eq_mods.get(&"carry_grid_rows_bonus", 0.0))))
	backpack.set_unlocked_rows(clampi(total_rows, BASE_GRID_ROWS, MAX_GRID_ROWS))
	return backpack.unlocked_rows


func get_equipment_modifiers() -> Dictionary:
	var surviving_dmg_factor: float = 1.0
	var max_hp_bonus: float = 0.0
	var max_stamina_bonus: float = 0.0
	var stamina_regen_bonus: float = 0.0
	var walk_speed_mult_bonus: float = 0.0
	var sprint_speed_mult_bonus: float = 0.0
	var dodge_cooldown_mult_bonus: float = 0.0
	var carry_grid_rows_bonus: float = 0.0
	var noise_mult_bonus: float = 0.0

	for slot_key: int in equipped_armor.keys():
		var inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		if inst == null:
			continue
		var eq: EquipmentData = inst.get_template(templates) as EquipmentData
		if eq == null:
			continue
		var clean: Dictionary = eq.get_sanitized_modifiers()
		var dr: float = clampf(float(clean.get(&"damage_reduction_pct", 0.0)), 0.0, 0.45)
		surviving_dmg_factor *= (1.0 - dr)
		max_hp_bonus += float(clean.get(&"max_hp_bonus", 0.0))
		max_stamina_bonus += float(clean.get(&"max_stamina_bonus", 0.0))
		stamina_regen_bonus += float(clean.get(&"stamina_regen_bonus", 0.0))
		walk_speed_mult_bonus += float(clean.get(&"walk_speed_mult_bonus", 0.0))
		sprint_speed_mult_bonus += float(clean.get(&"sprint_speed_mult_bonus", 0.0))
		dodge_cooldown_mult_bonus += float(clean.get(&"dodge_cooldown_mult_bonus", 0.0))
		carry_grid_rows_bonus += float(clean.get(&"carry_grid_rows_bonus", 0.0))
		noise_mult_bonus += float(clean.get(&"noise_mult_bonus", 0.0))

	return {
		&"damage_reduction_pct": clampf(1.0 - surviving_dmg_factor, 0.0, 0.70),
		&"max_hp_bonus": max_hp_bonus,
		&"max_stamina_bonus": max_stamina_bonus,
		&"stamina_regen_bonus": stamina_regen_bonus,
		&"walk_speed_mult_bonus": walk_speed_mult_bonus,
		&"sprint_speed_mult_bonus": sprint_speed_mult_bonus,
		&"dodge_cooldown_mult_bonus": dodge_cooldown_mult_bonus,
		&"carry_grid_rows_bonus": carry_grid_rows_bonus,
		&"noise_mult_bonus": noise_mult_bonus,
	}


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
	## Devuelve los IDs únicos de armas melee que posee el personaje (equipada + mochila), ordenados de forma estable.
	var ids: Array[StringName] = []
	if melee_weapon != null and melee_weapon.item_id != &"":
		ids.append(melee_weapon.item_id)
	for inst: ItemInstanceLogic in backpack.items.values():
		if inst != null and inst.is_melee_weapon(templates) and inst.item_id != &"" and not ids.has(inst.item_id):
			ids.append(inst.item_id)
	ids.sort_custom(func(a: StringName, b: StringName) -> bool:
		return String(a) < String(b)
	)
	return ids


func can_use_ranged(weapon_id: StringName) -> bool:
	var wdata: RangedWeaponData = templates.get(weapon_id, null) as RangedWeaponData
	if wdata == null:
		return false
	if class_data == null:
		return true
	return class_data.allows_ranged_category(int(wdata.category))


func can_equip_in_ranged_slot(slot_idx: int, weapon_data: RangedWeaponData) -> bool:
	if weapon_data == null:
		return false
	if class_data == null:
		return true
	if slot_idx == 0:
		return class_data.allows_primary_category(int(weapon_data.category))
	if slot_idx == 1:
		return class_data.allows_secondary_category(int(weapon_data.category))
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
	## Selecciona el slot que tenga weapon_id o, si es compatible y está en mochila, lo equipa.
	if primary_weapon != null and primary_weapon.item_id == weapon_id:
		active_ranged_slot = 0
		return true
	if secondary_weapon != null and secondary_weapon.item_id == weapon_id:
		active_ranged_slot = 1
		return true
	if not can_use_ranged(weapon_id):
		return false
	var inst: ItemInstanceLogic = backpack.find_first_instance_by_id(weapon_id)
	if inst != null:
		var wdata: RangedWeaponData = inst.get_template(templates) as RangedWeaponData
		var target_slot: int = 0 if can_equip_in_ranged_slot(0, wdata) else 1
		if equip_ranged_from_backpack(inst.instance_id, target_slot):
			active_ranged_slot = target_slot
			return true
	return false


func equip_ranged_from_backpack(instance_id: StringName, slot_idx: int) -> bool:
	if slot_idx != 0 and slot_idx != 1:
		return false
	var inst: ItemInstanceLogic = backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	var wdata: RangedWeaponData = inst.get_template(templates) as RangedWeaponData
	if not can_equip_in_ranged_slot(slot_idx, wdata):
		return false

	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = backpack.remove_item(instance_id, templates)
	if removed == null:
		return false

	var current_equipped: ItemInstanceLogic = primary_weapon if slot_idx == 0 else secondary_weapon
	if current_equipped != null:
		if not backpack.add_item(current_equipped, templates, prev_pos):
			if not backpack.add_item(current_equipped, templates):
				backpack.add_item(removed, templates, prev_pos)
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
	if not backpack.add_item(current, templates, preferred_pos):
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
	var p_data: RangedWeaponData = primary_weapon.get_template(templates) as RangedWeaponData if primary_weapon != null else null
	var s_data: RangedWeaponData = secondary_weapon.get_template(templates) as RangedWeaponData if secondary_weapon != null else null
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
	var inst: ItemInstanceLogic = backpack.find_first_instance_by_id(melee_id)
	if inst != null:
		return equip_melee_from_backpack(inst.instance_id)
	return false


func equip_melee_from_backpack(instance_id: StringName) -> bool:
	var inst: ItemInstanceLogic = backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null or not inst.is_melee_weapon(templates):
		return false
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = backpack.remove_item(instance_id, templates)
	if removed == null:
		return false
	if melee_weapon != null:
		if not backpack.add_item(melee_weapon, templates, prev_pos):
			if not backpack.add_item(melee_weapon, templates):
				backpack.add_item(removed, templates, prev_pos)
				return false
	melee_weapon = removed
	return true


func equip_armor_from_backpack(instance_id: StringName) -> bool:
	var inst: ItemInstanceLogic = backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	var eq: EquipmentData = inst.get_template(templates) as EquipmentData
	if eq == null:
		return false
	var slot_key: int = int(eq.slot)
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = backpack.remove_item(instance_id, templates)
	if removed == null:
		return false

	var prev_eq: ItemInstanceLogic = equipped_armor.get(slot_key, null) as ItemInstanceLogic
	if prev_eq != null:
		if not backpack.add_item(prev_eq, templates, prev_pos):
			if not backpack.add_item(prev_eq, templates):
				backpack.add_item(removed, templates, prev_pos)
				return false

	equipped_armor[slot_key] = removed
	var new_rows: int = _compute_target_rows()
	var needed_rows: int = backpack.get_highest_occupied_row(templates) + 1
	if new_rows < needed_rows:
		equipped_armor[slot_key] = prev_eq
		if prev_eq != null:
			backpack.remove_item(prev_eq.instance_id, templates)
		backpack.add_item(removed, templates, prev_pos)
		_refresh_backpack_rows()
		return false
	_refresh_backpack_rows()
	return true


func _compute_target_rows() -> int:
	var eq_mods: Dictionary = get_equipment_modifiers()
	var total_rows: int = BASE_GRID_ROWS + _carry_stat_rows_bonus + int(roundf(float(eq_mods.get(&"carry_grid_rows_bonus", 0.0))))
	return clampi(total_rows, BASE_GRID_ROWS, MAX_GRID_ROWS)


func unequip_armor(slot_key: int, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	var current: ItemInstanceLogic = equipped_armor.get(slot_key, null) as ItemInstanceLogic
	if current == null:
		return false
	equipped_armor[slot_key] = null
	var next_rows: int = _compute_target_rows()
	var prev_rows: int = backpack.unlocked_rows
	backpack.set_unlocked_rows(next_rows)
	if backpack.get_highest_occupied_row(templates) + 1 > next_rows:
		equipped_armor[slot_key] = current
		backpack.set_unlocked_rows(prev_rows)
		return false
	if not backpack.add_item(current, templates, preferred_pos):
		equipped_armor[slot_key] = current
		backpack.set_unlocked_rows(prev_rows)
		return false
	_refresh_backpack_rows()
	return true


func attach_mod_to_ranged_slot(slot_idx: int, mod_instance_id: StringName) -> bool:
	## Instala o reemplaza un mod libremente desde la mochila en un arma equipada.
	var weapon_inst: ItemInstanceLogic = get_ranged_slot(slot_idx)
	var mod_inst: ItemInstanceLogic = backpack.items.get(mod_instance_id, null) as ItemInstanceLogic
	if weapon_inst == null or mod_inst == null:
		return false
	if not weapon_inst.can_attach_mod(mod_inst, templates):
		return false

	var prev_pos: Vector2i = mod_inst.grid_pos
	var removed: ItemInstanceLogic = backpack.remove_item(mod_instance_id, templates)
	if removed == null:
		return false

	var res: Dictionary = weapon_inst.attach_mod(removed, templates)
	if not bool(res["attached"]):
		backpack.add_item(removed, templates, prev_pos)
		return false

	var displaced: ItemInstanceLogic = res["displaced"] as ItemInstanceLogic
	if displaced != null:
		if not backpack.add_item(displaced, templates, prev_pos):
			if not backpack.add_item(displaced, templates):
				# Revertir si no hay espacio
				var mdata: WeaponModData = removed.get_template(templates) as WeaponModData
				weapon_inst.detach_mod(int(mdata.slot_type))
				weapon_inst.attach_mod(displaced, templates)
				backpack.add_item(removed, templates, prev_pos)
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
	if backpack.add_item(mod_inst, templates, preferred_pos):
		_reconcile_mag_after_mod_change(weapon_inst)
		return true
	# Sin espacio 1x1 en mochila: re-acoplar
	weapon_inst.attach_mod(mod_inst, templates)
	return false


func _reconcile_mag_after_mod_change(weapon_inst: ItemInstanceLogic) -> void:
	if weapon_inst == null:
		return
	var eff: Dictionary = weapon_inst.compute_effective_ranged_stats(templates, false)
	var new_cap: int = maxi(1, int(eff.get("magazine_size", 1)))
	if weapon_inst.mag_ammo > new_cap:
		var overflow: int = weapon_inst.mag_ammo - new_cap
		weapon_inst.mag_ammo = new_cap
		add_ammo(weapon_inst.item_id, overflow)


func get_effective_weapon_stats(slot_idx: int, is_stationary: bool = false) -> Dictionary:
	var weapon_inst: ItemInstanceLogic = get_ranged_slot(slot_idx)
	if weapon_inst == null:
		return {}
	return weapon_inst.compute_effective_ranged_stats(templates, is_stationary)


func get_ammo_item_id_for_weapon(weapon_id: StringName) -> StringName:
	var wdata: RangedWeaponData = templates.get(weapon_id, null) as RangedWeaponData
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
	return backpack.get_total_count(ammo_id)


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
	var current_res: int = backpack.get_total_count(ammo_id)
	var target_res: int = maxi(0, p_reserve)
	if target_res < current_res:
		backpack.consume_item_quantity(ammo_id, current_res - target_res, templates)
	elif target_res > current_res:
		backpack.add_stackable(ammo_id, target_res - current_res, templates, id_gen)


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
	var loaded: int = backpack.consume_item_quantity(ammo_id, needed, templates) if ammo_id != &"" else 0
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
	return backpack.add_stackable(ammo_id, amount, templates, id_gen)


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
	## Consume 1 unidad de medicina de la grilla (en orden: preferida, venda, analgésico, botiquín).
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
	var ranged_slots_ids: Array[StringName] = []
	var ranged_slot_indices: Array[int] = []
	var slot_mag_ammo: Array[int] = []
	var mags_by_weapon: Dictionary = {}
	var reserve_by_weapon: Dictionary = {}
	var slot_eff_stats: Array[Dictionary] = []
	var mod_ids_by_slot: Dictionary = {}

	var slot_idx: int = 0
	for inst: ItemInstanceLogic in [primary_weapon, secondary_weapon]:
		if inst != null:
			ranged_slots_ids.append(inst.item_id)
			ranged_slot_indices.append(slot_idx)
			slot_mag_ammo.append(inst.mag_ammo)
			mags_by_weapon[inst.item_id] = inst.mag_ammo
			reserve_by_weapon[inst.item_id] = get_reserve(inst.item_id)
			slot_eff_stats.append(inst.compute_effective_ranged_stats(templates, false))
			var slot_mods: Dictionary = {}
			for m_slot: Variant in inst.installed_mods.keys():
				var m_inst: ItemInstanceLogic = inst.installed_mods[m_slot] as ItemInstanceLogic
				if m_inst != null:
					slot_mods[int(m_slot)] = m_inst.item_id
			mod_ids_by_slot[slot_idx] = slot_mods
		slot_idx += 1

	var eq_summary: Dictionary = {}
	for slot_key: int in equipped_armor.keys():
		var eq_inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		eq_summary[slot_key] = eq_inst.item_id if eq_inst != null else &""

	return {
		"char_id": char_id,
		"equipped_ranged_id": get_equipped_ranged_id(),
		"equipped_melee_id": get_equipped_melee_id(),
		"melee_slot_weapon_ids": get_owned_melee_ids(),
		"active_ranged_slot": active_ranged_slot,
		"ranged_slot_weapon_ids": ranged_slots_ids,
		"ranged_slot_indices": ranged_slot_indices,
		"slot_mag_ammo": slot_mag_ammo,
		"slot_effective_stats": slot_eff_stats,
		"equipped_mod_ids_by_slot": mod_ids_by_slot,
		"mag_ammo": mags_by_weapon,
		"reserve_ammo": reserve_by_weapon,
		"equipped_armor_ids": eq_summary,
		"equipment_modifiers": get_equipment_modifiers(),
		"medicine_counts": get_medicine_counts(),
		"total_medicines": get_total_medicine_count(),
		"grid_columns": backpack.columns,
		"grid_unlocked_rows": backpack.unlocked_rows,
		"grid_max_rows": backpack.max_rows,
	}


func to_dict() -> Dictionary:
	var armor_dict: Dictionary = {}
	for slot_key: int in equipped_armor.keys():
		var eq_inst: ItemInstanceLogic = equipped_armor[slot_key] as ItemInstanceLogic
		armor_dict[str(slot_key)] = eq_inst.to_dict() if eq_inst != null else {}
	return {
		"char_id": String(char_id),
		"class_id": String(class_data.class_id) if class_data != null else "",
		"active_ranged_slot": active_ranged_slot,
		"carry_stat_rows_bonus": _carry_stat_rows_bonus,
		"equipped_armor": armor_dict,
		"primary_weapon": primary_weapon.to_dict() if primary_weapon != null else {},
		"secondary_weapon": secondary_weapon.to_dict() if secondary_weapon != null else {},
		"melee_weapon": melee_weapon.to_dict() if melee_weapon != null else {},
		"backpack": backpack.to_dict(),
	}


static func from_dict(
	data: Dictionary,
	p_class_data: CharacterClassData,
	p_templates: Dictionary = {},
	p_id_gen: IdGenerator = null
) -> CharacterInventoryLogic:
	var cid := StringName(str(data.get("char_id", "")))
	var inv := CharacterInventoryLogic.new(cid, p_class_data, p_templates, p_id_gen, false)
	inv._carry_stat_rows_bonus = maxi(0, int(data.get("carry_stat_rows_bonus", 0)))

	var armor_raw: Variant = data.get("equipped_armor", {})
	if armor_raw is Dictionary:
		var armor_dict := armor_raw as Dictionary
		for slot_key_var: Variant in armor_dict.keys():
			var slot_idx: int = int(str(slot_key_var))
			if not inv.equipped_armor.has(slot_idx):
				continue
			var eq_raw: Variant = armor_dict[slot_key_var]
			if eq_raw is Dictionary and not (eq_raw as Dictionary).is_empty():
				var eq_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(eq_raw as Dictionary)
				if eq_inst != null and eq_inst.is_equipment(inv.templates):
					inv.equipped_armor[slot_idx] = eq_inst

	var prim_raw: Variant = data.get("primary_weapon", {})
	if prim_raw is Dictionary and not (prim_raw as Dictionary).is_empty():
		var prim_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(prim_raw as Dictionary)
		if prim_inst != null and prim_inst.is_ranged_weapon(inv.templates):
			inv.primary_weapon = prim_inst

	var sec_raw: Variant = data.get("secondary_weapon", {})
	if sec_raw is Dictionary and not (sec_raw as Dictionary).is_empty():
		var sec_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(sec_raw as Dictionary)
		if sec_inst != null and sec_inst.is_ranged_weapon(inv.templates):
			inv.secondary_weapon = sec_inst

	var mel_raw: Variant = data.get("melee_weapon", {})
	if mel_raw is Dictionary and not (mel_raw as Dictionary).is_empty():
		var mel_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(mel_raw as Dictionary)
		if mel_inst != null and mel_inst.is_melee_weapon(inv.templates):
			inv.melee_weapon = mel_inst

	inv.active_ranged_slot = clampi(int(data.get("active_ranged_slot", 0)), 0, 1)
	if inv.get_ranged_slot(inv.active_ranged_slot) == null:
		if inv.primary_weapon != null:
			inv.active_ranged_slot = 0
		elif inv.secondary_weapon != null:
			inv.active_ranged_slot = 1

	var bp_raw: Variant = data.get("backpack", {})
	if bp_raw is Dictionary:
		inv.backpack.from_dict(bp_raw as Dictionary, inv.templates)
	inv._refresh_backpack_rows()
	return inv
