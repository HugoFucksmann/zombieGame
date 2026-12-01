class_name RangedWeaponLogic
extends RefCounted

## Lógica pura de arma de fuego o arco/ballesta:
## cadencia, modo automático/semiautomático, cargador, recarga y modificadores por stats/habilidades.

var data: RangedWeaponData
var current_ammo: int = 0
var is_reloading: bool = false
var _cooldown_timer: float = 0.0
var _reload_timer: float = 0.0


func _init(p_data: RangedWeaponData = null) -> void:
	data = p_data if p_data != null else RangedWeaponData.new()
	current_ammo = data.magazine_size


func step(delta: float, reload_speed_mult: float = 1.0) -> bool:
	## Devuelve true en el frame en que finaliza la recarga (recarga completa estándar).
	return step_with_reserve(delta, reload_speed_mult, data.magazine_size) >= 0


func step_with_reserve(delta: float, reload_speed_mult: float, reserve_available: int) -> int:
	## Devuelve >= 0 (balas tomadas de la reserva) en el frame en que finaliza la recarga; -1 si no finalizó aún.
	var loaded_from_reserve: int = -1
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if is_reloading:
		_reload_timer -= delta * maxf(0.25, reload_speed_mult)
		if _reload_timer <= 0.0:
			is_reloading = false
			var needed: int = maxi(0, data.magazine_size - current_ammo)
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
	_cooldown_timer = 1.0 / maxf(0.1, data.fire_rate)
	return true


func start_reload(reserve_available: int = -1) -> bool:
	if is_reloading or current_ammo >= data.magazine_size:
		return false
	if reserve_available == 0:
		return false
	is_reloading = true
	_reload_timer = maxf(0.1, data.reload_time)
	return true


func get_spread_rad(spread_mult: float = 1.0) -> float:
	return deg_to_rad(maxf(0.02, data.spread_deg * maxf(0.15, spread_mult)))
