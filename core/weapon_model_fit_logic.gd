class_name WeaponModelFitLogic
extends RefCounted

## Lógica pura: calcula la transformación que lleva un modelo 3D arbitrario (orientación y escala
## desconocidas) a la convención de armas del rig: cañón/hoja hacia -Z, arriba +Y y empuñadura en el origen.
##
## Heurística de orientación:
## - eje largo del AABB = eje del arma;
## - de los otros dos, el de mayor extensión es "arriba" (cargador, empuñadura, cabeza del hacha);
## - el sentido se decide con el centroide de vértices: en armas de fuego el cañón queda del lado
##   liviano; en melee la cabeza (lado pesado) va hacia adelante. `flip` invierte el resultado.


static func compute_fit(
	aabb: AABB,
	centroid: Vector3,
	target_length: float,
	grip_t: float = 0.3,
	heavy_is_forward: bool = false,
	flip: bool = false
) -> Transform3D:
	var sizes: Array[float] = [aabb.size.x, aabb.size.y, aabb.size.z]
	var long_axis: int = _argmax(sizes, -1)
	if sizes[long_axis] <= 0.00001:
		return Transform3D.IDENTITY
	var up_axis: int = _argmax(sizes, long_axis)

	var forward_sign: float = _forward_sign(aabb, centroid, long_axis, heavy_is_forward)
	if flip:
		forward_sign = -forward_sign

	var fwd_model: Vector3 = _axis_vector(long_axis) * forward_sign
	var up_model: Vector3 = _axis_vector(up_axis)
	var back_model: Vector3 = -fwd_model
	var right_model: Vector3 = up_model.cross(back_model)
	# Basis(target->model); al ser ortonormal, su transpuesta es modelo->target
	var to_target: Basis = Basis(right_model, up_model, back_model).transposed()

	var uniform: float = target_length / sizes[long_axis]
	var rear: float = aabb.position[long_axis] if forward_sign > 0.0 else aabb.end[long_axis]
	var grip_coord: float = rear + forward_sign * clampf(grip_t, 0.0, 1.0) * sizes[long_axis]
	var grip_point: Vector3 = aabb.get_center()
	grip_point[long_axis] = grip_coord

	var scaled: Basis = to_target.scaled(Vector3.ONE * uniform)
	return Transform3D(scaled, -(scaled * grip_point))


## Distancia (en metros, ya escalada) desde la empuñadura hasta la boca/punta, hacia -Z.
static func muzzle_distance(target_length: float, grip_t: float) -> float:
	return target_length * (1.0 - clampf(grip_t, 0.0, 1.0))


static func _forward_sign(aabb: AABB, centroid: Vector3, axis: int, heavy_is_forward: bool) -> float:
	var offset: float = centroid[axis] - aabb.get_center()[axis]
	if absf(offset) < aabb.size[axis] * 0.01:
		return 1.0
	var heavy_side: float = 1.0 if offset > 0.0 else -1.0
	return heavy_side if heavy_is_forward else -heavy_side


static func _argmax(values: Array[float], skip: int) -> int:
	var best: int = -1
	for i: int in values.size():
		if i == skip:
			continue
		if best < 0 or values[i] > values[best]:
			best = i
	return best


static func _axis_vector(axis: int) -> Vector3:
	match axis:
		0: return Vector3.RIGHT
		1: return Vector3.UP
		_: return Vector3.BACK
