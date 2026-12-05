# features/progression/

Progresión por personaje: tirada inicial `3d6` con overdrive (`3..20`), árbol compartido radial de 366 nodos (**Centro → Afuera**) con clusters estilo *Path of Exile* y mejora de atributos comunes.

## Reglas

- **XP exclusiva del activo**: la experiencia solo se otorga al matar `zombie_common` (`30`) y `zombie_tank` (`130`) y se asigna únicamente a `active_char_id`. Curva: `100 + 40 × (nivel − 1)`, tope nivel `35` (`+1` punto de árbol y `+2` de stats por nivel, incluido el `1`, total `35` puntos de árbol).
- **Sistema sin clases (Centro → Afuera)**: todos los personajes arrancan en nivel `1` sin nodos comprados (`0`), con `1` punto de habilidad para abrir cualquiera de las `6` puertas `START` del anillo central (`r = 185 px`, desconectadas entre sí) y avanzar hacia afuera sin bloqueos entre ramas.
- **Árbol compartido (366 nodos)**: definido en `res://data/progression/shared_skill_tree.tres` (`SkillTreeData`). Todos los supervivientes comparten el mismo grafo (`6` puertas de origen en el centro + `360` nodos en asignación irreversible, `1` punto por nodo): `276` nodos Comunes (`6` `START` + anillo medio hexagonal de `12` en `r = 760 px` + tramos interiores/brazos curvos de los `6` sectores + `12` puentes laterales de zona) y `90` nodos Especiales en **`18` clusters** (`12` clusters finales exteriores A/B de armas + `6` clusters de zonas compartidas en el anillo medio). Alcanzar 1 final de arma cuesta `20` puntos y llegar a ambos finales de la misma arma cuesta `36 > 35` puntos (el presupuesto impide acumular 2 keystones finales sin bloqueos artificiales).
  - **Estructura de cada cluster (`5` nodos)**: `1` entrada → `2` nodos laterales con bonos distintos rodeando un aro circular → `1` Notable en el borde opuesto → `1` Keystone grande con borde naranja en el exterior. Cada cluster lleva un color temático según el tipo de bono (`Daño`, `Defensa`, `Movilidad` o `Utilidad`).
  - **Nodos Comunes vs Especiales**: los caminos finos `COMMON` y convergencias comparten manejo general de armas y **puntos efectivos de atributo (`stat_pts_*`)** que compensan tiradas bajas o superan el techo de `20`; los clusters `SPECIAL` aíslan daño (`%`), cadencia, cargador, alcance, perdigones, daño headshot y perforación (`ranged_pierce_count`) por categoría de arma.
  - **Zonas compartidas en anillo medio**: `Logística` (capacidad de carga, munición y recarga), `Melee` (daño, velocidad, desmembramiento y eficiencia de stamina), `Resistencia` (vida y reducción de daño), `Movilidad`, `Médico` (potencia pura de curación sin aura) y `Distancia`, todas desbloqueadas al 100% y sin nodos pendientes.
- **Atributos comunes**: `7` stats mejorables leídos desde `ProgressionConfigData` (`6` tirados en `3..20` con rareza alrededor de `10` con `mobility` unificada + `damage_reduction` iniciando en `0%`). Topes: `9` pts en `carry_capacity` (`+1` fila si efectivo `>= 13` y `+1` si `>= 18`, `+1` cada `3` pts, hasta `+2` árbol y `+3` equipo, máx `13`), `10` pts en el resto (`+5.5%` vida/stamina, `+6%` recup, `+2.5%` movilidad, `-3.5%` cooldown de esquive, `+4.5%` DR multiplicativo más puntos porcentuales del árbol hasta tope `70%`).
- **Stats efectivos**: combinan tirada base (`3..20`) + `stat_pts_*` del árbol centrados en `10` + puntos de stat + nodos especializados del árbol + bonos de equipamiento recibidos por evento.

## Capas

- `logic/`: `XpLevelLogic`, `StatUpgradeLogic` (incluye tirada `3..20` con rareza + mejoras), `SkillTreeGraphLogic`, `EffectiveStatsCalculator`, `ProgressionSerializer` (`to_dict`/`from_dict`), `CharacterProgressionLogic` (fachada).
- `nodes/`: `ProgressionService` (`export_state`/`import_state`).
- `ui/`: `ProgressionPanel`, `SkillTreeCanvas` (orquestador 360° con contador y controles integrados), `SkillTreeCamera`, `SkillTreePalette`, `SkillTreeIconMapper`, `SkillTreeRenderCache`, `SkillTreeRenderer`, `SkillNodeInspector` (flotante), `ProgressionAttributesView`.

## Eventos (`EventBus`)

- **Escucha**: `character_switched`, `character_died_permanently`, `character_loadout_updated`, `entity_died`, `xp_awarded`, `world_state_reset`.
- **Emite**: `skill_unlocked`, `stat_upgraded`, `character_progressed`, `character_effective_stats_updated`.
