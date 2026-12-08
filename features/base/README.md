# features/base/

Construcción modular de base sobre grilla 3D de `2.0 m` (celdas y bordes/aristas), piezas defensivas e interactivas, trampas de desgaste, autoridad única de comandos y persistencia por partida.

## Capas

- `data/`:
  - `res://data/resources/material_item_data.gd` (`MaterialItemData`) + `res://data/items/mat_scrap.tres` y `mat_alloy.tres`: recursos apilables (`1x1`, máx. `50`), almacenados en mochila o alijo de base.
  - `res://data/resources/base_config_data.gd` (`BaseConfigData`) + `res://data/base/base_config.tres`: grilla de `2.0 m`, altura de nivel `2.0 m` (`0..2`), radio `26.0 m`, tope técnico `350` piezas y proporciones de reparación/demolición/escombros (`0.35` / `0.50` / `0.25`).
  - `res://data/resources/base_piece_data.gd` (`BasePieceData`) + `res://data/base/*.tres`: catálogo con **8** piezas de ranura `CELL` o `EDGE` (`base_half_wall`, `base_wall`, `base_door`, `base_fence`, `base_spikes`, `base_pit`, `base_high_wall`, `base_fire_trap`), alturas calibradas (`0.95 m` Medio muro, `2.0 m` Muro/Reja/Puerta, `4.0 m` Muro alto con andamio) y banderas de visión/tiro.
- `logic/`:
  - `BasePlacementRulesLogic`: conversión mundo ↔ celda/arista canónica (`normalize_edge`, `edge_to_world`, `snap_aim_point_to_edge`), rotaciones en pasos de `90°`, chequeo de planos y solapamiento diferenciado entre celda y borde.
  - `BaseGridLogic`: grilla pura multinivel en `RefCounted` con ocupación separada (`occupied_cells` y `occupied_edges`), autoridad de validación (`validate_command`), escombros reciclables (`debris`), conteo de caídas de fosos (`pit_falls`), ocupación de andamios (`scaffold_occupants`), exportación de aristas/celdas (`export_nav_edges` / `export_nav_cells`), puesto inicial (`8` piezas) y serialización `to_dict`/`from_dict`.
- `components/`:
  - `BaseStructure3D`: nodo 3D por estructura (`WallBody`, `HalfWallBody` escalable `0.95 m`, `HighWallBody` `4.0 m` + plataforma trasera `ScaffoldBody` a `2.75 m`, `FenceBody` en `EntityTags.LAYER_BALLISTIC_TRANSPARENT`, puerta abatible `[E]`, foso con estado agotado tras 8 caídas, pinchos y brasero de fuego AoE en `GROUP_HAZARD_TRAP`).
  - `BaseGhostPreview3D`: silueta translúcida verde/roja alineada a celdas o bordes.
  - `BaseBuildController`: modo construcción interactivo (`[B]`, `1-8`, `[R]`, `Click izq.`, `[X]` / `Shift+X`) con raycast sobre capas `1 | 16`, validación dual, reparación canalizada y reciclaje de escombros.
- `ui/`:
  - `BaseBuildHud`: barra táctica inferior con las `8` piezas `[1-8]`, contadores de chatarra y aleación, progreso de canalización, caídas en foso y aviso contextual de reparación/escombros/demolición.
- `nodes/`:
  - `BaseService`: coordinador de escena con autoridad única (`execute_command`), `export_state`/`import_state`, reparación canalizada interrumpible (`start_repair_channel`), ascenso/descenso en andamios `[E]` (máx. 2, 50% de vida sin mitigar al derrumbarse), simulación de fosos (`_step_pits`), trampas (`step_traps`) y escombros.

## Eventos (`EventBus`)

- **Escucha**: `damage_requested`, `supply_consume_resolved`, `world_state_reset` (`BaseService`); `supply_counts_changed`, `character_loadout_updated`, `world_state_reset` (`BaseBuildController`).
- **Emite**: `supply_consume_requested`, `loot_pickup_requested`, `base_structure_placed`, `base_structure_damaged`, `base_structure_destroyed`, `base_nav_edges_synced`, `base_nav_cells_synced`, `pit_trap_triggered`, `entity_died` (`BaseService`); `damage_requested`, `entity_slow_requested` (`BaseStructure3D`).
