# features/world/

Ciclos de día/noche, clima dinámico de niebla nativa por altura, capa suave rasante y mundo abierto por chunks con terreno, obstáculos y cajas de botín deterministas.

## Capas

- `data/`:
  - `res://data/resources/world_atmosphere_config_data.gd` (`WorldAtmosphereConfigData`): duración del ciclo, pesos climáticos, niebla nativa por altura y parámetros de la capa rasante.
  - `res://data/resources/world_stream_config_data.gd` (`WorldStreamConfigData`): semilla del mundo, tamaño de chunk, radios NEAR/FAR, histéresis de bordes, presupuestos por paso, zonas de peligro y tiempos de repoblación.
- `logic/`:
  - `WorldCycleLogic`: simulación pura en `RefCounted` de hora, fase del día, transiciones de niebla, factor de visibilidad y serialización.
  - `WorldChunkGridLogic`: conversión 3D <-> chunk `Vector2i`, semilla determinista por chunk, ancla con histéresis espacial y colas acotadas de carga, LOD y descarga.
  - `WorldRegionLogic`: clasificación determinista de zona/bioma (`camp_perimeter`, `suburb`, `industrial`, `wilderness`), nivel de peligro y presupuestos de mutados/botín.
  - `WorldChunkStateLogic`: persistencia dispersa solo por deltas por chunk visitado/modificado (botín recogido, spawners limpiados con enfriamiento, obstáculos destruidos y encuentros de supervivientes resueltos).
  - `WorldChunkLayoutLogic`: generador puro y determinista de obstáculos, puntos de botín y encuentros de supervivientes por chunk según zona/peligro, respetando el radio seguro del campamento, la exclusión opcional de spawn inicial y exponiendo `sample_ground_y` como punto único para relieve futuro.
  - `WorldChunkLayoutLogic.roll_loot_bundle`: contenido determinista de cada caja (munición/medicina, rarezas por nivel de peligro, chatarra `mat_scrap` con 72 % y aleación `mat_alloy` con `12 % + 10 % por nivel` hasta 50 %, necesaria para muro alto y trampa de fuego).
  - `WorldLootSearchLogic`: máquina de estados pura de apertura por retención (cancelación al soltar/salir de rango y reapertura instantánea del contenedor si quedan ítems sobrantes).
  - `WorldSurvivorEncounterLogic`: generador determinista y máquina de estados pura de rescate por retención (`[E]`) para supervivientes varados, respetando el cupo comunitario antes de completar.
- `components/`:
  - `GroundFogLayer3D`: malla ligera de 2 triángulos con shader FBM en coordenadas XZ del mundo, *depth fade* y seguimiento relativo a la elevación del ancla.
  - `WorldLootCrate3D`: caja 3D interactuable con `[E]` mantenido en su primera apertura, barra de progreso 3D, señalización de vacío/sobrante y apertura como contenedor en `InventoryOverlayPanel` (`loot_open_requested`), persistiendo sobrantes (`loot_remainder_changed` / `loot_emptied`).
  - `WorldSurvivorEncounter3D`: nodo 3D de superviviente varado con baliza ámbar y rescate con `[E]` mantenido (arbitrado junto a cajas cercanas), que emite `rescue_completed`.
- `nodes/`:
  - `WorldAtmosphereService` (`export_state`/`import_state`, actualiza `WorldEnvironment`, `DirectionalLight3D` y `GroundFogLayer3D`).
  - `WorldChunkService` (`export_state`/`import_state`, orquesta `WorldChunkGridLogic`, `WorldRegionLogic` y `WorldChunkStateLogic`, emitiendo el ciclo de vida de chunks por `EventBus`).
  - `WorldChunkTerrainService`: construye/destruye el suelo, obstáculos (`GROUP_HIGH_OBSTACLE` / `GROUP_CLIMBABLE_OBSTACLE`), cajas `WorldLootCrate3D` y encuentros `WorldSurvivorEncounter3D` al cargarse/descargarse chunks (con despeje inicial opcional alrededor del punto de aparición), arbitra el foco `[E]`, persiste deltas en `WorldChunkService` y emite `survivor_rescue_requested` hacia la escena raíz.

## Eventos (`EventBus`)

- **Escucha**: `world_state_reset` (`WorldAtmosphereService`, `WorldChunkService`, `WorldChunkTerrainService`); `base_zone_changed` (`WorldChunkService`, `WorldChunkTerrainService`); `world_time_updated` (`WorldChunkService`); `world_chunk_loaded`, `world_chunk_unloaded` (`WorldChunkTerrainService`).
- **Emite**: `world_time_updated(time_of_day_hours, phase_id, day_count)`, `weather_changed(weather_id, visibility_factor)`, `world_region_changed(zone_id, danger_tier)`, `world_chunk_loaded(chunk_coord, world_origin, chunk_size_m, zone_id, danger_tier, chunk_seed, is_first_visit)`, `world_chunk_lod_changed(chunk_coord, lod_tier)`, `world_chunk_unloaded(chunk_coord)`.
