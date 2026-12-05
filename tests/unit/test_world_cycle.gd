class_name TestWorldCycle
extends TestCaseBase


func run() -> void:
	var cfg := WorldAtmosphereConfigData.new()
	cfg.day_duration_sec = 24.0 # 1 seg real = 1 hora in-game para probar rápido
	cfg.start_time_hours = 23.0
	cfg.weather_min_duration_sec = 10.0
	cfg.weather_max_duration_sec = 10.0
	cfg.weather_transition_sec = 4.0

	var logic := WorldCycleLogic.new(cfg, 4242)
	assert_eq(logic.day_count, 1, "Empieza en día 1")
	assert_eq(logic.get_phase_id(), WorldCycleLogic.PHASE_NIGHT, "23:00 es fase nocturna")

	# Avanzar 2 horas cruza medianoche al día 2
	var step1: Dictionary = logic.step(2.0)
	assert_eq(logic.day_count, 2, "Al cruzar las 24h incrementa day_count")
	assert_near(logic.time_of_day_hours, 1.0, 0.01, "Hora envuelve a 01:00")
	assert_false(bool(step1["phase_changed"]), "Sigue en noche entre 23:00 y 01:00")

	# Avanzar a amanecer (06:00) y mediodía (12:00)
	var step2: Dictionary = logic.step(5.0)
	assert_true(bool(step2["phase_changed"]), "Detecta cambio de fase a amanecer")
	assert_eq(logic.get_phase_id(), WorldCycleLogic.PHASE_DAWN, "06:00 es amanecer")

	logic.set_time_hours(12.0)
	assert_eq(logic.get_phase_id(), WorldCycleLogic.PHASE_DAY, "12:00 es día")
	var snap_day: Dictionary = logic.compute_atmosphere_snapshot()

	logic.set_time_hours(1.0)
	var snap_night: Dictionary = logic.compute_atmosphere_snapshot()
	assert_true(float(snap_day["sun_energy"]) > float(snap_night["sun_energy"]), "Día tiene más energía solar que la noche")

	# Transición suave de niebla de clear_haze a heavy_fog
	logic.set_weather(WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE, true)
	var snap_clear: Dictionary = logic.compute_atmosphere_snapshot()
	logic.set_weather(WorldAtmosphereConfigData.WEATHER_HEAVY_FOG, false)
	logic.step(2.0) # 50% de 4.0s
	var snap_mid: Dictionary = logic.compute_atmosphere_snapshot()
	logic.step(3.0) # Completa transición
	var snap_heavy: Dictionary = logic.compute_atmosphere_snapshot()

	assert_true(float(snap_heavy["fog_density"]) > float(snap_mid["fog_density"]), "Densidad crece durante transición a niebla densa")
	assert_true(float(snap_mid["fog_density"]) > float(snap_clear["fog_density"]), "Densidad intermedia mayor que niebla ligera")
	assert_true(float(snap_heavy["ground_fog_alpha"]) > float(snap_clear["ground_fog_alpha"]), "Capa rasante más visible en niebla densa")
	assert_true(float(snap_heavy["visibility_factor"]) < float(snap_clear["visibility_factor"]), "Menor factor de visibilidad en niebla densa")

	# Serialización roundtrip para SaveService
	var saved: Dictionary = logic.to_dict()
	var restored := WorldCycleLogic.new(cfg, 99)
	restored.from_dict(saved)
	assert_eq(restored.day_count, logic.day_count, "Roundtrip conserva day_count")
	assert_near(restored.time_of_day_hours, logic.time_of_day_hours, 0.001, "Roundtrip conserva hora")
	assert_eq(restored.current_weather, logic.current_weather, "Roundtrip conserva clima actual")

	# Compatibilidad con guardados antiguos (payload vacío)
	restored.from_dict({})
	assert_eq(restored.day_count, 1, "Payload vacío reinicia limpiamente al valor inicial")

	# Todas las fases del día y wrapping en set_time_hours
	logic.set_time_hours(18.5)
	assert_eq(logic.get_phase_id(), WorldCycleLogic.PHASE_DUSK, "18:30 es atardecer (dusk)")
	logic.set_time_hours(-2.0)
	assert_near(logic.time_of_day_hours, 22.0, 0.001, "Hora negativa envuelve a 22:00")
	assert_eq(logic.get_phase_id(), WorldCycleLogic.PHASE_NIGHT, "22:00 es noche")
	logic.set_time_hours(27.5)
	assert_near(logic.time_of_day_hours, 3.5, 0.001, "Hora >= 24 envuelve a 03:30")

	# Transición automática de clima al vencer weather_timer_sec y cruce en blend >= 0.5
	logic.set_weather(WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE, true)
	logic.weather_timer_sec = 0.2
	logic.step(0.3)
	assert_true(logic.target_weather != WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE, "Al vencer weather_timer_sec selecciona nuevo clima objetivo")
	assert_eq(logic.get_effective_weather_id(), WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE, "Antes de 0.5 blend mantiene clima anterior")
	var expected_next: StringName = logic.target_weather
	logic.step(2.5) # 2.5 / 4.0 > 0.5
	assert_eq(logic.get_effective_weather_id(), expected_next, "Al cruzar blend >= 0.5 publica nuevo clima")
	logic.step(2.0)
	assert_eq(logic.current_weather, expected_next, "Completa transición automática de clima")

	# reset() restaura hora, día e inicialización limpia
	logic.reset()
	assert_eq(logic.day_count, 1, "reset() vuelve al día 1")
	assert_near(logic.time_of_day_hours, 23.0, 0.001, "reset() restaura start_time_hours")
	assert_eq(logic.current_weather, cfg.initial_weather, "reset() restaura initial_weather")
	assert_near(logic.weather_blend, 1.0, 0.001, "reset() deja blend completo")
