class_name TraversalMotion
extends RefCounted

## Curvas de movimiento cinemático para cruzar obstáculos (sin física): un único lugar compartido por mutados,
## acompañantes y, más adelante, jugador y enlaces de trepa. Funciones puras: (inicio, fin, altura, progreso) -> posición.

enum Style {
	ARC = 0,        ## Salto limpio en arco (acompañantes).
	STEP_OVER = 1,  ## Paso erguido sobre el borde, sin caída (mutados pesados).
	TUMBLE = 2,     ## Choque, remonte y vuelco con caída (mutados comunes).
	MANTLE = 3,     ## Izarse a una plataforma: sube pegado al borde y avanza encima.
	LADDER = 4,     ## Escalera vertical: sube o baja pegado a la pared, peldaño a peldaño.
	DROP = 5,       ## Caída controlada: pequeño salto hacia fuera y caída libre.
}

## Fracciones del progreso (0..1) del vuelco: choque -> remonte hasta el borde -> vuelco y caída.
const TUMBLE_IMPACT_END: float = 0.20
const TUMBLE_TOP_END: float = 0.50
## Fracción del recorrido horizontal recorrida al estar sobre el borde.
const TUMBLE_TOP_REACH: float = 0.52
## Fracciones del progreso del izado: agarre -> subida pegado al borde -> avance encima.
const MANTLE_GRAB_END: float = 0.12
const MANTLE_HOIST_END: float = 0.62
const MANTLE_LEAN: float = 0.18
## Escalera: fracciones (montar, trepar, bajarse) y separación entre peldaños.
const LADDER_MOUNT_END: float = 0.08
const LADDER_CLIMB_END: float = 0.90
const LADDER_RUNG_M: float = 0.30
## Caída: fracción inicial del salto hacia fuera y su alcance horizontal.
const DROP_HOP_END: float = 0.18
const DROP_HOP_REACH: float = 0.35


static func position_at(style: Style, start_pos: Vector3, end_pos: Vector3, peak_y: float, progress: float) -> Vector3:
	match style:
		Style.STEP_OVER:
			return step_over(start_pos, end_pos, peak_y, progress)
		Style.TUMBLE:
			return tumble(start_pos, end_pos, peak_y, progress)
		Style.MANTLE:
			return mantle(start_pos, end_pos, peak_y, progress)
		Style.LADDER:
			return ladder(start_pos, end_pos, progress)
		Style.DROP:
			return drop(start_pos, end_pos, progress)
	return arc(start_pos, end_pos, peak_y, progress)


static func arc_peak_y(start_y: float, end_y: float, barrier_top_y: float, arc_height: float) -> float:
	return maxf(start_y, maxf(end_y, barrier_top_y)) + arc_height


