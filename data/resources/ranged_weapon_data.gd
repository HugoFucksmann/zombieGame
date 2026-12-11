class_name RangedWeaponData
extends Resource

## Definición de arma a distancia editable en el Inspector.
## Cubre las 6 familias del juego: escopeta, sniper, pistola, arco/ballesta, rifle de asalto y subfusil.

enum WeaponCategory {
	SHOTGUN = 0,
	SNIPER = 1,
	PISTOL = 2,
	BOW_CROSSBOW = 3,
	ASSAULT_RIFLE = 4,
	SMG = 5,
}

enum ReticleType {
	CARBINE_CROSS = 0,
	SHOTGUN_CIRCLE = 1,
	PISTOL_COMPACT = 2,
	SNIPER_SCOPE = 3,
	BOW_CROSSHAIR = 4,
	SMG_COMPACT_CROSS = 5,
}

static func get_category_label(cat: WeaponCategory) -> String:
	match cat:
		WeaponCategory.SHOTGUN: return "Escopeta"
		WeaponCategory.SNIPER: return "Sniper"
		WeaponCategory.PISTOL: return "Pistola"
		WeaponCategory.BOW_CROSSBOW: return "Arco/Ballesta"
		WeaponCategory.ASSAULT_RIFLE: return "Rifle de asalto"
		WeaponCategory.SMG: return "Subfusil"
	return "Desconocida"

@export var weapon_id: StringName = &"assault_rifle"
@export var display_name: String = "Rifle de Asalto"
@export var model_spec: WeaponModelSpec  ## Modelo 3D; si es null se usa el arma procedural de cajas.
@export var category: WeaponCategory = WeaponCategory.ASSAULT_RIFLE
@export var reticle_type: ReticleType = ReticleType.CARBINE_CROSS
@export var is_silent: bool = false
@export var noise_radius: float = 45.0

@export_group("Balística")
@export var damage: float = 34.0
@export var fire_rate: float = 8.0
@export var is_automatic: bool = true
@export var uses_projectile: bool = false
@export var pellets: int = 1
@export var max_range: float = 120.0
## Caída de daño con la distancia: daño completo hasta `falloff_start_m`, baja lineal hasta `falloff_min_mult`
## en `falloff_end_m`. `falloff_end_m <= falloff_start_m` = sin caída.
@export var falloff_start_m: float = 0.0
@export var falloff_end_m: float = 0.0
@export_range(0.05, 1.0, 0.05) var falloff_min_mult: float = 1.0
@export var spread_deg: float = 0.6
@export var magazine_size: int = 30
@export var reload_time: float = 1.5
@export var recoil_kick: float = 0.65

@export_group("Inventario y Modificadores")
@export var grid_size: Vector2i = Vector2i(4, 2)
@export var ammo_item_id: StringName = &"ammo_rifle"
@export var supported_mod_slots: Array[int] = [0, 1, 2, 3]

@export_group("Cámara al apuntar")
@export var aim_fov: float = 40.0
@export var aim_distance: float = 18.0
@export var aim_lateral_offset: float = 0.0
@export var aim_height_offset: float = 0.5


## Parámetros de caída de daño empaquetados para la balística (`CombatBallisticsUtils.range_falloff_mult`).
func get_falloff() -> Vector3:
	return Vector3(falloff_start_m, falloff_end_m, falloff_min_mult)


func to_runtime_base_stats() -> Dictionary:
	return {
		"damage": damage,
		"fire_rate": fire_rate,
		"spread_deg": spread_deg,
		"recoil_kick": recoil_kick,
		"noise_radius": noise_radius,
		"magazine_size": magazine_size,
		"reload_time": reload_time,
		"max_range": max_range,
		"aim_fov": aim_fov,
		"is_automatic": is_automatic,
		"is_silent": is_silent,
		"uses_projectile": uses_projectile,
	}


func compute_effective_stats(mods: Array, is_stationary: bool = false) -> Dictionary:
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
	var stat_spread_bonus: float = 0.0
	var stat_recoil_bonus: float = 0.0

	for mod_entry: Variant in mods:
		var m: WeaponModData = mod_entry as WeaponModData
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
		stat_spread_bonus += m.stationary_spread_mult_bonus
		stat_recoil_bonus += m.stationary_recoil_mult_bonus
		if m.enables_flashlight:
			enables_flashlight = true
		if is_stationary:
			spread_mult += m.stationary_spread_mult_bonus
			recoil_mult += m.stationary_recoil_mult_bonus

	var stat_spread_ratio: float = 1.0
	var stat_recoil_ratio: float = 1.0
	if not is_stationary:
		stat_spread_ratio = maxf(0.15, spread_mult + stat_spread_bonus) / maxf(0.15, spread_mult)
		stat_recoil_ratio = maxf(0.15, recoil_mult + stat_recoil_bonus) / maxf(0.15, recoil_mult)

	return {
		"damage": maxf(1.0, damage * maxf(0.25, dmg_mult)),
		"fire_rate": maxf(0.2, fire_rate * maxf(0.3, rof_mult)),
		"spread_deg": maxf(0.03, spread_deg * maxf(0.15, spread_mult)),
		"recoil_kick": maxf(0.05, recoil_kick * maxf(0.15, recoil_mult)),
		"noise_radius": maxf(2.0, noise_radius * maxf(0.2, noise_mult)),
		"magazine_size": maxi(1, magazine_size + mag_bonus),
		"reload_time": maxf(0.2, reload_time * maxf(0.35, reload_time_mult)),
		"max_range": maxf(10.0, max_range + range_bonus),
		"aim_fov": clampf(aim_fov + fov_delta, 16.0, 70.0),
		"enables_flashlight": enables_flashlight,
		"stationary_spread_mult": stat_spread_ratio,
		"stationary_recoil_mult": stat_recoil_ratio,
	}
