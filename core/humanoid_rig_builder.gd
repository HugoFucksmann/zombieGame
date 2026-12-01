class_name HumanoidRigBuilder
extends RefCounted

## Constructor procedural de personajes articulados (torso, extremidades, equipo táctico)
## y modelos 3D detallados para las 6 armas a distancia y 5 armas cuerpo a cuerpo.


static func build_survivor_rig(parent_root: Node3D, tint_color: Color) -> Dictionary:
	var jacket_mat := StandardMaterial3D.new()
	jacket_mat.albedo_color = tint_color.darkened(0.18)
	jacket_mat.roughness = 0.88

	var vest_mat := StandardMaterial3D.new()
	vest_mat.albedo_color = Color(0.14, 0.15, 0.14, 1.0)
	vest_mat.roughness = 0.82

	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.15, 0.16, 0.18, 1.0)
	pants_mat.roughness = 0.92

	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = Color(0.09, 0.08, 0.07, 1.0)
	boot_mat.roughness = 0.85

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.76, 0.62, 0.50, 1.0)
	skin_mat.roughness = 0.80

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.12, 0.10, 0.09, 1.0)
	hair_mat.roughness = 0.9

	var pack_mat := StandardMaterial3D.new()
	pack_mat.albedo_color = Color(0.22, 0.21, 0.17, 1.0)
	pack_mat.roughness = 0.90

	# Piernas pivotadas en cadera (y = 0.78)
	var left_leg_pivot := Node3D.new()
	left_leg_pivot.position = Vector3(-0.13, 0.78, 0.0)
	parent_root.add_child(left_leg_pivot)
	_add_box(left_leg_pivot, Vector3(0.16, 0.54, 0.18), Vector3(0.0, -0.31, 0.0), pants_mat)
	_add_box(left_leg_pivot, Vector3(0.17, 0.22, 0.24), Vector3(0.0, -0.66, -0.03), boot_mat)

	var right_leg_pivot := Node3D.new()
	right_leg_pivot.position = Vector3(0.13, 0.78, 0.0)
	parent_root.add_child(right_leg_pivot)
	_add_box(right_leg_pivot, Vector3(0.16, 0.54, 0.18), Vector3(0.0, -0.31, 0.0), pants_mat)
	_add_box(right_leg_pivot, Vector3(0.17, 0.22, 0.24), Vector3(0.0, -0.66, -0.03), boot_mat)

	# Torso + chaleco + mochila
	var torso_pivot := Node3D.new()
	torso_pivot.position = Vector3(0.0, 0.82, 0.0)
	parent_root.add_child(torso_pivot)

	_add_box(torso_pivot, Vector3(0.44, 0.58, 0.24), Vector3(0.0, 0.29, 0.0), jacket_mat)
	_add_box(torso_pivot, Vector3(0.46, 0.42, 0.27), Vector3(0.0, 0.34, 0.0), vest_mat)
	_add_box(torso_pivot, Vector3(0.45, 0.08, 0.27), Vector3(0.0, 0.03, 0.0), boot_mat) # Cinturón
	_add_box(torso_pivot, Vector3(0.32, 0.42, 0.18), Vector3(0.0, 0.32, 0.20), pack_mat) # Mochila
	# Cuello y cabeza
	_add_box(torso_pivot, Vector3(0.14, 0.12, 0.14), Vector3(0.0, 0.62, 0.0), skin_mat)
	var head := _add_box(torso_pivot, Vector3(0.28, 0.30, 0.28), Vector3(0.0, 0.78, -0.01), skin_mat)
	_add_box(torso_pivot, Vector3(0.30, 0.12, 0.30), Vector3(0.0, 0.89, 0.0), hair_mat)
	_add_box(torso_pivot, Vector3(0.30, 0.04, 0.10), Vector3(0.0, 0.84, -0.17), vest_mat) # Visera gorra táctica

	# Brazos pivotados en hombros
	var left_arm_pivot := Node3D.new()
	left_arm_pivot.position = Vector3(-0.29, 0.52, 0.0)
	torso_pivot.add_child(left_arm_pivot)
	_add_box(left_arm_pivot, Vector3(0.14, 0.34, 0.14), Vector3(0.0, -0.15, 0.0), jacket_mat)
	_add_box(left_arm_pivot, Vector3(0.12, 0.24, 0.12), Vector3(0.0, -0.40, -0.03), skin_mat)

	var right_arm_pivot := Node3D.new()
	right_arm_pivot.position = Vector3(0.29, 0.52, 0.0)
	torso_pivot.add_child(right_arm_pivot)
	_add_box(right_arm_pivot, Vector3(0.14, 0.34, 0.14), Vector3(0.0, -0.15, 0.0), jacket_mat)
	_add_box(right_arm_pivot, Vector3(0.12, 0.24, 0.12), Vector3(0.0, -0.40, -0.03), skin_mat)

	var hand_mount := Node3D.new()
	hand_mount.position = Vector3(0.0, -0.48, -0.08)
	right_arm_pivot.add_child(hand_mount)

	var back_mount := Node3D.new()
	back_mount.position = Vector3(0.14, 0.34, 0.29)
	back_mount.rotation_degrees = Vector3(14.0, 12.0, -36.0)
	torso_pivot.add_child(back_mount)

	var muzzle_marker := Marker3D.new()
	muzzle_marker.position = Vector3(0.0, 0.04, -0.58)
	hand_mount.add_child(muzzle_marker)

	return {
		"torso": torso_pivot,
		"head": head,
		"left_leg": left_leg_pivot,
		"right_leg": right_leg_pivot,
		"left_arm": left_arm_pivot,
		"right_arm": right_arm_pivot,
		"hand_mount": hand_mount,
		"back_mount": back_mount,
		"muzzle": muzzle_marker,
		"jacket_mat": jacket_mat,
	}


