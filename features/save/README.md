# features/save/

Sistema desacoplado de guardado y carga en formato JSON versionado (`user://saves/`).

## Arquitectura y aislamiento

- `SaveService` no importa ningún módulo externo (`combat/`, `community/`, `progression/`, `zombies/`).
- La escena raíz registra secciones mediante `register_section(section_id, exporter, importer, priority)`.
- Al cargar una partida:
  1. Valida y migra el sobre (`SaveEnvelopeLogic`).
  2. Emite `EventBus.world_state_reset` para limpiar cachés en vuelo.
  3. Invoca los `importer` en orden creciente de prioridad (`progression` -> `community` -> `player` -> `zombies`).
  4. Emite `EventBus.load_game_completed`.

## Capas

- `logic/`: `SaveEnvelopeLogic` (sobre `schema_version = 1`, validación y migración), `SaveRepositoryLogic` (escritura atómica `.tmp` -> `.json` con respaldo `.bak` y listado de ranuras).
- `nodes/`: `SaveService` (registro de secciones, escucha `EventBus.save_game_requested` / `load_game_requested`, emite `save_game_completed` / `load_game_completed`).
