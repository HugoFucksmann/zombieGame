class_name WorldCityPieceProxyData
extends Resource

## Ajustes de colisión de una pieza de la ciudad para que sea transitable sin lógica vertical en los controladores:
## rampas invisibles sobre sus escaleras y cajas "puerta" que quitan de la colisión las caras cerradas del modelo.
## Una pieza con proxy cuenta como sólida aunque su categoría no lo sea (p. ej. la pasarela, que es un prop).

@export var piece_id: StringName = &""
@export var ramps: Array[WorldCityRampData] = []
## Cajas locales (sin espejar): los triángulos de la colisión cuyo centro cae dentro se descartan.
@export var carve_boxes: Array[AABB] = []
## Cruces (vault/izado) que la pieza ofrece a los actores.
@export var crossings: Array[WorldCityCrossingData] = []
## Superficies caminables elevadas (cubierta) que la pieza ofrece a la simulación y al planificador de rutas.
@export var surfaces: Array[WorldCitySurfaceData] = []
