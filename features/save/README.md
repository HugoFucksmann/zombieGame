# features/save/

Guardado y carga desacoplados en JSON versionado (`user://saves/`).

## Arquitectura y flujo

- `SaveService` no importa otros módulos de `features/`; la escena raíz registra cada sección mediante `register_section(section_id, exporter, importer, priority)`.
- Orden actual de carga en `game_sandbox`: `progression (10)` -> `community (20)` -> `player (30)` -> `zombies (40)` -> `world (50)`.
- Flujo de carga: valida el sobre (`SaveEnvelopeLogic`, solo `schema_version == 2`) -> emite `EventBus.world_state_reset` -> ejecuta `importer` por prioridad -> emite `EventBus.load_game_completed` (rechaza versiones incompatibles sin modificar el archivo).

## Capas

- `logic/`: `SaveEnvelopeLogic` (`schema_version = 2`, validación estricta sin compatibilidad v1), `SaveRepositoryLogic` (escritura atómica `.tmp` -> `.json` con respaldo `.bak`, inspección de solo lectura `inspect_slot` y listado/borrado de ranuras).
- `nodes/`: `SaveService` (registro de secciones, inspección de ranuras y contador de tiempo de juego).

## Eventos (`EventBus`)

- **Escucha**: ninguna (la escena raíz invoca `save_game()` / `load_game()` directamente).
- **Emite**: `world_state_reset`, `save_game_completed`, `load_game_completed`, `system_notification`.
