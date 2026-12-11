class_name InteriorConfig
extends Resource

## Parámetros del generador de interiores (editables desde el inspector).
## Si usás modelos modulares, `cell_m` debería coincidir con el ancho de tu módulo de pared.

@export_group("Rejilla y medidas")
@export var cell_m: float = 1.5
@export var floor_height_m: float = 3.0
@export var slab_thickness_m: float = 0.3
@export var wall_thickness_m: float = 0.2
@export var door_height_m: float = 2.2
@export var min_grid_cells: int = 4
@export var max_grid_cells: int = 40

@export_group("Habitaciones")
@export var min_room_cells: int = 3
## Un cuarto con más celdas que esto se parte siempre.
@export var max_room_cells_area: int = 30
@export_range(0.0, 1.0) var split_chance: float = 0.75
@export_range(0.0, 1.0) var extra_door_chance: float = 0.25

@export_group("Escaleras")
@export var stair_width_cells: int = 2
## Incluye la celda de descanso en la planta de llegada.
@export var stair_length_cells: int = 5

@export_group("Contenido")
@export var furniture_density: float = 0.12
@export var max_furniture_per_room: int = 8
@export var mutants_enabled: bool = true
@export var mutant_density: float = 0.03
@export var max_mutants_per_level: int = 6

@export_group("Espacio del interior")
## Altura de mundo a la que se arma el interior. Mismo x/z que la puerta exterior (el streaming de chunks no se
## entera) pero muy por debajo del mundo, así no choca con nada.
@export var space_y: float = -2000.0

@export_group("Debug")
@export var room_lights: bool = false
@export var debug_labels: bool = false
