class_name WorldCycleLogic
extends RefCounted

## Simulación pura del ciclo día/noche y estados de niebla (sin nodos ni escena).
## Determinista, serializable para guardado y ejecutable en pruebas headless.

const PHASE_DAWN: StringName = &"dawn"
const PHASE_DAY: StringName = &"day"
const PHASE_DUSK: StringName = &"dusk"
const PHASE_NIGHT: StringName = &"night"

var config: WorldAtmosphereConfigData
var time_of_day_hours: float = 17.5
var day_count: int = 1
var current_weather: StringName = WorldAtmosphereConfigData.WEATHER_GROUND_MIST
var target_weather: StringName = WorldAtmosphereConfigData.WEATHER_GROUND_MIST
var weather_blend: float = 1.0
var weather_timer_sec: float = 75.0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(p_config: WorldAtmosphereConfigData = null, p_seed: int = 0) -> void:
	config = p_config if p_config != null else WorldAtmosphereConfigData.new()
	if p_seed != 0:
		_rng.seed = p_seed
	else:
		_rng.randomize()
	reset()


func reset() -> void:
	time_of_day_hours = fposmod(config.start_time_hours, 24.0)
	day_count = 1
	current_weather = config.initial_weather
	target_weather = config.initial_weather
	weather_blend = 1.0
	weather_timer_sec = _roll_weather_duration()


func step(delta: float) -> Dictionary:
	var dt: float = maxf(0.0, delta)
	var prev_phase: StringName = get_phase_id()
	var prev_weather: StringName = get_effective_weather_id()

	if config.cycle_enabled and config.day_duration_sec > 0.01:
		var hours_per_sec: float = 24.0 / config.day_duration_sec
		time_of_day_hours += hours_per_sec * dt
		while time_of_day_hours >= 24.0:
			time_of_day_hours -= 24.0
			day_count += 1

	if current_weather != target_weather:
		var trans_sec: float = maxf(0.5, config.weather_transition_sec)
		weather_blend = minf(1.0, weather_blend + dt / trans_sec)
		if weather_blend >= 1.0:
			current_weather = target_weather
	else:
		weather_timer_sec -= dt
		if weather_timer_sec <= 0.0:
			var next_w: StringName = _pick_next_weather(current_weather)
			weather_timer_sec = _roll_weather_duration()
			if next_w != current_weather:
				target_weather = next_w
				weather_blend = 0.0

	var new_phase: StringName = get_phase_id()
	var new_weather: StringName = get_effective_weather_id()
	return {
		"phase_changed": new_phase != prev_phase,
		"weather_changed": new_weather != prev_weather,
		"phase_id": new_phase,
		"weather_id": new_weather,
	}


func set_time_hours(hours: float) -> void:
	time_of_day_hours = fposmod(hours, 24.0)


func set_weather(weather_id: StringName, immediate: bool = false) -> void:
	if immediate:
		current_weather = weather_id
		target_weather = weather_id
		weather_blend = 1.0
	else:
		target_weather = weather_id
		weather_blend = 0.0 if current_weather != target_weather else 1.0
	weather_timer_sec = _roll_weather_duration()


func get_phase_id() -> StringName:
	if time_of_day_hours >= 5.2 and time_of_day_hours < 8.0:
		return PHASE_DAWN
	if time_of_day_hours >= 8.0 and time_of_day_hours < 17.0:
		return PHASE_DAY
	if time_of_day_hours >= 17.0 and time_of_day_hours < 20.2:
		return PHASE_DUSK
	return PHASE_NIGHT


func get_effective_weather_id() -> StringName:
	return target_weather if weather_blend >= 0.5 else current_weather


