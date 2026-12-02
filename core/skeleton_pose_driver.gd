class_name SkeletonPoseDriver
extends RefCounted

## Anima un `Skeleton3D` humanoide (huesos con nombres del perfil humanoide de Godot) con rotaciones
## expresadas en ejes del esqueleto, sin depender de la orientación local de cada hueso.
## Capa de presentación: recibe fase/estado de movimiento; no conoce nodos de gameplay.
##
## Convención del esqueleto (modelo glTF sin rotar): frente = +Z, arriba = +Y, izquierda del personaje = +X.
## Una rotación NEGATIVA sobre X lleva una extremidad que cuelga hacia adelante;
## en el tronco/cabeza (que apuntan hacia arriba) la inclinación hacia adelante es POSITIVA.

var skeleton: Skeleton3D

var _bone_ids: Dictionary = {}          # StringName -> int
var _deltas: Dictionary = {}            # int -> Basis (rotación en ejes del esqueleto, pivote en la cabeza del hueso)
var _root_offset: Vector3 = Vector3.ZERO
var _global_new: Dictionary = {}        # int -> Basis (caché por frame)


func _init(p_skeleton: Skeleton3D) -> void:
	skeleton = p_skeleton
	for i: int in skeleton.get_bone_count():
		_bone_ids[StringName(skeleton.get_bone_name(i))] = i


func has_bone(bone: StringName) -> bool:
	return _bone_ids.has(bone)


func clear() -> void:
	_deltas.clear()
	_root_offset = Vector3.ZERO


func add_rotation(bone: StringName, axis: Vector3, angle: float) -> void:
	if not _bone_ids.has(bone):
		return
	var idx: int = _bone_ids[bone]
	var current: Basis = _deltas.get(idx, Basis.IDENTITY)
	_deltas[idx] = Basis(axis, angle) * current


func set_root_offset(offset: Vector3) -> void:
	_root_offset = offset


## Escribe las poses de todos los huesos a partir de los deltas acumulados desde la última `clear()`.
func apply() -> void:
	_global_new.clear()
	for i: int in skeleton.get_bone_count():
		_apply_bone(i)


func _apply_bone(idx: int) -> Basis:
	if _global_new.has(idx):
		return _global_new[idx]
	var parent: int = skeleton.get_bone_parent(idx)
	var parent_global: Basis = Basis.IDENTITY if parent < 0 else _apply_bone(parent)
	var rest: Transform3D = skeleton.get_bone_rest(idx)
	var delta: Basis = _deltas.get(idx, Basis.IDENTITY)
	var local_basis: Basis = parent_global.inverse() * delta * parent_global * rest.basis
	skeleton.set_bone_pose_rotation(idx, local_basis.get_rotation_quaternion())
	var origin: Vector3 = rest.origin
	if parent < 0:
		origin += _root_offset
	skeleton.set_bone_pose_position(idx, origin)
	var result: Basis = parent_global * local_basis
	_global_new[idx] = result
	return result


# --------------------------------------------------------------------------- poses procedurales

const AXIS_X: Vector3 = Vector3.RIGHT
const AXIS_Y: Vector3 = Vector3.UP


func pose_idle(breath: float = 0.0) -> void:
	clear()
	add_rotation(&"Chest", AXIS_X, deg_to_rad(1.0) * breath)
	add_rotation(&"Head", AXIS_X, deg_to_rad(-1.0) * breath)
	apply()


## `phase` en radianes (un ciclo = TAU). `amount` 0..1 escala la amplitud (caminar -> correr).
func pose_walk(phase: float, amount: float = 1.0, crouch: float = 0.0) -> void:
	clear()
	var s: float = sin(phase)
	var c: float = cos(phase)
	var swing: float = deg_to_rad(32.0) * amount
	# piernas en contrafase
	add_rotation(&"LeftUpperLeg", AXIS_X, -s * swing)
	add_rotation(&"RightUpperLeg", AXIS_X, s * swing)
	var knee_l: float = maxf(0.0, c) * deg_to_rad(55.0) * amount
	var knee_r: float = maxf(0.0, -c) * deg_to_rad(55.0) * amount
	add_rotation(&"LeftLowerLeg", AXIS_X, knee_l)
	add_rotation(&"RightLowerLeg", AXIS_X, knee_r)
	add_rotation(&"LeftFoot", AXIS_X, -knee_l * 0.35)
	add_rotation(&"RightFoot", AXIS_X, -knee_r * 0.35)
	# brazos contrarios a las piernas
	var arm: float = deg_to_rad(24.0) * amount
	add_rotation(&"LeftUpperArm", AXIS_X, s * arm)
	add_rotation(&"RightUpperArm", AXIS_X, -s * arm)
	add_rotation(&"LeftLowerArm", AXIS_X, -deg_to_rad(10.0 + 14.0 * maxf(0.0, -s)) * amount)
	add_rotation(&"RightLowerArm", AXIS_X, -deg_to_rad(10.0 + 14.0 * maxf(0.0, s)) * amount)
	# torso: contra-rotación y balanceo leve
	add_rotation(&"Spine", AXIS_Y, -s * deg_to_rad(5.0) * amount)
	add_rotation(&"Chest", AXIS_Y, -s * deg_to_rad(4.0) * amount)
	add_rotation(&"Head", AXIS_Y, s * deg_to_rad(5.0) * amount)
	add_rotation(&"Spine", AXIS_X, deg_to_rad(4.0) * amount)  # inclinación al avanzar (+X = hacia adelante en tronco)
	# agachado
	if crouch > 0.0:
		add_rotation(&"LeftUpperLeg", AXIS_X, -deg_to_rad(62.0) * crouch)
		add_rotation(&"RightUpperLeg", AXIS_X, -deg_to_rad(62.0) * crouch)
		add_rotation(&"LeftLowerLeg", AXIS_X, deg_to_rad(105.0) * crouch)
		add_rotation(&"RightLowerLeg", AXIS_X, deg_to_rad(105.0) * crouch)
		add_rotation(&"LeftFoot", AXIS_X, -deg_to_rad(40.0) * crouch)
		add_rotation(&"RightFoot", AXIS_X, -deg_to_rad(40.0) * crouch)
		add_rotation(&"Spine", AXIS_X, deg_to_rad(24.0) * crouch)
		add_rotation(&"Chest", AXIS_X, deg_to_rad(10.0) * crouch)
		add_rotation(&"Head", AXIS_X, -deg_to_rad(18.0) * crouch)
		_root_offset = Vector3(0.0, -0.46 * crouch, -0.08 * crouch)
	else:
		_root_offset = Vector3(0.0, absf(c) * 0.025 * amount - 0.012 * amount, 0.0)
	apply()
