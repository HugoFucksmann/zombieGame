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


func begin(new_style: TraversalMotion.Style, from_pos: Vector3, to_pos: Vector3, new_peak_y: float, new_duration: float) -> void:
	style = new_style
	start = from_pos
	end = to_pos
	peak_y = new_peak_y
	progress = 0.0
	duration = new_duration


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
		"vault_progress": progress,
		"vault_duration": duration,
	}


func from_dict(data: Dictionary, default_peak_y: float) -> void:
	start = _vec(data.get("vault_start", []))
	end = _vec(data.get("vault_end", []))
	peak_y = float(data.get("vault_peak_y", default_peak_y))
	style = TraversalMotion.Style.STEP_OVER if bool(data.get("vault_graceful", false)) else TraversalMotion.Style.TUMBLE
	progress = clampf(float(data.get("vault_progress", 0.0)), 0.0, 1.0)
	duration = maxf(0.0, float(data.get("vault_duration", 0.0)))


static func _vec(a: Variant) -> Vector3:
	var arr: Array = a as Array if a is Array else []
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
