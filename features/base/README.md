# features/base/

Construcción modular de base sobre grilla 3D de `2.0 m` (celdas y bordes/aristas), piezas defensivas e interactivas, trampas de desgaste, autoridad única de comandos y persistencia por partida.

## Capas

- `data/`:
  - `res://data/resources/material_item_data.gd` (`MaterialItemData`) + `res://data/items/mat_scrap.tres` y `mat_alloy.tres`: recursos apilables (`1x1`, máx. `50`), almacenados en mochila o alijo de base.
  - `res://data/resources/base_config_data.gd` (`BaseConfigData`) + `res://data/base/base_config.tres`: grilla de `2.0 m`, nivel único en suelo (`max_level = 0`, altura `2.0 m`), construcción libre sin radio fijo (`enforce_build_radius = false`, `build_radius_m = 26.0` usado como piso de sincronización de navegación), tope técnico `350` piezas y proporciones de reparación/demolición/escombros (`0.35` / `0.0` / `0.0`, sin devolución al romper o demoler).
  - `res://data/resources/base_piece_data.gd` (`BasePieceData`) + `res://data/base/*.tres`: catálogo con **9** piezas de ranura `CELL` o `EDGE` (`base_half_wall`, `base_wall`, `base_door`, `base_fence`, `base_spikes`, `base_pit`, `base_high_wall`, `base_fire_trap`, `base_stash_chest`), alturas calibradas (`0.95 m` Medio muro, `2.0 m` Muro/Reja/Puerta, `4.0 m` Muro alto con andamio trasero a `2.75 m`), banderas de visión/tiro y propiedades para piezas únicas, indestructibles, requeridas desde inventario y recogibles al demoler.
- `logic/`:
  - `BasePlacementRulesLogic`: conversión mundo ↔ celda/arista canónica (`normalize_edge`, `edge_to_world`, `snap_aim_point_to_edge` con modo libre `AUTO` o bloqueado `lock_rotation` para `[R]`), rotaciones en pasos de `90°`, chequeo de planos y solapamiento diferenciado entre celda, borde y plataforma elevada de andamio.
  - `BaseGridLogic`: grilla pura de nivel único en `RefCounted` con ocupación separada (`occupied_cells` y `occupied_edges`), autoridad de validación (`validate_command`), límite por pieza (`max_placed_count`), inmunidad al daño (`indestructible`), demolición y limpieza de escombros sin devolución de materiales (`debris`), conteo de caídas de fosos (`pit_falls`), ocupación de andamios (`scaffold_occupants`), ancla y radio dinámico de navegación (`compute_nav_sync_bounds` / `compute_nav_sync_radius`), exportación de aristas/celdas relativas (`export_nav_edges` / `export_nav_cells`), puesto inicial (`8` piezas opcional) y serialización `to_dict`/`from_dict`.
  - `BaseRepairChannelLogic`: máquina pura de canales de reparación interrumpibles (temporizadores, validación de movimiento/distancia y cancelación headless).
  - `BaseBuildHudLogic`: serialización pura del snapshot hacia `BaseBuildHud` (incluyendo estado `manual_rot_locked`, progreso de `demolish_hold`, estado de ítems en mochila y `pickup_on_demolish`) y cálculo de firma liviana para evitar emisiones redundantes.
- `components/`:
  - `BaseStructure3D`: nodo 3D por estructura (`WallBody`, `HalfWallBody` escalable `0.95 m`, `HighWallBody` `4.0 m` + plataforma trasera `ScaffoldBody` a `2.75 m`, `FenceBody` en `EntityTags.LAYER_BALLISTIC_TRANSPARENT`, `FireTrapPickArea` en `EntityTags.LAYER_BALLISTIC_TRANSPARENT` para puntería sin bloquear balas ni paso, puerta abatible `[E]`, foso con estado agotado tras 8 caídas, pinchos y brasero de fuego AoE en `GROUP_HAZARD_TRAP`; para `is_chest`, la geometría física viva es `BaseStashChest3D`).
  - `BaseStructureMeshFactory`: fábrica estática de geometría procedural y caché compartida de `BoxMesh`, `CylinderMesh` y `StandardMaterial3D` para todas las piezas.
  - `BaseScaffoldCoordinator`: gestión en escena de andamios (ascenso/descenso `[E]` instantáneo, ocupación viva, eyección al demoler y daño por derrumbe).
  - `BaseHazardRunner`: ejecución por tick de trampas (`step_traps`), fosos (`step_pits`) y recursos/nodos 3D compartidos de escombros.
  - `BaseGhostPreview3D`: silueta minimalista verde/roja sin texto 3D, alineada a celdas o bordes con barra de perímetro, indicador frontal `-Z` (`wedge`), silueta de cofre para `base_stash_chest`, marco/hoja para puerta y referencia trasera de andamio para muro alto.
  - `BaseBuildController`: modo construcción interactivo (`[B]`, `1-9`, `[R]` fija rotación / `[Shift+R]` vuelve a `AUTO`, `Click izq.`, `[X]` repara o mantener `1.0 s` para demoler/recoger / `[Shift+X]` fuerza demolición de `1.0 s` en piezas dañadas) con raycast sobre capas `1 | 16` (`collide_with_areas = true`), inspección de superficie/soporte 5-puntos y volumen libre 3D (`inspect_placement_area`) para desplegables (`base_stash_chest`), validación dual, planos desbloqueados (`set_unlocked_blueprints`), ítems requeridos desde mochila y hooks desacoplados para colocar/recoger desplegables.
- `ui/`:
  - `BaseBuildHud`: barra táctica inferior compacta con las `9` piezas `[1-9]` con costo/estado en mochila, contadores de recursos, dirección `N/O/S/E · AUTO/FIJO`, progreso de reparación/demolición/recogida, caídas en foso y aviso contextual.
- `nodes/`:
  - `BaseService`: fachada coordinadora de escena con autoridad única (`execute_command`), `export_state`/`import_state`, sincronización de navegación centrada dinámicamente en la base portátil, interacción `[E]` guiada por puntería/mirada (`resolve_interact_target` / `has_active_interact_target`, compatible con la proximidad del alijo desde escena) y delegación hacia los submódulos de reparación canalizada, andamios y peligros/escombros.

## Eventos (`EventBus`)

- **Escucha**: `damage_requested`, `supply_consume_resolved`, `world_state_reset` (`BaseService`); `supply_counts_changed`, `character_loadout_updated`, `world_state_reset` (`BaseBuildController`); sincronización de `unlocked_blueprints` vía `character_effective_stats_updated` y `character_switched` desde `scenes/game_sandbox.gd`.
- **Emite**: `supply_consume_requested`, `loot_pickup_requested`, `base_structure_placed`, `base_structure_damaged`, `base_structure_destroyed`, `base_nav_edges_synced`, `base_nav_cells_synced`, `entity_died` (`BaseService`); `pit_trap_triggered`, `damage_requested`, `entity_slow_requested` (`BaseHazardRunner` / `BaseStructure3D` / `BaseScaffoldCoordinator`).

