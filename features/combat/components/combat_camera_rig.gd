class_name CombatCameraRig
extends Node3D

## Rig de cámara en 3.ª persona estilo State of Decay 2/3 más cercana.
## Al apuntar (clic derecho) hace zoom sobre el hombro según el perfil del arma equipada.

@export var mouse_sensitivity: float = 0.0023
@export var min_pitch_deg: float = -58.0
@export var max_pitch_deg: float = 54.0

var logic: CombatCameraLogic = CombatCameraLogic.new()
var yaw: float = 0.0
var pitch: float = -0.18
var is_aiming: bool = false

var _pitch_pivot: Node3D
var _lateral_pivot: Node3D
var _spring_arm: SpringArm3D
var _camera: Camera3D


func _ready() -> void:
	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "PitchPivot"
	add_child(_pitch_pivot)

	_lateral_pivot = Node3D.new()
	_lateral_pivot.name = "LateralPivot"
	_pitch_pivot.add_child(_lateral_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.name = "SpringArm"
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.22
	_spring_arm.spring_length = logic.explore_distance
	_lateral_pivot.add_child(_spring_arm)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.current = true
	_camera.fov = logic.explore_fov
	_camera.far = 400.0
	_spring_arm.add_child(_camera)


func add_look_input(relative: Vector2) -> void:
	var base_scale: float = GameSettings.get_mouse_sensitivity()
	var aim_factor: float = 0.56 * (GameSettings.get_aim_sensitivity() / 0.75)
	var sens_scale: float = base_scale * lerpf(1.0, aim_factor, logic.aim_alpha)
	var y_sign: float = -1.0 if GameSettings.is_invert_y() else 1.0
	yaw -= relative.x * mouse_sensitivity * sens_scale
	pitch -= relative.y * y_sign * mouse_sensitivity * sens_scale
	pitch = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func set_weapon_profile(weapon: RangedWeaponData) -> void:
	logic.apply_weapon_profile(weapon)


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming


func add_recoil(amount: float) -> void:
	logic.add_recoil(amount)


func update_rig(delta: float, is_crouching: bool = false, flat_speed: float = 0.0, is_sprinting: bool = false) -> void:
	logic.step(delta, is_aiming, is_crouching, flat_speed, is_sprinting)
	rotation.y = yaw
	_pitch_pivot.rotation.x = clampf(pitch + logic.recoil_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_lateral_pivot.position = Vector3(logic.get_lateral_offset(), logic.get_height_offset(), 0.0)
	_spring_arm.spring_length = logic.get_distance()
	_camera.fov = logic.get_fov()
	_camera.position = logic.get_bob_offset() if GameSettings.is_camera_shake_enabled() else Vector3.ZERO


func get_aim_ray(spread_rad: float = 0.0, advance_past_point: Vector3 = Vector3.INF) -> Dictionary:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var center: Vector2 = viewport_size * 0.5
	var origin: Vector3 = _camera.project_ray_origin(center)
	var dir: Vector3 = _camera.project_ray_normal(center)
	if advance_past_point != Vector3.INF:
		var push: float = maxf(0.0, (advance_past_point - origin).dot(dir) + 0.35)
		origin += dir * push
	if spread_rad > 0.0:
		var angle: float = randf_range(0.0, TAU)
		var mag: float = randf_range(0.0, spread_rad)
		var rx: float = cos(angle) * mag
		var ry: float = sin(angle) * mag
		dir = (dir + _camera.global_basis.x * rx + _camera.global_basis.y * ry).normalized()
	return {"origin": origin, "direction": dir}


func get_forward_flat() -> Vector3:
	return MathUtils.flat_direction(-global_basis.z)


func get_right_flat() -> Vector3:
	return MathUtils.flat_direction(global_basis.x)
