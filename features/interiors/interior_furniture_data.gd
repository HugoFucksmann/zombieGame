class_name InteriorFurnitureData
extends Resource

## Un tipo de mueble del catálogo. Con `scene` vacía se dibuja una caja de color (placeholder).

@export var id: StringName = &""
@export var scene: PackedScene
## Ancho (x local) × fondo (z local) en celdas. El frente del modelo es +Z local.
@export var size_cells: Vector2i = Vector2i(1, 1)
@export var room_kinds: Array[StringName] = []
## Se apoya contra una pared, mirando hacia el cuarto.
@export var against_wall: bool = false
## Genera un punto de botín (caja de botín) sobre el mueble.
@export var container: bool = false
@export var weight: float = 1.0
@export var height_m: float = 1.0
## Añade una caja de colisión de la huella del mueble.
@export var auto_collision: bool = true


func to_def() -> Dictionary:
	return {
		"id": id, "size": size_cells, "rooms": room_kinds, "wall": against_wall,
		"container": container, "weight": weight, "height": height_m,
	}
