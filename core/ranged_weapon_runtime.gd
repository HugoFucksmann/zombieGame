class_name RangedWeaponRuntime
extends RefCounted

## Estado y ciclo puro de un arma a distancia sin depender de Resources de `data/`.
## Compartido entre jugador (`RangedWeaponLogic`) y acompañantes (`CompanionCombatExecutor`).

const LOW_MAG_THRESHOLD_RATIO: float = 0.35

var current_ammo: int = 0
var is_reloading: bool = false
var cooldown_timer: float = 0.0
var reload_timer: float = 0.0
var post_reload_shots_remaining: int = 0

var base_damage: float = 34.0
var base_fire_rate: float = 8.0
var base_spread_deg: float = 0.6
var base_recoil_kick: float = 0.65
var base_noise_radius: float = 45.0
var base_magazine_size: int = 30
var base_reload_time: float = 1.5
var base_max_range: float = 120.0
var base_aim_fov: float = 44.0
var is_automatic: bool = true
var is_silent: bool = false

var _mod_fire_rate: float = 8.0
var _mod_magazine_size: int = 30
var _mod_max_range: float = 120.0
var char_fire_rate_mult: float = 1.0
var char_magazine_mult: float = 1.0
var char_range_mult: float = 1.0

var effective_damage: float = 34.0
var effective_fire_rate: float = 8.0
var effective_spread_deg: float = 0.6
var effective_recoil_kick: float = 0.65
var effective_noise_radius: float = 45.0
var effective_magazine_size: int = 30
var effective_reload_time: float = 1.5
var effective_max_range: float = 120.0
var effective_aim_fov: float = 44.0
var stationary_spread_mult: float = 1.0
var stationary_recoil_mult: float = 1.0


func configure(base_stats: Dictionary, eff_stats: Dictionary = {}, reset_ammo: bool = true) -> void:
	base_damage = float(base_stats.get("damage", 34.0))
	base_fire_rate = float(base_stats.get("fire_rate", 8.0))
	base_spread_deg = float(base_stats.get("spread_deg", 0.6))
	base_recoil_kick = float(base_stats.get("recoil_kick", 0.65))
	base_noise_radius = float(base_stats.get("noise_radius", 45.0))
	base_magazine_size = int(base_stats.get("magazine_size", 30))
	base_reload_time = float(base_stats.get("reload_time", 1.5))
	base_max_range = float(base_stats.get("max_range", 120.0))
	base_aim_fov = float(base_stats.get("aim_fov", 44.0))
	is_automatic = bool(base_stats.get("is_automatic", true))
	is_silent = bool(base_stats.get("is_silent", false))
	apply_effective_stats(eff_stats)
	post_reload_shots_remaining = 0
	if reset_ammo:
		current_ammo = effective_magazine_size


func apply_effective_stats(eff: Dictionary) -> void:
	effective_damage = float(eff.get("damage", base_damage))
	_mod_fire_rate = maxf(0.1, float(eff.get("fire_rate", base_fire_rate)))
	effective_spread_deg = maxf(0.02, float(eff.get("spread_deg", base_spread_deg)))
	effective_recoil_kick = maxf(0.05, float(eff.get("recoil_kick", base_recoil_kick)))
	effective_noise_radius = maxf(1.0, float(eff.get("noise_radius", base_noise_radius)))
	_mod_magazine_size = maxi(1, int(eff.get("magazine_size", base_magazine_size)))
	effective_reload_time = maxf(0.1, float(eff.get("reload_time", base_reload_time)))
	_mod_max_range = maxf(5.0, float(eff.get("max_range", base_max_range)))
	effective_aim_fov = clampf(float(eff.get("aim_fov", base_aim_fov)), 16.0, 75.0)
	stationary_spread_mult = clampf(float(eff.get("stationary_spread_mult", 1.0)), 0.15, 2.0)
	stationary_recoil_mult = clampf(float(eff.get("stationary_recoil_mult", 1.0)), 0.15, 2.0)
	_recompute_character_scaled_stats()


