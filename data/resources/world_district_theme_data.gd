class_name WorldDistrictThemeData
extends Resource

## Tema de un distrito del generador (centro, residencial, industrial, granjas...): dónde aparece según la
## urbanidad, cómo son sus calles y su suelo, qué recetas rellenan sus manzanas y cómo afecta al juego.

@export var id: StringName = &""
@export var display_name: String = ""

@export_group("Dónde aparece")
## Rango de urbanidad (0 campo abierto, 1 junto a la ciudad) en el que el tema puede tocarle a un distrito.
@export_range(0.0, 1.0, 0.01) var urbanity_min: float = 0.0
@export_range(0.0, 1.0, 0.01) var urbanity_max: float = 1.0
@export var weight: float = 1.0

@export_group("Juego")
## Clase de zona para obstáculos, botín y encuentros: `suburb`, `industrial` o `wilderness`.
@export_enum("suburb", "industrial", "wilderness") var zone_class: String = "suburb"
## Ajuste del nivel de peligro (que sale de la distancia al origen).
@export var danger_offset: int = 0
## Multiplicadores de población de mutados, cajas de botín y encuentros con supervivientes.
@export var population_mult: float = 1.0
@export var loot_mult: float = 1.0
@export var survivor_mult: float = 1.0
## Barricadas y obstáculos sueltos generados al azar en el espacio libre (0 = ninguno).
@export_range(0.0, 1.0, 0.05) var obstacle_mult: float = 0.0

@export_group("Calles")
## Fracción de líneas de la cuadrícula con calle local dentro del distrito (las avenidas existen siempre).
@export_range(0.0, 1.0, 0.05) var street_density: float = 0.7
## Calles sin salida permitidas (si no, un tramo que no conecta por un extremo se quita).
@export var allow_dead_ends: bool = false
@export var sidewalks: bool = false
## `asphalt` o `dirt` (caminos de tierra en el campo).
@export_enum("asphalt", "dirt") var road_surface: String = "asphalt"
## Coches aparcados junto a la acera por cada 100 m de calle, y probabilidad de un choque en un tramo.
@export var parked_cars_per_100m: float = 0.0
@export_range(0.0, 1.0, 0.05) var wreck_chance: float = 0.1
@export var cars: PackedStringArray = PackedStringArray()

@export_group("Suelo")
@export_enum("asphalt", "dirt", "grass") var ground: String = "asphalt"
@export var ground_color: Color = Color(0.56, 0.57, 0.55)

@export_group("Manzanas")
@export var recipes: Array[WorldBlockRecipeData] = []
