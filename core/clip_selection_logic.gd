class_name ClipSelectionLogic
extends RefCounted

## Lógica pura (sin nodos) para elegir clips de locomoción del jugador. Convención de ejes: `vx` = velocidad local
## hacia la derecha, `vz` = velocidad local hacia atrás (frente = -Z), igual que `PlayerVisualRig.step_motion`.

const PACK := "pro_rifle"
const WALK_MAX_SPEED := 4.0  # por encima (sin apuntar) se usa "run"


## Sector de 8 direcciones relativo al frente: forward, forward_left, left, backward_left, backward, …
static func direction_suffix(vx: float, vz: float) -> String:
	var angle: float = rad_to_deg(atan2(vx, -vz))  # 0 = adelante, +90 = derecha
	var abs_angle: float = absf(angle)
	var side: String = "right" if angle > 0.0 else "left"
	if abs_angle < 22.5:
		return "forward"
	if abs_angle < 67.5:
		return "forward_" + side
	if abs_angle < 112.5:
		return side
	if abs_angle < 157.5:
		return "backward_" + side
	return "backward"


## Nombre de la marcha: walk_crouching / sprint / walk / run.
static func gait_name(speed: float, crouching: bool, sprinting: bool, aiming: bool) -> String:
	if crouching:
		return "walk_crouching"
	if sprinting:
		return "sprint"
	return "walk" if (speed < WALK_MAX_SPEED or aiming) else "run"


## Clip de pie/quieto.
static func idle_clip(crouching: bool, aiming: bool) -> StringName:
	if crouching:
		return StringName("%s/idle_crouching_aiming" % PACK) if aiming else StringName("%s/idle_crouching" % PACK)
	return StringName("%s/idle_aiming" % PACK) if aiming else StringName("%s/idle" % PACK)


## Clip de esquive según la dirección dominante del movimiento.
static func dodge_clip(vx: float, vz: float) -> StringName:
	var forward: float = -vz
	if absf(vx) > absf(forward):
		return &"pro_longbow/standing_dodge_right" if vx > 0.0 else &"pro_longbow/standing_dodge_left"
	return &"pro_longbow/standing_dodge_forward" if forward >= 0.0 else &"pro_longbow/standing_dodge_backward"