static func set_rig_tint(rig: Dictionary, tint_color: Color) -> void:
	var mat := rig.get("jacket_mat", null) as StandardMaterial3D
	if mat != null:
		mat.albedo_color = tint_color.darkened(0.18)


static func animate_rig(
	rig: Dictionary,
	delta: float,
	anim_phase: float,
	flat_speed: float,
	is_aiming: bool,
	melee_swing_t: float
) -> float:
	var next_phase: float = anim_phase + delta * maxf(1.5, flat_speed * 2.15)
	var left_leg := rig.get("left_leg", null) as Node3D
	var right_leg := rig.get("right_leg", null) as Node3D
	var left_arm := rig.get("left_arm", null) as Node3D
	var right_arm := rig.get("right_arm", null) as Node3D
	var torso := rig.get("torso", null) as Node3D
	if left_leg == null or right_leg == null or left_arm == null or right_arm == null or torso == null:
		return next_phase

	var move_blend: float = clampf(flat_speed / 5.2, 0.0, 1.35)
	var leg_swing: float = sin(next_phase) * 0.62 * move_blend
	left_leg.rotation.x = MathUtils.damp_float(left_leg.rotation.x, leg_swing, 14.0, delta)
	right_leg.rotation.x = MathUtils.damp_float(right_leg.rotation.x, -leg_swing, 14.0, delta)

	if is_aiming:
		torso.rotation.x = MathUtils.damp_float(torso.rotation.x, -0.06, 12.0, delta)
		right_arm.rotation.x = MathUtils.damp_float(right_arm.rotation.x, 1.36, 18.0, delta)
		right_arm.rotation.y = MathUtils.damp_float(right_arm.rotation.y, 0.08, 18.0, delta)
		left_arm.rotation.x = MathUtils.damp_float(left_arm.rotation.x, 1.24, 18.0, delta)
		left_arm.rotation.y = MathUtils.damp_float(left_arm.rotation.y, -0.45, 18.0, delta)
	elif melee_swing_t > 0.0:
		var swing_arc: float = sin(melee_swing_t * PI)
		torso.rotation.x = -0.18 * swing_arc
		right_arm.rotation.x = lerpf(0.25, 2.05, swing_arc)
		right_arm.rotation.y = lerpf(0.0, 0.55, swing_arc)
		left_arm.rotation.x = -0.35 * swing_arc
		left_arm.rotation.y = 0.0
	else:
		var breath: float = sin(next_phase * 0.45) * 0.02
		torso.rotation.x = MathUtils.damp_float(torso.rotation.x, -0.04 * move_blend + breath, 10.0, delta)
		right_arm.rotation.x = MathUtils.damp_float(right_arm.rotation.x, -leg_swing * 0.65 - 0.12, 12.0, delta)
		right_arm.rotation.y = MathUtils.damp_float(right_arm.rotation.y, 0.0, 12.0, delta)
		left_arm.rotation.x = MathUtils.damp_float(left_arm.rotation.x, leg_swing * 0.65 - 0.08, 12.0, delta)
		left_arm.rotation.y = MathUtils.damp_float(left_arm.rotation.y, 0.0, 12.0, delta)

	return next_phase


