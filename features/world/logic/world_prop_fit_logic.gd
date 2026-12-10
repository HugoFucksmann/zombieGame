class_name WorldPropFitLogic
extends RefCounted

## Ajuste puro de un modelo 3D a la caja de un obstáculo: gira 90° si su eje largo no coincide con el de la caja,
## escala uniformemente por largo y alto, y apoya la base en el fondo de la caja (origen = centro de la caja).


## `bounds`: AABB del modelo en su propio espacio; `target`: tamaño de la caja del obstáculo.
## Devuelve {"yaw": rad, "scale": float, "offset": Vector3} para aplicar como Basis(Y, yaw) * scale + offset.
static func fit(bounds: AABB, target: Vector3) -> Dictionary:
	var size: Vector3 = bounds.size
	if size.x < 0.0001 or size.y < 0.0001 or size.z < 0.0001:
		return {"yaw": 0.0, "scale": 1.0, "offset": Vector3.ZERO}
	var model_long_x: bool = size.x >= size.z
	var target_long_x: bool = target.x >= target.z
	var yaw: float = 0.0 if model_long_x == target_long_x else PI * 0.5
	var sx: float = size.x if yaw == 0.0 else size.z
	var scale: float = minf(target.x / sx, target.y / size.y)
	var rot := Basis(Vector3.UP, yaw)
	var center: Vector3 = rot * (bounds.get_center() * scale)
	var bottom: float = (bounds.position.y) * scale
	return {
		"yaw": yaw,
		"scale": scale,
		"offset": Vector3(-center.x, -target.y * 0.5 - bottom, -center.z),
	}
