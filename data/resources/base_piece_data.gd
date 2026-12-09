class_name BasePieceData
extends Resource

## Definición orientada a datos de una pieza construible en la grilla (celda o borde).

enum PlacementSlot {
	CELL = 0,
	EDGE = 1,
}

@export var piece_id: StringName = &"base_wall"
@export var display_name: String = "Muro"
@export_multiline var description: String = "Muro sólido en borde. Bloquea vista, disparos y paso."
@export var category: StringName = &"defense"
@export var tier: int = 1
@export var placement_slot: int = PlacementSlot.EDGE
@export var height_m: float = 2.0
@export var max_hp: float = 260.0
@export var scrap_cost: int = 6
@export var advanced_cost: int = 0
@export var blocks_movement: bool = true
@export var blocks_mutants: bool = true
@export var allows_vision_and_shot: bool = false
@export var is_door: bool = false
@export var is_fence: bool = false
@export var is_half_wall: bool = false
@export var is_trap: bool = false
@export var is_pit: bool = false
@export var is_fire_trap: bool = false
@export var scaffold_enabled: bool = false
@export var scaffold_deck_y: float = 2.75
@export var scaffold_capacity: int = 2
@export var pit_max_falls: int = 8
@export var pit_trap_sec: float = 4.0
@export var pit_tank_trap_sec: float = 1.8
@export var pit_player_damage: float = 8.0
@export var fire_aoe_radius: float = 1.65
@export var trap_damage: float = 0.0
@export var trap_slow_factor: float = 1.0
@export var trap_slow_duration_sec: float = 0.0
@export var trap_tick_interval_sec: float = 0.5
@export var trap_wear_per_hit: float = 0.0
@export var climb_wear_per_cross: float = 0.0
@export var required_blueprint_id: StringName = &""
@export var is_chest: bool = false
@export var indestructible: bool = false
@export var max_placed_count: int = 0
@export var requires_inventory_item_id: StringName = &""
@export var pickup_on_demolish: bool = false


func is_edge_piece() -> bool:
	return placement_slot == PlacementSlot.EDGE
