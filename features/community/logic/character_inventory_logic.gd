class_name CharacterInventoryLogic
extends RefCounted

## Almacén y equipamiento propio e independiente de cada superviviente:
## - Armas permitidas según clase (su arma de especialidad + pistola; Médico/Mecánico solo pistola).
## - Munición en cargador y reserva propia por arma.
## - Botiquines y chatarra individuales.

var char_id: StringName
var allowed_ranged_ids: Array[StringName] = [&"pistol"]
var equipped_ranged_id: StringName = &"pistol"
var equipped_melee_id: StringName = &"combat_knife"

var mag_ammo: Dictionary = {} # weapon_id -> int
var reserve_ammo: Dictionary = {} # weapon_id -> int
var medkits: int = 2
var scrap: int = 10


func _init(
	p_char_id: StringName,
	p_class_data: CharacterClassData,
	weapon_catalog: Dictionary = {} # weapon_id -> RangedWeaponData
) -> void:
	char_id = p_char_id
	if p_class_data != null:
		allowed_ranged_ids = p_class_data.allowed_ranged_ids.duplicate()
		if not allowed_ranged_ids.has(&"pistol"):
			allowed_ranged_ids.append(&"pistol")
		equipped_ranged_id = p_class_data.preferred_weapon_id
		if not allowed_ranged_ids.has(equipped_ranged_id):
			equipped_ranged_id = allowed_ranged_ids[0]
		equipped_melee_id = p_class_data.starting_melee_id
		medkits = p_class_data.starting_medkits
		scrap = p_class_data.starting_scrap
		for wid_var: Variant in p_class_data.starting_ammo_reserve.keys():
			var wid := StringName(str(wid_var))
			reserve_ammo[wid] = int(p_class_data.starting_ammo_reserve[wid_var])

	for wid: StringName in allowed_ranged_ids:
		var wdata: RangedWeaponData = weapon_catalog.get(wid, null) as RangedWeaponData
		var mag_size: int = wdata.magazine_size if wdata != null else 15
		mag_ammo[wid] = mag_size
		if not reserve_ammo.has(wid):
			reserve_ammo[wid] = mag_size * 2


func can_use_ranged(weapon_id: StringName) -> bool:
	return allowed_ranged_ids.has(weapon_id)


func equip_ranged(weapon_id: StringName) -> bool:
	if not can_use_ranged(weapon_id):
		return false
	equipped_ranged_id = weapon_id
	return true


func equip_melee(melee_id: StringName) -> void:
	equipped_melee_id = melee_id


func get_mag(weapon_id: StringName) -> int:
	return int(mag_ammo.get(weapon_id, 0))


func get_reserve(weapon_id: StringName) -> int:
	return int(reserve_ammo.get(weapon_id, 0))


func sync_ammo(weapon_id: StringName, p_mag: int, p_reserve: int) -> void:
	mag_ammo[weapon_id] = maxi(0, p_mag)
	reserve_ammo[weapon_id] = maxi(0, p_reserve)


func consume_mag(weapon_id: StringName, amount: int = 1) -> bool:
	var cur: int = get_mag(weapon_id)
	if cur < amount:
		return false
	mag_ammo[weapon_id] = cur - amount
	return true


func reload_from_reserve(weapon_id: StringName, mag_capacity: int) -> Dictionary:
	var cur_mag: int = get_mag(weapon_id)
	var cur_res: int = get_reserve(weapon_id)
	var needed: int = maxi(0, mag_capacity - cur_mag)
	var loaded: int = mini(needed, cur_res)
	mag_ammo[weapon_id] = cur_mag + loaded
	reserve_ammo[weapon_id] = cur_res - loaded
	return {
		"loaded": loaded,
		"mag": int(mag_ammo[weapon_id]),
		"reserve": int(reserve_ammo[weapon_id]),
	}


func use_medkit() -> bool:
	if medkits <= 0:
		return false
	medkits -= 1
	return true


func add_ammo(weapon_id: StringName, amount: int) -> void:
	if amount <= 0:
		return
	reserve_ammo[weapon_id] = get_reserve(weapon_id) + amount


func add_medkit(amount: int = 1) -> void:
	if amount > 0:
		medkits += amount


func add_scrap(amount: int) -> void:
	if amount > 0:
		scrap += amount


func craft_ammo_from_scrap(weapon_id: StringName, scrap_cost: int, base_rounds: int, craft_bonus_mult: float = 0.0) -> int:
	if scrap < scrap_cost or not can_use_ranged(weapon_id):
		return 0
	scrap -= scrap_cost
	var produced: int = maxi(1, int(roundf(float(base_rounds) * (1.0 + maxf(0.0, craft_bonus_mult)))))
	add_ammo(weapon_id, produced)
	return produced


func to_snapshot() -> Dictionary:
	return {
		"char_id": char_id,
		"allowed_ranged_ids": allowed_ranged_ids.duplicate(),
		"equipped_ranged_id": equipped_ranged_id,
		"equipped_melee_id": equipped_melee_id,
		"mag_ammo": mag_ammo.duplicate(),
		"reserve_ammo": reserve_ammo.duplicate(),
		"medkits": medkits,
		"scrap": scrap,
	}
