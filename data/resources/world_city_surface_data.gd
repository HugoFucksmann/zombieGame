class_name WorldCitySurfaceData
extends Resource

## Superficie caminable elevada de una pieza de la ciudad (cubierta de pasarela, azotea), en coordenadas locales de la
## pieza sin espejar. El mundo la publica como `TraversalSurface` junto con los enlaces de la pieza.

## Centro del rectángulo; `center.y` es la altura de la superficie.
@export var center: Vector3 = Vector3.ZERO
## Tamaño en ejes locales (x, z).
@export var size: Vector2 = Vector2(2.0, 2.0)