func compute_atmosphere_snapshot() -> Dictionary:
	var h: float = fposmod(time_of_day_hours, 24.0)
	var time_vals: Dictionary = _sample_time_keyframes(h)

	var from_prof: Dictionary = WorldAtmosphereConfigData.get_weather_profile(current_weather)
	var to_prof: Dictionary = WorldAtmosphereConfigData.get_weather_profile(target_weather)
	var w_t: float = _smoothstep01(weather_blend)

	var fog_density: float = lerpf(float(from_prof["fog_density"]), float(to_prof["fog_density"]), w_t)
	var fog_height: float = lerpf(float(from_prof["fog_height"]), float(to_prof["fog_height"]), w_t)
	var fog_height_density: float = lerpf(float(from_prof["fog_height_density"]), float(to_prof["fog_height_density"]), w_t)
	var ground_alpha: float = lerpf(float(from_prof["ground_alpha"]), float(to_prof["ground_alpha"]), w_t)
	var visibility: float = lerpf(float(from_prof["visibility"]), float(to_prof["visibility"]), w_t)
	var sun_mult: float = lerpf(float(from_prof["sun_mult"]), float(to_prof["sun_mult"]), w_t)
	var wind_mult: float = lerpf(float(from_prof["wind_mult"]), float(to_prof["wind_mult"]), w_t)

	return {
		"time_hours": h,
		"day_count": day_count,
		"phase_id": get_phase_id(),
		"weather_id": get_effective_weather_id(),
		"sun_pitch_deg": float(time_vals["sun_pitch"]),
		"sun_yaw_deg": float(time_vals["sun_yaw"]),
		"sun_color": time_vals["sun_color"] as Color,
		"sun_energy": float(time_vals["sun_energy"]) * sun_mult,
		"sky_top_color": time_vals["sky_top"] as Color,
		"sky_horizon_color": time_vals["sky_horizon"] as Color,
		"ground_horizon_color": time_vals["ground_horizon"] as Color,
		"ambient_energy": float(time_vals["ambient_energy"]),
		"fog_color": time_vals["fog_color"] as Color,
		"fog_density": fog_density,
		"fog_height": fog_height,
		"fog_height_density": fog_height_density,
		"ground_fog_alpha": ground_alpha,
		"ground_fog_wind_speed": config.ground_fog_wind_speed * wind_mult,
		"visibility_factor": visibility,
	}


