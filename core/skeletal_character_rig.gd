class_name SkeletalCharacterRig
extends RefCounted

## Instancia un personaje `.glb` con `Skeleton3D` humanoide y expone puntos de anclaje (mano, espalda, linterna)
## que siguen a los huesos conservando una orientación deseada en reposo. Sin dependencias de gameplay.

var model: Node3D
var skeleton: Skeleton3D
var pose: SkeletonPoseDriver
var hand_mount: Node3D
var back_mount: Node3D
var flashlight_mount: Node3D
var muzzle: Marker3D

var _skeleton_in_parent: Transform3D = Transform3D.IDENTITY
var _followers: Array[Dictionary] = []


## Devuelve null si el modelo no existe, no carga o no tiene esqueleto.
static func try_build(parent: Node3D, model_path: String) -> SkeletalCharacterRig:
	if not ResourceLoader.exists(model_path):
		return null
	var scene := load(model_path) as PackedScene
	if scene == null:
		return null
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return null
	var found: Skeleton3D = _find_skeleton(instance)
	if found == null:
		instance.queue_free()
		return null

	var rig := SkeletalCharacterRig.new()
	rig.model = instance
	rig.skeleton = found
	instance.rotation.y = PI  # el glTF mira a +Z; el juego usa -Z como frente
	parent.add_child(instance)
	rig.pose = SkeletonPoseDriver.new(found)
	rig._skeleton_in_parent = rig._relative_transform(found, parent)

	# Orientaciones de reposo deseadas (espacio del nodo padre; frente = -Z)
	rig.hand_mount = rig._add_follower(parent, &"RightHand", Basis(Vector3.RIGHT, deg_to_rad(-84.0)), Vector3(0.0, -0.07, -0.02))
	# Arma al hombro: cañón hacia arriba, inclinado en diagonal sobre la espalda
	var sling: Basis = Basis(Vector3.BACK, deg_to_rad(-22.0)) * Basis(Vector3.RIGHT, deg_to_rad(72.0))
	rig.back_mount = rig._add_follower(parent, &"Chest", sling, Vector3(0.05, -0.16, 0.24))
	rig.flashlight_mount = rig._add_follower(parent, &"Chest", Basis.IDENTITY, Vector3(-0.20, 0.20, -0.22))
	rig.muzzle = Marker3D.new()
	rig.muzzle.name = "Muzzle"
	rig.hand_mount.add_child(rig.muzzle)
	rig.update_mounts()
	return rig


func update_mounts() -> void:
	for f: Dictionary in _followers:
		var idx: int = f["bone"]
		var bone_xf: Transform3D = _skeleton_in_parent * skeleton.get_bone_global_pose(idx)
		var basis: Basis = bone_xf.basis.orthonormalized()
		var node := f["node"] as Node3D
		node.transform = Transform3D(basis * (f["corr"] as Basis), bone_xf.origin + basis * (f["offset"] as Vector3))


## Recalcula la corrección de un anclaje tomando la pose ACTUAL del esqueleto como referencia
## (p. ej. tras reproducir el primer frame de un clip de apuntado): en esa pose el nodo tendrá `desired` / `offset`
## (espacio del padre, frente = -Z).
func calibrate_follower(node: Node3D, desired: Basis, offset: Vector3) -> void:
	for f: Dictionary in _followers:
		if f["node"] == node:
			var idx: int = f["bone"]
			var cur: Transform3D = _skeleton_in_parent * skeleton.get_bone_global_pose(idx)
			var b: Basis = cur.basis.orthonormalized()
			f["corr"] = b.inverse() * desired
			f["offset"] = b.inverse() * offset
			return


## Crea el driver de clips Mixamo si existen las librerías y calibra el anclaje de mano en pose de apuntado.
func create_clip_driver(libs: Array[String]) -> ClipMotionDriver:
	if libs.is_empty() or not ResourceLoader.exists(ClipMotionDriver.LIB_DIR + libs[0] + ".res"):
		return null
	var driver := ClipMotionDriver.new(model, libs)
	driver.pose_reference(&"pro_rifle/idle_aiming")
	calibrate_follower(hand_mount, Basis.IDENTITY, Vector3(0.0, 0.0, -0.05))
	return driver


func _add_follower(parent: Node3D, bone_name: StringName, desired_rest: Basis, rest_offset: Vector3) -> Node3D:
	var idx: int = skeleton.find_bone(String(bone_name))
	var node := Node3D.new()
	node.name = "Mount_%s" % bone_name
	parent.add_child(node)
	if idx < 0:
		return node
	var rest_xf: Transform3D = _skeleton_in_parent * skeleton.get_bone_global_rest(idx)
	var rest_basis: Basis = rest_xf.basis.orthonormalized()
	_followers.append({
		"node": node,
		"bone": idx,
		"corr": rest_basis.inverse() * desired_rest,
		"offset": rest_basis.inverse() * rest_offset,
	})
	return node


func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child: Node in root.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null
