class_name DeployableItemData
extends Resource

## Ítem de mochila desplegable como estructura en el mundo (ej. Cofre Base 2x3).
## Define tamaño en grilla y protecciones para impedir que se tire, venda o guarde en sí mismo.

@export var item_id: StringName = &"base_stash_chest"
@export var display_name: String = "Cofre Base"
@export_multiline var description: String = "Contenedor central portátil de la comunidad (2×3). Colocalo desde construcción [B] (ranura 9) para activar la zona de base."
@export var grid_size: Vector2i = Vector2i(2, 3)
@export var max_stack: int = 1
@export var piece_id: StringName = &"base_stash_chest"
@export var can_drop: bool = false
@export var can_sell: bool = false
@export var can_store_in_stash: bool = false
