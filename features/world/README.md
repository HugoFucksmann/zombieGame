# features/world/

Ciclos de día/noche, clima dinámico de niebla nativa por altura, capa suave rasante y base lógica/servicio para mundo abierto por chunks.

## Capas

- `data/`:
  - `res://data/resources/world_atmosphere_config_data.gd` (`WorldAtmosphereConfigData`): duración del ciclo, pesos climáticos, niebla nativa por altura y parámetros de la capa rasante.
  - `res://data/resources/world_stream_config_data.gd` (`WorldStreamConfigData`): semilla del mundo, tamaño de chunk, radios NEAR/FAR, histéresis de bordes, presupuestos por paso, zonas de peligro y tiempos de repoblación.
- `logic/`:
  - `WorldCycleLogic`: simulación pura en `RefCounted` de hora, fase del día, transiciones de niebla, factor de visibilidad y serialización.
  - `WorldChunkGridLogic`: conversión 3D <-> chunk `Vector2i`, semilla determinista por chunk, ancla con histéresis espacial y colas acotadas de carga, LOD y descarga.
  - `WorldRegionLogic`: clasificación determinista de zona/bioma (`camp_perimeter`, `suburb`, `industrial`, `wilderness`), nivel de peligro y presupuestos de zombis/botín.
  - `WorldChunkStateLogic`: persistencia dispersa solo por deltas por chunk visitado/modificado (botín recogido, spawners limpiados con enfriamiento, obstáculos destruidos).
- `components/`: `GroundFogLayer3D` (malla ligera de 2 triángulos con shader FBM en coordenadas XZ del mundo, *depth fade* y seguimiento relativo a la elevación del ancla).
- `nodes/`:
  - `WorldAtmosphereService` (`export_state`/`import_state`, actualiza `WorldEnvironment`, `DirectionalLight3D` y `GroundFogLayer3D`).
  - `WorldChunkService` (`export_state`/`import_state`, orquesta `WorldChunkGridLogic`, `WorldRegionLogic` y `WorldChunkStateLogic`, emitiendo el ciclo de vida de chunks por `EventBus`).

## Eventos (`EventBus`)

- **Escucha**: `world_state_reset` (`WorldAtmosphereService`, `WorldChunkService`); `world_time_updated` (`WorldChunkService` para marcas temporales de repoblación).
- **Emite**: `world_time_updated(time_of_day_hours, phase_id, day_count)`, `weather_changed(weather_id, visibility_factor)`, `world_chunk_loaded(chunk_coord, world_origin, chunk_size_m, zone_id, danger_tier, chunk_seed, is_first_visit)`, `world_chunk_lod_changed(chunk_coord, lod_tier)`, `world_chunk_unloaded(chunk_coord)`.