static func build_ranged_weapon_mesh(weapon_id: StringName) -> Dictionary:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.14, 0.16, 1.0)
	steel.metallic = 0.72
	steel.roughness = 0.42

	var dark_polymer := StandardMaterial3D.new()
	dark_polymer.albedo_color = Color(0.08, 0.085, 0.09, 1.0)
	dark_polymer.roughness = 0.78

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.26, 0.16, 0.10, 1.0)
	wood.roughness = 0.75

	var muzzle_z: float = -0.52

	match weapon_id:
		&"shotgun":
			_add_box(root, Vector3(0.075, 0.11, 0.34), Vector3(0.0, 0.02, -0.06), steel)
			_add_box(root, Vector3(0.065, 0.10, 0.28), Vector3(0.0, -0.01, 0.22), wood) # Culata madera
			_add_box(root, Vector3(0.045, 0.045, 0.56), Vector3(0.0, 0.05, -0.46), steel) # Cañón
			_add_box(root, Vector3(0.062, 0.058, 0.22), Vector3(0.0, -0.01, -0.40), wood) # Corredera bomba
			muzzle_z = -0.76
		&"sniper":
			_add_box(root, Vector3(0.075, 0.10, 0.44), Vector3(0.0, 0.02, -0.04), dark_polymer)
			_add_box(root, Vector3(0.065, 0.11, 0.30), Vector3(0.0, -0.01, 0.26), dark_polymer)
			_add_box(root, Vector3(0.036, 0.036, 0.74), Vector3(0.0, 0.04, -0.58), steel) # Cañón largo
			_add_box(root, Vector3(0.055, 0.055, 0.28), Vector3(0.0, 0.11, -0.10), steel) # Mira telescópica
			muzzle_z = -0.96
		&"pistol":
			_add_box(root, Vector3(0.048, 0.065, 0.24), Vector3(0.0, 0.04, -0.10), steel)
			_add_box(root, Vector3(0.044, 0.12, 0.065), Vector3(0.0, -0.04, -0.01), dark_polymer)
			muzzle_z = -0.24
		&"crossbow":
			_add_box(root, Vector3(0.06, 0.07, 0.66), Vector3(0.0, 0.02, -0.18), wood)
			_add_box(root, Vector3(0.56, 0.035, 0.06), Vector3(0.0, 0.04, -0.48), steel) # Arco frontal
			_add_box(root, Vector3(0.02, 0.02, 0.32), Vector3(0.0, 0.055, -0.32), dark_polymer) # Virote cargado
			muzzle_z = -0.54
		&"smg":
			_add_box(root, Vector3(0.065, 0.095, 0.34), Vector3(0.0, 0.03, -0.12), dark_polymer)
			_add_box(root, Vector3(0.040, 0.040, 0.22), Vector3(0.0, 0.04, -0.38), steel)
			_add_box(root, Vector3(0.042, 0.18, 0.055), Vector3(0.0, -0.09, -0.16), steel) # Cargador largo
			muzzle_z = -0.50
		_: # assault_rifle y fallback
			_add_box(root, Vector3(0.070, 0.105, 0.42), Vector3(0.0, 0.02, -0.10), dark_polymer)
			_add_box(root, Vector3(0.060, 0.10, 0.26), Vector3(0.0, -0.01, 0.22), dark_polymer)
			_add_box(root, Vector3(0.038, 0.038, 0.46), Vector3(0.0, 0.04, -0.50), steel)
			_add_box(root, Vector3(0.044, 0.16, 0.075), Vector3(0.0, -0.09, -0.15), steel) # Cargador curvo
			muzzle_z = -0.74

	return {"root": root, "muzzle_z": muzzle_z}


