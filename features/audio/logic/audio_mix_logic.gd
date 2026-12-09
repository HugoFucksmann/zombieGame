class_name AudioMixLogic
extends RefCounted

## Controlador puro de mezcla ambiental y música dinámica según fase horaria,
## clima, proximidad de horda, zona segura y estado de pausa/menú.

const MUSIC_MENU: StringName = &"music_menu"
const MUSIC_CAMP: StringName = &"music_camp"
const MUSIC_EXPLORE_DAY: StringName = &"music_explore_day"
const MUSIC_EXPLORE_NIGHT: StringName = &"music_explore_night"
const MUSIC_COMBAT: StringName = &"music_combat"

var gameplay_active: bool = false
var in_base: bool = false
var is_night: bool = false
var weather_id: StringName = &"clear_haze"
var visibility_factor: float = 1.0
var horde_intensity: float = 0.0
var paused: bool = false

var active_music_track: StringName = MUSIC_MENU
var music_gain: float = 1.0
var ambient_wind_gain: float = 0.25
var ambient_fog_gain: float = 0.15
var ambient_night_gain: float = 0.0
var horde_drone_gain: float = 0.0


func reset() -> void:
	gameplay_active = false
	in_base = false
	is_night = false
	weather_id = &"clear_haze"
	visibility_factor = 1.0
	horde_intensity = 0.0
	paused = false
	active_music_track = MUSIC_MENU
	music_gain = 1.0
	ambient_wind_gain = 0.25
	ambient_fog_gain = 0.15
	ambient_night_gain = 0.0
	horde_drone_gain = 0.0


func set_world_time(phase_id: StringName) -> void:
	is_night = (phase_id == &"night")


func set_weather(p_weather_id: StringName, p_visibility_factor: float) -> void:
	weather_id = p_weather_id
	visibility_factor = clampf(p_visibility_factor, 0.1, 1.0)


func set_horde_intensity(intensity: float) -> void:
	horde_intensity = clampf(intensity, 0.0, 1.0)


func resolve_target_music_track() -> StringName:
	if not gameplay_active:
		return MUSIC_MENU
	if horde_intensity >= 0.35:
		return MUSIC_COMBAT
	if in_base:
		return MUSIC_CAMP
	if is_night:
		return MUSIC_EXPLORE_NIGHT
	return MUSIC_EXPLORE_DAY


func step(delta: float) -> Dictionary:
	active_music_track = resolve_target_music_track()

	var target_music: float = 0.55 if paused else 1.0
	var target_wind: float = 0.22
	var target_fog: float = 0.10
	if String(weather_id).contains("fog"):
		target_fog = clampf(0.45 + (1.0 - visibility_factor) * 0.5, 0.35, 0.95)
		target_wind = 0.38
	elif String(weather_id).contains("wind") or String(weather_id).contains("storm"):
		target_wind = 0.85
		target_fog = 0.25
	elif String(weather_id).contains("ash"):
		target_wind = 0.55
		target_fog = 0.45

	var target_night: float = 0.75 if is_night else 0.08
	var target_drone: float = horde_intensity * (0.45 if paused else 1.0)

	var dt: float = maxf(0.0, delta)
	var rate: float = 3.2
	music_gain = MathUtils.damp_float(music_gain, target_music, rate, dt)
	ambient_wind_gain = MathUtils.damp_float(ambient_wind_gain, target_wind, rate, dt)
	ambient_fog_gain = MathUtils.damp_float(ambient_fog_gain, target_fog, rate, dt)
	ambient_night_gain = MathUtils.damp_float(ambient_night_gain, target_night, rate, dt)
	horde_drone_gain = MathUtils.damp_float(horde_drone_gain, target_drone, rate * 1.4, dt)

	return get_snapshot()


func get_snapshot() -> Dictionary:
	return {
		"music_track": active_music_track,
		"music_gain": music_gain,
		"ambient_wind_gain": ambient_wind_gain,
		"ambient_fog_gain": ambient_fog_gain,
		"ambient_night_gain": ambient_night_gain,
		"horde_drone_gain": horde_drone_gain,
	}
