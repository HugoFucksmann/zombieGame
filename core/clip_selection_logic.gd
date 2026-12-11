class_name ClipSelectionLogic
extends RefCounted

## Lógica pura (sin nodos) para elegir clips de locomoción del jugador. Convención de ejes: `vx` = velocidad local
## hacia la derecha, `vz` = velocidad local hacia atrás (frente = -Z), igual que `HumanoidActorVisual3D.step_motion`.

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


## Clip de pie/quieto según postura de arma ("rifle", "pistol", "melee", "unarmed").
static func idle_clip(crouching: bool, aiming: bool, stance: String = "rifle") -> StringName:
	if crouching:
		if stance == "pistol":
			return &"pistol/pistol_kneeling_idle"
		return StringName("%s/idle_crouching_aiming" % PACK) if aiming else StringName("%s/idle_crouching" % PACK)
	match stance:
		"pistol":
			return &"pistol/pistol_aim" if aiming else &"pistol/pistol_idle"
		"sniper":
			return &"basic_shooter/rifle_aiming_idle" if aiming else StringName("%s/idle" % PACK)
		"melee":
			return &"loose/neutral_idle"
		"unarmed":
			return &"loose/idle"
		_:
			return StringName("%s/idle_aiming" % PACK) if aiming else StringName("%s/idle" % PACK)


## Clips de muerte posibles según la postura de arma (se elige uno por muerte; el índice se reduce con módulo).
static func death_clips(stance: String) -> Array[StringName]:
	if stance == "melee" or stance == "unarmed":
		return [
			&"pro_longbow/standing_death_forward_01", &"pro_longbow/standing_death_backward_01", &"pro_rifle/death_from_right",
			&"pro_melee/flying_back_death", &"pro_melee/shoulder_hit_and_fall",
		]
	return [
		&"pro_rifle/death_from_the_front", &"pro_rifle/death_from_the_back", &"pro_rifle/death_from_right",
		&"pro_rifle/death_from_front_headshot", &"pro_rifle/death_from_back_headshot",
	]


static func pick_death_clip(stance: String, pick: int) -> StringName:
	var clips: Array[StringName] = death_clips(stance)
	return clips[posmod(pick, clips.size())]


## Clip de locomoción según postura de arma y dirección; cae a `pro_rifle` si no hay equivalente.
static func locomotion_clip(
	speed: float,
	vx: float,
	vz: float,
	crouching: bool,
	sprinting: bool,
	aiming: bool,
	stance: String = "rifle"
) -> StringName:
	var dir: String = direction_suffix(vx, vz)
	var gait: String = gait_name(speed, crouching, sprinting, aiming)
	if not crouching and not sprinting:
		if stance == "pistol":
			var p_clip: StringName = _pistol_loco_clip(gait == "run", dir)
			if p_clip != &"":
				return p_clip
		elif stance == "melee" or stance == "unarmed":
			var m_clip: StringName = _unarmed_loco_clip(gait == "run", dir)
			if m_clip != &"":
				return m_clip
	if crouching and (stance == "melee" or stance == "unarmed") and dir == "forward":
		return &"pro_longbow/crouched_walk"
	return StringName("%s/%s_%s" % [PACK, gait, dir])


## Clip de recarga (tren superior) según la postura de arma.
static func reload_clip(stance: String) -> StringName:
	return &"pistol/pistol_reload" if stance == "pistol" else &"basic_shooter/reloading"


## Clip de disparo (tren superior) según la postura de arma.
static func fire_clip(stance: String) -> StringName:
	return &"pistol/pistol_shoot" if stance == "pistol" else &"basic_shooter/firing_rifle"


static func _pistol_loco_clip(is_run: bool, dir: String) -> StringName:
	if dir == "left" or dir == "right":
		return &"pistol/pistol_strafe_2" if is_run else &"pistol/pistol_strafe"
	if dir.begins_with("backward"):
		return &"pistol/pistol_run_backward" if is_run else &"pistol/pistol_walk_backward"
	return &"pistol/pistol_run" if is_run else &"pistol/pistol_walk"


static func _unarmed_loco_clip(is_run: bool, dir: String) -> StringName:
	var prefix: String = "pro_longbow/standing_run_" if is_run else "pro_longbow/standing_walk_"
	if dir.begins_with("backward"):
		return StringName(prefix + "back")
	if dir == "left" or dir == "right":
		return StringName(prefix + dir)
	return StringName(prefix + "forward")


## Clip de esquive según la dirección dominante del movimiento.
static func dodge_clip(vx: float, vz: float) -> StringName:
	var forward: float = -vz
	if absf(vx) > absf(forward):
		return &"pro_longbow/standing_dodge_right" if vx > 0.0 else &"pro_longbow/standing_dodge_left"
	return &"pro_longbow/standing_dodge_forward" if forward >= 0.0 else &"pro_longbow/standing_dodge_backward"


## Clip del jugador durante un cruce por enlace de traversal. `drop_height`: desnivel de una caída.
static func traversal_clip(style: TraversalMotion.Style, drop_height: float) -> StringName:
	match style:
		TraversalMotion.Style.LADDER:
			return &"loose/climbing_ladder"
		TraversalMotion.Style.MANTLE:
			return &"loose/hanging_idle"
		TraversalMotion.Style.DROP:
			return &"loose/fall_high_pj" if drop_height > 1.3 else &"loose/jump_over_pj"
	return &"loose/jump_over_pj"
