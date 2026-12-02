class_name ItemInstanceLogic
extends RefCounted

## Instancia serializable de un ítem (arma, armadura, mod, medicina o munición).
## Lista para guardado (save/) y sincronización multijugador (net/).

var instance_id: StringName = &""
var item_id: StringName = &""
var stack_count: int = 1
var grid_pos: Vector2i = Vector2i(-1, -1)
var mag_ammo: int = 0
var installed_mods: Dictionary = {} # ModSlotType (int) -> ItemInstanceLogic


func _init(
	p_instance_id: StringName = &"",
	p_item_id: StringName = &"",
	p_stack_count: int = 1,
	p_mag_ammo: int = 0
) -> void:
	instance_id = p_instance_id
	item_id = p_item_id
	stack_count = maxi(1, p_stack_count)
	mag_ammo = maxi(0, p_mag_ammo)


func get_template(templates: Dictionary) -> Resource:
	return templates.get(item_id, null) as Resource


func get_grid_size(templates: Dictionary) -> Vector2i:
	return GameDataCatalog.get_item_grid_size(get_template(templates))


func get_max_stack(templates: Dictionary) -> int:
	return GameDataCatalog.get_item_max_stack(get_template(templates))


func is_ranged_weapon(templates: Dictionary) -> bool:
	return get_template(templates) is RangedWeaponData


func is_melee_weapon(templates: Dictionary) -> bool:
	return get_template(templates) is MeleeWeaponData


func is_equipment(templates: Dictionary) -> bool:
	return get_template(templates) is EquipmentData


func is_mod(templates: Dictionary) -> bool:
	return get_template(templates) is WeaponModData


func is_medicine(templates: Dictionary) -> bool:
	return get_template(templates) is MedicineData


func is_ammo(templates: Dictionary) -> bool:
	return get_template(templates) is AmmoTypeData


func can_attach_mod(mod_inst: ItemInstanceLogic, templates: Dictionary) -> bool:
	if mod_inst == null:
		return false
	var wdata: RangedWeaponData = get_template(templates) as RangedWeaponData
	if wdata == null:
		# Melee u otros ítems nunca aceptan modificadores
		return false
	var mdata: WeaponModData = mod_inst.get_template(templates) as WeaponModData
	if mdata == null:
		return false
	return mdata.is_compatible_with(wdata)


func attach_mod(mod_inst: ItemInstanceLogic, templates: Dictionary) -> Dictionary:
	## Instala un mod en el slot correspondiente. Devuelve {"attached": bool, "displaced": ItemInstanceLogic}.
	if not can_attach_mod(mod_inst, templates):
		return {"attached": false, "displaced": null}
	var mdata: WeaponModData = mod_inst.get_template(templates) as WeaponModData
	var slot_key: int = int(mdata.slot_type)
	var previous: ItemInstanceLogic = installed_mods.get(slot_key, null) as ItemInstanceLogic
	mod_inst.grid_pos = Vector2i(-1, -1)
	installed_mods[slot_key] = mod_inst
	return {"attached": true, "displaced": previous}


func detach_mod(slot_type: int) -> ItemInstanceLogic:
	if not installed_mods.has(slot_type):
		return null
	var mod_inst: ItemInstanceLogic = installed_mods[slot_type] as ItemInstanceLogic
	installed_mods.erase(slot_type)
	return mod_inst


func compute_effective_ranged_stats(templates: Dictionary, is_stationary: bool = false) -> Dictionary:
	var wdata: RangedWeaponData = get_template(templates) as RangedWeaponData
	if wdata == null:
		return {}

	var dmg_mult: float = 1.0
	var rof_mult: float = 1.0
	var spread_mult: float = 1.0
	var recoil_mult: float = 1.0
	var noise_mult: float = 1.0
	var mag_bonus: int = 0
	var reload_time_mult: float = 1.0
	var range_bonus: float = 0.0
	var fov_delta: float = 0.0
	var enables_flashlight: bool = false

	for mod_inst: ItemInstanceLogic in installed_mods.values():
		if mod_inst == null:
			continue
		var m: WeaponModData = mod_inst.get_template(templates) as WeaponModData
		if m == null:
			continue
		dmg_mult += m.damage_mult_bonus
		rof_mult += m.fire_rate_mult_bonus
		spread_mult += m.spread_mult_bonus
		recoil_mult += m.recoil_mult_bonus
		noise_mult += m.noise_mult_bonus
		mag_bonus += m.magazine_size_bonus
		reload_time_mult += m.reload_time_mult_bonus
		range_bonus += m.max_range_bonus
		fov_delta += m.aim_fov_delta
		if m.enables_flashlight:
			enables_flashlight = true
		if is_stationary:
			spread_mult += m.stationary_spread_mult_bonus
			recoil_mult += m.stationary_recoil_mult_bonus

	return {
		"damage": maxf(1.0, wdata.damage * maxf(0.25, dmg_mult)),
		"fire_rate": maxf(0.2, wdata.fire_rate * maxf(0.3, rof_mult)),
		"spread_deg": maxf(0.03, wdata.spread_deg * maxf(0.15, spread_mult)),
		"recoil_kick": maxf(0.05, wdata.recoil_kick * maxf(0.15, recoil_mult)),
		"noise_radius": maxf(2.0, wdata.noise_radius * maxf(0.2, noise_mult)),
		"magazine_size": maxi(1, wdata.magazine_size + mag_bonus),
		"reload_time": maxf(0.2, wdata.reload_time * maxf(0.35, reload_time_mult)),
		"max_range": maxf(10.0, wdata.max_range + range_bonus),
		"aim_fov": clampf(wdata.aim_fov + fov_delta, 16.0, 70.0),
		"enables_flashlight": enables_flashlight,
	}


func to_dict() -> Dictionary:
	var mods_dict: Dictionary = {}
	for slot_key: Variant in installed_mods.keys():
		var m_inst: ItemInstanceLogic = installed_mods[slot_key] as ItemInstanceLogic
		if m_inst != null:
			mods_dict[str(slot_key)] = m_inst.to_dict()
	return {
		"instance_id": String(instance_id),
		"item_id": String(item_id),
		"stack_count": stack_count,
		"grid_pos": [grid_pos.x, grid_pos.y],
		"mag_ammo": mag_ammo,
		"installed_mods": mods_dict,
	}


static func from_dict(data: Dictionary) -> ItemInstanceLogic:
	if data.is_empty():
		return null
	var iid := StringName(str(data.get("instance_id", "")))
	var it_id := StringName(str(data.get("item_id", "")))
	if iid == &"" or it_id == &"":
		return null
	var inst := ItemInstanceLogic.new(
		iid,
		it_id,
		int(data.get("stack_count", 1)),
		int(data.get("mag_ammo", 0))
	)
	var gp_raw: Variant = data.get("grid_pos", [-1, -1])
	if gp_raw is Array:
		var gp := gp_raw as Array
		if gp.size() >= 2:
			inst.grid_pos = Vector2i(int(gp[0]), int(gp[1]))
	var mods_raw: Variant = data.get("installed_mods", {})
	if mods_raw is Dictionary:
		var mods_dict := mods_raw as Dictionary
		for k: Variant in mods_dict.keys():
			var m_raw: Variant = mods_dict[k]
			if m_raw is Dictionary:
				var mod_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(m_raw as Dictionary)
				if mod_inst != null:
					inst.installed_mods[int(str(k))] = mod_inst
	return inst
