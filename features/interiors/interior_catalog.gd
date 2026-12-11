class_name InteriorCatalog
extends Resource

## Assets del interior. Todo es opcional: lo que quede vacío se dibuja con cajas de color.
## Módulos de pared/puerta/piso: UNA celda de ancho (`InteriorConfig.cell_m`), origen en el centro de la base.
## Las paredes miran a lo largo de X local (el generador las gira para el otro eje).

@export var wall_scene: PackedScene
## Tramo de pared con hueco de puerta (una celda). Sin esto se pone solo un dintel.
@export var door_scene: PackedScene
@export var floor_scene: PackedScene
## Escalera completa; se instancia al pie de la subida mirando hacia arriba (-Z local = sentido de subida).
@export var stair_scene: PackedScene
@export var wall_material: Material
@export var floor_material: Material
@export var stair_material: Material
@export var furniture_material: Material
## Si queda vacío se usan los muebles placeholder de `InteriorLayoutLogic.DEFAULT_FURNITURE`.
@export var furniture: Array[InteriorFurnitureData] = []


func furniture_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: InteriorFurnitureData in furniture:
		if item != null:
			out.append(item.to_def())
	return out


func find_furniture(furniture_id: StringName) -> InteriorFurnitureData:
	for item: InteriorFurnitureData in furniture:
		if item != null and item.id == furniture_id:
			return item
	return null
