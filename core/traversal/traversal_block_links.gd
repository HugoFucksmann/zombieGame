class_name TraversalBlockLinks
extends RefCounted

## Enlaces de un bloque macizo (caja, contenedor, plataforma): izado desde el suelo y caída desde la cubierta por cada
## lado, repartidos a lo largo de la cara para que siempre haya uno al alcance. Función pura: quien conoce la
## geometría (mundo, escena) la llama y publica el resultado por `traversal_changed`.

## Más alto que esto no se ofrece izado (el mayor alcance de los arquetipos es 2,6 m).
const MAX_MANTLE_HEIGHT_M: float = 2.6
## Más alto que esto tampoco se ofrece caída.
const MAX_DROP_HEIGHT_M: float = 4.0
## Por debajo es un escalón: se pasa caminando.
const MIN_HEIGHT_M: float = 0.45
## Cubierta mínima (m, en cada eje) para que quepa alguien arriba.
const MIN_TOP_SIZE_M: float = 0.9
## Separación entre enlaces a lo largo de una cara (menor que el alcance del [E]).
const SPACING_M: float = 1.5
## Distancias a la cara: pie del izado fuera, salida del izado y borde de caída dentro, aterrizaje de la caída fuera.
const GROUND_OUT_M: float = 0.7
const TOP_IN_M: float = 0.5
const DROP_EDGE_IN_M: float = 0.3
const DROP_LAND_OUT_M: float = 1.0

## Caras: +X, -X, +Z, -Z (en el marco local del bloque).
const SIDE_POS_X: int = 1
const SIDE_NEG_X: int = 2
const SIDE_POS_Z: int = 4
const SIDE_NEG_Z: int = 8
const ALL_SIDES: int = 15


## `base`: centro de la cara inferior (a ras del suelo). `size`: ancho X, alto Y, fondo Z locales. `yaw`: giro en Y.
## `sides`: máscara de caras a enlazar (p. ej. sin la cara de una rampa o pegada a una pared).
static func for_block(base: Vector3, size: Vector3, yaw: float = 0.0, sides: int = ALL_SIDES) -> Array[TraversalLink]:
	var out: Array[TraversalLink] = []
	var h: float = size.y
	if h < MIN_HEIGHT_M or h > MAX_DROP_HEIGHT_M or size.x < MIN_TOP_SIZE_M or size.z < MIN_TOP_SIZE_M:
		return out
	var top_y: float = base.y + h
	var basis := Basis(Vector3.UP, yaw)
	var faces: Array[Dictionary] = [
		{"mask": SIDE_POS_X, "n": Vector3.RIGHT, "half_depth": size.x * 0.5, "len": size.z},
		{"mask": SIDE_NEG_X, "n": Vector3.LEFT, "half_depth": size.x * 0.5, "len": size.z},
		{"mask": SIDE_POS_Z, "n": Vector3.BACK, "half_depth": size.z * 0.5, "len": size.x},
		{"mask": SIDE_NEG_Z, "n": Vector3.FORWARD, "half_depth": size.z * 0.5, "len": size.x},
	]
	for face: Dictionary in faces:
		if (sides & int(face["mask"])) == 0:
			continue
		var n_local: Vector3 = face["n"]
		var n: Vector3 = basis * n_local
		var along: Vector3 = basis * Vector3(n_local.z, 0.0, -n_local.x)
		var half_depth: float = float(face["half_depth"])
		var face_len: float = float(face["len"])
		var count: int = maxi(1, ceili((face_len - 0.6) / SPACING_M))
		for k: int in count:
			var t: float = 0.0 if count == 1 else lerpf(-0.5, 0.5, float(k) / float(count - 1)) * (face_len - 0.8)
			var on_face: Vector3 = base + n * half_depth + along * t
			var top_in: Vector3 = Vector3(on_face.x, top_y, on_face.z) - n * minf(TOP_IN_M, half_depth)
			if h <= MAX_MANTLE_HEIGHT_M:
				out.append(TraversalLink.crossing(TraversalLink.Kind.MANTLE, on_face + n * GROUND_OUT_M, top_in, top_y, false))
			var edge: Vector3 = Vector3(on_face.x, top_y, on_face.z) - n * minf(DROP_EDGE_IN_M, half_depth)
			out.append(TraversalLink.crossing(TraversalLink.Kind.DROP, edge, on_face + n * DROP_LAND_OUT_M, top_y, false))
	return out


## Cubierta del bloque como superficie elevada (para la simulación sin física).
static func top_surface(base: Vector3, size: Vector3, yaw: float = 0.0) -> TraversalSurface:
	return TraversalSurface.make(base + Vector3(0.0, size.y, 0.0), Vector2(size.x, size.z), yaw)
