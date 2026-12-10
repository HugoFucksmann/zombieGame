class_name TraversalPlanner
extends RefCounted

## Decide, sin estado, a qué punto debe ir un actor para llegar al nivel de su objetivo usando los enlaces cargados.
## Por ahora resuelve las rampas (`WALK_RAMP`: foot/top); vault, trepa y escaleras verticales se añadirán aquí.
## La decisión es 2D más un escalar de altura: las rampas se suben por física normal.

## Diferencia de altura a partir de la cual el objetivo está "en otro nivel".
const LEVEL_DIFF_M: float = 1.5
const MAX_SEARCH_DIST_M: float = 70.0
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
## Tolerancia entre la altura de la cima del enlace y la del objetivo.
const TOP_MATCH_M: float = 2.5

## Distancia plana al punto de entrada a la que se inicia un cruce (vault/mantle).
const CROSS_START_DIST_M: float = 1.1
## La escalera se monta pegado a ella (la curva sube en vertical sobre el punto de inicio).
const LADDER_START_DIST_M: float = 0.6
## Desnivel mínimo para tratar un cruce como cambio de nivel (hay que ir hasta su entrada).
const CROSS_LEVEL_CHANGE_M: float = 0.75
## Radio máximo en que se busca un cruce utilizable.
const CROSS_SEARCH_DIST_M: float = 22.0


## Plan completo para un actor: `{waypoint, link, reverse}`. `link` no nulo = iniciar ya ese cruce (vault, izado,
## escalera o caída); si no, `waypoint` (finito) es el punto al que ir (rampa o aproximación a un cruce de cambio de
## nivel), o `Vector3.INF` si no hace falta. `ability`: lo que el actor sabe usar (null = nada).
static func plan(registry: TraversalRegistry, pos: Vector3, target_pos: Vector3, ability: TraversalAbility) -> Dictionary:
	var out: Dictionary = {"waypoint": Vector3.INF, "link": null, "reverse": false}
	if registry == null or registry.is_empty():
		return out
	if ability != null:
		var best_d: float = CROSS_SEARCH_DIST_M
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
				# Solo si el objetivo queda claramente del lado de salida.
				if target_pos.distance_to(exit_pos) + 1.0 >= target_pos.distance_to(entry):
					continue
				var level_change: bool = absf(exit_pos.y - entry.y) >= CROSS_LEVEL_CHANGE_M
				if level_change and absf(target_pos.y - exit_pos.y) > TOP_MATCH_M:
					continue
				var d: float = _flat(pos, entry)
				if d >= best_d:
					continue
				best_d = d
				var start_dist: float = LADDER_START_DIST_M if link.kind == TraversalLink.Kind.LADDER else CROSS_START_DIST_M
				if d <= start_dist:
					out["link"] = link
					out["reverse"] = reverse
					out["waypoint"] = Vector3.INF
				elif level_change:
					out["link"] = null
					out["waypoint"] = entry
				else:
					# Obstáculo a nivel: la dirección normal de persecución ya lo lleva; solo se inicia al llegar.
					out["link"] = null
					out["waypoint"] = Vector3.INF
	if out["link"] != null or (out["waypoint"] as Vector3).is_finite():
		return out
	out["waypoint"] = waypoint(registry, pos, target_pos)
	return out


## Punto 3D al que debe dirigirse el mutado para llegar al nivel del objetivo; `Vector3.INF` si no hace falta
## (mismo nivel) o no hay enlace utilizable. Sin estado: se recalcula cada paso a partir de las dos posiciones.
static func waypoint(registry: TraversalRegistry, pos: Vector3, target_pos: Vector3) -> Vector3:
	var dy: float = target_pos.y - pos.y
	if registry == null or registry.is_empty():
		return Vector3.INF
	# Mismo nivel: solo se sigue usando un enlace si el mutado ya está subiendo por su rampa.
	var same_level: bool = absf(dy) < LEVEL_DIFF_M
	var going_up: bool = dy > 0.0 or same_level
	var best: TraversalLink = null
	var best_d: float = MAX_SEARCH_DIST_M
	for link: TraversalLink in registry.all_links():
		if link.kind != TraversalLink.Kind.WALK_RAMP:
			continue
		var foot: Vector3 = link.from_pos
		var top: Vector3 = link.to_pos
		var near: Vector3 = foot if going_up else top
		var far: Vector3 = top if going_up else foot
		# El mutado debe estar al nivel del extremo por el que entra (o ya subido en la rampa).
		var on_entry_level: bool = absf(pos.y - near.y) <= LEVEL_DIFF_M
		var on_ramp: bool = _is_on_ramp(pos, foot, top)
		if same_level and not on_ramp:
			continue
		if not (on_entry_level or on_ramp):
			continue
		if absf(far.y - target_pos.y) > TOP_MATCH_M and absf(near.y - target_pos.y) > TOP_MATCH_M:
			continue
		var d: float = _flat(pos, near)
		if on_ramp:
			d = 0.0
		if d < best_d:
			best_d = d
			best = link
	if best == null:
		return Vector3.INF
	var b_foot: Vector3 = best.from_pos
	var b_top: Vector3 = best.to_pos
	if same_level:
		# Ya en la rampa con alturas parecidas: el sentido lo da el extremo cuyo nivel es el del objetivo.
		going_up = absf(target_pos.y - b_top.y) <= absf(target_pos.y - b_foot.y)
	if going_up:
		# En el suelo: entrar al carril de la escalera por el frente (las barandas laterales bloquean) y luego
		# subir en línea recta; una vez sobre la rampa, hacia la cima.
		if pos.y < b_foot.y + LEVEL_MARGIN_M:
			if not _in_lane(pos, b_foot, b_top):
				return _approach_point(b_foot, b_top)
			if _lane_u(pos, b_foot, b_top) > ALIGN_DIST_M:
				return b_foot # alinearse con el centro de la rampa antes de entrar
		return b_top
	# Bajando: hasta la cima por la plataforma; una vez allí, hacia el pie (salida por el frente de la escalera).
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


## En la rampa: altura entre la del pie y la de la plataforma, antes de llegar a la salida y cerca del eje en planta.
## Así el mutado no suelta el enlace a medio subir cuando su altura ya se acerca a la del objetivo.
static func _is_on_ramp(pos: Vector3, foot: Vector3, top: Vector3) -> bool:
	if pos.y < foot.y + LEVEL_MARGIN_M or pos.y > top.y + 0.3:
		return false
	var seg := Vector2(top.x - foot.x, top.z - foot.z)
	var len_sq: float = seg.length_squared()
	if len_sq < 0.0001:
		return false
	var t: float = Vector2(pos.x - foot.x, pos.z - foot.z).dot(seg) / len_sq
	if t < 0.0 or t >= 0.93:
		return false
	var closest: Vector2 = Vector2(foot.x, foot.z) + seg * t
	return Vector2(pos.x, pos.z).distance_to(closest) <= 1.2
