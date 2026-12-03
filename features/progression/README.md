# features/progression/

Progresión por personaje: tirada inicial `4d6`, árbol de habilidades por clase y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia solo se otorga al matar `zombie_common` (`30`) y `zombie_tank` (`130`) y se asigna únicamente a `active_char_id`. Curva: `100 + 40 × (nivel − 1)`, tope nivel `25` (`+1` punto de árbol y `+2` de stats por nivel, incluido el `1`).
- **Árbol de habilidades**: provisional por clase hasta Paso 2 (asignación irreversible).
- **Atributos comunes**: `7` stats mejorables leídos desde `ProgressionConfigData` (`6` tirados con `4d6` con `mobility` unificada + `damage_reduction` iniciando en `0%`). Topes: `9` pts en `carry_capacity` (`+1` fila cada `3` pts y `+1` si tirada `>= 14`), `10` pts en el resto (`+5%` vida/stamina/recup, `+2%` movilidad, `-3%` cooldown de esquive, `+4%` DR multiplicativo hasta tope `70%`).
- **Stats efectivos**: combinan tirada base + puntos de stat + nodos del árbol + bonos de equipamiento recibidos por evento (`base × (1 + stats + árbol)`).

## Capas

- `logic/`: `StatRollerLogic`, `CharacterProgressionLogic` (`to_dict`/`from_dict`), `ClassCatalog`.
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel`, `SkillTreeCanvas`, `ProgressionAttributesView`.

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `xp_awarded`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
