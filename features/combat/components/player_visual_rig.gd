class_name PlayerVisualRig
extends Node3D

## Presentación 3D del superviviente activo:
## - Construye y tiñe el rig humanoide y piezas de armadura equipadas.
## - Adjunta armas activas, controla visibilidad entre exploración/apuntado y el haz de linterna.
## - Conduce la animación procedural (caminar, sprint, sigilo, esquive, retroceso y tambaleo).

var _rig: Dictionary = {}
var _hand_mount: Node3D
var _back_mount: Node3D
var _muzzle_marker: Marker3D
var _weapon_meshes: Dictionary = {}
var _flashlight: SpotLight3D
## Modelo `.glb` con esqueleto humanoide. Si no existe o falla, se usa el rig procedural de cajas.
const SKELETAL_MODEL_PATH: String = "res://assets/models_v3/characters/breacher_rigged.glb"

var _skeletal: SkeletalCharacterRig
var _skeletal_driver: SkeletalMotionDriver
## Si hay librerías de clips (assets/animations/libs) se anima con clips Mixamo; si no, con el driver procedural.
const USE_CLIPS: bool = true
const CLIP_LIBS: Array[String] = ["pro_rifle", "pro_longbow", "basic_shooter", "pistol"]
var _clip_driver: ClipMotionDriver
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _motion_state: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_skeletal = SkeletalCharacterRig.try_build(self, SKELETAL_MODEL_PATH)
	if _skeletal != null:
		_skeletal_driver = SkeletalMotionDriver.new(_skeletal.pose)
		if USE_CLIPS and ResourceLoader.exists(ClipMotionDriver.LIB_DIR + CLIP_LIBS[0] + ".res"):
			_clip_driver = ClipMotionDriver.new(_skeletal.model, CLIP_LIBS)
			# En la pose de apuntado con rifle el arma debe quedar horizontal apuntando al frente (-Z), agarrada por la mano derecha.
			_clip_driver.pose_reference(&"pro_rifle/idle_aiming")
			_skeletal.calibrate_follower(_skeletal.hand_mount, Basis.IDENTITY, Vector3(0.0, 0.0, -0.05))
		_hand_mount = _skeletal.hand_mount
		_back_mount = _skeletal.back_mount
		_muzzle_marker = _skeletal.muzzle
		_flashlight = _make_flashlight()
		_skeletal.flashlight_mount.add_child(_flashlight)
		return
	_rig = HumanoidRigBuilder.build_survivor_rig(self, Color(0.24, 0.33, 0.42, 1.0))
	_hand_mount = _rig["hand_mount"] as Node3D
	_back_mount = _rig["back_mount"] as Node3D
	_muzzle_marker = _rig["muzzle"] as Marker3D

	var torso := _rig["torso"] as Node3D
	_flashlight = _make_flashlight()
	_flashlight.position = Vector3(-0.22, 0.46, -0.18)
	torso.add_child(_flashlight)


func _make_flashlight() -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = Color(0.98, 0.94, 0.84, 1.0)
	light.light_energy = 1.65
	light.spot_range = 28.0
	light.spot_angle = 34.0
	light.spot_attenuation = 1.15
	light.shadow_enabled = false
	return light


func get_forward_dir() -> Vector3:
	return -global_basis.z


func get_muzzle_marker() -> Marker3D:
	_ensure_built()
	return _muzzle_marker


func get_yaw() -> float:
	return rotation.y


func set_yaw(yaw_rad: float) -> void:
	rotation.y = yaw_rad


func damp_yaw(target_yaw: float, speed: float, delta: float) -> void:
	rotation.y = MathUtils.damp_angle(rotation.y, target_yaw, speed, delta)


func apply_armor(equipped_armor_ids: Dictionary) -> void:
	_ensure_built()
	if not _rig.is_empty():
		HumanoidRigBuilder.apply_equipped_armor(_rig, equipped_armor_ids)


func apply_tint(tint_col: Color) -> void:
	_ensure_built()
	if not _rig.is_empty():
		HumanoidRigBuilder.set_rig_tint(_rig, tint_col)
		_motion_driver.set_base_tint(tint_col)


func rebuild_weapons(
	ranged_id: StringName,
	melee_id: StringName,
	active_mods: Dictionary,
	holding_ranged: bool
) -> void:
	_ensure_built()
	_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
		_hand_mount,
		_back_mount,
		_muzzle_marker,
		ranged_id,
		melee_id,
		_weapon_meshes,
		active_mods,
		_skeletal != null
	)
	sync_weapon_visibility(holding_ranged)


func sync_weapon_visibility(holding_ranged: bool) -> void:
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, holding_ranged)


func trigger_shot_recoil(amount: float) -> void:
	_motion_driver.trigger_shot_recoil(amount)
	if _skeletal_driver != null:
		_skeletal_driver.trigger_shot_recoil(amount)
	if _clip_driver != null:
		_clip_driver.trigger_shot_recoil(amount)


func trigger_stagger(amount: float) -> void:
	_motion_driver.trigger_stagger(amount)
	if _skeletal_driver != null:
		_skeletal_driver.trigger_stagger(amount)
	if _clip_driver != null:
		_clip_driver.trigger_stagger(amount)


func step_motion(
	delta: float,
	flat_velocity: Vector3,
	is_aiming: bool,
	is_crouching: bool,
	is_sprinting: bool,
	is_dodging: bool,
	is_reloading: bool,
	melee_swing_t: float
) -> void:
	_ensure_built()
	var local_vx: float = flat_velocity.dot(global_basis.x)
	var local_vz: float = flat_velocity.dot(global_basis.z)
	_motion_state["flat_speed"] = Vector2(flat_velocity.x, flat_velocity.z).length()
	_motion_state["local_vel_x"] = local_vx
	_motion_state["local_vel_z"] = local_vz
	_motion_state["is_aiming"] = is_aiming
	_motion_state["is_crouching"] = is_crouching
	_motion_state["is_sprinting"] = is_sprinting
	_motion_state["is_dodging"] = is_dodging
	_motion_state["is_reloading"] = is_reloading
	_motion_state["melee_swing_t"] = melee_swing_t
	if _clip_driver != null:
		_clip_driver.step(delta, _motion_state)
		_skeletal.update_mounts()
	elif _skeletal != null:
		_skeletal_driver.step(delta, _motion_state)
		_skeletal.update_mounts()
	else:
		_motion_driver.step(_rig, delta, _motion_state)


func update_flashlight(flashlight_on: bool, is_aiming: bool, has_laser: bool) -> void:
	if _flashlight == null:
		return
	_flashlight.visible = flashlight_on
	_flashlight.light_energy = (2.8 if is_aiming else 1.95) if has_laser else (2.4 if is_aiming else 1.45)
	_flashlight.spot_range = 38.0 if has_laser else 28.0
	_flashlight.spot_angle = 28.0 if has_laser else 34.0
	_flashlight.light_color = Color(1.0, 0.96, 0.88, 1.0) if has_laser else Color(0.98, 0.94, 0.84, 1.0)
