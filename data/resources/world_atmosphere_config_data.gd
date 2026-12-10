class_name WorldAtmosphereConfigData
extends Resource

## Configuración de ciclos día/noche, niebla nativa por altura y capa suave rasante.
## Editable desde el Inspector sin tocar lógica ni nodos de otros módulos.

const WEATHER_CLEAR_HAZE: StringName = &"clear_haze"
const WEATHER_GROUND_MIST: StringName = &"ground_mist"
const WEATHER_HEAVY_FOG: StringName = &"heavy_fog"

@export_group("Ciclo Día / Noche")
@export var cycle_enabled: bool = true
@export var day_duration_sec: float = 480.0
@export var start_time_hours: float = 10.5

@export_group("Visibilidad")
## Multiplica la energía del sol y la luz ambiente del ciclo (1 = paleta original, más oscura).
@export_range(0.5, 4.0, 0.05) var light_boost: float = 1.9
## Luz ambiente mínima (también de noche) para que la escena siempre se lea.
@export_range(0.0, 2.0, 0.05) var min_ambient_energy: float = 0.7
## Multiplica la densidad de la niebla (1 = original).
@export_range(0.0, 2.0, 0.05) var fog_scale: float = 0.6

@export_group("Clima y Ciclos de Niebla")
@export var initial_weather: StringName = WEATHER_GROUND_MIST
@export var weather_min_duration_sec: float = 55.0
@export var weather_max_duration_sec: float = 120.0
@export var weather_transition_sec: float = 14.0
@export var weather_weights: Dictionary = {
	WEATHER_CLEAR_HAZE: 0.30,
	WEATHER_GROUND_MIST: 0.42,
	WEATHER_HEAVY_FOG: 0.28,
}

@export_group("Capa Suave Rasante")
@export var ground_fog_enabled: bool = true
@export var ground_fog_radius_m: float = 68.0
@export var ground_fog_height_y: float = 0.28
@export var ground_fog_soft_fade_m: float = 0.36
@export var ground_fog_wind_speed: float = 0.022


static func get_weather_profile(weather_id: StringName) -> Dictionary:
	match weather_id:
		WEATHER_CLEAR_HAZE:
			return {
				"fog_density": 0.0085,
				"fog_height": 0.90,
				"fog_height_density": 0.06,
				"ground_alpha": 0.14,
				"visibility": 1.0,
				"sun_mult": 1.0,
				"wind_mult": 0.85,
			}
		WEATHER_HEAVY_FOG:
			return {
				"fog_density": 0.027,
				"fog_height": 2.40,
				"fog_height_density": 0.34,
				"ground_alpha": 0.48,
				"visibility": 0.56,
				"sun_mult": 0.65,
				"wind_mult": 1.25,
			}
		_:
			# WEATHER_GROUND_MIST por defecto
			return {
				"fog_density": 0.0155,
				"fog_height": 1.65,
				"fog_height_density": 0.24,
				"ground_alpha": 0.34,
				"visibility": 0.80,
				"sun_mult": 0.88,
				"wind_mult": 1.0,
			}
