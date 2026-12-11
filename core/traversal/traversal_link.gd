class_name TraversalLink
extends RefCounted

## Paso especial entre dos niveles, publicado como dato por quien conoce la geometría (mundo, base) y consumido por
## quien se mueve (mutados, acompañantes, jugador) sin que se conozcan entre sí. Coordenadas de mundo.

enum Kind {
	WALK_RAMP = 0, ## Rampa o escalera caminable por física normal (sin animación).
	VAULT = 1,     ## Saltar un obstáculo bajo.
	MANTLE = 2,    ## Izarse a una plataforma.
	LADDER = 3,    ## Escalera vertical.
	DROP = 4,      ## Caída controlada hacia abajo.
}

var kind: Kind = Kind.WALK_RAMP
## Extremo bajo (a pie de la subida) y extremo alto (salida sobre la plataforma).
var from_pos: Vector3 = Vector3.ZERO
var to_pos: Vector3 = Vector3.ZERO
## Altura mundial del borde que se salva (vault/mantle).
var edge_y: float = 0.0
## Si también se puede usar de `to_pos` a `from_pos`.
var two_way: bool = false
## Solo para supervivientes (jugador, acompañantes): p. ej. la escalera del andamio de la base. Los mutados no la usan.
var survivors_only: bool = false


static func ramp(low: Vector3, high: Vector3) -> TraversalLink:
	var link := TraversalLink.new()
	link.kind = Kind.WALK_RAMP
	link.from_pos = low
	link.to_pos = high
	return link


static func crossing(link_kind: Kind, a: Vector3, b: Vector3, edge_height_y: float, bidirectional: bool) -> TraversalLink:
	var link := TraversalLink.new()
	link.kind = link_kind
	link.from_pos = a
	link.to_pos = b
	link.edge_y = edge_height_y
	link.two_way = bidirectional
	return link


## Altura a salvar desde el punto de entrada indicado.
func edge_height(reverse: bool) -> float:
	return edge_y - (to_pos.y if reverse else from_pos.y)


## Desnivel entre los dos extremos (m).
func height() -> float:
	return absf(to_pos.y - from_pos.y)
