class_name OffhandWristModifier
extends SkeletonModifier3D

## Orienta la mano de apoyo tras el IK del brazo: dedos hacia delante del arma y la palma girada `palm_roll_deg`
## alrededor del eje del arma (0 = palma hacia abajo, agarre desde arriba; 180 = palma arriba, agarre desde abajo).
## Asume que en el reposo del esqueleto (T/A-pose) la palma mira hacia abajo; `roll_bias_deg` corrige otras convenciones.

var target: Node3D
var palm_roll_deg: float = 0.0
var roll_bias_deg: float = 0.0

var _idx: int = -1
var _frame_rest: Basis = Basis.IDENTITY
var _rest_basis: Basis = Basis.IDENTITY


## Calcula el marco de reposo de la mano. Devuelve false si faltan huesos.
func setup(hand_bone: String, finger_bone: String) -> bool:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return false
	_idx = sk.find_bone(hand_bone)
	var finger: int = sk.find_bone(finger_bone)
	if _idx < 0 or finger < 0:
		return false
	var hand_rest: Transform3D = sk.get_bone_global_rest(_idx)
	var f0: Vector3 = (sk.get_bone_global_rest(finger).origin - hand_rest.origin).normalized()
	var n0: Vector3 = Vector3.DOWN - f0 * Vector3.DOWN.dot(f0)
	if n0.length() < 0.001:
		return false
	n0 = n0.normalized()
	_frame_rest = Basis(f0, n0, f0.cross(n0))
	_rest_basis = hand_rest.basis.orthonormalized()
	return true


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or target == null or _idx < 0 or not target.is_inside_tree():
		return
	var tb: Basis = (sk.global_transform.affine_inverse().basis * target.global_basis).orthonormalized()
	var f: Vector3 = tb * Vector3(0.0, 0.0, -1.0)
	var n: Vector3 = (tb * Vector3(0.0, -1.0, 0.0)).rotated(f, deg_to_rad(palm_roll_deg + roll_bias_deg))
	var desired: Basis = Basis(f, n, f.cross(n)) * _frame_rest.inverse() * _rest_basis
	var parent: int = sk.get_bone_parent(_idx)
	var parent_basis: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(_idx, (parent_basis.inverse() * desired).get_rotation_quaternion())
