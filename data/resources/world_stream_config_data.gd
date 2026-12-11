class_name WorldStreamConfigData
extends Resource

## Configuración de streaming por chunks, histéresis de bordes, zonas de peligro y repoblación.
## Editable desde el Inspector sin acoplar lógica ni nodos de escena.

@export_group("Semilla y Geometría")
## Semilla por defecto (tests y partidas guardadas antes de que la semilla se guardara).
@export var world_seed: int = 202607
## Cada partida nueva sortea su propia semilla (se guarda con la partida). La ciudad fija no cambia.
@export var random_seed_per_game: bool = true
@export var chunk_size_m: float = 64.0

@export_group("Streaming y Histéresis")
@export var near_chunk_radius: int = 2
@export var far_chunk_radius: int = 4
@export var hysteresis_margin_m: float = 8.0
@export var max_loads_per_step: int = 2
@export var max_unloads_per_step: int = 3

@export_group("Zonas y Peligro")
@export var safe_camp_radius_m: float = 36.0
@export var suburb_radius_m: float = 260.0
@export var industrial_radius_m: float = 520.0
@export var max_danger_tier: int = 5
## Pueblos sueltos más allá del anillo industrial: el mundo se divide en celdas de N×N chunks y cada celda
## sortea si tiene un pueblo (zona suburbio) alrededor de un chunk central. El peligro sigue la distancia.
@export var settlement_cell_chunks: int = 6
@export_range(0.0, 1.0, 0.05) var settlement_chance: float = 0.35
@export var settlement_radius_chunks: float = 1.5

@export_group("Ciudad Fija")
## Zona autorada con piezas del pack de ciudad; fuera de ella el mundo se genera por semilla.
@export var city: WorldCityData
## Zonas fijas adicionales (mismo pack y paleta que `city`): el generador rellena alrededor de todas.
@export var extra_fixed_zones: Array[WorldCityData] = []
## Generador procedural del resto del mundo (distritos, calles, manzanas). Sin él, el mundo fuera de las zonas
## fijas solo tiene obstáculos sueltos y zonas por anillos.
@export var generation: WorldGenerationData

@export_group("Ciclo de Repoblación")
@export var loot_respawn_hours: float = 24.0
@export var spawner_respawn_hours: float = 12.0
