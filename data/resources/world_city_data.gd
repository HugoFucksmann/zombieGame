class_name WorldCityData
extends Resource

## Ciudad fija autorada (pack LowPoly City): qué layout cargar, dónde se ancla en el mundo
## y con qué paleta se pinta. Cambiar `palette`/`tint` recolorea toda la ciudad.
## Editable desde el Inspector sin acoplar lógica ni nodos de escena.

@export var enabled: bool = true

@export_group("Archivos")
@export_file("*.json") var manifest_path: String = "res://assets/models/city/manifest.json"
@export_file("*.json") var layout_path: String = "res://assets/models/city/city_layout_original.json"
@export_dir var models_dir: String = "res://assets/models/city"

@export_group("Colocación")
## Desplazamiento del layout original al mundo. El punto (-55, 35) del pack (calle despejada, borde del suburbio) queda en el (0, 0) del juego.
@export var origin_offset: Vector3 = Vector3(55.0, 0.0, -35.0)
## Familias del pack que no se instancian (terreno gigante del layout original).
@export var skip_families: PackedStringArray = ["landscape", "green_a", "water_a", "sand_a", "wall"]

@export_group("Aparición")
## Dónde aparece el jugador al empezar. Debe quedar en la calle, despejado de edificios.
@export var player_spawn: Vector3 = Vector3(0.0, 0.1, 0.0)

@export_group("Dibujo")
## Las piezas pequeñas (props, vehículos, vallas) se dejan de dibujar más allá de esta distancia (0 = nunca).
@export_range(0.0, 400.0, 5.0) var small_piece_cull_m: float = 110.0
## Una pieza cuenta como pequeña si su lado mayor mide menos que esto (m).
@export_range(1.0, 20.0, 0.5) var small_piece_max_size_m: float = 6.0

@export_group("Colisión")
## Colisiones simplificadas horneadas por modelo (`tools/bake_city_collision.gd`); si falta el archivo se calcula al vuelo.
@export_dir var collision_dir: String = "res://assets/models/city/collision"
## Los triángulos menores a esta área (m²) no cuentan para la colisión (detalles de fachada).
@export_range(0.0, 2.0, 0.05) var collision_min_area_m2: float = 0.2

@export_group("Colisión especial")
## Piezas transitables que necesitan rampas o puertas abiertas (ver `WorldCityPieceProxyData`).
@export var piece_proxies: Array[WorldCityPieceProxyData] = []

@export_group("Aspecto")
@export var palette: Texture2D
@export var tint: Color = Color.WHITE
@export_range(0.0, 1.0, 0.01) var roughness: float = 1.0