static func build_melee_weapon_mesh(weapon_id: StringName) -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.47, 0.50, 1.0)
	steel.metallic = 0.80
	steel.roughness = 0.38

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.28, 0.18, 0.11, 1.0)
	wood.roughness = 0.80

	var rust_red := StandardMaterial3D.new()
	rust_red.albedo_color = Color(0.46, 0.14, 0.11, 1.0)
	rust_red.metallic = 0.45
	rust_red.roughness = 0.55

	match weapon_id:
		&"combat_knife":
			_add_box(root, Vector3(0.035, 0.035, 0.14), Vector3(0.0, 0.0, -0.04), wood)
			_add_box(root, Vector3(0.018, 0.042, 0.22), Vector3(0.0, 0.0, -0.22), steel)
		&"spiked_bat":
			_add_box(root, Vector3(0.055, 0.055, 0.72), Vector3(0.0, 0.0, -0.34), wood)
			_add_box(root, Vector3(0.11, 0.025, 0.025), Vector3(0.0, 0.0, -0.58), steel)
			_add_box(root, Vector3(0.025, 0.11, 0.025), Vector3(0.0, 0.0, -0.50), steel)
		&"machete":
			_add_box(root, Vector3(0.038, 0.040, 0.16), Vector3(0.0, 0.0, -0.05), wood)
			_add_box(root, Vector3(0.016, 0.075, 0.52), Vector3(0.0, 0.01, -0.39), steel)
		&"fire_axe":
			_add_box(root, Vector3(0.048, 0.052, 0.78), Vector3(0.0, 0.0, -0.36), wood)
			_add_box(root, Vector3(0.035, 0.18, 0.22), Vector3(0.0, 0.05, -0.68), rust_red)
			_add_box(root, Vector3(0.020, 0.17, 0.06), Vector3(0.0, 0.05, -0.78), steel)
		_: # crowbar
			_add_box(root, Vector3(0.038, 0.038, 0.64), Vector3(0.0, 0.0, -0.30), rust_red)
			_add_box(root, Vector3(0.042, 0.10, 0.10), Vector3(0.0, 0.03, -0.62), steel)

	return root


static func attach_equipped_weapons(
	hand_mount: Node3D,
	back_mount: Node3D,
	muzzle_marker: Marker3D,
	ranged_id: StringName,
	melee_id: StringName,
	previous_meshes: Dictionary = {}
) -> Dictionary:
	if hand_mount == null or back_mount == null:
		return previous_meshes

	for key: String in ["melee_hand", "ranged_hand", "ranged_back"]:
		var prev_node := previous_meshes.get(key, null) as Node3D
		if prev_node != null and is_instance_valid(prev_node):
			prev_node.queue_free()

	var melee_hand: Node3D = build_melee_weapon_mesh(melee_id)
	melee_hand.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	hand_mount.add_child(melee_hand)

	var built_hand: Dictionary = build_ranged_weapon_mesh(ranged_id)
	var ranged_hand := built_hand["root"] as Node3D
	ranged_hand.rotation_degrees = Vector3(-84.0, 0.0, 0.0)
	hand_mount.add_child(ranged_hand)
	if muzzle_marker != null:
		muzzle_marker.position = Vector3(0.0, float(built_hand["muzzle_z"]), -0.10)

	var built_back: Dictionary = build_ranged_weapon_mesh(ranged_id)
	var ranged_back := built_back["root"] as Node3D
	back_mount.add_child(ranged_back)

	return {
		"melee_hand": melee_hand,
		"ranged_hand": ranged_hand,
		"ranged_back": ranged_back,
	}


static func sync_weapon_visibility(meshes: Dictionary, holding_ranged: bool) -> void:
	var ranged_hand := meshes.get("ranged_hand", null) as Node3D
	var ranged_back := meshes.get("ranged_back", null) as Node3D
	var melee_hand := meshes.get("melee_hand", null) as Node3D
	if ranged_hand != null:
		ranged_hand.visible = holding_ranged
	if ranged_back != null:
		ranged_back.visible = not holding_ranged
	if melee_hand != null:
		melee_hand.visible = not holding_ranged


static func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
