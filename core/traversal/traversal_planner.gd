class_name TraversalPlanner
extends RefCounted

## Decide, sin estado, qué hace un actor con los enlaces cargados: iniciar un cruce animado (vault, izado, escalera,
## caída) o ir a un punto (rampa o entrada del siguiente enlace). La ruta entre niveles, de varios saltos, la calcula
## `TraversalRouter` sobre el grafo de enlaces y superficies; aquí se traduce su siguiente paso a una acción.

## Diferencia de altura a partir de la cual el objetivo está "en otro nivel".
const LEVEL_DIFF_M: float = 1.5
## Distancia plana a la que un waypoint se da por alcanzado.
const ARRIVE_DIST_M: float = 1.4
## Margen de altura para saber si el mutado está en la base o en la cima del enlace.
const LEVEL_MARGIN_M: float = 0.6
## Semiancho del carril de la escalera y distancia del punto de aproximación frente a su pie.
const LANE_HALF_WIDTH_M: float = 0.6
const APPROACH_DIST_M: float = 3.5
## Dentro del carril, más lejos que esto del pie se apunta al centro del pie para entrar alineado.
const ALIGN_DIST_M: float = 0.8
## El carril incluye el primer tramo de rampa (donde la altura aún es baja) para no oscilar al subir.
const LANE_RAMP_START_M: float = 1.5

## Distancia plana al punto de entrada a la que se inicia un cruce (vault/mantle).
const CROSS_START_DIST_M: float = 1.1
## La escalera se monta pegado a ella (la curva sube en vertical sobre el punto de inicio).
const LADDER_START_DIST_M: float = 0.6
## Desnivel mínimo para tratar un cruce como cambio de nivel (hay que ir hasta su entrada).
const CROSS_LEVEL_CHANGE_M: float = 0.75


## Plan completo para un actor: `{waypoint, link, reverse}`. `link` no nulo = iniciar ya ese cruce (vault, izado,
## escalera o caída); si no, `waypoint` (finito) es el punto al que ir (rampa o entrada del siguiente enlace de la
## ruta), o `Vector3.INF` si no hace falta (mismo nivel o sin ruta conocida). `ability`: lo que el actor sabe usar
## (null = solo rampas). `reach_bonus`: metros extra para dar por alcanzada una entrada (actores de paso largo, MID).
static func plan(
	registry: TraversalRegistry, pos: Vector3, target_pos: Vector3, ability: TraversalAbility, reach_bonus: float = 0.0
) -> Dictionary:
	var out: Dictionary = {"waypoint": Vector3.INF, "link": null, "reverse": false}
	if registry == null or registry.is_empty():
		return out
	# 1) Obstáculo a nivel (valla) en el camino: la persecución normal lleva hasta él y aquí solo se inicia al llegar.
	if ability != null:
		var best_d: float = CROSS_START_DIST_M + reach_bonus
		# Solo cuentan entradas a `best_d` o menos, y el índice espacial guarda los enlaces por sus extremos.
		for link: TraversalLink in registry.links_near(pos, best_d):
			if link.kind == TraversalLink.Kind.WALK_RAMP or link.height() >= CROSS_LEVEL_CHANGE_M:
				continue
			for r: int in 2:
				var reverse: bool = r == 1
				if not TraversalRouter.usable(link, reverse, ability):
					continue
				var entry: Vector3 = link.to_pos if reverse else link.from_pos
				var exit_pos: Vector3 = link.from_pos if reverse else link.to_pos
				if absf(pos.y - entry.y) > 1.0:
					continue
				# Solo si el objetivo queda claramente del lado de salida.
				if target_pos.distance_to(exit_pos) + 1.0 >= target_pos.distance_to(entry):
					continue
				var d: float = _flat(pos, entry)
				if d <= best_d:
					best_d = d
					out["link"] = link
					out["reverse"] = reverse
		if out["link"] != null:
			return out
	# 2) Cambio de nivel: siguiente enlace de la ruta más corta sobre el grafo.
	var step: Dictionary = TraversalRouter.next_step(registry, pos, target_pos, ability)
	if step.is_empty():
		return out
	var next: TraversalLink = step["link"] as TraversalLink
	var rev: bool = bool(step["reverse"])
	if next.kind == TraversalLink.Kind.WALK_RAMP:
		out["waypoint"] = ramp_waypoint(pos, next, not rev)
		return out
	var next_entry: Vector3 = next.to_pos if rev else next.from_pos
	var start_dist: float = (LADDER_START_DIST_M if next.kind == TraversalLink.Kind.LADDER else CROSS_START_DIST_M) + reach_bonus
	if _flat(pos, next_entry) <= start_dist and absf(pos.y - next_entry.y) <= 1.0:
		out["link"] = next
		out["reverse"] = rev
	else:
		out["waypoint"] = next_entry
	return out


## Punto 3D al que debe dirigirse el actor para llegar al nivel del objetivo por rampas; `Vector3.INF` si no hace
## falta. Atajo de `plan` sin habilidades (solo rampas).
static func waypoint(registry: TraversalRegistry, pos: Vector3, target_pos: Vector3) -> Vector3:
	return plan(registry, pos, target_pos, null)["waypoint"] as Vector3


## Punto al que ir para recorrer la rampa `ramp` en el sentido indicado: entrar a su carril por el frente (las
## barandas laterales bloquean), subir recto hasta la cima; bajando, ir a la cima y salir por el frente del pie.
static func ramp_waypoint(pos: Vector3, ramp: TraversalLink, going_up: bool) -> Vector3:
	var b_foot: Vector3 = ramp.from_pos
	var b_top: Vector3 = ramp.to_pos
	if going_up:
		if pos.y < b_foot.y + LEVEL_MARGIN_M:
			if not _in_lane(pos, b_foot, b_top):
				return _approach_point(b_foot, b_top)
			if _lane_u(pos, b_foot, b_top) > ALIGN_DIST_M:
				return b_foot # alinearse con el centro de la rampa antes de entrar
		return b_top
	if pos.y > b_top.y - LEVEL_MARGIN_M and _flat(pos, b_top) > ARRIVE_DIST_M:
		return b_top
	return _approach_point(b_foot, b_top) if _flat(pos, b_foot) > APPROACH_DIST_M + 1.0 else b_foot


## Dirección en planta que sale del pie hacia afuera de la escalera (opuesta a la cima).
static func _axis_out(foot: Vector3, top: Vector3) -> Vector2:
	var out := Vector2(foot.x - top.x, foot.z - top.z)
	return out.normalized() if out.length_squared() > 0.0001 else Vector2.RIGHT


static func _approach_point(foot: Vector3, top: Vector3) -> Vector3:
	var axis: Vector2 = _axis_out(foot, top)
	return Vector3(foot.x + axis.x * APPROACH_DIST_M, foot.y, foot.z + axis.y * APPROACH_DIST_M)


## ¿Está frente al pie de la escalera, dentro de su carril? Desde ahí la subida es recta.
static func _lane_u(pos: Vector3, foot: Vector3, top: Vector3) -> float:
	var axis: Vector2 = _axis_out(foot, top)
	return Vector2(pos.x - foot.x, pos.z - foot.z).dot(axis)


static func _in_lane(pos: Vector3, foot: Vector3, top: Vector3) -> bool:
	var axis: Vector2 = _axis_out(foot, top)
	var rel := Vector2(pos.x - foot.x, pos.z - foot.z)
	var u: float = rel.dot(axis)
	var v: float = absf(rel.x * axis.y - rel.y * axis.x)
	return v <= LANE_HALF_WIDTH_M and u >= -LANE_RAMP_START_M


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
