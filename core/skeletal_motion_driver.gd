class_name SkeletalMotionDriver
extends RefCounted

## Animación procedural para un personaje con `Skeleton3D` humanoide (ver `SkeletonPoseDriver`).
## Misma API de eventos que `HumanoidMotionDriver` (recoil, stagger, footstep) pero sobre huesos.
## Todas las rotaciones están en ejes del esqueleto (frente = +Z): extremidades hacia adelante = -X;
## tronco/cabeza inclinados hacia adelante = +X; aducción del brazo derecho = +Z, del izquierdo = -Z.

var anim_phase: float = 0.0
var crouch_alpha: float = 0.0
var shot_recoil: float = 0.0
var hurt_stagger: float = 0.0
var footstep_triggered: bool = false

var _pose: SkeletonPoseDriver
var _prev_stride_sin: float = 0.0
var _stagger_side: float = 1.0
var _move_blend: float = 0.0
var _aim_alpha: float = 0.0
var _reload_alpha: float = 0.0
var _lean: float = 0.0
var _bank: float = 0.0


func _init(pose_driver: SkeletonPoseDriver) -> void:
	_pose = pose_driver


func trigger_shot_recoil(strength: float = 1.0) -> void:
	shot_recoil = clampf(shot_recoil + 0.35 * strength, 0.0, 1.0)


func trigger_stagger(strength: float = 1.0) -> void:
	hurt_stagger = clampf(maxf(hurt_stagger, 0.75 * strength), 0.0, 1.2)
	_stagger_side = -_stagger_side


