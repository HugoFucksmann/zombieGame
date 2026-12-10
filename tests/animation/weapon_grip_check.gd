extends SceneTree

## Mide el agarre real de cada arma normalizada. Dos comprobaciones independientes:
##   1. alcance (der / izq): distancia del centro de cada palma (calculado del esqueleto) a su socket, con el IK ya
##      resuelto, en varias poses de la clase;
##   2. autoría (sup-*): distancia de cada socket (Grip, OffHand, Muzzle) a la superficie del arma; un socket en el
##      aire significa que el .glb se normalizó mal.
## Sale con código 1 si alguna distancia supera la tolerancia.
##
## godot --headless --path . --script res://tests/animation/weapon_grip_check.gd [-- --tol=0.03] [--sabotage=0.4]
## `--sabotage=<m>` desplaza el punto de apoyo del arma esa distancia: control negativo, debe hacer fallar el chequeo.

var _sabotage: float = 0.0

const MODEL: String = GameDataCatalog.DEFAULT_CHARACTER_MODEL_PATH
const LIBS: Array[String] = ["pro_rifle", "pro_longbow", "basic_shooter", "pistol"]
## Armas ya normalizadas: id → [id_ranged, id_melee, es_melee]
const WEAPONS: Array[Dictionary] = [
	{"id": &"pistol", "ranged": &"pistol", "melee": &"", "melee_weapon": false},
	{"id": &"assault_rifle", "ranged": &"assault_rifle", "melee": &"", "melee_weapon": false},
	{"id": &"crowbar", "ranged": &"", "melee": &"crowbar", "melee_weapon": true},
	{"id": &"shotgun", "ranged": &"shotgun", "melee": &"", "melee_weapon": false},
	{"id": &"smg", "ranged": &"smg", "melee": &"", "melee_weapon": false},
	{"id": &"sniper", "ranged": &"sniper", "melee": &"", "melee_weapon": false},
	{"id": &"machete", "ranged": &"", "melee": &"machete", "melee_weapon": true},
	{"id": &"combat_knife", "ranged": &"", "melee": &"combat_knife", "melee_weapon": true},
]
const POSES: Array[Dictionary] = [
	{"name": "aim", "state": {"is_aiming": true}},
	{"name": "idle", "state": {}},
	{"name": "walk", "state": {"flat_speed": 3.5, "local_vel_z": -3.5}},
]


func _init() -> void:
	var tol: float = 0.03
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--tol="):
			tol = float(arg.trim_prefix("--tol="))
		elif arg.begins_with("--sabotage="):
			_sabotage = float(arg.trim_prefix("--sabotage="))
	await process_frame
	var failures: int = 0
	for entry: Dictionary in WEAPONS:
		for pose: Dictionary in POSES:
			var result: Dictionary = await _measure(entry, pose)
			var ok: bool = true
			var line: String = "%-14s %-5s" % [String(entry["id"]), pose["name"]]
			for key: String in result:
				var d: float = float(result[key])
				var flag: String = "ok" if d <= tol else "FALLA"
				if d > tol:
					ok = false
				line += "  %s=%.1f cm %s" % [key, d * 100.0, flag]
			print("GRIP ", line)
			if not ok:
				failures += 1
	for entry: Dictionary in WEAPONS:
		var surf: Dictionary = _surface_check(entry)
		var line: String = "%-14s %-5s" % [String(entry["id"]), "autor"]
		var ok: bool = true
		for key: String in surf:
			var d: float = float(surf[key])
			if d > tol:
				ok = false
			line += "  %s=%.1f cm %s" % [key, d * 100.0, "ok" if d <= tol else "FALLA"]
		print("GRIP ", line)
		if not ok:
			failures += 1
	print("GRIP resumen: %d combinaciones fuera de %.0f cm" % [failures, tol * 100.0])
	quit(1 if failures > 0 else 0)


