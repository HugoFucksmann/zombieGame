class_name WorldGround
extends RefCounted

## Punto único de altura del suelo del mundo abierto, compartido por todos los módulos (generador de chunks,
## aparición de mutados, encuentros, piezas). Hoy el suelo es plano (y = 0); al añadir relieve solo cambia esto
## y la malla/colisión del suelo de `features/world/`.

static func sample_y(_world_x: float, _world_z: float) -> float:
	return 0.0
