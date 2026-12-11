class_name WorldCityProxyLogic
extends RefCounted

## Colisión especial de piezas de la ciudad (pasarelas, escaleras): rampas lisas invisibles sobre los escalones
## y recorte de triángulos para abrir puertas. Lógica pura: el servicio de terreno solo crea los nodos.

const FOOT_OVERSHOOT_M: float = 0.3

## Transform y tamaño de la caja que forma una rampa, en el marco local de la pieza (espejado si corresponde).
## La caja queda hundida por debajo de la superficie caminable, que pasa por `foot` -> `top`.
static func ramp_box(ramp: WorldCityRampData, mirrored: bool) -> Dictionary:
	var foot: Vector3 = ramp.foot
	var top: Vector3 = ramp.top
	if mirrored:
		foot.x = -foot.x
		top.x = -top.x
	var run: Vector3 = top - foot
	var fwd: Vector3 = run.normalized()
	var up: Vector3 = (Vector3.UP - fwd * Vector3.UP.dot(fwd)).normalized()
	var side: Vector3 = fwd.cross(up).normalized()
	# Se prolonga solo por el extremo bajo (se hunde en el suelo); el alto termina justo donde empieza el piso.
	var length: float = run.length() + FOOT_OVERSHOOT_M
	var center: Vector3 = foot + fwd * (length * 0.5 - FOOT_OVERSHOOT_M) - up * (ramp.thickness * 0.5)
	return {
		"transform": Transform3D(Basis(fwd, up, side), center),
		"size": Vector3(length, ramp.thickness, ramp.width),
	}


## Pendiente de la rampa en grados (debe quedar bajo el ángulo máximo de suelo del motor, 45°).
static func ramp_slope_deg(ramp: WorldCityRampData) -> float:
	var run: Vector3 = ramp.top - ramp.foot
	var flat: float = Vector2(run.x, run.z).length()
	return rad_to_deg(atan2(run.y, maxf(flat, 0.0001)))


## true si el centro del triángulo cae dentro de alguna caja de recorte (cajas sin espejar).
static func is_carved(a: Vector3, b: Vector3, c: Vector3, boxes: Array[AABB], mirrored: bool) -> bool:
	var center: Vector3 = (a + b + c) / 3.0
	if mirrored:
		center.x = -center.x
	for box: AABB in boxes:
		if box.has_point(center):
			return true
	return false


## Busca el proxy de una pieza por id; null si no tiene.
static func find_proxy(proxies: Array[WorldCityPieceProxyData], piece_id: StringName) -> WorldCityPieceProxyData:
	for proxy: WorldCityPieceProxyData in proxies:
		if proxy != null and proxy.piece_id == piece_id:
			return proxy
	return null


## Enlaces de traversal de una pieza colocada en el mundo: una rampa (`TraversalLink`) por cada rampa del proxy
## marcada como `climb_link`. `piece` trae `pos`, `yaw` y `mirror` (mismo formato que las piezas de la ciudad).
static func traversal_links(piece: Dictionary, proxy: WorldCityPieceProxyData) -> Array[TraversalLink]:
	var out: Array[TraversalLink] = []
	if proxy == null:
		return out
	var mirrored: bool = bool(piece["mirror"])
	var yaw: float = float(piece["yaw"])
	var origin: Vector3 = piece["pos"] as Vector3
	for ramp: WorldCityRampData in proxy.ramps:
		if not ramp.climb_link:
			continue
		out.append(TraversalLink.ramp(
			origin + _to_world(ramp.foot, mirrored, yaw),
			origin + _to_world(ramp.link_exit if ramp.link_exit != Vector3.ZERO else ramp.top, mirrored, yaw)
		))
	for crossing: WorldCityCrossingData in proxy.crossings:
		out.append(TraversalLink.crossing(
			crossing.kind,
			origin + _to_world(crossing.from_pos, mirrored, yaw),
			origin + _to_world(crossing.to_pos, mirrored, yaw),
			origin.y + crossing.edge_y,
			crossing.two_way
		))
	return out


## Superficies elevadas de la pieza en coordenadas de mundo (el espejo no cambia un rectángulo centrado en su eje).
static func traversal_surfaces(piece: Dictionary, proxy: WorldCityPieceProxyData) -> Array[TraversalSurface]:
	var out: Array[TraversalSurface] = []
	if proxy == null:
		return out
	var mirrored: bool = bool(piece["mirror"])
	var yaw: float = float(piece["yaw"])
	var origin: Vector3 = piece["pos"] as Vector3
	for surf: WorldCitySurfaceData in proxy.surfaces:
		out.append(TraversalSurface.make(origin + _to_world(surf.center, mirrored, yaw), surf.size, yaw))
	return out


static func _to_world(local: Vector3, mirrored: bool, yaw: float) -> Vector3:
	var p: Vector3 = local
	if mirrored:
		p.x = -p.x
	return p.rotated(Vector3.UP, yaw)
