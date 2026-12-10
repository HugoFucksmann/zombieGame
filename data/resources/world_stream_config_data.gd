class_name WorldStreamConfigData
extends Resource

## Configuración de streaming por chunks, histéresis de bordes, zonas de peligro y repoblación.
## Editable desde el Inspector sin acoplar lógica ni nodos de escena.

@export_group("Semilla y Geometría")
@export var world_seed: int = 202607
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

@export_group("Ciudad Fija")
## Zona autorada con piezas del pack de ciudad; fuera de ella el mundo se genera por semilla.
@export var city: WorldCityData
## Generador de calles y parcelas por semilla para las zonas urbanas fuera de la ciudad fija.
@export var town: WorldTownData

@export_group("Ciclo de Repoblación")
@export var loot_respawn_hours: float = 24.0
@export var spawner_respawn_hours: float = 12.0