func to_dict() -> Dictionary:
	return {
		"time_of_day_hours": time_of_day_hours,
		"day_count": day_count,
		"current_weather": String(current_weather),
		"target_weather": String(target_weather),
		"weather_blend": weather_blend,
		"weather_timer_sec": weather_timer_sec,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		reset()
		return
	time_of_day_hours = fposmod(float(data.get("time_of_day_hours", config.start_time_hours)), 24.0)
	day_count = maxi(1, int(data.get("day_count", 1)))
	current_weather = StringName(str(data.get("current_weather", String(config.initial_weather))))
	target_weather = StringName(str(data.get("target_weather", String(current_weather))))
	weather_blend = clampf(float(data.get("weather_blend", 1.0)), 0.0, 1.0)
	weather_timer_sec = maxf(1.0, float(data.get("weather_timer_sec", _roll_weather_duration())))


func _roll_weather_duration() -> float:
	var min_d: float = maxf(5.0, config.weather_min_duration_sec)
	var max_d: float = maxf(min_d, config.weather_max_duration_sec)
	return _rng.randf_range(min_d, max_d)


func _pick_next_weather(exclude_id: StringName) -> StringName:
	var total_w: float = 0.0
	var candidates: Array[Dictionary] = []
	for raw_k: Variant in config.weather_weights.keys():
		var wid: StringName = StringName(str(raw_k))
		if wid == exclude_id:
			continue
		var w: float = maxf(0.0, float(config.weather_weights[raw_k]))
		if w > 0.0:
			candidates.append({"id": wid, "weight": w})
			total_w += w
	if candidates.is_empty() or total_w <= 0.0:
		return exclude_id
	var pick: float = _rng.randf() * total_w
	var acc: float = 0.0
	for item: Dictionary in candidates:
		acc += float(item["weight"])
		if pick <= acc:
			return item["id"] as StringName
	return candidates[candidates.size() - 1]["id"] as StringName


func _sample_time_keyframes(hour: float) -> Dictionary:
	# Paleta horror survival sobria a lo largo de las 24h (incluye luna fría nocturna legible)
	var frames: Array[Dictionary] = [
		{
			"h": 0.0,
			"sun_pitch": -34.0,
			"sun_yaw": 128.0,
			"sun_color": Color(0.42, 0.50, 0.66, 1.0),
			"sun_energy": 0.24,
			"sky_top": Color(0.024, 0.032, 0.050, 1.0),
			"sky_horizon": Color(0.068, 0.082, 0.110, 1.0),
			"ground_horizon": Color(0.048, 0.054, 0.068, 1.0),
			"ambient_energy": 0.24,
			"fog_color": Color(0.060, 0.072, 0.095, 1.0),
		},
		{
			"h": 5.5,
			"sun_pitch": -14.0,
			"sun_yaw": 74.0,
			"sun_color": Color(0.68, 0.56, 0.52, 1.0),
			"sun_energy": 0.42,
			"sky_top": Color(0.065, 0.080, 0.108, 1.0),
			"sky_horizon": Color(0.18, 0.17, 0.18, 1.0),
			"ground_horizon": Color(0.10, 0.10, 0.11, 1.0),
			"ambient_energy": 0.34,
			"fog_color": Color(0.135, 0.138, 0.150, 1.0),
		},
		{
			"h": 9.5,
			"sun_pitch": -44.0,
			"sun_yaw": 48.0,
			"sun_color": Color(0.84, 0.85, 0.82, 1.0),
			"sun_energy": 0.82,
			"sky_top": Color(0.13, 0.16, 0.19, 1.0),
			"sky_horizon": Color(0.24, 0.26, 0.27, 1.0),
			"ground_horizon": Color(0.15, 0.16, 0.16, 1.0),
			"ambient_energy": 0.52,
			"fog_color": Color(0.18, 0.20, 0.21, 1.0),
		},
		{
			"h": 14.5,
			"sun_pitch": -52.0,
			"sun_yaw": 12.0,
			"sun_color": Color(0.86, 0.84, 0.78, 1.0),
			"sun_energy": 0.86,
			"sky_top": Color(0.14, 0.16, 0.18, 1.0),
			"sky_horizon": Color(0.25, 0.25, 0.24, 1.0),
			"ground_horizon": Color(0.16, 0.15, 0.14, 1.0),
			"ambient_energy": 0.54,
			"fog_color": Color(0.185, 0.195, 0.195, 1.0),
		},
		{
			"h": 18.0,
			"sun_pitch": -22.0,
			"sun_yaw": -46.0,
			"sun_color": Color(0.76, 0.62, 0.56, 1.0),
			"sun_energy": 0.56,
			"sky_top": Color(0.055, 0.072, 0.098, 1.0),
			"sky_horizon": Color(0.155, 0.155, 0.175, 1.0),
			"ground_horizon": Color(0.095, 0.100, 0.115, 1.0),
			"ambient_energy": 0.38,
			"fog_color": Color(0.115, 0.128, 0.150, 1.0),
		},
		{
			"h": 21.0,
			"sun_pitch": -32.0,
			"sun_yaw": -105.0,
			"sun_color": Color(0.46, 0.54, 0.70, 1.0),
			"sun_energy": 0.28,
			"sky_top": Color(0.028, 0.036, 0.056, 1.0),
			"sky_horizon": Color(0.076, 0.090, 0.118, 1.0),
			"ground_horizon": Color(0.052, 0.058, 0.072, 1.0),
			"ambient_energy": 0.26,
			"fog_color": Color(0.066, 0.078, 0.102, 1.0),
		},
	]

	var a_idx: int = frames.size() - 1
	var b_idx: int = 0
	for i: int in frames.size():
		var fh: float = float(frames[i]["h"])
		if hour >= fh:
			a_idx = i
			b_idx = (i + 1) % frames.size()

	var fa: Dictionary = frames[a_idx]
	var fb: Dictionary = frames[b_idx]
	var ha: float = float(fa["h"])
	var hb: float = float(fb["h"])
	var span: float = hb - ha if hb > ha else (hb + 24.0 - ha)
	var diff: float = hour - ha if hour >= ha else (hour + 24.0 - ha)
	var t: float = _smoothstep01(clampf(diff / maxf(0.001, span), 0.0, 1.0))

	return {
		"sun_pitch": lerpf(float(fa["sun_pitch"]), float(fb["sun_pitch"]), t),
		"sun_yaw": lerpf(float(fa["sun_yaw"]), float(fb["sun_yaw"]), t),
		"sun_color": (fa["sun_color"] as Color).lerp(fb["sun_color"] as Color, t),
		"sun_energy": lerpf(float(fa["sun_energy"]), float(fb["sun_energy"]), t),
		"sky_top": (fa["sky_top"] as Color).lerp(fb["sky_top"] as Color, t),
		"sky_horizon": (fa["sky_horizon"] as Color).lerp(fb["sky_horizon"] as Color, t),
		"ground_horizon": (fa["ground_horizon"] as Color).lerp(fb["ground_horizon"] as Color, t),
		"ambient_energy": lerpf(float(fa["ambient_energy"]), float(fb["ambient_energy"]), t),
		"fog_color": (fa["fog_color"] as Color).lerp(fb["fog_color"] as Color, t),
	}


func _smoothstep01(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)
