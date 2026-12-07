class_name RangedWeaponLogic
extends RefCounted

## Lógica de arma a distancia ligada a `RangedWeaponData`, delegando el estado de cargador,
## cadencia, recarga y stats efectivos al núcleo compartido `RangedWeaponRuntime`.

var data: RangedWeaponData
var runtime: RangedWeaponRuntime = RangedWeaponRuntime.new()

var current_ammo: int:
	get:
		return runtime.current_ammo
	set(v):
		runtime.current_ammo = v

var is_reloading: bool:
	get:
		return runtime.is_reloading
	set(v):
		runtime.is_reloading = v

var effective_damage: float:
	get:
		return runtime.effective_damage

var effective_fire_rate: float:
	get:
		return runtime.effective_fire_rate

var effective_spread_deg: float:
	get:
		return runtime.effective_spread_deg

var effective_recoil_kick: float:
	get:
		return runtime.effective_recoil_kick

var effective_noise_radius: float:
	get:
		return runtime.effective_noise_radius

var effective_magazine_size: int:
	get:
		return runtime.effective_magazine_size

var effective_reload_time: float:
	get:
		return runtime.effective_reload_time

var effective_max_range: float:
	get:
		return runtime.effective_max_range

var effective_aim_fov: float:
	get:
		return runtime.effective_aim_fov


func _init(p_data: RangedWeaponData = null) -> void:
	data = p_data if p_data != null else RangedWeaponData.new()
	runtime.configure(data.to_runtime_base_stats(), {}, true)


func apply_mod_stats(eff: Dictionary) -> void:
	runtime.apply_effective_stats(eff)


func apply_character_multipliers(fire_rate_mult: float, magazine_mult: float, range_mult: float) -> void:
	runtime.apply_character_multipliers(fire_rate_mult, magazine_mult, range_mult)


func step(delta: float, reload_speed_mult: float = 1.0) -> bool:
	## Devuelve true en el frame en que finaliza la recarga (recarga completa estándar).
	return step_with_reserve(delta, reload_speed_mult, runtime.effective_magazine_size) >= 0


func step_with_reserve(
	delta: float,
	reload_speed_mult: float,
	reserve_available: int,
	post_reload_empower_grant: int = 0
) -> int:
	return runtime.step_with_reserve(delta, reload_speed_mult, reserve_available, post_reload_empower_grant)


func is_low_mag_before_fired() -> bool:
	return runtime.is_low_mag_before_fired()


func consume_post_reload_empower() -> bool:
	return runtime.consume_post_reload_empower()


func cancel_reload() -> void:
	runtime.cancel_reload()


func can_fire() -> bool:
	return runtime.can_fire()


func try_fire(pressed: bool, held: bool) -> bool:
	return runtime.try_fire(pressed, held)


func start_reload(reserve_available: int = -1) -> bool:
	return runtime.start_reload(reserve_available)


func get_reload_progress() -> float:
	return runtime.get_reload_progress()


func get_spread_rad(spread_mult: float = 1.0, is_stationary: bool = false) -> float:
	return runtime.get_spread_rad(spread_mult, 0.02, is_stationary)


func get_effective_recoil_kick(recoil_mult: float = 1.0, is_stationary: bool = false) -> float:
	return runtime.get_effective_recoil_kick(recoil_mult, is_stationary)
