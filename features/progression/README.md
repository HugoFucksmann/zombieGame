# features/progression/

Progresión por personaje: tirada inicial configurable desde `ProgressionConfigData` (`2d4+5` + overdrive, `7..15`), árbol compartido radial de 318 nodos (**Centro → Afuera en 3 anillos**) con clusters estilo *Path of Exile* y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia solo se otorga al matar mutados (`mutant_common`: `30`, `mutant_crawler`: `35`, `mutant_long`: `50`, `mutant_tank`: `130`, leídos desde `MutantArchetypeData.xp_reward` vía `GameDataCatalog` con respaldo en `ProgressionConfigData`) y se asigna únicamente a `active_char_id`, emitiendo `EventBus.system_notification` al subir de nivel. Curva cuadrática: `220 + 130×d + 30×d²` (`d = nivel − 1`), tope nivel `30` (`+1` punto de árbol y `+2` de stats por nivel, incluido el `1`, total `30` puntos de árbol y `60` de stats).
- **Sistema sin clases (Centro → Afuera)**: todos los personajes arrancan en nivel `1` sin nodos comprados (`0`), con `1` punto de habilidad para abrir cualquiera de las `6` puertas `START` del anillo central (`r = 185 px`, desconectadas entre sí) y avanzar hacia afuera sin bloqueos entre ramas.
- **Árbol compartido (318 nodos en 3 anillos)**: definido en `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`). Todos los supervivientes comparten el mismo grafo (`6` puertas de origen en el centro + `312` nodos en asignación irreversible, `1` punto por nodo): `228` nodos Comunes (`6` `START` + anillo medio `outer_hex2` de `12` en `r = 525 px` + anillo exterior `outer_hex3` de `18` en `r = 1072 px` + tramos interiores, anillos de 4 y 6 nodos, puentes internos `*_bridge` y puertas laterales de zona) y `90` nodos Especiales en **`18` clusters** (`12` clusters finales exteriores A/B de armas + `6` clusters de zonas compartidas en el anillo medio). Con `30` puntos de árbol, cualquier build puede completar `1` Keystone de arma (`16` pts) + `1` Keystone de zona compartida (hasta `27` pts combinados) dejando `3–9` puntos flexibles.
  - **Estructura de cada cluster (`5` nodos)**: `1` entrada → `2` nodos laterales con bonos distintos rodeando un aro circular → `1` Notable en el borde opuesto → `1` Keystone grande con borde naranja en el exterior. Cada cluster lleva un color temático según el tipo de bono (`Daño`, `Defensa`, `Movilidad` o `Utilidad`).
  - **Nodos Comunes vs Especiales**: los caminos finos `COMMON`, puentes `*_bridge` y anillos `outer_hex2`/`outer_hex3` comparten manejo general de armas, defensa, movilidad y **puntos efectivos de atributo (`stat_pts_*`)** que compensan tiradas bajas; los clusters `SPECIAL` aíslan daño (`%`), cadencia, cargador, alcance, perdigones, daño headshot y perforación (`ranged_pierce_count`) por categoría de arma.
  - **Zonas compartidas en anillo medio**: `Logística` (capacidad de carga, munición y recarga), `Melee` (daño, velocidad, desmembramiento y eficiencia de stamina), `Resistencia` (vida y reducción de daño), `Movilidad`, `Médico` (potencia pura de curación sin aura) y `Distancia`, todas accesibles tanto desde `outer_hex2` como desde los laterales exteriores de los brazos (`ad1b`/`bd1b`), 100% desbloqueadas y sin nodos pendientes.
- **Atributos comunes**: `7` stats mejorables leídos desde `ProgressionConfigData` (`6` tirados en `7..15` alrededor de `10` con `mobility` unificada + `damage_reduction` iniciando en `0%`). Topes: `9` pts en `carry_capacity` (`+1` fila si efectivo `>= 13` y `+1` si `>= 17`, `+1` cada `3` pts, hasta `+2` árbol y `+3` equipo, máx `13`), `10` pts en el resto (`+5.5%` vida/stamina, `+6%` recup, `+2.5%` movilidad, `-3.5%` cooldown de esquive, `+4.5%` DR multiplicativo combinado multiplicativamente con equipo y nodos del árbol hasta tope `70%`).
- **Stats efectivos**: combinan tirada base (`7..15`, peso moderado frente al nivel máximo) + `stat_pts_*` del árbol centrados en `10` + puntos de stat + nodos especializados del árbol (incluyendo clamp de recarga `0.50..2.25`) + bonos de equipamiento recibidos por evento.

## Capas

- `logic/`: `XpLevelLogic`, `StatUpgradeLogic` (delega tirada configurable a `StatDefinitionData` + mejoras), `SkillTreeGraphLogic`, `EffectiveStatsCalculator`, `ProgressionSerializer` (`to_dict`/`from_dict`), `CharacterProgressionLogic` (fachada).
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel`, `SkillTreeCanvas` (orquestador 360° con contador y controles integrados), `SkillTreeCamera`, `SkillTreePalette`, `SkillTreeIconMapper`, `SkillTreeVectorIcons` (íconos vectoriales de nodos), `SkillTreeSubRingDetector`, `SkillTreeRenderCache`, `SkillTreeRenderer`, `SkillNodeInspector` (flotante), `ProgressionAttributesView`.

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