static func arc(start_pos: Vector3, end_pos: Vector3, peak_y: float, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var xz: Vector3 = start_pos.lerp(end_pos, t)
	var base_y: float = lerpf(start_pos.y, end_pos.y, t)
	var arc_lift: float = maxf(0.0, peak_y - base_y) * sin(t * PI)
	return Vector3(xz.x, base_y + arc_lift, xz.z)


## Paso por encima de un obstáculo de un mutado pesado: sube sin prisa hasta el borde, lo cruza y baja
## hasta el suelo sin rebote ni caída (a diferencia de `tumble`).
static func step_over(start_pos: Vector3, end_pos: Vector3, barrier_top_y: float, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var peak_y: float = maxf(barrier_top_y + 0.05, maxf(start_pos.y, end_pos.y))
	var rise: float = smoothstep(0.0, 0.38, t)
	var drop: float = smoothstep(0.62, 1.0, t)
	var y: float = lerpf(start_pos.y, peak_y, rise)
	y = lerpf(y, end_pos.y, drop)
	var h: float = smoothstep(0.12, 0.88, t)
	var xz: Vector3 = start_pos.lerp(end_pos, h)
	return Vector3(xz.x, y, xz.z)


## Trayectoria de "chocar, pasar y caer" sobre un obstáculo (sin salto balístico):
## 1) choque: se frena y rebota un poco hacia atrás, 2) remonte: sube lento hasta el borde,
## 3) vuelco: cruza el borde y 4) cae con aceleración de gravedad hasta el aterrizaje.
static func tumble(start_pos: Vector3, end_pos: Vector3, barrier_top_y: float, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var top_y: float = maxf(barrier_top_y + 0.12, maxf(start_pos.y, end_pos.y))
	var h: float
	var y: float
	if t < TUMBLE_IMPACT_END:
		h = -0.05 * sin(t / TUMBLE_IMPACT_END * PI)
		y = start_pos.y
	elif t < TUMBLE_TOP_END:
		var u: float = (t - TUMBLE_IMPACT_END) / (TUMBLE_TOP_END - TUMBLE_IMPACT_END)
		h = TUMBLE_TOP_REACH * (u * u * (3.0 - 2.0 * u))
		y = lerpf(start_pos.y, top_y, 1.0 - pow(1.0 - u, 2.0))
	else:
		var u2: float = (t - TUMBLE_TOP_END) / (1.0 - TUMBLE_TOP_END)
		h = lerpf(TUMBLE_TOP_REACH, 1.0, 1.0 - pow(1.0 - u2, 1.5))
		y = lerpf(top_y, end_pos.y, u2 * u2)
	var xz: Vector3 = start_pos.lerp(end_pos, h)
	return Vector3(xz.x, y, xz.z)


## Izado a una plataforma: breve agarre, sube casi vertical hasta el borde (`edge_y`) y luego se desplaza encima.
static func mantle(start_pos: Vector3, end_pos: Vector3, edge_y: float, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	var top_y: float = maxf(edge_y, maxf(start_pos.y, end_pos.y))
	var h: float
	var y: float
	if t < MANTLE_GRAB_END:
		h = 0.0
		y = start_pos.y
	elif t < MANTLE_HOIST_END:
		var u: float = (t - MANTLE_GRAB_END) / (MANTLE_HOIST_END - MANTLE_GRAB_END)
		h = MANTLE_LEAN * u
		y = lerpf(start_pos.y, top_y, u * u * (3.0 - 2.0 * u))
	else:
		var u2: float = (t - MANTLE_HOIST_END) / (1.0 - MANTLE_HOIST_END)
		h = lerpf(MANTLE_LEAN, 1.0, smoothstep(0.0, 1.0, u2))
		y = lerpf(top_y, end_pos.y, smoothstep(0.7, 1.0, u2))
	var xz: Vector3 = start_pos.lerp(end_pos, h)
	return Vector3(xz.x, y, xz.z)


## Escalera vertical: monta, sube (o baja) en línea recta con un leve vaivén por peldaño y se baja en el otro extremo.
## `start_pos` es el pie de la escalera (o la cima al bajar) y `end_pos` la salida.
static func ladder(start_pos: Vector3, end_pos: Vector3, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	if t < LADDER_MOUNT_END:
		return start_pos
	if t < LADDER_CLIMB_END:
		var u: float = (t - LADDER_MOUNT_END) / (LADDER_CLIMB_END - LADDER_MOUNT_END)
		var rungs: float = maxf(1.0, roundf(absf(end_pos.y - start_pos.y) / LADDER_RUNG_M))
		var bob: float = 0.025 * sin(u * rungs * TAU)
		return Vector3(start_pos.x, lerpf(start_pos.y, end_pos.y, u) + bob, start_pos.z)
	var u2: float = (t - LADDER_CLIMB_END) / (1.0 - LADDER_CLIMB_END)
	var xz: Vector3 = start_pos.lerp(end_pos, smoothstep(0.0, 1.0, u2))
	return Vector3(xz.x, end_pos.y, xz.z)


## Caída controlada: un pequeño salto hacia fuera y luego caída con gravedad hasta el aterrizaje.
static func drop(start_pos: Vector3, end_pos: Vector3, progress: float) -> Vector3:
	var t: float = clampf(progress, 0.0, 1.0)
	if t < DROP_HOP_END:
		var u: float = t / DROP_HOP_END
		var xz0: Vector3 = start_pos.lerp(end_pos, DROP_HOP_REACH * u)
		return Vector3(xz0.x, start_pos.y + 0.12 * sin(u * PI), xz0.z)
	var u2: float = (t - DROP_HOP_END) / (1.0 - DROP_HOP_END)
	var xz: Vector3 = start_pos.lerp(end_pos, lerpf(DROP_HOP_REACH, 1.0, u2))
	return Vector3(xz.x, lerpf(start_pos.y, end_pos.y, u2 * u2), xz.z)
