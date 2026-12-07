# features/base/

Construcción modular de base sobre grilla 3D multinivel, piezas defensivas/interactivas, trampas de desgaste, combate contra estructuras y persistencia por partida.

## Capas

- `data/`:
  - `res://data/resources/material_item_data.gd` (`MaterialItemData`) + `res://data/items/mat_scrap.tres`: recurso apilable `mat_scrap` (`1x1`, máx. `50`), recolectable en cajas del mundo y almacenado en mochila o alijo de base.
  - `res://data/resources/base_config_data.gd` (`BaseConfigData`) + `res://data/base/base_config.tres`: grilla de `2.5 m`, altura de nivel `2.0 m` (`0..2`), radio de construcción `26.0 m` y proporciones de reparación/demolición.
  - `res://data/resources/base_piece_data.gd` (`BasePieceData`) + `res://data/base/*.tres`: catálogo inicial (`base_wall`, `base_door`, `base_spikes`, `base_ramp`) con soporte para bloqueo futuro por planos (`required_blueprint_id`).
- `logic/`:
  - `BasePlacementRulesLogic`: conversión mundo ↔ celda/nivel, rotaciones en pasos de `90°`, chequeo de planos y detección de solapamiento con actores para no encerrar personajes al construir.
  - `BaseGridLogic`: grilla pura multinivel en `RefCounted` (validación, colocación, puertas abiertas/cerradas, daño y destrucción, reparación, reembolso por demolición, puesto inicial editable y serialización `to_dict`/`from_dict`).
- `components/`:
  - `BaseStructure3D`: nodo 3D por estructura (`StaticBody3D` en `EntityTags.GROUP_BASE_STRUCTURE`, puerta abatible `[E]` que deshabilita bloqueo al abrirse, pinchos de desgaste marcados en `GROUP_HAZARD_TRAP` y rampa con `ConvexPolygonShape3D`).
  - `BaseGhostPreview3D`: silueta translúcida verde/roja alineada a la grilla para colocación.
  - `BaseBuildController`: modo construcción interactivo (`[B]`, `1-4`, `[R]`, `Click izq.`, `[X]` / `Shift+X`) con raycast snap multinivel (piso, tope de cubos y caras laterales) y validación de actores/chatarra sin acoplarse a `combat/` ni `community/`.
- `ui/`:
  - `BaseBuildHud`: barra táctica inferior del modo construcción con costos de chatarra, orientación/nivel y aviso contextual de reparación o demolición.
- `nodes/`:
  - `BaseService`: coordinador de escena con `export_state`/`import_state`, construcción/reparación/demolición con cobro de chatarra vía `EventBus`, bloqueo de fuego amigo aliado contra estructuras, interacción de puertas `[E]` (respetando prioridades de UI/alijo) y paso de trampas contra `GROUP_ZOMBIE`, `GROUP_PLAYER` y `GROUP_COMPANION`.

## Eventos (`EventBus`)

- **Escucha**: `damage_requested`, `supply_consume_resolved`, `world_state_reset` (`BaseService`); `supply_counts_changed`, `character_loadout_updated`, `world_state_reset` (`BaseBuildController`).
- **Emite**: `supply_consume_requested`, `loot_pickup_requested`, `base_structure_placed`, `base_structure_damaged`, `base_structure_destroyed`, `entity_died` (`BaseService`); `damage_requested`, `entity_slow_requested` (`BaseStructure3D`).
