# features/save/

Guardado y carga desacoplados en JSON versionado (`user://saves/`).

## Arquitectura y flujo

- `SaveService` no importa otros módulos de `features/`; la escena raíz registra cada sección mediante `register_section(section_id, exporter, importer, priority)`.
- Orden actual de carga en `game_sandbox`: `progression (10)` -> `community (20)` -> `player (30)` -> `zombies (40)`.
- Flujo de carga: valida/migra el sobre (`SaveEnvelopeLogic`) -> emite `EventBus.world_state_reset` -> ejecuta `importer` por prioridad -> emite `EventBus.load_game_completed`.

## Capas

- `logic/`: `SaveEnvelopeLogic` (`schema_version = 2`, validación y migración `v1 -> v2` con reescalado de XP, reembolso de puntos, fusión `walk_speed`/`sprint_speed` -> `mobility` y preservación de filas de inventario), `SaveRepositoryLogic` (escritura atómica `.tmp` -> `.json` con respaldo `.bak` y listado/borrado de ranuras).
- `nodes/`: `SaveService` (registro de secciones y contador de tiempo de juego).

## Eventos (`EventBus`)

- **Escucha**: `save_game_requested`, `load_game_requested`.
- **Emite**: `world_state_reset`, `save_game_completed`, `load_game_completed`, `system_notification`.
