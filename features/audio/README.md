# features/audio/

Capa de audio desacoplada sobre los buses de `GameSettings` (`Master`, `SFX`, `Ambient`, `Music`, `UI` en `res://default_bus_layout.tres`).

## Capas

- `logic/`:
  - `AudioCueLogic`: mapeo puro de eventos de combate, locomoción, supervivencia, base y UI a especificaciones de cue (`cue_id`, `bus`, espacialidad 2D/3D y enfriamiento anti-spam determinista en `ms`).
  - `AudioMixLogic`: cálculo puro y suavizado de mezcla dinámica (`music_menu`, `music_camp`, `music_explore_day`, `music_explore_night`, `music_combat`) y capas ambientales (`wind`, `night`, `horde_drone`) según hora, clima, zona de base, pausa e intensidad de horda.
- `nodes/`:
  - `AudioService`: nodo coordinador en escena (`PROCESS_MODE_ALWAYS`) con pools acotados 2D/3D por bus y catálogo opcional de `AudioStream` (`register_stream`). Opera de forma segura incluso mientras no haya archivos `.wav`/`.ogg` asignados en `stream_catalog`.

## Eventos (`EventBus`)

- **Escucha**: `shot_fired`, `melee_attack_performed`, `hit_confirmed`, `melee_outcome_confirmed`, `noise_emitted`, `dodge_performed`, `entity_died`, `character_healed`, `character_switched`, `skill_unlocked`, `stat_upgraded`, `pit_trap_triggered`, `base_structure_damaged`, `base_structure_destroyed`, `base_zone_changed`, `horde_proximity_updated`, `world_time_updated`, `weather_changed`, `save_game_completed`, `load_game_completed`, `system_notification`, `world_state_reset` (`bind_player` solo aporta la posición del jugador para la música de base; apertura/cierre de menús vía `notify_menu_opened` / `notify_menu_closed` desde `scenes/`).
- **Emite**: ninguno.
