class_name SkeletalCharacterRig
extends RefCounted

## Instancia un personaje `.glb` con `Skeleton3D` humanoide y expone puntos de anclaje (mano, espalda, linterna)
## que siguen a los huesos conservando una orientación deseada en reposo. Sin dependencias de gameplay.

var model: Node3D
var skeleton: Skeleton3D
var hand_mount: Node3D
var back_mount: Node3D
var hip_mount: Node3D
var flashlight_mount: Node3D
var muzzle: Marker3D
## IK de la mano izquierda: sigue el punto de apoyo del arma (`update_offhand`). Null si el esqueleto no lo permite.
var offhand_ik: TwoBoneIK3D
var offhand_wrist: OffhandWristModifier
## Distancia muñeca→centro de la palma izquierda (m), medida del esqueleto al crear el IK.
var left_palm_length: float = 0.075
var offhand_target: Node3D
var offhand_pole: Node3D

var _parent: Node3D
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
	rig._skeleton_in_parent = rig._relative_transform(found, parent)
	# Pies en y=0 sea cual sea el origen del .glb (los exportados de Blender traen el origen a media altura).
	rig._parent = parent
	rig.ground_feet()

	# Orientaciones de reposo deseadas (espacio del nodo padre; frente = -Z)
	rig.hand_mount = rig._add_follower(parent, &"RightHand", Basis(Vector3.RIGHT, deg_to_rad(-84.0)), Vector3(0.0, -0.07, -0.02))
	# Arma al hombro: cañón hacia arriba, inclinado en diagonal sobre la espalda
	var sling: Basis = Basis(Vector3.BACK, deg_to_rad(-22.0)) * Basis(Vector3.RIGHT, deg_to_rad(72.0))
	rig.back_mount = rig._add_follower(parent, &"Chest", sling, Vector3(0.04, -0.12, 0.13))
	# Pistolera en la cadera derecha: culata arriba, cañón hacia abajo y apenas inclinado hacia atrás
	var holster: Basis = Basis(Vector3.RIGHT, deg_to_rad(-100.0))
	rig.hip_mount = rig._add_follower(parent, &"Hips", holster, Vector3(0.19, -0.04, 0.02))
	rig.flashlight_mount = rig._add_follower(parent, &"Chest", Basis.IDENTITY, Vector3(-0.20, 0.20, -0.22))
	rig.muzzle = Marker3D.new()
	rig.muzzle.name = "Muzzle"
	rig.hand_mount.add_child(rig.muzzle)
	rig.update_mounts()
	rig._setup_offhand_ik(parent)
	return rig


## Fracción de la distancia muñeca→nudillo del dedo medio donde está el centro de la palma.
const PALM_T: float = 0.55


## Vector muñeca→centro de la palma (espacio del padre, pose actual) de la mano `side` ("Left" / "Right").
func palm_vector_in_parent(side: StringName) -> Vector3:
	var wrist: int = skeleton.find_bone("%sHand" % side)
	var knuckle: int = skeleton.find_bone("%sMiddleProximal" % side)
	if wrist < 0 or knuckle < 0:
		return Vector3(0.0, 0.0, -0.05)
	var w: Vector3 = (_skeleton_in_parent * skeleton.get_bone_global_pose(wrist)).origin
	var k: Vector3 = (_skeleton_in_parent * skeleton.get_bone_global_pose(knuckle)).origin
	return (k - w) * PALM_T

## Mano izquierda hacia el punto de apoyo del arma (metadatos `offhand_local` / `offhand_roll` de `weapon`);
## sin arma o `want = false` se suelta suavemente y la animación vuelve a mandar.
func update_offhand(weapon: Node3D, want: bool, delta: float) -> void:
	if offhand_ik == null:
		return
	var has_point: bool = weapon != null and weapon.is_inside_tree() and weapon.has_meta("offhand_local")
	var on: bool = want and has_point
	if on:
		var palm: Vector3 = weapon.global_transform * (weapon.get_meta("offhand_local") as Vector3)
		var forward: Vector3 = -weapon.global_basis.z
		offhand_target.global_transform = Transform3D(weapon.global_basis, palm - forward * left_palm_length)
		offhand_wrist.palm_roll_deg = float(weapon.get_meta("offhand_roll", 0.0))
	var target_influence: float = 1.0 if on else 0.0
	offhand_ik.influence = move_toward(offhand_ik.influence, target_influence, delta * 8.0)
	offhand_ik.active = offhand_ik.influence > 0.001
	offhand_wrist.influence = offhand_ik.influence
	offhand_wrist.active = offhand_ik.active


