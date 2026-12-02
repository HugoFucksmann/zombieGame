class_name RangedWeaponLogic
extends RefCounted

## Lógica pura de arma de fuego o arco/ballesta:
## cadencia, modo automático/semiautomático, cargador, recarga y modificadores por stats/mods.

var data: RangedWeaponData
var current_ammo: int = 0
var is_reloading: bool = false
var _cooldown_timer: float = 0.0
var _reload_timer: float = 0.0

var effective_damage: float = 0.0
var effective_fire_rate: float = 1.0
var effective_spread_deg: float = 1.0
var effective_recoil_kick: float = 0.5
var effective_noise_radius: float = 40.0
var effective_magazine_size: int = 10
var effective_reload_time: float = 1.0
var effective_max_range: float = 80.0
var effective_aim_fov: float = 45.0


func _init(p_data: RangedWeaponData = null) -> void:
	data = p_data if p_data != null else RangedWeaponData.new()
	apply_mod_stats({})
	current_ammo = effective_magazine_size


func apply_mod_stats(eff: Dictionary) -> void:
	effective_damage = float(eff.get("damage", data.damage))
	effective_fire_rate = maxf(0.1, float(eff.get("fire_rate", data.fire_rate)))
	effective_spread_deg = maxf(0.02, float(eff.get("spread_deg", data.spread_deg)))
	effective_recoil_kick = maxf(0.05, float(eff.get("recoil_kick", data.recoil_kick)))
	effective_noise_radius = maxf(1.0, float(eff.get("noise_radius", data.noise_radius)))
	effective_magazine_size = maxi(1, int(eff.get("magazine_size", data.magazine_size)))
	effective_reload_time = maxf(0.1, float(eff.get("reload_time", data.reload_time)))
	effective_max_range = maxf(5.0, float(eff.get("max_range", data.max_range)))
	effective_aim_fov = clampf(float(eff.get("aim_fov", data.aim_fov)), 16.0, 75.0)
	current_ammo = clampi(current_ammo, 0, effective_magazine_size)


func step(delta: float, reload_speed_mult: float = 1.0) -> bool:
	## Devuelve true en el frame en que finaliza la recarga (recarga completa estándar).
	return step_with_reserve(delta, reload_speed_mult, effective_magazine_size) >= 0


func step_with_reserve(delta: float, reload_speed_mult: float, reserve_available: int) -> int:
	## Devuelve >= 0 (balas tomadas de la reserva) en el frame en que finaliza la recarga; -1 si no finalizó aún.
	var loaded_from_reserve: int = -1
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if is_reloading:
		_reload_timer -= delta * maxf(0.25, reload_speed_mult)
		if _reload_timer <= 0.0:
			is_reloading = false
			var needed: int = maxi(0, effective_magazine_size - current_ammo)
			var loaded: int = mini(needed, maxi(0, reserve_available))
			current_ammo += loaded
			loaded_from_reserve = loaded
	return loaded_from_reserve


func cancel_reload() -> void:
	is_reloading = false
	_reload_timer = 0.0


func can_fire() -> bool:
	return not is_reloading and _cooldown_timer <= 0.0 and current_ammo > 0


func try_fire(pressed: bool, held: bool) -> bool:
	var wants_fire: bool = held if data.is_automatic else pressed
	if not wants_fire or not can_fire():
		return false
	current_ammo -= 1
	_cooldown_timer = 1.0 / maxf(0.1, effective_fire_rate)
	return true


func start_reload(reserve_available: int = -1) -> bool:
	if is_reloading or current_ammo >= effective_magazine_size:
		return false
	if reserve_available == 0:
		return false
	is_reloading = true
	_reload_timer = maxf(0.1, effective_reload_time)
	return true


func get_spread_rad(spread_mult: float = 1.0) -> float:
	return deg_to_rad(maxf(0.02, effective_spread_deg * maxf(0.15, spread_mult)))
