class_name TraversalRouter
extends RefCounted

## Ruta de varios saltos entre niveles sobre el grafo de enlaces. Nodos = extremos de cada enlace usable (entrada y
## salida por sentido); aristas = el propio enlace (con su coste) y caminar en línea recta entre nodos del mismo nivel.
## "Mismo nivel" = misma superficie elevada (`TraversalSurface`) o, sin superficie conocida, la misma franja de altura.
##
## Para cada objetivo se calcula una vez un campo de distancias hacia él (Dijkstra inverso) y se cachea en el registro:
## muchos actores que persiguen al mismo objetivo comparten el campo y cada uno solo mira los nodos de su nivel.
## Puro y sin estado propio (la caché vive en `TraversalRegistry` y se vacía cuando cambian enlaces o superficies).

## Radio alrededor del objetivo en que se tienen en cuenta enlaces.
const ROUTE_RADIUS_M: float = 60.0
## Rejilla a la que se redondea el objetivo para compartir campos.
const GOAL_SNAP_M: float = 2.0
const CACHE_MAX: int = 64
## Alto de cada franja de altura cuando no hay superficie conocida.
const BAND_M: float = 1.5
## Coste extra (m equivalentes de caminar) de cada tipo de cruce, además de su longitud.
const VAULT_COST_M: float = 1.5
const MANTLE_COST_M: float = 3.0
const LADDER_COST_M: float = 2.0
const LADDER_COST_PER_M: float = 1.5
const DROP_COST_M: float = 1.0
## Sobre una rampa: distancia lateral máxima al eje y fracción final en que aún se está "en" ella.
const RAMP_HALF_WIDTH_M: float = 1.2
const RAMP_END_T: float = 0.93
const LEVEL_MARGIN_M: float = 0.6


## Región (nivel) de un punto: id de superficie (>= 0) o franja de altura (< 0).
static func region_of(registry: TraversalRegistry, pos: Vector3) -> int:
	var sid: int = registry.surface_at(pos)
	if sid >= 0:
		return sid
	return -1000 - floori((pos.y + BAND_M * 0.5) / BAND_M)


static func link_cost(link: TraversalLink) -> float:
	var length: float = link.from_pos.distance_to(link.to_pos)
	match link.kind:
		TraversalLink.Kind.VAULT:
			return length + VAULT_COST_M
		TraversalLink.Kind.MANTLE:
			return length + MANTLE_COST_M
		TraversalLink.Kind.LADDER:
			return length + LADDER_COST_M + LADDER_COST_PER_M * link.height()
		TraversalLink.Kind.DROP:
			return length + DROP_COST_M
	return length


static func usable(link: TraversalLink, reverse: bool, ability: TraversalAbility) -> bool:
	if reverse and not link.two_way and link.kind != TraversalLink.Kind.WALK_RAMP:
		return false
	if link.kind == TraversalLink.Kind.WALK_RAMP:
		return true
	return ability != null and ability.can_use(link, reverse)


## Siguiente enlace de la ruta más corta de `pos` a `target`: `{link, reverse}` (ir a su entrada y cruzarlo), o `{}` si
## lo mejor es ir directo (mismo nivel) o no hay ruta conocida. Sin habilidad (`null`) solo se usan rampas.
static func next_step(registry: TraversalRegistry, pos: Vector3, target: Vector3, ability: TraversalAbility) -> Dictionary:
	if registry == null or registry.is_empty() or _flat(pos, target) > ROUTE_RADIUS_M:
		return {} # lejos: primero acercarse en plano (el campo solo cubre el entorno del objetivo)
	var field: Dictionary = _field(registry, target, ability)
	var nodes_pos: PackedVector3Array = field["pos"]
	var region: PackedInt32Array = field["region"]
	var dist: PackedFloat32Array = field["dist"]
	var links: Array = field["link"]
	var reverse: PackedByteArray = field["reverse"]
	var count: int = nodes_pos.size() / 2

	# Sobre una rampa: seguir hacia el extremo que deja más cerca del objetivo (no se baja a medio subir).
	for k: int in count:
		var ramp: TraversalLink = links[k] as TraversalLink
		if ramp.kind != TraversalLink.Kind.WALK_RAMP or reverse[k] == 1:
			continue
		if not is_on_ramp(pos, ramp.from_pos, ramp.to_pos):
			continue
		var up_cost: float = _flat(pos, ramp.to_pos) + dist[k * 2 + 1]
		var down_cost: float = INF
		for j: int in count:
			if links[j] == ramp and reverse[j] == 1:
				down_cost = _flat(pos, ramp.from_pos) + dist[j * 2 + 1]
		if is_inf(up_cost) and is_inf(down_cost):
			return {"link": ramp, "reverse": target.y < pos.y}
		return {"link": ramp, "reverse": down_cost < up_cost}

	var start_region: int = region_of(registry, pos)
	var best: Dictionary = {}
	var best_cost: float = INF
	if start_region == int(field["goal_region"]):
		best_cost = _flat(pos, field["goal"] as Vector3) # mismo objetivo redondeado que el campo

	for k: int in count:
		var entry: int = k * 2
		if region[entry] != start_region or is_inf(dist[entry]):
			continue
		var cost: float = _flat(pos, nodes_pos[entry]) + dist[entry]
		if cost < best_cost - 0.01:
			best_cost = cost
			best = {"link": links[k], "reverse": reverse[k] == 1}
	return best


