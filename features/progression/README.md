# features/progression/

Progresión por personaje: tirada inicial `3d6` con overdrive (`3..20`), árbol compartido radial de 174 nodos con clusters estilo *Path of Exile* y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia solo se otorga al matar `zombie_common` (`30`) y `zombie_tank` (`130`) y se asigna únicamente a `active_char_id`. Curva: `100 + 40 × (nivel − 1)`, tope nivel `25` (`+1` punto de árbol y `+2` de stats por nivel, incluido el `1`).
- **Sistema sin clases**: todos los personajes arrancan en nivel `1` sin nodos comprados (`0`), con `1` punto de habilidad para abrir cualquiera de las `6` puertas de origen del árbol compartido y moldear su estilo libremente sin bloqueos entre ramas.
- **Árbol compartido (174 nodos)**: definido en `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`). Todos los supervivientes ven el mismo grafo (`6` puertas de origen en el borde exterior + `168` nodos internos en asignación irreversible, `1` punto por nodo): `84` nodos Comunes de tránsito (`6` sectores con `2` hileras de `3` comunes + unión Notable, 2.º hexágono de `12`, `6` puentes de zona de `3` y hexágono central de `6`) y `90` nodos Especiales agrupados en **`18` clusters** (`12` especializaciones A/B + `6` clusters de zonas de utilidad). Al inicio (árbol vacío), las `6` puertas `START` están disponibles; tras adquirir una, la progresión continúa por adyacencia sin bloquear otros `START`.
  - **Estructura de cada cluster (`5` nodos)**: `1` entrada → `2` nodos laterales con bonos distintos rodeando un aro circular → `1` Notable en el borde opuesto → `1` Keystone grande con borde naranja en el exterior. Cada cluster lleva un color temático según el tipo de bono (`Daño`, `Defensa`, `Movilidad` o `Utilidad`).
  - **Nodos Comunes vs Especiales**: los caminos finos `COMMON` y convergencias comparten manejo general de armas y **puntos efectivos de atributo (`stat_pts_*`)** que compensan tiradas bajas o superan el techo de `20`; los clusters `SPECIAL` aíslan daño (`%`), cadencia, cargador, alcance, perdigones, daño headshot y perforación (`ranged_pierce_count`) por categoría de arma.
  - **Zonas de utilidad**: `Logística` (reemplaza Construcción con capacidad de carga, munición y recarga), `Médico` (potencia pura de curación sin aura), `Distancia`, `Melee`, `Movilidad` y `Resistencia` (con `zone_res_ka` bloqueado como único nodo pendiente final de cadena).
- **Atributos comunes**: `7` stats mejorables leídos desde `ProgressionConfigData` (`6` tirados en `3..20` con rareza alrededor de `10` con `mobility` unificada + `damage_reduction` iniciando en `0%`). Topes: `9` pts en `carry_capacity` (`+1` fila si efectivo `>= 13` y `+1` si `>= 18`, `+1` cada `3` pts, hasta `+2` árbol y `+3` equipo, máx `13`), `10` pts en el resto (`+5.5%` vida/stamina, `+6%` recup, `+2.5%` movilidad, `-3.5%` cooldown de esquive, `+4.5%` DR multiplicativo más puntos porcentuales del árbol hasta tope `70%`).
- **Stats efectivos**: combinan tirada base (`3..20`) + `stat_pts_*` del árbol centrados en `10` + puntos de stat + nodos especializados del árbol + bonos de equipamiento recibidos por evento.

## Capas

- `logic/`: `XpLevelLogic`, `StatUpgradeLogic` (incluye tirada `3..20` con rareza + mejoras), `SkillTreeGraphLogic`, `EffectiveStatsCalculator`, `ProgressionSerializer` (`to_dict`/`from_dict`), `CharacterProgressionLogic` (fachada).
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel`, `SkillTreeCanvas` (orquestador 360° con contador y controles integrados), `SkillTreeCamera`, `SkillTreePalette`, `SkillTreeIconMapper`, `SkillTreeRenderCache`, `SkillTreeRenderer`, `SkillNodeInspector` (flotante), `ProgressionAttributesView`.

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `xp_awarded`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