func _setup_offhand_ik(parent: Node3D) -> void:
	for bone: String in ["LeftUpperArm", "LeftLowerArm", "LeftHand"]:
		if skeleton.find_bone(bone) < 0:
			return
	offhand_target = Node3D.new()
	offhand_target.name = "OffhandTarget"
	parent.add_child(offhand_target)
	# Codo hacia abajo y afuera del torso (izquierda = -X en el espacio del padre)
	offhand_pole = _add_follower(parent, &"Chest", Basis.IDENTITY, Vector3(-0.40, -0.30, 0.15))
	offhand_pole.name = "OffhandPole"
	update_mounts()
	offhand_ik = TwoBoneIK3D.new()
	offhand_ik.name = "OffhandIK"
	skeleton.add_child(offhand_ik)
	offhand_ik.set_setting_count(1)
	offhand_ik.set_root_bone_name(0, "LeftUpperArm")
	offhand_ik.set_middle_bone_name(0, "LeftLowerArm")
	offhand_ik.set_end_bone_name(0, "LeftHand")
	offhand_ik.set_target_node(0, offhand_ik.get_path_to(offhand_target))
	offhand_ik.set_pole_node(0, offhand_ik.get_path_to(offhand_pole))
	offhand_ik.influence = 0.0
	offhand_ik.active = false
	offhand_wrist = OffhandWristModifier.new()
	offhand_wrist.name = "OffhandWrist"
	offhand_wrist.target = offhand_target
	skeleton.add_child(offhand_wrist)  # después del IK: orienta la mano sobre la posición ya resuelta
	offhand_wrist.setup("LeftHand", "LeftMiddleProximal")
	left_palm_length = palm_vector_in_parent(&"Left").length()
	offhand_wrist.influence = 0.0
	offhand_wrist.active = false


## Baja/sube el modelo hasta que el vértice más bajo (con la pose actual) quede en y=0 del padre.
func ground_feet() -> void:
	var lowest: float = _lowest_skinned_y(model, _parent)
	if is_finite(lowest):
		model.position.y -= lowest
		_skeleton_in_parent = _relative_transform(skeleton, _parent)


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
	if libs.is_empty() or not ResourceLoader.exists(ClipMotionDriver.resolve_library_path(libs[0])):
		return null
	var driver := ClipMotionDriver.new(model, libs)
	driver.pose_reference(&"pro_rifle/idle_aiming")
	ground_feet()  # la pose de apuntado cambia la altura de cadera respecto al reposo
	# El arma (origen = socket Grip = centro de la palma) cuelga del centro de la palma, calculado del esqueleto
	calibrate_follower(hand_mount, Basis.IDENTITY, palm_vector_in_parent(&"Right"))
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


## Y mínima (espacio del padre) de los vértices ya deformados por el esqueleto en pose de reposo
## (el AABB de la malla no sirve: ignora el skinning). INF si no hay mallas con skin.
func _lowest_skinned_y(model: Node3D, parent: Node3D) -> float:
	var lowest: float = INF
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var binds: Array[Transform3D] = []
		for k: int in mi.skin.get_bind_count():
			var bone: int = mi.skin.get_bind_bone(k)
			if bone < 0:
				bone = skeleton.find_bone(mi.skin.get_bind_name(k))
			binds.append(_skeleton_in_parent * skeleton.get_bone_global_pose(maxi(bone, 0)) * mi.skin.get_bind_pose(k))
		for surf: int in mi.mesh.get_surface_count():
			var arrays: Array = mi.mesh.surface_get_arrays(surf)
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var bones := arrays[Mesh.ARRAY_BONES] as PackedInt32Array
			var weights := arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
			if bones.size() < verts.size() * 4 or weights.size() < verts.size() * 4:
				continue
			for i: int in range(verts.size()):
				var pos := Vector3.ZERO
				for j: int in 4:
					var w: float = weights[i * 4 + j]
					if w > 0.0:
						pos += w * (binds[bones[i * 4 + j]] * verts[i])
				lowest = minf(lowest, pos.y)
	return lowest


static func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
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
