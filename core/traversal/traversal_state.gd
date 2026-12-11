class_name TraversalState
extends RefCounted

## Estado de un cruce cinemático en curso (vault, paso, vuelco; luego trepa y escaleras). Lo lleva cualquier actor
## y lo avanza `step`. No conoce escenas ni tipos de actor.

var style: TraversalMotion.Style = TraversalMotion.Style.TUMBLE
var start: Vector3 = Vector3.ZERO
var end: Vector3 = Vector3.ZERO
## Altura de referencia de la curva (borde del obstáculo o cima del arco, según `style`).
var peak_y: float = 0.0
var progress: float = 0.0
var duration: float = 0.0

## Escaleras verticales: segundos de montaje/desmontaje y velocidad de trepa (m/s).
const LADDER_MOUNT_SEC: float = 0.9
const LADDER_SPEED_MPS: float = 1.4
## Caída controlada: tiempo base del salto hacia fuera.
const DROP_BASE_SEC: float = 0.35


func begin(new_style: TraversalMotion.Style, from_pos: Vector3, to_pos: Vector3, new_peak_y: float, new_duration: float) -> void:
	style = new_style
	start = from_pos
	end = to_pos
	peak_y = new_peak_y
	progress = 0.0
	duration = new_duration


## Inicia el cruce de un enlace desde `actor_pos`. `vault_base_sec`: duración base de un vault del actor.
func begin_link(link: TraversalLink, reverse: bool, actor_pos: Vector3, vault_base_sec: float) -> void:
	var entry: Vector3 = link.to_pos if reverse else link.from_pos
	var exit_pos: Vector3 = link.from_pos if reverse else link.to_pos
	var edge_h: float = maxf(0.0, link.edge_height(reverse))
	var start_pos: Vector3 = actor_pos
	var new_style: TraversalMotion.Style = TraversalMotion.Style.ARC
	var new_peak: float = link.edge_y + 0.25
	var secs: float = vault_base_sec * (0.55 + 0.30 * edge_h)
	match link.kind:
		TraversalLink.Kind.MANTLE:
			new_style = TraversalMotion.Style.MANTLE
			new_peak = link.edge_y
		TraversalLink.Kind.LADDER:
			# Se monta desde el pie (o la cima) exacto de la escalera y la recorre a ritmo constante.
			new_style = TraversalMotion.Style.LADDER
			start_pos = entry
			new_peak = maxf(entry.y, exit_pos.y)
			secs = LADDER_MOUNT_SEC + link.height() / LADDER_SPEED_MPS
		TraversalLink.Kind.DROP:
			new_style = TraversalMotion.Style.DROP
			new_peak = actor_pos.y
			secs = DROP_BASE_SEC + sqrt(2.0 * link.height() / 9.8)
	begin(new_style, start_pos, exit_pos, new_peak, maxf(0.35, secs))


## Yaw (rad, convención del proyecto: frente = -Z) con que se mira al cruzar de `entry` a `exit_pos`.
static func yaw_for(entry: Vector3, exit_pos: Vector3, fallback: float) -> float:
	var dir := Vector3(exit_pos.x - entry.x, 0.0, exit_pos.z - entry.z)
	return atan2(-dir.x, -dir.z) if dir.length_squared() > 0.001 else fallback


func clear() -> void:
	style = TraversalMotion.Style.TUMBLE
	progress = 0.0
	duration = 0.0


## Cruce controlado: sin vuelco ni caída al aterrizar (todo menos el vuelco).
func is_graceful() -> bool:
	return style != TraversalMotion.Style.TUMBLE


func is_active() -> bool:
	return duration > 0.0


## Avanza `dt` segundos; devuelve true al completarse.
func step(dt: float) -> bool:
	progress = minf(1.0, progress + dt / maxf(0.20, duration))
	return progress >= 1.0


func position() -> Vector3:
	return TraversalMotion.position_at(style, start, end, peak_y, progress)


func to_dict() -> Dictionary:
	return {
		"vault_start": [start.x, start.y, start.z],
		"vault_end": [end.x, end.y, end.z],
		"vault_peak_y": peak_y,
		"vault_graceful": is_graceful(),
		"vault_style": int(style),
		"vault_progress": progress,
		"vault_duration": duration,
	}


func from_dict(data: Dictionary, default_peak_y: float) -> void:
	start = _vec(data.get("vault_start", []))
	end = _vec(data.get("vault_end", []))
	peak_y = float(data.get("vault_peak_y", default_peak_y))
	var raw_style: int = int(data.get("vault_style", -1))
	if raw_style in TraversalMotion.Style.values():
		style = raw_style as TraversalMotion.Style
	else:
		# Guardados antiguos solo traían `vault_graceful`.
		style = TraversalMotion.Style.STEP_OVER if bool(data.get("vault_graceful", false)) else TraversalMotion.Style.TUMBLE
	progress = clampf(float(data.get("vault_progress", 0.0)), 0.0, 1.0)
	duration = maxf(0.0, float(data.get("vault_duration", 0.0)))


static func _vec(a: Variant) -> Vector3:
	var arr: Array = a as Array if a is Array else []
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
