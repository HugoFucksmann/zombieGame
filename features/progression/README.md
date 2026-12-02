# features/progression/

Progresión por personaje: tirada inicial `4d6`, árbol de habilidades por clase y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia por muertes o eventos solo se asigna a `active_char_id`.
- **Árbol de habilidades**: exclusivo de cada una de las 6 clases (`13` nodos en 3 ramas, tope nivel `15`, asignación irreversible).
- **Atributos comunes**: `8` stats mejorables (`+5%` por punto en los 7 stats base tirados con `4d6`; `+4%` multiplicativo en `damage_reduction`, iniciando en `0%` hasta un tope de `70%`).
- **Stats efectivos**: combinan tirada base + puntos de stat + nodos del árbol + bonos de equipamiento recibidos por evento.

## Capas

- `logic/`: `StatRollerLogic`, `CharacterProgressionLogic` (`to_dict`/`from_dict`), `ClassCatalog`.
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel` (incluye `SkillTreeCanvas` + inspector de nodos/planos y vista de atributos).

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `xp_awarded`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
