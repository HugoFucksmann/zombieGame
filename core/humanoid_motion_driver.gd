class_name HumanoidMotionDriver
extends RefCounted

## Capa de presentación visual desacoplada para rigs articulados (sin depender de .glb).
## Solo recibe estados de movimiento/combate y anima pivotes procedurales;
## cuando se importen esqueletos .glb con AnimationTree, se reemplaza únicamente este driver.

const BASE_TORSO_Y: float = 0.82
const CROUCH_TORSO_Y: float = 0.56
const BASE_LEG_Y: float = 0.78
const CROUCH_LEG_Y: float = 0.54

var anim_phase: float = 0.0
var crouch_alpha: float = 0.0
var shot_recoil: float = 0.0
var hurt_stagger: float = 0.0
var hurt_flash_timer: float = 0.0
var base_tint: Color = Color(0.24, 0.33, 0.42, 1.0)
var footstep_triggered: bool = false

var _prev_stride_sin: float = 0.0
var _stagger_side: float = 1.0


func set_base_tint(tint: Color) -> void:
	base_tint = tint


func trigger_shot_recoil(strength: float = 1.0) -> void:
	shot_recoil = clampf(shot_recoil + 0.35 * strength, 0.0, 1.0)


func trigger_stagger(strength: float = 1.0) -> void:
	hurt_stagger = clampf(maxf(hurt_stagger, 0.75 * strength), 0.0, 1.2)
	hurt_flash_timer = 0.14
	_stagger_side = -_stagger_side


