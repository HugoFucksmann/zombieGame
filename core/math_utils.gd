class_name MathUtils
extends RefCounted

## Utilidades matemáticas compartidas independientes de framerate.


static func damp_float(current: float, target: float, speed: float, delta: float) -> float:
	if delta <= 0.0:
		return current
	var weight: float = 1.0 - exp(-maxf(0.0, speed) * delta)
	return lerpf(current, target, weight)


static func damp_angle(current: float, target: float, speed: float, delta: float) -> float:
	if delta <= 0.0:
		return current
	var weight: float = 1.0 - exp(-maxf(0.0, speed) * delta)
	return lerp_angle(current, target, weight)


static func damp_vec3(current: Vector3, target: Vector3, speed: float, delta: float) -> Vector3:
	if delta <= 0.0:
		return current
	var weight: float = 1.0 - exp(-maxf(0.0, speed) * delta)
	return current.lerp(target, weight)


static func flat_direction(vec: Vector3) -> Vector3:
	var flat := Vector3(vec.x, 0.0, vec.z)
	if flat.length_squared() <= 0.000001:
		return Vector3.ZERO
	return flat.normalized()


static func vec3_to_array(vec: Vector3) -> Array[float]:
	return [vec.x, vec.y, vec.z]


static func array_to_vec3(raw: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if raw is Array:
		var arr := raw as Array
		if arr.size() >= 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback
