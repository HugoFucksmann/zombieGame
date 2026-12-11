class_name GameSettings
extends RefCounted

## Persistencia y aplicación en runtime de los ajustes del juego (`user://settings.cfg`).
## Vive en `core/` para que tanto `features/menus/` como `features/combat/` y `scenes/`
## lean y apliquen opciones sin acoplamiento entre módulos.

const USER_SETTINGS_PATH: String = "user://settings.cfg"

const DEFAULT_SETTINGS: Dictionary = {
	"window_mode": 0,
	"resolution": 1,
	"vsync": true,
	"fps_limit": 1,
	"quality": 2,
	"gamma": 1.0,
	"master_volume": 80.0,
	"sfx_volume": 85.0,
	"ambient_volume": 75.0,
	"music_volume": 65.0,
	"ui_volume": 80.0,
	"mute_unfocused": false,
	"mouse_sensitivity": 1.0,
	"aim_sensitivity": 0.75,
	"invert_y": false,
	"camera_shake": true,
	"show_hud_hints": true,
	"language": 0,
}

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const FPS_CAPS: Array[int] = [60, 120, 144, 0]
const AUDIO_CHILD_BUSES: Array[StringName] = [&"SFX", &"Ambient", &"Music", &"UI"]

static var _current: Dictionary = DEFAULT_SETTINGS.duplicate(true)


static func load_settings() -> Dictionary:
	var out: Dictionary = DEFAULT_SETTINGS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(USER_SETTINGS_PATH) == OK:
		for key: String in DEFAULT_SETTINGS.keys():
			if cfg.has_section_key("settings", key):
				out[key] = cfg.get_value("settings", key, DEFAULT_SETTINGS[key])
	_current = out.duplicate(true)
	return out


static func save_settings(values: Dictionary) -> Dictionary:
	var clean: Dictionary = DEFAULT_SETTINGS.duplicate(true)
	for key: String in DEFAULT_SETTINGS.keys():
		if values.has(key):
			clean[key] = values[key]
	_current = clean.duplicate(true)
	var cfg := ConfigFile.new()
	for key: String in clean.keys():
		cfg.set_value("settings", key, clean[key])
	cfg.save(USER_SETTINGS_PATH)
	return clean


static func load_and_apply(tree: SceneTree = null) -> Dictionary:
	var loaded: Dictionary = load_settings()
	apply_to_runtime(loaded, tree)
	return loaded


static func save_and_apply(values: Dictionary, tree: SceneTree = null) -> Dictionary:
	var saved: Dictionary = save_settings(values)
	apply_to_runtime(saved, tree)
	return saved


static func apply_to_runtime(values: Dictionary, tree: SceneTree = null) -> void:
	for key: String in DEFAULT_SETTINGS.keys():
		if values.has(key):
			_current[key] = values[key]

	var fps_idx: int = clampi(int(_current.get("fps_limit", 1)), 0, FPS_CAPS.size() - 1)
	Engine.max_fps = FPS_CAPS[fps_idx]

	var vsync_enabled: bool = bool(_current.get("vsync", true))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		)
		var win_mode: int = clampi(int(_current.get("window_mode", 0)), 0, 2)
		match win_mode:
			0:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			1:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
			_:
				DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				var res_idx: int = clampi(int(_current.get("resolution", 1)), 0, RESOLUTIONS.size() - 1)
				DisplayServer.window_set_size(RESOLUTIONS[res_idx])

	ensure_audio_buses()
	_apply_audio_bus(&"Master", float(_current.get("master_volume", 80.0)))
	_apply_audio_bus(&"SFX", float(_current.get("sfx_volume", 85.0)))
	_apply_audio_bus(&"Ambient", float(_current.get("ambient_volume", 75.0)))
	_apply_audio_bus(&"Music", float(_current.get("music_volume", 65.0)))
	_apply_audio_bus(&"UI", float(_current.get("ui_volume", 80.0)))

	if tree != null and tree.root != null:
		tree.root.msaa_3d = get_msaa_mode()
		var ssao_on: bool = is_ssao_enabled()
		var backdrop_msaa: Viewport.MSAA = get_backdrop_msaa_mode()
		for vp_node: Node in tree.get_nodes_in_group(EntityTags.GROUP_QUALITY_SCALED_VIEWPORT):
			var sub_vp := vp_node as Viewport
			if sub_vp != null:
				sub_vp.msaa_3d = backdrop_msaa
		var world_env := tree.root.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if world_env != null and world_env.environment != null:
			world_env.environment.ssao_enabled = ssao_on
			world_env.environment.adjustment_enabled = true
			world_env.environment.adjustment_brightness = get_gamma()


static func get_quality_index() -> int:
	return clampi(int(_current.get("quality", 2)), 0, 3)


static func get_msaa_mode() -> Viewport.MSAA:
	match get_quality_index():
		0:
			return Viewport.MSAA_DISABLED
		1:
			return Viewport.MSAA_DISABLED
		2:
			return Viewport.MSAA_2X
		_:
			return Viewport.MSAA_4X


static func get_backdrop_msaa_mode() -> Viewport.MSAA:
	return Viewport.MSAA_2X if get_quality_index() >= 2 else Viewport.MSAA_DISABLED


static func is_ssao_enabled() -> bool:
	return get_quality_index() >= 3


static func ensure_audio_buses() -> void:
	if AudioServer.get_bus_index(&"Master") < 0:
		AudioServer.add_bus(0)
		AudioServer.set_bus_name(0, &"Master")
	for bus_name: StringName in AUDIO_CHILD_BUSES:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, &"Master")


static func _apply_audio_bus(bus_name: StringName, pct: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var norm: float = clampf(pct / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, norm <= 0.005)
	if norm > 0.005:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(norm))


static func get_gamma() -> float:
	return clampf(float(_current.get("gamma", 1.0)), 0.80, 1.20)


static func get_mouse_sensitivity() -> float:
	return clampf(float(_current.get("mouse_sensitivity", 1.0)), 0.2, 2.5)


static func get_aim_sensitivity() -> float:
	return clampf(float(_current.get("aim_sensitivity", 0.75)), 0.2, 2.0)


static func is_invert_y() -> bool:
	return bool(_current.get("invert_y", false))


static func is_camera_shake_enabled() -> bool:
	return bool(_current.get("camera_shake", true))


static func should_show_hud_hints() -> bool:
	return bool(_current.get("show_hud_hints", true))


static func set_application_focused(focused: bool) -> void:
	ensure_audio_buses()
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx < 0:
		return
	if not focused and bool(_current.get("mute_unfocused", false)):
		AudioServer.set_bus_mute(master_idx, true)
	else:
		_apply_audio_bus(&"Master", float(_current.get("master_volume", 80.0)))
