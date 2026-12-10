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


## Base diestra cuyas columnas son los ejes principales de una nube de puntos (mayor, medio y menor varianza).
## Sirve para enderezar modelos guardados con una rotación arbitraria: `basis.transposed()` los alinea con X, Y, Z.
static func principal_axes(points: PackedVector3Array) -> Basis:
	if points.size() < 4:
		return Basis.IDENTITY
	var mean := Vector3.ZERO
	for q: Vector3 in points:
		mean += q
	mean /= float(points.size())
	var cov: Array = [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for q: Vector3 in points:
		var d: Vector3 = q - mean
		for i: int in 3:
			for j: int in 3:
				cov[i][j] = float(cov[i][j]) + d[i] * d[j]
	return _jacobi_basis(cov)


## Autovectores de una matriz simétrica 3x3 (Jacobi), de mayor a menor autovalor.
static func _jacobi_basis(m: Array) -> Basis:
	var v: Array = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
	for _sweep: int in 30:
		if absf(float(m[0][1])) + absf(float(m[0][2])) + absf(float(m[1][2])) < 1e-12:
			break
		for p: int in 2:
			for q: int in range(p + 1, 3):
				var apq: float = float(m[p][q])
				if absf(apq) < 1e-15:
					continue
				var theta: float = (float(m[q][q]) - float(m[p][p])) / (2.0 * apq)
				var t: float = signf(theta) / (absf(theta) + sqrt(theta * theta + 1.0)) if theta != 0.0 else 1.0
				var c: float = 1.0 / sqrt(t * t + 1.0)
				var sn: float = t * c
				for k: int in 3:
					var akp: float = float(m[k][p])
					var akq: float = float(m[k][q])
					m[k][p] = c * akp - sn * akq
					m[k][q] = sn * akp + c * akq
				for k: int in 3:
					var apk: float = float(m[p][k])
					var aqk: float = float(m[q][k])
					m[p][k] = c * apk - sn * aqk
					m[q][k] = sn * apk + c * aqk
				for k: int in 3:
					var vkp: float = float(v[k][p])
					var vkq: float = float(v[k][q])
					v[k][p] = c * vkp - sn * vkq
					v[k][q] = sn * vkp + c * vkq
	var order: Array[int] = [0, 1, 2]
	order.sort_custom(func(a: int, b: int) -> bool: return float(m[a][a]) > float(m[b][b]))
	var cols: Array[Vector3] = []
	for idx: int in order:
		cols.append(Vector3(float(v[0][idx]), float(v[1][idx]), float(v[2][idx])).normalized())
	cols[2] = cols[0].cross(cols[1])
	return Basis(cols[0], cols[1], cols[2])
