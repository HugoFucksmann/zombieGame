class_name BaseConfigData
extends Resource

## Parámetros globales de la grilla de construcción (2.0 m), economía y límites técnicos de la base.

@export var cell_size_m: float = 2.0
@export var level_height_m: float = 2.0
@export var max_level: int = 0
@export var enforce_build_radius: bool = false
@export var build_radius_m: float = 26.0
@export var max_structure_count: int = 350
@export var repair_cost_ratio: float = 0.35
@export var demolish_refund_ratio: float = 0.30
@export var debris_refund_ratio: float = 0.25
@export var material_item_id: StringName = &"mat_scrap"
@export var advanced_material_item_id: StringName = &"mat_alloy"
