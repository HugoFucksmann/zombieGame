class_name HudWorldClockLabel
extends Label

## Lectura compacta superior de día, hora, fase del día, clima y zona actual para el HUD de combate.

const ZONE_CAMP_PERIMETER: StringName = &"camp_perimeter"
const ZONE_SUBURB: StringName = &"suburb"
const ZONE_INDUSTRIAL: StringName = &"industrial"
const ZONE_WILDERNESS: StringName = &"wilderness"

var _has_world_state: bool = false
var _world_day: int = 1
var _world_hours: float = 17.5
var _world_phase: StringName = &"dusk"
var _world_weather: StringName = WorldAtmosphereConfigData.WEATHER_GROUND_MIST
var _has_region: bool = false
var _zone_id: StringName = &""
var _danger_tier: int = 0


func _init() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 11)
	add_theme_color_override("font_color", UiPalette.TEXT_SECONDARY)
	DarkThemeFactory.apply_text_outline(self, 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func update_time(time_of_day_hours: float, phase_id: StringName, day_count: int) -> void:
	_has_world_state = true
	_world_hours = time_of_day_hours
	_world_phase = phase_id
	_world_day = maxi(1, day_count)
	_refresh_view()


func update_weather(weather_id: StringName) -> void:
	_world_weather = weather_id
	if _has_world_state or _has_region:
		_refresh_view()


func update_region(zone_id: StringName, danger_tier: int) -> void:
	_has_region = (zone_id != &"")
	_zone_id = zone_id
	_danger_tier = maxi(0, danger_tier)
	if _has_world_state or _has_region:
		_refresh_view()


func reset() -> void:
	_has_world_state = false
	_world_day = 1
	_world_hours = 17.5
	_world_phase = &"dusk"
	_world_weather = WorldAtmosphereConfigData.WEATHER_GROUND_MIST
	_has_region = false
	_zone_id = &""
	_danger_tier = 0
	visible = false


func _refresh_view() -> void:
	if not _has_world_state and not _has_region:
		visible = false
		return
	var parts: Array[String] = []
	if _has_world_state:
		var total_mins: int = int(floorf(fposmod(_world_hours, 24.0) * 60.0))
		var hh: int = total_mins / 60
		var mm: int = total_mins % 60
		var weather_lbl: String = _format_weather_label(_world_weather)
		parts.append("D%d · %02d:%02d · %s" % [_world_day, hh, mm, weather_lbl])
	if _has_region:
		parts.append(format_region_label(_zone_id, _danger_tier))
	text = "  ·  ".join(parts)
	var phase_col := Color(0.82, 0.84, 0.82, 0.84)
	if _world_phase == &"night":
		phase_col = Color(0.68, 0.78, 0.92, 0.86)
	elif _world_phase == &"dawn" or _world_phase == &"dusk":
		phase_col = Color(0.88, 0.78, 0.68, 0.86)
	add_theme_color_override("font_color", phase_col)
	visible = true


static func format_region_label(zone_id: StringName, danger_tier: int) -> String:
	var tier: int = maxi(0, danger_tier)
	match zone_id:
		ZONE_CAMP_PERIMETER:
			return "Campamento"
		ZONE_SUBURB:
			return "Suburbio · P%d" % maxi(1, tier)
		ZONE_INDUSTRIAL:
			return "Industrial · P%d" % maxi(1, tier)
		ZONE_WILDERNESS:
			return "Yermo · P%d" % maxi(1, tier)
		_:
			# Distritos del generador (`downtown`, `farmland`...) y zonas fijas: nombre del tema en sus datos.
			var region_name: String = WorldGenerationData.display_name_for(zone_id)
			if region_name != "":
				return "%s · P%d" % [region_name, maxi(1, tier)]
			return "Peligro %d" % tier if tier > 0 else "Zona segura"


static func _format_weather_label(weather_id: StringName) -> String:
	match weather_id:
		WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE:
			return "Despejado"
		WorldAtmosphereConfigData.WEATHER_HEAVY_FOG:
			return "Niebla"
		_:
			return "Bruma"
