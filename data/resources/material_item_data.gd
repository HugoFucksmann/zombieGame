class_name MaterialItemData
extends Resource

## Material apilable utilizable para construir y reparar estructuras de base.

@export var item_id: StringName = &"mat_scrap"
@export var display_name: String = "Chatarra"
@export_multiline var description: String = "Restos metálicos y madera útil para levantar o reparar defensas."
@export var grid_size: Vector2i = Vector2i(1, 1)
@export var max_stack: int = 50
