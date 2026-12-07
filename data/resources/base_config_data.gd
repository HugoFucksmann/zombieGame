class_name BaseConfigData
extends Resource

## Parámetros globales de la grilla de construcción y reglas económicas de la base.

@export var cell_size_m: float = 2.5
@export var level_height_m: float = 2.0
@export var max_level: int = 2
@export var build_radius_m: float = 26.0
@export var repair_cost_ratio: float = 0.5
@export var demolish_refund_ratio: float = 0.5
@export var material_item_id: StringName = &"mat_scrap"
