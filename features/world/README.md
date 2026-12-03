# features/world/

Ciclos de día/noche, clima dinámico de niebla nativa por altura y capa suave rasante en el suelo.

## Capas

- `data/` (`res://data/resources/world_atmosphere_config_data.gd`): `WorldAtmosphereConfigData` con duración del ciclo, pesos climáticos, niebla nativa por altura y parámetros de la capa rasante.
- `logic/`: `WorldCycleLogic` (simulación pura en `RefCounted` de hora, fase del día, transiciones de niebla, factor de visibilidad y serialización).
- `components/`: `GroundFogLayer3D` (malla ligera de 2 triángulos con shader FBM en coordenadas XZ del mundo y *depth fade*).
- `nodes/`: `WorldAtmosphereService` (`export_state`/`import_state`, actualiza `WorldEnvironment`, `DirectionalLight3D` y `GroundFogLayer3D`).

## Eventos (`EventBus`)

- **Escucha**: `world_state_reset`.
- **Emite**: `world_time_updated(time_of_day_hours, phase_id, day_count)` y `weather_changed(weather_id, visibility_factor)`.
