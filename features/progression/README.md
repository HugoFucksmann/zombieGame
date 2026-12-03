# features/progression/

Progresión por personaje: tirada inicial `4d6`, árbol compartido radial de 102 nodos estilo *Path of Exile* y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia solo se otorga al matar `zombie_common` (`30`) y `zombie_tank` (`130`) y se asigna únicamente a `active_char_id`. Curva: `100 + 40 × (nivel − 1)`, tope nivel `25` (`+1` punto de árbol y `+2` de stats por nivel, incluido el `1`).
- **Árbol compartido (138 nodos)**: definido en `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`). Todos los supervivientes ven el mismo grafo (`6` inicios gratuitos por clase en el borde exterior + `132` nodos comprables en asignación irreversible, `1` punto por nodo con al menos un vecino comprado): `6` sectores de clase (`14` nodos c/u: inicio + `2` hileras de `3` comunes hacia el 2.º hexágono + `1` nodo unión Notable + `2` especializaciones de `3` nodos hasta Keystone), 2.º hexágono (`12` nodos comunes), `6` zonas de utilidad (`6` nodos c/u: puente común de `3` pasos + ramal lateral opcional de `3` nodos con Keystone) y 1.º hexágono central (`6` nodos comunes).
  - **Nodos Comunes vs Especiales**: los nodos de tránsito y conexión entre ramas (`COMMON`) dan bonos generales válidos para cualquier superviviente; los nodos exclusivos de categoría de arma y las especializaciones finales (`SPECIAL`) no bloquean el paso.
  - **Nodos pendientes**: si dan paso a otros nodos (`zone_med_2`, `zone_mec_1..3`, `zone_mec_a1/a2`) se pueden comprar con aviso; si cierran cadena (`zone_mec_ka`, `zone_res_ka`) permanecen visibles pero bloqueados (`pending_blocks_purchase = true`).
- **Atributos comunes**: `7` stats mejorables leídos desde `ProgressionConfigData` (`6` tirados con `4d6` alrededor de `10` con `mobility` unificada + `damage_reduction` iniciando en `0%`). Topes: `9` pts en `carry_capacity` (`+1` fila si tirada `>= 14`, `+1` cada `3` pts, hasta `+2` árbol y `+3` equipo, máx `13`), `10` pts en el resto (`+5%` vida/stamina/recup, `+2%` movilidad, `-3%` cooldown de esquive, `+4%` DR multiplicativo más puntos porcentuales del árbol hasta tope `70%`).
- **Stats efectivos**: combinan tirada base centrada en `10` + puntos de stat + nodos del árbol + bonos de equipamiento recibidos por evento (`base × (1 + stats + árbol)`).

## Capas

- `logic/`: `StatRollerLogic`, `CharacterProgressionLogic` (`to_dict`/`from_dict`), `ClassCatalog`.
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel`, `SkillTreeCanvas` (pan/zoom radial), `ProgressionAttributesView`.

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `xp_awarded`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