func step(rig: Dictionary, delta: float, state: Dictionary) -> void:
	footstep_triggered = false
	if rig.is_empty() or delta <= 0.0:
		return

	var left_leg := rig.get("left_leg", null) as Node3D
	var right_leg := rig.get("right_leg", null) as Node3D
	var left_arm := rig.get("left_arm", null) as Node3D
	var right_arm := rig.get("right_arm", null) as Node3D
	var torso := rig.get("torso", null) as Node3D
	if left_leg == null or right_leg == null or left_arm == null or right_arm == null or torso == null:
		return

	var flat_speed: float = float(state.get("flat_speed", 0.0))
	var local_vx: float = float(state.get("local_vel_x", 0.0))
	var local_vz: float = float(state.get("local_vel_z", 0.0))
	var is_aiming: bool = bool(state.get("is_aiming", false))
	var is_crouching: bool = bool(state.get("is_crouching", false))
	var is_sprinting: bool = bool(state.get("is_sprinting", false))
	var is_dodging: bool = bool(state.get("is_dodging", false))
	var is_reloading: bool = bool(state.get("is_reloading", false))
	var melee_swing_t: float = float(state.get("melee_swing_t", 0.0))

	# Decaimiento de impulsos visuales
	shot_recoil = maxf(0.0, shot_recoil - 7.5 * delta)
	hurt_stagger = maxf(0.0, hurt_stagger - 5.2 * delta)
	if hurt_flash_timer > 0.0:
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - delta)
		if hurt_flash_timer <= 0.0:
			HumanoidRigBuilder.set_rig_tint(rig, base_tint)
		else:
			HumanoidRigBuilder.set_rig_tint(rig, base_tint.lerp(Color(0.95, 0.24, 0.20, 1.0), 0.72))

	# Postura agachada / esquive suave
	var target_crouch: float = 1.0 if (is_crouching or is_dodging) else 0.0
	crouch_alpha = MathUtils.damp_float(crouch_alpha, target_crouch, 14.0 if is_dodging else 11.0, delta)

	torso.position.y = lerpf(BASE_TORSO_Y, CROUCH_TORSO_Y, crouch_alpha)
	left_leg.position.y = lerpf(BASE_LEG_Y, CROUCH_LEG_Y, crouch_alpha)
	right_leg.position.y = lerpf(BASE_LEG_Y, CROUCH_LEG_Y, crouch_alpha)

	# Fase de zancada + evento visual de pisada
	var stride_rate: float = maxf(1.5, flat_speed * (2.35 if is_sprinting else 2.05))
	anim_phase += delta * stride_rate
	var cur_stride_sin: float = sin(anim_phase)
	if flat_speed > 0.9 and not is_dodging:
		if (_prev_stride_sin <= 0.0 and cur_stride_sin > 0.0) or (_prev_stride_sin >= 0.0 and cur_stride_sin < 0.0):
			footstep_triggered = true
	_prev_stride_sin = cur_stride_sin

	var move_blend: float = clampf(flat_speed / 5.2, 0.0, 1.45)
	var leg_amp: float = 0.42 if is_crouching else 0.64
	var leg_swing: float = cur_stride_sin * leg_amp * move_blend
	var crouch_hip_bias: float = 0.28 * crouch_alpha

	if is_dodging:
		left_leg.rotation.x = MathUtils.damp_float(left_leg.rotation.x, 0.52, 20.0, delta)
		right_leg.rotation.x = MathUtils.damp_float(right_leg.rotation.x, -0.45, 20.0, delta)
	else:
		left_leg.rotation.x = MathUtils.damp_float(left_leg.rotation.x, leg_swing + crouch_hip_bias, 14.0, delta)
		right_leg.rotation.x = MathUtils.damp_float(right_leg.rotation.x, -leg_swing + crouch_hip_bias, 14.0, delta)

	# Inclinación del torso: sprint, crouch, esquive, strafe, retroceso y stagger
	var forward_lean: float = 0.0
	var lateral_bank: float = 0.0
	if is_dodging:
		forward_lean = clampf(local_vz * 0.025, -0.34, 0.24)
		lateral_bank = clampf(-local_vx * 0.032, -0.34, 0.34)
	else:
		var sprint_lean: float = -0.18 if (is_sprinting and move_blend > 0.3) else (-0.05 * move_blend)
		var crouch_lean: float = -0.24 * crouch_alpha
		forward_lean = sprint_lean + crouch_lean
		lateral_bank = clampf(-local_vx * 0.022, -0.14, 0.14)

	var recoil_torso: float = shot_recoil * 0.14
	var stagger_x: float = hurt_stagger * 0.26
	var stagger_z: float = hurt_stagger * 0.20 * _stagger_side

	if melee_swing_t > 0.0:
		var swing_arc: float = sin(melee_swing_t * PI)
		torso.rotation.x = -0.22 * swing_arc + stagger_x
		torso.rotation.z = MathUtils.damp_float(torso.rotation.z, lateral_bank + stagger_z, 14.0, delta)
		right_arm.rotation.x = lerpf(0.25, 2.08, swing_arc)
		right_arm.rotation.y = lerpf(0.0, 0.56, swing_arc)
		left_arm.rotation.x = -0.38 * swing_arc
		left_arm.rotation.y = 0.0
	elif is_reloading:
		torso.rotation.x = MathUtils.damp_float(torso.rotation.x, forward_lean + stagger_x, 12.0, delta)
		torso.rotation.z = MathUtils.damp_float(torso.rotation.z, lateral_bank + stagger_z, 12.0, delta)
		var reload_bob: float = sin(anim_phase * 2.2) * 0.10
		right_arm.rotation.x = MathUtils.damp_float(right_arm.rotation.x, 0.85 + reload_bob, 14.0, delta)
		right_arm.rotation.y = MathUtils.damp_float(right_arm.rotation.y, -0.38, 14.0, delta)
		left_arm.rotation.x = MathUtils.damp_float(left_arm.rotation.x, 0.96 - reload_bob, 14.0, delta)
		left_arm.rotation.y = MathUtils.damp_float(left_arm.rotation.y, 0.42, 14.0, delta)
	elif is_aiming:
		torso.rotation.x = MathUtils.damp_float(torso.rotation.x, -0.06 - 0.14 * crouch_alpha + recoil_torso + stagger_x, 14.0, delta)
		torso.rotation.z = MathUtils.damp_float(torso.rotation.z, lateral_bank * 0.7 + stagger_z, 12.0, delta)
		var arm_kick: float = shot_recoil * 0.24
		right_arm.rotation.x = MathUtils.damp_float(right_arm.rotation.x, 1.36 + arm_kick, 22.0, delta)
		right_arm.rotation.y = MathUtils.damp_float(right_arm.rotation.y, 0.08, 18.0, delta)
		left_arm.rotation.x = MathUtils.damp_float(left_arm.rotation.x, 1.24 + arm_kick * 0.7, 22.0, delta)
		left_arm.rotation.y = MathUtils.damp_float(left_arm.rotation.y, -0.45, 18.0, delta)
	else:
		var breath: float = sin(anim_phase * 0.45) * 0.02
		torso.rotation.x = MathUtils.damp_float(torso.rotation.x, forward_lean + breath + stagger_x, 11.0, delta)
		torso.rotation.z = MathUtils.damp_float(torso.rotation.z, lateral_bank + stagger_z, 11.0, delta)
		var arm_amp: float = 0.48 if is_crouching else (0.82 if is_sprinting else 0.65)
		right_arm.rotation.x = MathUtils.damp_float(right_arm.rotation.x, -leg_swing * arm_amp - 0.12 + shot_recoil * 0.18, 13.0, delta)
		right_arm.rotation.y = MathUtils.damp_float(right_arm.rotation.y, 0.0, 12.0, delta)
		left_arm.rotation.x = MathUtils.damp_float(left_arm.rotation.x, leg_swing * arm_amp - 0.08, 13.0, delta)
		left_arm.rotation.y = MathUtils.damp_float(left_arm.rotation.y, 0.0, 12.0, delta)