func apply_character_multipliers(p_fire_rate_mult: float, p_magazine_mult: float, p_range_mult: float) -> void:
	char_fire_rate_mult = clampf(p_fire_rate_mult, 0.5, 2.5)
	char_magazine_mult = clampf(p_magazine_mult, 0.5, 2.5)
	char_range_mult = clampf(p_range_mult, 0.5, 2.5)
	_recompute_character_scaled_stats()


func _recompute_character_scaled_stats() -> void:
	effective_fire_rate = maxf(0.1, _mod_fire_rate * char_fire_rate_mult)
	effective_magazine_size = maxi(1, int(roundf(float(_mod_magazine_size) * char_magazine_mult)))
	effective_max_range = maxf(5.0, _mod_max_range * char_range_mult)
	current_ammo = clampi(current_ammo, 0, effective_magazine_size)


func step_with_reserve(
	delta: float,
	reload_speed_mult: float,
	reserve_available: int,
	post_reload_empower_grant: int = 0
) -> int:
	## Devuelve >= 0 (balas tomadas de la reserva) en el frame en que finaliza la recarga; -1 si sigue pendiente.
	var loaded_from_reserve: int = -1
	if cooldown_timer > 0.0:
		cooldown_timer = maxf(0.0, cooldown_timer - delta)
	if is_reloading:
		reload_timer -= delta * maxf(0.25, reload_speed_mult)
		if reload_timer <= 0.0:
			is_reloading = false
			var needed: int = maxi(0, effective_magazine_size - current_ammo)
			var loaded: int = mini(needed, maxi(0, reserve_available))
			current_ammo += loaded
			loaded_from_reserve = loaded
			if loaded > 0 and post_reload_empower_grant > 0:
				post_reload_shots_remaining = post_reload_empower_grant
	return loaded_from_reserve


func cancel_reload() -> void:
	is_reloading = false
	reload_timer = 0.0


func can_fire() -> bool:
	return not is_reloading and cooldown_timer <= 0.0 and current_ammo > 0


func try_fire(
	pressed: bool,
	held: bool,
	min_cooldown: float = 0.0,
	min_fire_rate_divisor: float = 0.1
) -> bool:
	var wants_fire: bool = held if is_automatic else pressed
	if not wants_fire or not can_fire():
		return false
	current_ammo -= 1
	cooldown_timer = maxf(min_cooldown, 1.0 / maxf(min_fire_rate_divisor, effective_fire_rate))
	return true


func start_reload(reserve_available: int = -1) -> bool:
	if is_reloading or current_ammo >= effective_magazine_size:
		return false
	if reserve_available == 0:
		return false
	is_reloading = true
	reload_timer = maxf(0.1, effective_reload_time)
	return true


func get_spread_rad(spread_mult: float = 1.0, min_deg: float = 0.02, is_stationary: bool = false) -> float:
	var stat_mult: float = stationary_spread_mult if is_stationary else 1.0
	return deg_to_rad(maxf(min_deg, effective_spread_deg * maxf(0.15, spread_mult) * stat_mult))


func get_effective_recoil_kick(recoil_mult: float = 1.0, is_stationary: bool = false) -> float:
	var stat_mult: float = stationary_recoil_mult if is_stationary else 1.0
	return effective_recoil_kick * maxf(0.15, recoil_mult) * stat_mult


func get_reload_progress() -> float:
	if not is_reloading:
		return 0.0
	var total: float = maxf(0.1, effective_reload_time)
	return clampf(1.0 - (reload_timer / total), 0.0, 1.0)


func is_quiet(noise_mult: float, noise_threshold: float = 15.0) -> bool:
	if is_silent:
		return true
	return (effective_noise_radius * maxf(0.05, noise_mult)) <= noise_threshold


func is_low_mag_before_fired() -> bool:
	## Evalúa justo tras `try_fire()` si el disparo salió con <= 35% del cargador disponible.
	if effective_magazine_size < 2:
		return false
	var ammo_before: float = float(current_ammo + 1)
	return ammo_before <= maxf(1.0, float(effective_magazine_size) * LOW_MAG_THRESHOLD_RATIO)


func consume_post_reload_empower() -> bool:
	if post_reload_shots_remaining <= 0:
		return false
	post_reload_shots_remaining -= 1
	return true
