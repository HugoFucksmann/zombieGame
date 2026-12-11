class_name WorldGenerationData
extends Resource

## Generador procedural del mundo abierto que rellena alrededor de las zonas fijas: distritos con tema,
## urbanidad continua (alta junto a las zonas fijas y en pueblos sueltos, baja en el campo), calles con
## jerarquía (avenidas, calles locales, caminos) y manzanas rellenadas por recetas. Todo determinista por semilla.

const DEFAULT_PATH: String = "res://data/world_generation.tres"

@export var enabled: bool = true
@export_file("*.json") var manifest_path: String = "res://assets/models/city/manifest.json"
@export var themes: Array[WorldDistrictThemeData] = []

@export_group("Zonas fijas")
## Nombre de región dentro de una zona fija (HUD).
@export var fixed_zone_display_name: String = "Ciudad"
## Margen libre alrededor de una zona fija: ni piezas ni calles generadas (m).
@export var fixed_zone_margin_m: float = 3.0

@export_group("Distritos")
## Los distritos son regiones de Voronoi: una semilla por celda de N×N chunks, desplazada al azar.
@export var district_cell_chunks: int = 4
@export_range(0.0, 1.0, 0.05) var district_jitter: float = 0.8

@export_group("Urbanidad")
## Distancia desde el borde de una zona fija hasta la que llega su influencia urbana (m).
@export var fixed_zone_influence_m: float = 1000.0
## Urbanidad pegada al borde de una zona fija.
@export_range(0.0, 1.0, 0.01) var fixed_zone_urbanity: float = 0.95
## Ruido de baja frecuencia sumado a la urbanidad: rompe los anillos y mezcla los temas vecinos.
@export var noise_frequency: float = 0.0018
@export_range(0.0, 0.6, 0.01) var noise_amplitude: float = 0.15
## Pueblos sueltos: una celda de N×N chunks sortea un pueblo con pico de urbanidad y radio dados.
@export var town_cell_chunks: int = 9
@export_range(0.0, 1.0, 0.05) var town_chance: float = 0.5
@export var town_radius_m: float = 230.0
@export_range(0.0, 1.0, 0.01) var town_peak_urbanity: float = 0.72

@export_group("Calles")
## Cada cuántas líneas de la cuadrícula hay una avenida (cruza todos los distritos).
@export var arterial_every_lines: int = 4
@export var arterial_width_m: float = 10.0
@export var local_width_m: float = 7.0
@export var country_width_m: float = 5.5
@export var sidewalk_width_m: float = 2.0
@export var asphalt_color: Color = Color(0.29, 0.29, 0.30)
@export var dirt_road_color: Color = Color(0.42, 0.36, 0.27)
@export var line_color: Color = Color(0.9, 0.88, 0.8)
@export var sidewalk_color: Color = Color(0.55, 0.55, 0.53)


func find_theme(theme_id: StringName) -> WorldDistrictThemeData:
	for theme: WorldDistrictThemeData in themes:
		if theme != null and theme.id == theme_id:
			return theme
	return null


## Nombre visible de una región (`id` de tema o `fixed`), para el HUD. Vacío si no existe.
static func display_name_for(region_id: StringName) -> String:
	if not ResourceLoader.exists(DEFAULT_PATH):
		return ""
	var data: WorldGenerationData = load(DEFAULT_PATH) as WorldGenerationData
	if data == null:
		return ""
	if region_id == &"fixed":
		return data.fixed_zone_display_name
	var theme: WorldDistrictThemeData = data.find_theme(region_id)
	return theme.display_name if theme != null else ""
