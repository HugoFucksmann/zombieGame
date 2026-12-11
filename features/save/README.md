# features/save/

Guardado y carga desacoplados en JSON versionado (`user://saves/`).

## Arquitectura y flujo

- `SaveService` no importa otros módulos de `features/`; la escena raíz registra cada sección mediante `register_section(section_id, exporter, importer, priority)` y opcionalmente `can_autosave_provider`.
- Orden actual de carga en `game_sandbox`: `progression (10)` -> `community (20)` -> `player (30)` -> `mutants (40)` -> `base (45)` -> `world (50)` -> `world_chunks (55)`.
- Flujo de carga: valida el sobre (`SaveEnvelopeLogic`, solo `schema_version == 4`) -> emite `EventBus.world_state_reset` -> ejecuta `importer` por prioridad -> emite `EventBus.load_game_completed` (rechaza versiones incompatibles sin modificar el archivo).
- Ranuras estándar (`SaveAutosaveLogic`): `autosave`, `quicksave` (`F5`/`F9`) y 3 ranuras manuales (`slot_1`..`slot_3`). El autoguardado corre cada `180 s` de juego activo y al cambiar de día (con cooldown mínimo y validación de `can_autosave_provider`). Si falla, se reintenta tras el cooldown mínimo (`15 s`), no en cada frame.

## Capas

- `logic/`: `SaveEnvelopeLogic` (`schema_version = 4`, validación estricta sin compatibilidad con versiones anteriores), `SaveRepositoryLogic` (escritura atómica `.tmp` -> `.json` con respaldo `.bak`, inspección enriquecida `inspect_slot`/`inspect_slots`, recuperación desde `.bak` en `list_slots`, `get_latest_slot` y `delete_slot`), `SaveAutosaveLogic` (temporizador, cambio de día, etiquetas estándar).
- `nodes/`: `SaveService` (registro de secciones, autoguardado, inspección/borrado de ranuras y contador de tiempo de juego).

## Eventos (`EventBus`)

- **Escucha**: `world_time_updated`, `world_state_reset` (`SaveService` para autoguardado por cambio de día y reinicio de sesión).
- **Emite**: `world_state_reset`, `save_game_completed`, `load_game_completed`, `system_notification`.