## Campo de distancias al objetivo (cacheado). Nodo 2k = entrada del enlace-sentido k; 2k+1 = su salida.
static func _field(registry: TraversalRegistry, target: Vector3, ability: TraversalAbility) -> Dictionary:
	var snapped := Vector3(snappedf(target.x, GOAL_SNAP_M), target.y, snappedf(target.z, GOAL_SNAP_M))
	var goal_region: int = region_of(registry, target)
	var key: String = "%d|%d|%d|%s" % [goal_region, roundi(snapped.x), roundi(snapped.z), _ability_key(ability)]
	var cached: Variant = registry.route_cache.get(key, null)
	if cached != null:
		return cached as Dictionary
	if registry.route_cache.size() >= CACHE_MAX:
		registry.route_cache.clear()

	var nodes_pos := PackedVector3Array()
	var region := PackedInt32Array()
	var links: Array = []
	var reverse := PackedByteArray()
	for link: TraversalLink in registry.links_near(snapped, ROUTE_RADIUS_M):
		for r: int in 2:
			var rev: bool = r == 1
			if not usable(link, rev, ability):
				continue
			var entry: Vector3 = link.to_pos if rev else link.from_pos
			var exit_pos: Vector3 = link.from_pos if rev else link.to_pos
			nodes_pos.append(entry)
			nodes_pos.append(exit_pos)
			region.append(region_of(registry, entry))
			region.append(region_of(registry, exit_pos))
			links.append(link)
			reverse.append(r)

	var n: int = nodes_pos.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	for i: int in n:
		dist[i] = _flat(nodes_pos[i], snapped) if region[i] == goal_region else INF
	# Dijkstra inverso (O(n²); n es pequeño: extremos de los enlaces cercanos al objetivo)
	var done := PackedByteArray()
	done.resize(n)
	for _iter: int in n:
		var u: int = -1
		var du: float = INF
		for i: int in n:
			if done[i] == 0 and dist[i] < du:
				du = dist[i]
				u = i
		if u < 0:
			break
		done[u] = 1
		for v: int in n:
			if done[v] == 1:
				continue
			var c: float = INF
			if v % 2 == 0 and v + 1 == u:
				c = link_cost(links[v / 2] as TraversalLink)
			elif region[v] == region[u]:
				c = _flat(nodes_pos[v], nodes_pos[u])
			if du + c < dist[v]:
				dist[v] = du + c

	var field: Dictionary = {
		"pos": nodes_pos, "region": region, "dist": dist, "link": links, "reverse": reverse, "goal_region": goal_region, "goal": snapped,
	}
	registry.route_cache[key] = field
	return field


## Altura de la rampa bajo `pos` (interpolada a lo largo de su eje) o `-INF` si `pos` no está sobre su carril.
static func ramp_height_at(pos: Vector3, ramp: TraversalLink) -> float:
	var foot: Vector3 = ramp.from_pos
	var top: Vector3 = ramp.to_pos
	var seg := Vector2(top.x - foot.x, top.z - foot.z)
	var len_sq: float = seg.length_squared()
	if len_sq < 0.0001:
		return -INF
	var t: float = Vector2(pos.x - foot.x, pos.z - foot.z).dot(seg) / len_sq
	if t < 0.0 or t > 1.0:
		return -INF
	var closest: Vector2 = Vector2(foot.x, foot.z) + seg * t
	if Vector2(pos.x, pos.z).distance_to(closest) > RAMP_HALF_WIDTH_M:
		return -INF
	return lerpf(foot.y, top.y, t)


## En la rampa: altura entre la del pie y la de la plataforma, antes de llegar a la salida y cerca del eje en planta.
## Así el actor no suelta el enlace a medio subir cuando su altura ya se acerca a la del objetivo.
static func is_on_ramp(pos: Vector3, foot: Vector3, top: Vector3) -> bool:
	if pos.y < foot.y + LEVEL_MARGIN_M or pos.y > top.y + 0.3:
		return false
	var seg := Vector2(top.x - foot.x, top.z - foot.z)
	var len_sq: float = seg.length_squared()
	if len_sq < 0.0001:
		return false
	var t: float = Vector2(pos.x - foot.x, pos.z - foot.z).dot(seg) / len_sq
	if t < 0.0 or t >= RAMP_END_T:
		return false
	var closest: Vector2 = Vector2(foot.x, foot.z) + seg * t
	return Vector2(pos.x, pos.z).distance_to(closest) <= RAMP_HALF_WIDTH_M


static func _ability_key(ability: TraversalAbility) -> String:
	if ability == null:
		return "-"
	return "%.2f|%d|%.2f|%d" % [ability.max_edge_height_m, int(ability.can_ladder), ability.max_drop_m, int(ability.is_survivor)]


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
