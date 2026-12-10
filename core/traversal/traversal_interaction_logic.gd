class_name TraversalInteractionLogic
extends RefCounted

## Interacción de un actor controlado a mano (jugador): qué enlace de traversal tiene al alcance y qué texto mostrar.
## Función pura sobre un registro; no lee entrada ni nodos.

## Alcance plano al punto de entrada (m); la escalera exige estar más pegado.
const REACH_M: float = 1.6
const LADDER_REACH_M: float = 1.3
## Cuánto debe mirar hacia la salida (producto punto) para vault/izado/caída.
const FACING_MIN_DOT: float = 0.2


## `{link, reverse}` del enlace usable más cercano, o `{}`. `facing`: dirección plana a la que mira el actor.
static func find(registry: TraversalRegistry, pos: Vector3, facing: Vector3, ability: TraversalAbility) -> Dictionary:
	if registry == null or registry.is_empty() or ability == null:
		return {}
	var flat_facing := Vector3(facing.x, 0.0, facing.z)
	var has_facing: bool = flat_facing.length_squared() > 0.001
	if has_facing:
		flat_facing = flat_facing.normalized()
	var best: Dictionary = {}
	var best_d: float = INF
	for link: TraversalLink in registry.all_links():
		if link.kind == TraversalLink.Kind.WALK_RAMP:
			continue
		for reverse: bool in [false, true]:
			if reverse and not link.two_way:
				continue
			if not ability.can_use(link, reverse):
				continue
			var entry: Vector3 = link.to_pos if reverse else link.from_pos
			var exit_pos: Vector3 = link.from_pos if reverse else link.to_pos
			if absf(pos.y - entry.y) > 1.0:
				continue
			var reach: float = LADDER_REACH_M if link.kind == TraversalLink.Kind.LADDER else REACH_M
			var d: float = Vector2(pos.x - entry.x, pos.z - entry.z).length()
			if d > reach or d >= best_d:
				continue
			if link.kind != TraversalLink.Kind.LADDER and has_facing:
				var dir := Vector3(exit_pos.x - entry.x, 0.0, exit_pos.z - entry.z)
				if dir.length_squared() > 0.001 and flat_facing.dot(dir.normalized()) < FACING_MIN_DOT:
					continue
			best_d = d
			best = {"link": link, "reverse": reverse}
	return best


static func prompt_text(link: TraversalLink, reverse: bool) -> String:
	var up: bool = (link.from_pos.y if reverse else link.to_pos.y) > (link.to_pos.y if reverse else link.from_pos.y)
	match link.kind:
		TraversalLink.Kind.LADDER:
			return "[E] Subir por la escalera" if up else "[E] Bajar por la escalera"
		TraversalLink.Kind.MANTLE:
			return "[E] Trepar"
		TraversalLink.Kind.DROP:
			return "[E] Saltar abajo"
	return "[E] Saltar el obstáculo"