func _palm_world(skeleton: Skeleton3D, side: String) -> Vector3:
	var wrist: int = skeleton.find_bone(side + "Hand")
	var knuckle: int = skeleton.find_bone(side + "MiddleProximal")
	var w: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(wrist).origin
	var k: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(knuckle).origin
	return w.lerp(k, SkeletalCharacterRig.PALM_T)


func _measure(entry: Dictionary, pose: Dictionary) -> Dictionary:
	var root := Node3D.new()
	get_root().add_child(root)
	var rig: SkeletalCharacterRig = SkeletalCharacterRig.try_build(root, MODEL)
	var driver: ClipMotionDriver = rig.create_clip_driver(LIBS)
	var is_melee: bool = bool(entry["melee_weapon"])
	var meshes: Dictionary = HumanoidRigBuilder.attach_equipped_weapons(
		rig.hand_mount, rig.back_mount, rig.muzzle, entry["ranged"], entry["melee"], {}, {}, true)
	HumanoidRigBuilder.sync_weapon_visibility(meshes, not is_melee)
	var weapon: Node3D = meshes["melee_hand" if is_melee else "ranged_hand"] as Node3D
	if _sabotage > 0.0 and weapon.has_meta("offhand_local"):
		weapon.set_meta("offhand_local", (weapon.get_meta("offhand_local") as Vector3) + Vector3(0.0, _sabotage, 0.0))
	for i: int in 90:
		driver.step(0.016, pose["state"])
		rig.update_mounts()
		rig.update_offhand(weapon, not is_melee, 0.05)
	# Los modificadores (IK) solo se reflejan en la pose dentro de `skeleton_updated`: se mide ahí, con la pose final.
	var final_palms: Dictionary = {}
	rig.skeleton.skeleton_updated.connect(func() -> void:
		final_palms["Right"] = _palm_world(rig.skeleton, "Right")
		final_palms["Left"] = _palm_world(rig.skeleton, "Left"))
	for i: int in 4:
		await process_frame
	var out: Dictionary = {}
	# La malla del arma es hija de `weapon`; su origen es el socket Grip.
	out["der"] = (final_palms["Right"] as Vector3).distance_to(weapon.global_position)
	if not is_melee and weapon.has_meta("offhand_local"):
		var target: Vector3 = weapon.global_transform * (weapon.get_meta("offhand_local") as Vector3)
		out["izq"] = (final_palms["Left"] as Vector3).distance_to(target)
	root.queue_free()
	await process_frame
	return out


## Distancia de cada socket a la superficie (vértices muestreados) del arma, en el espacio del arma.
func _surface_check(entry: Dictionary) -> Dictionary:
	var is_melee: bool = bool(entry["melee_weapon"])
	var node: Node3D = HumanoidRigBuilder.build_melee_weapon_mesh(entry["melee"]) if is_melee else \
		(HumanoidRigBuilder.build_ranged_weapon_mesh(entry["ranged"])["root"] as Node3D)
	var model: Node3D = node.find_child("WeaponModel", true, false) as Node3D
	var pts: PackedVector3Array = _mesh_points(model if model != null else node, node)
	var out: Dictionary = {}
	out["sup-grip"] = _nearest(pts, Vector3.ZERO)
	if model != null and model.has_meta("offhand_local"):
		out["sup-apoyo"] = _nearest(pts, (model.get_meta("offhand_local") as Vector3) + Vector3(0.0, _sabotage, 0.0))
	if model != null and model.has_meta("muzzle_local"):
		out["sup-boca"] = _nearest(pts, model.get_meta("muzzle_local") as Vector3)
	node.queue_free()
	return out


func _mesh_points(root: Node3D, space: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != space:
			xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for surf: int in mi.mesh.get_surface_count():
			for v: Vector3 in (mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				out.append(xf * v)
	return out


func _nearest(pts: PackedVector3Array, p: Vector3) -> float:
	var best: float = INF
	for v: Vector3 in pts:
		best = minf(best, v.distance_to(p))
	return best