func step(delta: float, state: Dictionary) -> void:
	footstep_triggered = false
	if delta <= 0.0:
		return

	var flat_speed: float = float(state.get("flat_speed", 0.0))
	var local_vx: float = float(state.get("local_vel_x", 0.0))
	var is_aiming: bool = bool(state.get("is_aiming", false))
	var is_crouching: bool = bool(state.get("is_crouching", false))
	var is_sprinting: bool = bool(state.get("is_sprinting", false))
	var is_dodging: bool = bool(state.get("is_dodging", false))
	var is_reloading: bool = bool(state.get("is_reloading", false))
	var melee_t: float = float(state.get("melee_swing_t", 0.0))

	shot_recoil = maxf(0.0, shot_recoil - 7.5 * delta)
	hurt_stagger = maxf(0.0, hurt_stagger - 5.2 * delta)

	var target_crouch: float = 1.0 if (is_crouching or is_dodging) else 0.0
	crouch_alpha = MathUtils.damp_float(crouch_alpha, target_crouch, 14.0 if is_dodging else 11.0, delta)

	var stride_rate: float = maxf(1.5, flat_speed * (2.35 if is_sprinting else 2.05))
	anim_phase += delta * stride_rate
	var s: float = sin(anim_phase)
	var c: float = cos(anim_phase)
	if flat_speed > 0.9 and not is_dodging:
		if (_prev_stride_sin <= 0.0 and s > 0.0) or (_prev_stride_sin >= 0.0 and s < 0.0):
			footstep_triggered = true
	_prev_stride_sin = s

	_move_blend = MathUtils.damp_float(_move_blend, clampf(flat_speed / 5.2, 0.0, 1.45), 10.0, delta)
	_aim_alpha = MathUtils.damp_float(_aim_alpha, 1.0 if (is_aiming and melee_t <= 0.0) else 0.0, 16.0, delta)
	_reload_alpha = MathUtils.damp_float(_reload_alpha, 1.0 if is_reloading else 0.0, 12.0, delta)
	var mb: float = _move_blend
	var crouch: float = crouch_alpha

	_pose.clear()

	# --- piernas (más corta la zancada agachado) ---------------------------------------------
	var swing: float = deg_to_rad(34.0 if not is_crouching else 22.0) * mb
	if is_dodging:
		_pose.add_rotation(&"LeftUpperLeg", Vector3.RIGHT, -deg_to_rad(40.0))
		_pose.add_rotation(&"RightUpperLeg", Vector3.RIGHT, deg_to_rad(25.0))
	else:
		_pose.add_rotation(&"LeftUpperLeg", Vector3.RIGHT, -s * swing)
		_pose.add_rotation(&"RightUpperLeg", Vector3.RIGHT, s * swing)
	var knee_l: float = maxf(0.0, c) * deg_to_rad(58.0) * minf(mb, 1.2)
	var knee_r: float = maxf(0.0, -c) * deg_to_rad(58.0) * minf(mb, 1.2)
	_pose.add_rotation(&"LeftLowerLeg", Vector3.RIGHT, knee_l)
	_pose.add_rotation(&"RightLowerLeg", Vector3.RIGHT, knee_r)
	_pose.add_rotation(&"LeftFoot", Vector3.RIGHT, -knee_l * 0.35)
	_pose.add_rotation(&"RightFoot", Vector3.RIGHT, -knee_r * 0.35)

	# --- agachado ----------------------------------------------------------------------------
	_pose.add_rotation(&"LeftUpperLeg", Vector3.RIGHT, -deg_to_rad(62.0) * crouch)
	_pose.add_rotation(&"RightUpperLeg", Vector3.RIGHT, -deg_to_rad(62.0) * crouch)
	_pose.add_rotation(&"LeftLowerLeg", Vector3.RIGHT, deg_to_rad(105.0) * crouch)
	_pose.add_rotation(&"RightLowerLeg", Vector3.RIGHT, deg_to_rad(105.0) * crouch)
	_pose.add_rotation(&"LeftFoot", Vector3.RIGHT, -deg_to_rad(40.0) * crouch)
	_pose.add_rotation(&"RightFoot", Vector3.RIGHT, -deg_to_rad(40.0) * crouch)
	var bob: float = absf(c) * 0.022 * mb
	_pose.set_root_offset(Vector3(0.0, -0.46 * crouch - 0.012 * mb + bob * (1.0 - crouch), -0.08 * crouch))

	# --- inclinación del tronco ---------------------------------------------------------------
	var lean_target: float = 0.06 * mb + (0.20 if (is_sprinting and mb > 0.3) else 0.0) + 0.30 * crouch
	var bank_target: float = clampf(local_vx * 0.022, -0.14, 0.14)
	if is_dodging:
		lean_target = 0.32
		bank_target = clampf(local_vx * 0.032, -0.34, 0.34)
	if is_aiming and not is_dodging:
		lean_target = 0.04 + 0.12 * crouch
		bank_target *= 0.7
	_lean = MathUtils.damp_float(_lean, lean_target, 11.0, delta)
	_bank = MathUtils.damp_float(_bank, bank_target, 11.0, delta)
	var stagger_x: float = hurt_stagger * 0.26
	var stagger_z: float = hurt_stagger * 0.20 * _stagger_side
	var breath: float = sin(anim_phase * 0.45) * 0.02
	var torso_x: float = _lean + breath - stagger_x - shot_recoil * 0.12
	_pose.add_rotation(&"Spine", Vector3.RIGHT, torso_x * 0.55)
	_pose.add_rotation(&"Chest", Vector3.RIGHT, torso_x * 0.45)
	_pose.add_rotation(&"Head", Vector3.RIGHT, -torso_x * 0.55 - 0.05 * crouch)  # la cabeza compensa para mirar al frente
	_pose.add_rotation(&"Spine", Vector3.BACK, (_bank + stagger_z) * 0.55)
	_pose.add_rotation(&"Chest", Vector3.BACK, (_bank + stagger_z) * 0.45)
	var twist: float = -s * deg_to_rad(5.0) * mb * (1.0 - _aim_alpha)
	_pose.add_rotation(&"Spine", Vector3.UP, twist)
	_pose.add_rotation(&"Chest", Vector3.UP, twist * 0.8)
	_pose.add_rotation(&"Head", Vector3.UP, -twist * 1.2)

	# --- brazos --------------------------------------------------------------------------------
	var arm_amp: float = deg_to_rad(26.0) * mb * (0.7 if is_crouching else 1.0)
	var relaxed: float = deg_to_rad(16.0)  # acerca los brazos al cuerpo respecto de la pose A
	var r_x: float = -s * arm_amp  # contrafase: brazo derecho adelante con pierna izquierda atrás
	var l_x: float = s * arm_amp
	var r_y: float = 0.0
	var l_y: float = 0.0
	var r_elbow: float = -deg_to_rad(10.0 + 14.0 * maxf(0.0, s)) * minf(mb, 1.0)
	var l_elbow: float = -deg_to_rad(10.0 + 14.0 * maxf(0.0, -s)) * minf(mb, 1.0)
	var adduct: float = relaxed

	if melee_t > 0.0:
		var arc: float = sin(melee_t * PI)
		r_x = -lerpf(0.5, 2.35, arc)
		r_y = 0.5 * arc
		l_x = -0.38 * arc
		r_elbow = -deg_to_rad(30.0) * (1.0 - arc)
		adduct = lerpf(relaxed, 0.0, arc)
	elif _reload_alpha > 0.02:
		var reload_bob: float = sin(anim_phase * 2.2) * 0.10
		r_x = lerpf(r_x, -(0.95 + reload_bob), _reload_alpha)
		l_x = lerpf(l_x, -(1.05 - reload_bob), _reload_alpha)
		r_y = lerpf(r_y, 0.40, _reload_alpha)
		l_y = lerpf(l_y, -0.45, _reload_alpha)
		r_elbow = lerpf(r_elbow, -deg_to_rad(55.0), _reload_alpha)
		l_elbow = lerpf(l_elbow, -deg_to_rad(65.0), _reload_alpha)
		adduct = lerpf(relaxed, 0.0, _reload_alpha)
	if _aim_alpha > 0.02:
		var kick: float = shot_recoil * 0.22
		r_x = lerpf(r_x, -(1.40 - kick), _aim_alpha)
		l_x = lerpf(l_x, -(1.30 - kick * 0.7), _aim_alpha)
		r_y = lerpf(r_y, 0.24, _aim_alpha)
		l_y = lerpf(l_y, -0.62, _aim_alpha)
		r_elbow = lerpf(r_elbow, -deg_to_rad(18.0), _aim_alpha)
		l_elbow = lerpf(l_elbow, -deg_to_rad(52.0), _aim_alpha)
		adduct = lerpf(adduct, 0.0, _aim_alpha)

	# derecho = lado -X del esqueleto, izquierdo = +X
	_pose.add_rotation(&"RightUpperArm", Vector3.BACK, adduct)
	_pose.add_rotation(&"LeftUpperArm", Vector3.BACK, -adduct)
	_pose.add_rotation(&"RightUpperArm", Vector3.RIGHT, r_x)
	_pose.add_rotation(&"LeftUpperArm", Vector3.RIGHT, l_x)
	_pose.add_rotation(&"RightUpperArm", Vector3.UP, r_y)
	_pose.add_rotation(&"LeftUpperArm", Vector3.UP, l_y)
	_pose.add_rotation(&"RightLowerArm", Vector3.RIGHT, r_elbow)
	_pose.add_rotation(&"LeftLowerArm", Vector3.RIGHT, l_elbow)

	_pose.apply()
