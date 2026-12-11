class_name WorldBlockRecipeData
extends Resource

## Receta de una manzana del generador: cómo se rellena el espacio entre calles. Un tema de distrito tiene
## varias recetas con peso; cada manzana elige una según su densidad. Los ids son del manifest del pack.

const STYLE_FRONTAGE: StringName = &"frontage"
const STYLE_SINGLE: StringName = &"single"
const STYLE_CLUSTER: StringName = &"cluster"
const STYLE_SCATTER: StringName = &"scatter"

@export var id: StringName = &""
## `frontage`: edificios en fila mirando a cada calle; `single`: un edificio grande; `cluster`: unos pocos
## edificios sueltos (granja, depósito); `scatter`: solo árboles/props alrededor de una pieza central opcional.
@export_enum("frontage", "single", "cluster", "scatter") var style: String = "frontage"
@export var weight: float = 1.0
## Rango de densidad (0 = borde ralo del distrito, 1 = su parte más densa) en el que se usa la receta.
@export_range(0.0, 1.0, 0.05) var min_density: float = 0.0
@export_range(0.0, 1.0, 0.05) var max_density: float = 1.0

@export_group("Edificios")
@export var buildings: PackedStringArray = PackedStringArray()
## Distancia de la fachada al borde de la calle (m).
@export var setback_m: float = 1.5
## Hueco entre edificios vecinos de una fila (m): mínimo con densidad 1, máximo con densidad 0.
@export var gap_min_m: float = 1.0
@export var gap_max_m: float = 6.0
## Probabilidad de dejar una parcela vacía con densidad 0 (con densidad 1 se reduce a una cuarta parte).
@export_range(0.0, 1.0, 0.05) var vacancy: float = 0.1
## `cluster`: cuántos edificios.
@export var cluster_min: int = 1
@export var cluster_max: int = 3
## Junto a la fachada de cada edificio de fila (buzones, carteles): probabilidad y piezas.
@export var front_props: PackedStringArray = PackedStringArray()
@export_range(0.0, 1.0, 0.05) var front_prop_chance: float = 0.0

@export_group("Relleno")
## Pieza central (parque, cancha) para `scatter`, o pavimento junto al edificio en `single`.
@export var features: PackedStringArray = PackedStringArray()
@export var trees: PackedStringArray = PackedStringArray()
## Árboles por cada 100 m² libres de la manzana.
@export var tree_density: float = 0.0
## Árboles en filas (huerto, alameda) en vez de sueltos.
@export var tree_rows: bool = false
@export var props: PackedStringArray = PackedStringArray()
@export var prop_min: int = 0
@export var prop_max: int = 0
## Vehículos aparcados dentro de la manzana (aparcamiento, patio de carga).
@export var vehicles: PackedStringArray = PackedStringArray()
@export var vehicle_min: int = 0
@export var vehicle_max: int = 0

@export_group("Vallas")
## Vallas en los fondos de parcela y bordes sin calle.
@export var fences: PackedStringArray = PackedStringArray()
@export_range(0.0, 1.0, 0.05) var fence_chance: float = 0.0
