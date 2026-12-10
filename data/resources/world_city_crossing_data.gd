class_name WorldCityCrossingData
extends Resource

## Cruce autorado en una pieza de la ciudad (coordenadas locales de la pieza, sin espejar): salto de obstáculo o
## izado a una plataforma. El mundo lo publica como `TraversalLink` para que mutados y demás actores lo usen.

@export var kind: TraversalLink.Kind = TraversalLink.Kind.VAULT
## Punto en el suelo de un lado y punto de salida del otro.
@export var from_pos: Vector3 = Vector3.ZERO
@export var to_pos: Vector3 = Vector3.ZERO
## Altura local del borde que se salva.
@export var edge_y: float = 1.0
@export var two_way: bool = true
