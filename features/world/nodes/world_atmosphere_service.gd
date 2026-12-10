class_name WorldAtmosphereService
extends Node

## Servicio desacoplado de atmósfera del mundo (`features/world/`):
## - Maneja ciclo día/noche + niebla nativa por altura (`Environment.fog_height*`) + `GroundFogLayer3D`.
## - No conoce otros módulos (`combat`, `mutants`, `community`, `save`); se comunica vía `EventBus`.

var config: WorldAtmosphereConfigData
var logic: WorldCycleLogic
var follow_target: Node3D

const ATMOS_APPLY_INTERVAL_SEC: float = 0.25

var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _ground_fog: GroundFogLayer3D
var _last_emitted_hour_bucket: int = -1
var _last_emitted_phase: StringName = &""
var _last_emitted_weather: StringName = &""
var _fog_anchor_y: float = 0.0
var _apply_accum: float = 0.0
var _bound_events: Array[Array] = []


func _init(p_config: WorldAtmosphereConfigData = null) -> void:
	config = p_config if p_config != null else WorldAtmosphereConfigData.new()
	logic = WorldCycleLogic.new(config)


func _ready() -> void:
	_bound_events = SignalBinder.bind([
		[EventBus.world_state_reset, _on_world_state_reset],
	])
	_ensure_ground_fog()
	apply_atmosphere(true)


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_environment(p_world_env: WorldEnvironment, p_sun_light: DirectionalLight3D) -> void:
	_world_env = p_world_env
	_sun_light = p_sun_light
	apply_atmosphere(true)


func reset_cycle() -> void:
	logic.reset()
	_last_emitted_hour_bucket = -1
	_last_emitted_phase = &""
	_last_emitted_weather = &""
	_apply_accum = 0.0
	_fog_anchor_y = _resolve_follow_position().y
	apply_atmosphere(true, 0.0)


func set_time_hours(hours: float) -> void:
	logic.set_time_hours(hours)
	apply_atmosphere(true, 0.0)


func set_weather(weather_id: StringName, immediate: bool = false) -> void:
	logic.set_weather(weather_id, immediate)
	apply_atmosphere(true, 0.0)


func _process(delta: float) -> void:
	if logic == null:
		return
	var step_info: Dictionary = logic.step(delta)
	var force_events: bool = bool(step_info.get("phase_changed", false)) or bool(step_info.get("weather_changed", false))
	_apply_accum += delta
	if force_events or _apply_accum >= ATMOS_APPLY_INTERVAL_SEC:
		_apply_accum = 0.0
		apply_atmosphere(force_events, delta)
	elif _ground_fog != null and _ground_fog.visible:
		_update_ground_fog_transform(delta)


func apply_atmosphere(force_events: bool = false, delta: float = 0.0) -> void:
	if logic == null:
		return
	var snap: Dictionary = logic.compute_atmosphere_snapshot()

	if _sun_light != null:
		_sun_light.rotation_degrees = Vector3(float(snap["sun_pitch_deg"]), float(snap["sun_yaw_deg"]), 0.0)
		_sun_light.light_color = snap["sun_color"] as Color
		_sun_light.light_energy = float(snap["sun_energy"]) * logic.config.light_boost

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ambient_light_energy = maxf(float(snap["ambient_energy"]) * logic.config.light_boost, logic.config.min_ambient_energy)
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = snap["fog_color"] as Color
		env.fog_density = float(snap["fog_density"]) * logic.config.fog_scale
		env.fog_height = float(snap["fog_height"])
		env.fog_height_density = float(snap["fog_height_density"])
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
			var next_top: Color = snap["sky_top_color"] as Color
			var next_hor: Color = snap["sky_horizon_color"] as Color
			var next_gnd: Color = snap["ground_horizon_color"] as Color
			# Evitar mutar ProceduralSkyMaterial si el cambio es imperceptible (reduce re-horneado de IBL en Forward+)
			if force_events or not _color_approx_eq(sky_mat.sky_top_color, next_top):
				sky_mat.sky_top_color = next_top
			if force_events or not _color_approx_eq(sky_mat.sky_horizon_color, next_hor):
				sky_mat.sky_horizon_color = next_hor
			if force_events or not _color_approx_eq(sky_mat.ground_horizon_color, next_gnd):
				sky_mat.ground_horizon_color = next_gnd

	_ensure_ground_fog()
	if _ground_fog != null:
		var center_pos: Vector3 = _compute_fog_center(delta)
		_ground_fog.update_atmosphere(
			center_pos,
			snap["fog_color"] as Color,
			float(snap["ground_fog_alpha"]),
			float(snap["ground_fog_wind_speed"]),
			config.ground_fog_enabled
		)

	var hour_bucket: int = int(floorf(float(snap["time_hours"]) * 12.0)) # cada ~5 min in-game
	var cur_phase: StringName = snap["phase_id"] as StringName
	if force_events or hour_bucket != _last_emitted_hour_bucket or cur_phase != _last_emitted_phase:
		_last_emitted_hour_bucket = hour_bucket
		_last_emitted_phase = cur_phase
		EventBus.world_time_updated.emit(float(snap["time_hours"]), cur_phase, int(snap["day_count"]))

	var cur_weather: StringName = snap["weather_id"] as StringName
	if force_events or cur_weather != _last_emitted_weather:
		_last_emitted_weather = cur_weather
		EventBus.weather_changed.emit(cur_weather, float(snap["visibility_factor"]))


func _compute_fog_center(delta: float) -> Vector3:
	var raw_pos: Vector3 = _resolve_follow_position()
	if delta > 0.0:
		_fog_anchor_y = MathUtils.damp_float(_fog_anchor_y, raw_pos.y, 3.0, delta)
	else:
		_fog_anchor_y = raw_pos.y
	return Vector3(raw_pos.x, _fog_anchor_y, raw_pos.z)


func _update_ground_fog_transform(delta: float) -> void:
	if _ground_fog == null:
		return
	_ground_fog.update_position(_compute_fog_center(delta))


static func _color_approx_eq(a: Color, b: Color, eps: float = 0.0025) -> bool:
	return absf(a.r - b.r) <= eps and absf(a.g - b.g) <= eps and absf(a.b - b.b) <= eps


func export_state() -> Dictionary:
	return logic.to_dict()


func import_state(data: Dictionary) -> void:
	logic.from_dict(data)
	apply_atmosphere(true)


func _on_world_state_reset() -> void:
	reset_cycle()


func _ensure_ground_fog() -> void:
	if _ground_fog != null:
		return
	if not is_inside_tree():
		return
	_ground_fog = GroundFogLayer3D.new()
	_ground_fog.name = "GroundFogLayer3D"
	_ground_fog.configure(config.ground_fog_radius_m, config.ground_fog_height_y, config.ground_fog_soft_fade_m)
	add_child(_ground_fog)


func _resolve_follow_position() -> Vector3:
	if follow_target != null and is_instance_valid(follow_target):
		return follow_target.global_position
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null:
			return Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	return Vector3.ZERO
