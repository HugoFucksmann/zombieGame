class_name InteriorSpec
extends RefCounted

## Pedido de interior: lo arma quien abre la puerta (mundo/ciudad) y lo consume `InteriorController`.
## Con la misma spec (misma `interior_seed`) el interior sale idéntico siempre.

var interior_id: StringName = &""
## Chunk del edificio exterior: ahí se persisten los deltas (botín tomado, etc.) en `WorldChunkService`.
var chunk_coord: Vector2i = Vector2i.ZERO
## `house`, `building`, `shop`, `industrial`, `farm` (ver `InteriorLayoutLogic.KIND_RULES`).
var kind: StringName = &"house"
## Huella aproximada del edificio exterior (m, x/z). Solo orienta el tamaño; el interior es independiente.
var footprint_m: Vector2 = Vector2(10.0, 8.0)
## Plantas sobre el suelo. 0 = automático según el tipo.
var floors: int = 0
## Sótano: -1 = automático, 0 = no, 1 = sí.
var basement: int = -1
var interior_seed: int = 0
var danger_tier: int = 0
## Lado de la huella donde cae la puerta: 0 = +Z, 1 = -Z, 2 = +X, 3 = -X.
var entrance_side: int = 0
## Dónde reaparece el jugador al salir (mundo exterior) y hacia dónde mira (yaw de Godot: frente = -Z).
var return_position: Vector3 = Vector3.ZERO
var return_yaw: float = 0.0


static func make(
	p_id: StringName, p_chunk: Vector2i, p_kind: StringName, p_footprint_m: Vector2, p_seed: int,
	p_danger_tier: int = 0, p_entrance_side: int = 0, p_return_position: Vector3 = Vector3.ZERO, p_return_yaw: float = 0.0
) -> InteriorSpec:
	var spec := InteriorSpec.new()
	spec.interior_id = p_id
	spec.chunk_coord = p_chunk
	spec.kind = p_kind
	spec.footprint_m = p_footprint_m
	spec.interior_seed = p_seed
	spec.danger_tier = p_danger_tier
	spec.entrance_side = clampi(p_entrance_side, 0, 3)
	spec.return_position = p_return_position
	spec.return_yaw = p_return_yaw
	return spec
