class_name CombatCameraRig
extends Node3D

## Rig de cámara en 3.ª persona estilo State of Decay 2/3 más cercana.
## Al apuntar (clic derecho) hace zoom sobre el hombro según el perfil del arma equipada.

@export var mouse_sensitivity: float = 0.0023
@export var min_pitch_deg: float = -85.0
@export var max_pitch_deg: float = -40.0

var logic: CombatCameraLogic = CombatCameraLogic.new()
var yaw: float = 0.0
var pitch: float = -1.134
var is_aiming: bool = false

## Apuntado con cursor (vista alta): el ratón mueve un cursor virtual sobre la pantalla y el arma apunta al punto
## del suelo bajo él. La cámara no rota (yaw e inclinación fijos).
@export var cursor_aim: bool = true
@export var fixed_pitch_deg: float = -65.0
@export var cursor_sensitivity: float = 1.0
## Corrimiento de la cámara en su plano (metros): x<0 mueve al personaje hacia la derecha, y>0 hacia abajo.
@export var screen_shift: Vector2 = Vector2(-3.2, 1.8)
var cursor_pos: Vector2 = Vector2(-1.0, -1.0)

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
	if cursor_aim:
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		if cursor_pos.x < 0.0:
			cursor_pos = vp_size * 0.5
		cursor_pos = (cursor_pos + relative * cursor_sensitivity).clamp(Vector2.ZERO, vp_size)
		EventBus.aim_cursor_moved.emit(cursor_pos)
		return
	var base_scale: float = GameSettings.get_mouse_sensitivity()
	var aim_factor: float = 0.56 * (GameSettings.get_aim_sensitivity() / 0.75)
	var sens_scale: float = base_scale * lerpf(1.0, aim_factor, logic.aim_alpha)
	var y_sign: float = -1.0 if GameSettings.is_invert_y() else 1.0
	yaw -= relative.x * mouse_sensitivity * sens_scale
	pitch -= relative.y * y_sign * mouse_sensitivity * sens_scale
	pitch = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func set_weapon_profile(weapon: RangedWeaponData, effective_aim_fov: float = -1.0) -> void:
	logic.apply_weapon_profile(weapon, effective_aim_fov)


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming


func add_recoil(amount: float) -> void:
	logic.add_recoil(amount)


## Temblor de cámara (0..1) por un impacto; respeta el ajuste de temblor de cámara.
func add_trauma(amount: float) -> void:
	logic.add_trauma(amount)


func update_rig(delta: float, is_crouching: bool = false, flat_speed: float = 0.0, is_sprinting: bool = false) -> void:
	logic.step(delta, is_aiming, is_crouching, flat_speed, is_sprinting)
	if cursor_aim:
		yaw = 0.0
		pitch = deg_to_rad(fixed_pitch_deg)
		if cursor_pos.x < 0.0:
			cursor_pos = get_viewport().get_visible_rect().size * 0.5
			EventBus.aim_cursor_moved.emit(cursor_pos)
	rotation.y = yaw
	_pitch_pivot.rotation.x = clampf(pitch + logic.recoil_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	var shift := Vector3(screen_shift.x, screen_shift.y, 0.0) if cursor_aim else Vector3.ZERO
	_lateral_pivot.position = Vector3(logic.get_lateral_offset(), logic.get_height_offset(), 0.0) + shift
	_spring_arm.spring_length = logic.get_distance()
	_camera.fov = logic.get_fov()
	_camera.position = (logic.get_bob_offset() + logic.get_shake_offset()) if GameSettings.is_camera_shake_enabled() else Vector3.ZERO


## Punto del suelo (plano horizontal y = plane_y) bajo el cursor virtual. Vector3.INF si el rayo no llega al plano.
func get_cursor_ground_point(plane_y: float) -> Vector3:
	var origin: Vector3 = _camera.project_ray_origin(cursor_pos)
	var dir: Vector3 = _camera.project_ray_normal(cursor_pos)
	if absf(dir.y) < 0.001:
		return Vector3.INF
	var t: float = (plane_y - origin.y) / dir.y
	if t < 0.0:
		return Vector3.INF
	return origin + dir * t


## Dirección horizontal desde `from` hacia el cursor (o hacia delante de la cámara si no hay cursor).
func get_aim_forward_flat(from: Vector3) -> Vector3:
	if cursor_aim:
		var p: Vector3 = get_cursor_ground_point(from.y)
		if p != Vector3.INF:
			var d: Vector3 = MathUtils.flat_direction(p - from)
			if d.length_squared() > 0.0001:
				return d
	return get_forward_flat()


func get_aim_ray(spread_rad: float = 0.0, advance_past_point: Vector3 = Vector3.INF) -> Dictionary:
	if cursor_aim and advance_past_point != Vector3.INF:
		var chest: Vector3 = advance_past_point
		var p: Vector3 = get_cursor_ground_point(chest.y)
		var flat: Vector3 = MathUtils.flat_direction(p - chest) if p != Vector3.INF else get_forward_flat()
		if flat.length_squared() < 0.0001:
			flat = get_forward_flat()
		var cdir: Vector3 = flat.normalized()
		if spread_rad > 0.0:
			var off: Vector2 = CombatBallisticsUtils.sample_spread_offsets(spread_rad)
			var right: Vector3 = cdir.cross(Vector3.UP).normalized()
			cdir = (cdir + right * off.x + Vector3.UP * off.y).normalized()
		return {"origin": chest, "direction": cdir}
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var center: Vector2 = viewport_size * 0.5
	var origin: Vector3 = _camera.project_ray_origin(center)
	var dir: Vector3 = _camera.project_ray_normal(center)
	if advance_past_point != Vector3.INF:
		var push: float = maxf(0.0, (advance_past_point - origin).dot(dir) + 0.35)
		origin += dir * push
	if spread_rad > 0.0:
		var offset: Vector2 = CombatBallisticsUtils.sample_spread_offsets(spread_rad)
		dir = (dir + _camera.global_basis.x * offset.x + _camera.global_basis.y * offset.y).normalized()
	return {"origin": origin, "direction": dir}


func get_forward_flat() -> Vector3:
	return MathUtils.flat_direction(-global_basis.z)


func get_right_flat() -> Vector3:
	return MathUtils.flat_direction(global_basis.x)
