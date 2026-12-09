class_name SimLod
extends RefCounted

## Niveles de detalle de simulación para entidades del mundo abierto (mutados, hordas, comunidades).
## NEAR: Nodo completo en escena con física, colisión y actualización por frame.
## MID:  Datos en memoria + render agrupado ligero, IA a baja frecuencia, sin física.
## FAR:  Solo datos en memoria con ticks espaciados; sin render ni nodos.

enum Tier {
	NEAR = 0,
	MID = 1,
	FAR = 2,
}


static func compute_tier(distance_sq: float, near_radius_sq: float, mid_radius_sq: float) -> Tier:
	if distance_sq <= near_radius_sq:
		return Tier.NEAR
	if distance_sq <= mid_radius_sq:
		return Tier.MID
	return Tier.FAR


static func compute_tier_with_hysteresis(
	current_tier: Tier,
	distance: float,
	near_radius: float,
	mid_radius: float,
	hysteresis: float = 3.0
) -> Tier:
	## Evita cambios rápidos de nivel cuando una entidad camina justo sobre el borde.
	var margin: float = maxf(0.0, hysteresis)
	match current_tier:
		Tier.NEAR:
			if distance > near_radius + margin:
				return Tier.FAR if distance > mid_radius + margin else Tier.MID
			return Tier.NEAR
		Tier.MID:
			if distance <= near_radius - margin:
				return Tier.NEAR
			if distance > mid_radius + margin:
				return Tier.FAR
			return Tier.MID
		_:
			if distance <= near_radius - margin:
				return Tier.NEAR
			if distance <= mid_radius - margin:
				return Tier.MID
			return Tier.FAR


static func flat_distance_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz


static func flat_distance(a: Vector3, b: Vector3) -> float:
	return sqrt(flat_distance_sq(a, b))
