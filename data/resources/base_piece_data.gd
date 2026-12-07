class_name BasePieceData
extends Resource

## Definición de una pieza construible en la grilla de la base.

@export var piece_id: StringName = &"base_wall"
@export var display_name: String = "Muro"
@export_multiline var description: String = "Bloque sólido que frena a los zombis y permite caminar por encima."
@export var category: StringName = &"defense"
@export var max_hp: float = 250.0
@export var scrap_cost: int = 6
@export var blocks_movement: bool = true
@export var blocks_zombies: bool = true
@export var is_door: bool = false
@export var is_ramp: bool = false
@export var is_trap: bool = false
@export var trap_damage: float = 0.0
@export var trap_slow_factor: float = 1.0
@export var trap_slow_duration_sec: float = 0.0
@export var trap_tick_interval_sec: float = 0.5
@export var trap_wear_per_hit: float = 0.0
@export var required_blueprint_id: StringName = &""
