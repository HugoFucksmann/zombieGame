# features/base/

Construcción modular de base sobre grilla 3D multinivel, piezas defensivas/interactivas, trampas de desgaste y persistencia por partida.

## Capas

- `data/`:
  - `res://data/resources/material_item_data.gd` (`MaterialItemData`) + `res://data/items/mat_scrap.tres`: recurso apilable `mat_scrap` (`1x1`, máx. `50`), recolectable en cajas del mundo y almacenado en mochila o alijo de base.
  - `res://data/resources/base_config_data.gd` (`BaseConfigData`) + `res://data/base/base_config.tres`: grilla de `2.5 m`, altura de nivel `2.0 m` (`0..2`), radio de construcción `26.0 m` y proporciones de reparación/demolición.
  - `res://data/resources/base_piece_data.gd` (`BasePieceData`) + `res://data/base/*.tres`: catálogo inicial (`base_wall`, `base_door`, `base_spikes`, `base_ramp`) con soporte para bloqueo futuro por planos (`required_blueprint_id`).
- `logic/` *(Fase 1)*:
  - `BasePlacementRulesLogic`: conversión mundo ↔ celda/nivel, rotaciones en pasos de `90°`, chequeo de planos y detección de solapamiento con actores para no encerrar personajes al construir.
  - `BaseGridLogic`: grilla pura multinivel en `RefCounted` (validación, colocación, puertas abiertas/cerradas, daño y destrucción, reparación, reembolso por demolición, puesto inicial editable y serialización `to_dict`/`from_dict`).
- `components/` *(Fase 2, pendiente)*: nodos 3D de estructura y previsualización fantasma.
- `nodes/` *(Fase 2, pendiente)*: `BaseService` coordinador de escena y sección `"base"` en guardado.

## Eventos (`EventBus`)

- **Contratos definidos**: `supply_consume_requested`, `supply_consume_resolved`, `supply_counts_changed`, `entity_slow_requested`, `base_structure_placed`, `base_structure_damaged`, `base_structure_destroyed`.
