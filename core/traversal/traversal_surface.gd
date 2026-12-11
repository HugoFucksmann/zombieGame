class_name TraversalSurface
extends RefCounted

## Superficie caminable elevada (cubierta de pasarela, azotea, plataforma de andamio): rectángulo orientado a una
## altura. La publica quien conoce la geometría (mundo, base) junto con sus enlaces; la usan el planificador (para saber
## qué puntos están en el mismo nivel) y la simulación sin física (para saber a qué altura camina un registro).

## Centro del rectángulo; `center.y` es la altura de la superficie.
var center: Vector3 = Vector3.ZERO
## Semitamaño en ejes locales (x, z).
var half_size: Vector2 = Vector2.ONE
var yaw: float = 0.0


static func make(surface_center: Vector3, size: Vector2, surface_yaw: float = 0.0) -> TraversalSurface:
	var s := TraversalSurface.new()
	s.center = surface_center
	s.half_size = size * 0.5
	s.yaw = surface_yaw
	return s


func height() -> float:
	return center.y


## ¿Cae `pos` (en planta) dentro del rectángulo, ampliado en `margin` m?
func contains_xz(pos: Vector3, margin: float = 0.0) -> bool:
	var local := Vector3(pos.x - center.x, 0.0, pos.z - center.z).rotated(Vector3.UP, -yaw)
	return absf(local.x) <= half_size.x + margin and absf(local.z) <= half_size.y + margin


## Radio del círculo que contiene el rectángulo (para el índice espacial).
func radius() -> float:
	return half_size.length()
