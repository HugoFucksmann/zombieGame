class_name TraversalAbility
extends RefCounted

## Qué enlaces de traversal sabe usar un actor. Lo construye cada tipo de actor desde sus datos; el planificador solo lo lee.

## Borde más alto (m) que salva con vault o izado. 0 = no los usa.
var max_edge_height_m: float = 0.0
var can_ladder: bool = false
## Caída controlada máxima (m). 0 = no se tira.
var max_drop_m: float = 0.0
## Puede usar enlaces `survivors_only` (escaleras de la base).
var is_survivor: bool = false


static func make(edge_m: float, ladder: bool, drop_m: float, survivor: bool = false) -> TraversalAbility:
	var a := TraversalAbility.new()
	a.is_survivor = survivor
	a.max_edge_height_m = edge_m
	a.can_ladder = ladder
	a.max_drop_m = drop_m
	return a


func can_use(link: TraversalLink, reverse: bool) -> bool:
	if link.survivors_only and not is_survivor:
		return false
	match link.kind:
		TraversalLink.Kind.VAULT, TraversalLink.Kind.MANTLE:
			return max_edge_height_m > 0.0 and link.edge_height(reverse) <= max_edge_height_m
		TraversalLink.Kind.LADDER:
			return can_ladder
		TraversalLink.Kind.DROP:
			return not reverse and max_drop_m > 0.0 and link.height() <= max_drop_m
	return false
