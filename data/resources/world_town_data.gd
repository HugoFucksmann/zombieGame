class_name WorldTownData
extends Resource

## Parámetros del generador de pueblos por semilla (fuera de la ciudad fija): calles en cuadrícula y parcelas
## con piezas del pack. Los pools listan ids del manifest; cambiar la semilla del mundo cambia todo el trazado.

@export var enabled: bool = true
@export_file("*.json") var manifest_path: String = "res://assets/models/city/manifest.json"
## Ancho del asfalto de las calles (m).
@export_range(4.0, 14.0, 0.5) var road_width_m: float = 7.0
## Probabilidad de que cada línea de calle (fila o columna) exista.
@export_range(0.0, 1.0, 0.05) var street_chance: float = 0.85
@export var asphalt_color: Color = Color(0.31, 0.31, 0.32)
@export var line_color: Color = Color(0.92, 0.92, 0.9)

@export_group("Tipos de parcela por zona")
## Peso relativo de cada tipo de parcela: residential, commercial, industrial, park, yard.
@export var suburb_weights: Dictionary = {&"residential": 6.0, &"commercial": 2.0, &"park": 2.0, &"yard": 1.0}
@export var industrial_weights: Dictionary = {&"industrial": 5.0, &"yard": 2.0, &"commercial": 1.0, &"residential": 1.0}
## Zona salvaje: sin calles, parcelas sueltas (granjas, arboledas).
@export var wilderness_weights: Dictionary = {&"park": 6.0, &"yard": 2.0, &"residential": 1.0, &"industrial": 0.5}

@export_group("Piezas")
## Tipo de parcela (o `trees`, `cars`, `props`) -> ids del manifest.
@export var pools: Dictionary = {}
