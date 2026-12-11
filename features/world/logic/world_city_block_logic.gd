class_name WorldCityBlockLogic
extends RefCounted

## Enlaces de bloque (izado desde el suelo y caída desde arriba, por cada cara) para las piezas escalables de la ciudad
## sin proxy: vehículos, cajas, barriles, troncos... Salen de su colisión: la caja envolvente da las caras
## (`TraversalBlockLinks`) y la altura real donde se apoya el pie arriba (capó, techo, caja) sale de los triángulos.
## Son solo para supervivientes: los mutados ya saltan estas piezas con su sensor, y así el campo de rutas no crece
## con cientos de coches.


## Enlaces en el marco local de la pieza (caras ya espejadas si la pieza lo está). Sin donde pararse arriba, no hay.
static func local_links(faces: PackedVector3Array) -> Array[TraversalLink]:
	var out: Array[TraversalLink] = []
	if faces.size() < 3:
		return out
	var box := AABB(faces[0], Vector3.ZERO)
	for p: Vector3 in faces:
		box = box.expand(p)
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for link: TraversalLink in TraversalBlockLinks.for_block(base, box.size):
		var up: bool = link.kind == TraversalLink.Kind.MANTLE
		var top: Vector3 = link.to_pos if up else link.from_pos
		var y: float = surface_y(faces, top, box.end.y + 0.5)
		var h: float = y - base.y
		if h < TraversalBlockLinks.MIN_HEIGHT_M or (up and h > TraversalBlockLinks.MAX_MANTLE_HEIGHT_M):
			continue
		top.y = y
		if up:
			link.to_pos = top
		else:
			link.from_pos = top
		link.edge_y = y
		link.survivors_only = true
		out.append(link)
	return out


## Altura del triángulo más alto bajo (x, z) empezando a buscar en `from_y`, o `-INF` si no hay ninguno.
static func surface_y(faces: PackedVector3Array, at: Vector3, from_y: float) -> float:
	var best: float = -INF
	var origin := Vector3(at.x, from_y, at.z)
	for i: int in range(0, faces.size() - 2, 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			best = maxf(best, (hit as Vector3).y)
	return best


## Lleva enlaces locales al mundo (posición y giro de la pieza). Devuelve copias: los locales se cachean por modelo.
static func to_world(local: Array[TraversalLink], pos: Vector3, yaw: float) -> Array[TraversalLink]:
	var out: Array[TraversalLink] = []
	for l: TraversalLink in local:
		var w: TraversalLink = TraversalLink.crossing(l.kind, pos + l.from_pos.rotated(Vector3.UP, yaw), pos + l.to_pos.rotated(Vector3.UP, yaw), pos.y + l.edge_y, l.two_way)
		w.survivors_only = l.survivors_only
		out.append(w)
	return out
