class_name HumanoidRigBuilder
extends RefCounted

## Constructor procedural de personajes articulados (torso, extremidades, equipo por zona)
## y modelos 3D detallados para las 6 armas a distancia (con mods visuales) y 5 armas cuerpo a cuerpo.

const ARMOR_SLOT_HEAD: int = 0
const ARMOR_SLOT_BODY: int = 1
const ARMOR_SLOT_LEGS: int = 2
const ARMOR_SLOT_FEET: int = 3

static var _model_specs: Dictionary = {}  # weapon_id -> WeaponModelSpec (o null si el arma no define modelo)


static func build_survivor_rig(parent_root: Node3D, tint_color: Color) -> Dictionary:
	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = tint_color.darkened(0.28)
	shirt_mat.roughness = 0.88

	var base_pants_mat := StandardMaterial3D.new()
	base_pants_mat.albedo_color = Color(0.14, 0.14, 0.16, 1.0)
	base_pants_mat.roughness = 0.92

	var base_shoe_mat := StandardMaterial3D.new()
	base_shoe_mat.albedo_color = Color(0.10, 0.09, 0.08, 1.0)
	base_shoe_mat.roughness = 0.88

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.76, 0.62, 0.50, 1.0)
	skin_mat.roughness = 0.80

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.12, 0.10, 0.09, 1.0)
	hair_mat.roughness = 0.90

	var pack_mat := StandardMaterial3D.new()
	pack_mat.albedo_color = Color(0.20, 0.19, 0.15, 1.0)
	pack_mat.roughness = 0.90

	# Piernas pivotadas en cadera (y = 0.78)
	var left_leg_pivot := Node3D.new()
	left_leg_pivot.position = Vector3(-0.13, 0.78, 0.0)
	parent_root.add_child(left_leg_pivot)
	_add_box(left_leg_pivot, Vector3(0.15, 0.54, 0.16), Vector3(0.0, -0.31, 0.0), base_pants_mat)
	_add_box(left_leg_pivot, Vector3(0.155, 0.18, 0.22), Vector3(0.0, -0.67, -0.02), base_shoe_mat)

	var left_leg_armor_mount := Node3D.new()
	left_leg_pivot.add_child(left_leg_armor_mount)
	var left_boot_armor_mount := Node3D.new()
	left_leg_pivot.add_child(left_boot_armor_mount)

	var right_leg_pivot := Node3D.new()
	right_leg_pivot.position = Vector3(0.13, 0.78, 0.0)
	parent_root.add_child(right_leg_pivot)
	_add_box(right_leg_pivot, Vector3(0.15, 0.54, 0.16), Vector3(0.0, -0.31, 0.0), base_pants_mat)
	_add_box(right_leg_pivot, Vector3(0.155, 0.18, 0.22), Vector3(0.0, -0.67, -0.02), base_shoe_mat)

	var right_leg_armor_mount := Node3D.new()
	right_leg_pivot.add_child(right_leg_armor_mount)
	var right_boot_armor_mount := Node3D.new()
	right_leg_pivot.add_child(right_boot_armor_mount)

	# Torso base + mochila
	var torso_pivot := Node3D.new()
	torso_pivot.position = Vector3(0.0, 0.82, 0.0)
	parent_root.add_child(torso_pivot)

	_add_box(torso_pivot, Vector3(0.42, 0.58, 0.23), Vector3(0.0, 0.29, 0.0), shirt_mat)
	_add_box(torso_pivot, Vector3(0.43, 0.07, 0.25), Vector3(0.0, 0.03, 0.0), base_shoe_mat) # Cinturón
	_add_box(torso_pivot, Vector3(0.30, 0.40, 0.16), Vector3(0.0, 0.32, 0.19), pack_mat) # Mochila

	var body_armor_mount := Node3D.new()
	torso_pivot.add_child(body_armor_mount)

	# Cuello y cabeza base
	_add_box(torso_pivot, Vector3(0.14, 0.12, 0.14), Vector3(0.0, 0.62, 0.0), skin_mat)
	var head := _add_box(torso_pivot, Vector3(0.28, 0.30, 0.28), Vector3(0.0, 0.78, -0.01), skin_mat)
	_add_box(torso_pivot, Vector3(0.295, 0.11, 0.295), Vector3(0.0, 0.89, 0.0), hair_mat)

	var head_armor_mount := Node3D.new()
	torso_pivot.add_child(head_armor_mount)

	# Brazos pivotados en hombros
	var left_arm_pivot := Node3D.new()
	left_arm_pivot.position = Vector3(-0.29, 0.52, 0.0)
	torso_pivot.add_child(left_arm_pivot)
	_add_box(left_arm_pivot, Vector3(0.14, 0.34, 0.14), Vector3(0.0, -0.15, 0.0), shirt_mat)
	_add_box(left_arm_pivot, Vector3(0.12, 0.24, 0.12), Vector3(0.0, -0.40, -0.03), skin_mat)

	var right_arm_pivot := Node3D.new()
	right_arm_pivot.position = Vector3(0.29, 0.52, 0.0)
	torso_pivot.add_child(right_arm_pivot)
	_add_box(right_arm_pivot, Vector3(0.14, 0.34, 0.14), Vector3(0.0, -0.15, 0.0), shirt_mat)
	_add_box(right_arm_pivot, Vector3(0.12, 0.24, 0.12), Vector3(0.0, -0.40, -0.03), skin_mat)

	var hand_mount := Node3D.new()
	hand_mount.position = Vector3(0.0, -0.48, -0.08)
	right_arm_pivot.add_child(hand_mount)

	var back_mount := Node3D.new()
	back_mount.position = Vector3(0.14, 0.34, 0.29)
	back_mount.rotation_degrees = Vector3(14.0, 12.0, -36.0)
	torso_pivot.add_child(back_mount)

	var hip_mount := Node3D.new()
	hip_mount.position = Vector3(0.21, 0.02, 0.0)
	hip_mount.rotation_degrees = Vector3(-100.0, 0.0, 0.0)
	torso_pivot.add_child(hip_mount)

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
		"hip_mount": hip_mount,
		"muzzle": muzzle_marker,
		"jacket_mat": shirt_mat,
		"armor_head_mount": head_armor_mount,
		"armor_body_mount": body_armor_mount,
		"armor_left_leg_mount": left_leg_armor_mount,
		"armor_right_leg_mount": right_leg_armor_mount,
		"armor_left_boot_mount": left_boot_armor_mount,
		"armor_right_boot_mount": right_boot_armor_mount,
	}


static func set_rig_tint(rig: Dictionary, tint_color: Color) -> void:
	var mat := rig.get("jacket_mat", null) as StandardMaterial3D
	if mat != null:
		mat.albedo_color = tint_color.darkened(0.28)


static func apply_equipped_armor(rig: Dictionary, equipped_armor_ids: Dictionary) -> void:
	## Actualiza las piezas 3D visibles de Cabeza, Cuerpo, Piernas y Pies sobre el rig.
	var head_mount := rig.get("armor_head_mount", null) as Node3D
	var body_mount := rig.get("armor_body_mount", null) as Node3D
	var l_leg_mount := rig.get("armor_left_leg_mount", null) as Node3D
	var r_leg_mount := rig.get("armor_right_leg_mount", null) as Node3D
	var l_boot_mount := rig.get("armor_left_boot_mount", null) as Node3D
	var r_boot_mount := rig.get("armor_right_boot_mount", null) as Node3D

	for m: Node3D in [head_mount, body_mount, l_leg_mount, r_leg_mount, l_boot_mount, r_boot_mount]:
		if m != null:
			_clear_children(m)

	var head_id: StringName = StringName(str(equipped_armor_ids.get(ARMOR_SLOT_HEAD, equipped_armor_ids.get("0", &""))))
	var body_id: StringName = StringName(str(equipped_armor_ids.get(ARMOR_SLOT_BODY, equipped_armor_ids.get("1", &""))))
	var legs_id: StringName = StringName(str(equipped_armor_ids.get(ARMOR_SLOT_LEGS, equipped_armor_ids.get("2", &""))))
	var feet_id: StringName = StringName(str(equipped_armor_ids.get(ARMOR_SLOT_FEET, equipped_armor_ids.get("3", &""))))

	# 1. Cabeza
	if head_mount != null and head_id != &"":
		match head_id:
			&"eq_head_cap":
				var cap_mat := _make_mat(Color(0.18, 0.21, 0.17, 1.0), 0.85, 0.05)
				_add_box(head_mount, Vector3(0.31, 0.11, 0.31), Vector3(0.0, 0.90, 0.0), cap_mat)
				_add_box(head_mount, Vector3(0.30, 0.035, 0.13), Vector3(0.0, 0.85, -0.19), cap_mat)
			&"eq_head_riot":
				var riot_mat := _make_mat(Color(0.15, 0.18, 0.22, 1.0), 0.55, 0.35)
				var visor_mat := _make_mat(Color(0.28, 0.45, 0.56, 0.85), 0.18, 0.25)
				_add_box(head_mount, Vector3(0.35, 0.24, 0.35), Vector3(0.0, 0.86, 0.0), riot_mat)
				_add_box(head_mount, Vector3(0.32, 0.13, 0.04), Vector3(0.0, 0.78, -0.18), visor_mat)
			_: # eq_head_ballistic y cascos tácticos
				var kevlar_mat := _make_mat(Color(0.22, 0.24, 0.18, 1.0), 0.72, 0.18)
				var nv_mount := _make_mat(Color(0.12, 0.12, 0.13, 1.0), 0.45, 0.65)
				_add_box(head_mount, Vector3(0.36, 0.23, 0.36), Vector3(0.0, 0.86, 0.0), kevlar_mat)
				_add_box(head_mount, Vector3(0.09, 0.06, 0.06), Vector3(0.0, 0.87, -0.19), nv_mount)

	# 2. Cuerpo
	if body_mount != null and body_id != &"":
		match body_id:
			&"eq_body_jacket":
				var leather_mat := _make_mat(Color(0.28, 0.18, 0.12, 1.0), 0.78, 0.08)
				_add_box(body_mount, Vector3(0.47, 0.56, 0.27), Vector3(0.0, 0.29, 0.0), leather_mat)
			&"eq_body_vest":
				var vest_mat := _make_mat(Color(0.16, 0.19, 0.16, 1.0), 0.76, 0.18)
				var pouch_mat := _make_mat(Color(0.26, 0.24, 0.18, 1.0), 0.88, 0.05)
				_add_box(body_mount, Vector3(0.48, 0.44, 0.29), Vector3(0.0, 0.33, 0.0), vest_mat)
				_add_box(body_mount, Vector3(0.12, 0.14, 0.06), Vector3(-0.13, 0.22, -0.16), pouch_mat)
				_add_box(body_mount, Vector3(0.12, 0.14, 0.06), Vector3(0.13, 0.22, -0.16), pouch_mat)
			_: # eq_body_heavy
				var plate_mat := _make_mat(Color(0.17, 0.18, 0.20, 1.0), 0.46, 0.55)
				var trim_mat := _make_mat(Color(0.35, 0.32, 0.24, 1.0), 0.65, 0.30)
				_add_box(body_mount, Vector3(0.53, 0.50, 0.34), Vector3(0.0, 0.33, 0.0), plate_mat)
				_add_box(body_mount, Vector3(0.16, 0.14, 0.28), Vector3(-0.29, 0.52, 0.0), trim_mat) # Hombrera izq
				_add_box(body_mount, Vector3(0.16, 0.14, 0.28), Vector3(0.29, 0.52, 0.0), trim_mat) # Hombrera der

	# 3. Piernas
	if l_leg_mount != null and r_leg_mount != null and legs_id != &"":
		match legs_id:
			&"eq_legs_jeans":
				var denim_mat := _make_mat(Color(0.16, 0.22, 0.32, 1.0), 0.90, 0.0)
				_add_box(l_leg_mount, Vector3(0.17, 0.55, 0.19), Vector3(0.0, -0.31, 0.0), denim_mat)
				_add_box(r_leg_mount, Vector3(0.17, 0.55, 0.19), Vector3(0.0, -0.31, 0.0), denim_mat)
			&"eq_legs_cargo":
				var cargo_mat := _make_mat(Color(0.24, 0.23, 0.17, 1.0), 0.88, 0.0)
				var pocket_mat := _make_mat(Color(0.19, 0.18, 0.13, 1.0), 0.90, 0.0)
				_add_box(l_leg_mount, Vector3(0.18, 0.55, 0.20), Vector3(0.0, -0.31, 0.0), cargo_mat)
				_add_box(r_leg_mount, Vector3(0.18, 0.55, 0.20), Vector3(0.0, -0.31, 0.0), cargo_mat)
				_add_box(l_leg_mount, Vector3(0.05, 0.16, 0.12), Vector3(-0.10, -0.32, 0.0), pocket_mat)
				_add_box(r_leg_mount, Vector3(0.05, 0.16, 0.12), Vector3(0.10, -0.32, 0.0), pocket_mat)
			_: # eq_legs_riot
				var tac_mat := _make_mat(Color(0.14, 0.15, 0.17, 1.0), 0.78, 0.15)
				var pad_mat := _make_mat(Color(0.24, 0.25, 0.28, 1.0), 0.45, 0.55)
				_add_box(l_leg_mount, Vector3(0.18, 0.55, 0.20), Vector3(0.0, -0.31, 0.0), tac_mat)
				_add_box(r_leg_mount, Vector3(0.18, 0.55, 0.20), Vector3(0.0, -0.31, 0.0), tac_mat)
				_add_box(l_leg_mount, Vector3(0.17, 0.16, 0.06), Vector3(0.0, -0.37, -0.10), pad_mat) # Rodillera
				_add_box(r_leg_mount, Vector3(0.17, 0.16, 0.06), Vector3(0.0, -0.37, -0.10), pad_mat)

	# 4. Pies
	if l_boot_mount != null and r_boot_mount != null and feet_id != &"":
		match feet_id:
			&"eq_feet_sneakers":
				var sneak_mat := _make_mat(Color(0.32, 0.34, 0.38, 1.0), 0.75, 0.0)
				_add_box(l_boot_mount, Vector3(0.17, 0.18, 0.25), Vector3(0.0, -0.67, -0.03), sneak_mat)
				_add_box(r_boot_mount, Vector3(0.17, 0.18, 0.25), Vector3(0.0, -0.67, -0.03), sneak_mat)
			&"eq_feet_stealth":
				var stealth_mat := _make_mat(Color(0.07, 0.08, 0.09, 1.0), 0.92, 0.05)
				_add_box(l_boot_mount, Vector3(0.17, 0.22, 0.25), Vector3(0.0, -0.65, -0.03), stealth_mat)
				_add_box(r_boot_mount, Vector3(0.17, 0.22, 0.25), Vector3(0.0, -0.65, -0.03), stealth_mat)
			_: # eq_feet_boots
				var boot_mat := _make_mat(Color(0.20, 0.13, 0.09, 1.0), 0.76, 0.15)
				_add_box(l_boot_mount, Vector3(0.185, 0.24, 0.27), Vector3(0.0, -0.64, -0.03), boot_mat)
				_add_box(r_boot_mount, Vector3(0.185, 0.24, 0.27), Vector3(0.0, -0.64, -0.03), boot_mat)


static func build_ranged_weapon_mesh(weapon_id: StringName, installed_mods: Dictionary = {}) -> Dictionary:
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
	var optic_pos := Vector3(0.0, 0.095, -0.10)
	var mag_pos := Vector3(0.0, -0.09, -0.15)
	var underbarrel_pos := Vector3(0.0, -0.03, -0.36)

	var spec: WeaponModelSpec = _get_model_spec(weapon_id, true)
	var overridden: bool = WeaponModelRegistry.has_override(weapon_id)
	var model: Node3D = _build_weapon_model(weapon_id, spec)
	var offhand: Variant = null  # Vector3 en espacio del arma, o null = la mano izquierda sigue la animación
	var offhand_roll: float = 0.0
	if model != null:
		root.add_child(model)
		if model.has_meta("muzzle_local"):
			muzzle_z = (model.get_meta("muzzle_local") as Vector3).z
		elif overridden:
			muzzle_z = WeaponModelRegistry.get_muzzle_z(weapon_id)
		else:
			muzzle_z = -WeaponModelFitLogic.muzzle_distance(spec.length_m, spec.grip_t)
		if overridden:
			offhand = model.get_meta("offhand_local", null)
		elif spec.effective_two_handed():
			offhand = model.get_meta("offhand_local", spec.offhand_local())
			offhand_roll = spec.effective_offhand_roll()
		optic_pos = Vector3(0.0, 0.095, muzzle_z * 0.25)
		mag_pos = Vector3(0.0, -0.09, muzzle_z * 0.2)
		underbarrel_pos = Vector3(0.0, -0.03, muzzle_z * 0.65)
	else:
		_add_procedural_ranged_body(root, weapon_id, steel, dark_polymer, wood)
		match weapon_id:
			&"shotgun":
				muzzle_z = -0.76
				optic_pos = Vector3(0.0, 0.095, -0.08)
				underbarrel_pos = Vector3(0.0, -0.03, -0.54)
			&"sniper":
				muzzle_z = -0.96
				optic_pos = Vector3(0.0, 0.125, -0.10)
				mag_pos = Vector3(0.0, -0.07, -0.10)
				underbarrel_pos = Vector3(0.0, -0.02, -0.66)
			&"pistol":
				muzzle_z = -0.24
				optic_pos = Vector3(0.0, 0.085, -0.06)
				mag_pos = Vector3(0.0, -0.10, -0.01)
				underbarrel_pos = Vector3(0.0, -0.005, -0.16)
			&"crossbow":
				muzzle_z = -0.54
				optic_pos = Vector3(0.0, 0.085, -0.12)
				underbarrel_pos = Vector3(0.0, -0.025, -0.38)
			&"smg":
				muzzle_z = -0.50
				optic_pos = Vector3(0.0, 0.095, -0.12)
				mag_pos = Vector3(0.0, -0.14, -0.16)
				underbarrel_pos = Vector3(0.0, -0.025, -0.32)
			_:
				muzzle_z = -0.74

	muzzle_z = _add_ranged_mods(root, installed_mods, muzzle_z, optic_pos, mag_pos, underbarrel_pos)
	if model == null:
		offhand = Vector3(0.0, -0.03, muzzle_z * 0.45)
	return {"root": root, "muzzle_z": muzzle_z, "offhand": offhand, "offhand_roll": offhand_roll}


## Caja procedural de reserva para armas sin `WeaponModelSpec` (o con el modelo ausente).
static func _add_procedural_ranged_body(root: Node3D, weapon_id: StringName, steel: Material, dark_polymer: Material, wood: Material) -> void:
	match weapon_id:
		&"shotgun":
			_add_box(root, Vector3(0.075, 0.11, 0.34), Vector3(0.0, 0.02, -0.06), steel)
			_add_box(root, Vector3(0.065, 0.10, 0.28), Vector3(0.0, -0.01, 0.22), wood)
			_add_box(root, Vector3(0.045, 0.045, 0.56), Vector3(0.0, 0.05, -0.46), steel)
			_add_box(root, Vector3(0.062, 0.058, 0.22), Vector3(0.0, -0.01, -0.40), wood)
		&"sniper":
			_add_box(root, Vector3(0.075, 0.10, 0.44), Vector3(0.0, 0.02, -0.04), dark_polymer)
			_add_box(root, Vector3(0.065, 0.11, 0.30), Vector3(0.0, -0.01, 0.26), dark_polymer)
			_add_box(root, Vector3(0.036, 0.036, 0.74), Vector3(0.0, 0.04, -0.58), steel)
			_add_box(root, Vector3(0.055, 0.055, 0.28), Vector3(0.0, 0.11, -0.10), steel)
		&"pistol":
			_add_box(root, Vector3(0.048, 0.065, 0.24), Vector3(0.0, 0.04, -0.10), steel)
			_add_box(root, Vector3(0.044, 0.12, 0.065), Vector3(0.0, -0.04, -0.01), dark_polymer)
		&"crossbow":
			_add_box(root, Vector3(0.06, 0.07, 0.66), Vector3(0.0, 0.02, -0.18), wood)
			_add_box(root, Vector3(0.56, 0.035, 0.06), Vector3(0.0, 0.04, -0.48), steel)
			_add_box(root, Vector3(0.02, 0.02, 0.32), Vector3(0.0, 0.055, -0.32), dark_polymer)
		&"smg":
			_add_box(root, Vector3(0.065, 0.095, 0.34), Vector3(0.0, 0.03, -0.12), dark_polymer)
			_add_box(root, Vector3(0.040, 0.040, 0.22), Vector3(0.0, 0.04, -0.38), steel)
			_add_box(root, Vector3(0.042, 0.18, 0.055), Vector3(0.0, -0.09, -0.16), steel)
		_: # assault_rifle y fallback
			_add_box(root, Vector3(0.070, 0.105, 0.42), Vector3(0.0, 0.02, -0.10), dark_polymer)
			_add_box(root, Vector3(0.060, 0.10, 0.26), Vector3(0.0, -0.01, 0.22), dark_polymer)
			_add_box(root, Vector3(0.038, 0.038, 0.46), Vector3(0.0, 0.04, -0.50), steel)
			_add_box(root, Vector3(0.044, 0.16, 0.075), Vector3(0.0, -0.09, -0.15), steel)


## Modificadores acoplados visibles sobre el arma. Devuelve la posición Z de la boca resultante (los supresores/compensadores la alargan).
static func _add_ranged_mods(
	root: Node3D,
	installed_mods: Dictionary,
	muzzle_z: float,
	optic_pos: Vector3,
	mag_pos: Vector3,
	underbarrel_pos: Vector3
) -> float:
	# Modificadores acoplados visibles sobre el arma
	var mod_ids: Array[StringName] = []
	for mv: Variant in installed_mods.values():
		var mid := StringName(str(mv))
		if mid != &"":
			mod_ids.append(mid)

	if mod_ids.has(&"mod_suppressor"):
		var sup_mat := _make_mat(Color(0.09, 0.10, 0.11, 1.0), 0.38, 0.78)
		_add_box(root, Vector3(0.052, 0.052, 0.22), Vector3(0.0, 0.04, muzzle_z - 0.10), sup_mat)
		muzzle_z -= 0.21
	elif mod_ids.has(&"mod_compensator") or mod_ids.has(&"mod_choke"):
		var comp_mat := _make_mat(Color(0.24, 0.25, 0.28, 1.0), 0.35, 0.85)
		_add_box(root, Vector3(0.050, 0.050, 0.10), Vector3(0.0, 0.04, muzzle_z - 0.04), comp_mat)
		muzzle_z -= 0.09

	if mod_ids.has(&"mod_red_dot"):
		var dot_frame := _make_mat(Color(0.11, 0.12, 0.13, 1.0), 0.45, 0.65)
		var red_lens := _make_mat(Color(0.95, 0.20, 0.18, 1.0), 0.15, 0.0)
		_add_box(root, Vector3(0.046, 0.044, 0.085), optic_pos, dot_frame)
		_add_box(root, Vector3(0.022, 0.018, 0.015), optic_pos + Vector3(0.0, 0.008, -0.02), red_lens)
	elif mod_ids.has(&"mod_scope_4x"):
		var scope_mat := _make_mat(Color(0.10, 0.11, 0.12, 1.0), 0.35, 0.80)
		_add_box(root, Vector3(0.058, 0.058, 0.24), optic_pos + Vector3(0.0, 0.01, 0.0), scope_mat)

	if mod_ids.has(&"mod_mag_extended"):
		var ext_mat := _make_mat(Color(0.20, 0.21, 0.18, 1.0), 0.55, 0.50)
		_add_box(root, Vector3(0.046, 0.14, 0.072), mag_pos + Vector3(0.0, -0.07, 0.0), ext_mat)
	elif mod_ids.has(&"mod_mag_fast"):
		var tape_mat := _make_mat(Color(0.15, 0.32, 0.52, 1.0), 0.78, 0.10)
		_add_box(root, Vector3(0.058, 0.055, 0.082), mag_pos, tape_mat)

	if mod_ids.has(&"mod_bipod"):
		var bipod_mat := _make_mat(Color(0.15, 0.16, 0.17, 1.0), 0.42, 0.72)
		_add_box(root, Vector3(0.06, 0.03, 0.06), underbarrel_pos, bipod_mat)
		_add_box(root, Vector3(0.022, 0.16, 0.022), underbarrel_pos + Vector3(-0.055, -0.08, 0.0), bipod_mat)
		_add_box(root, Vector3(0.022, 0.16, 0.022), underbarrel_pos + Vector3(0.055, -0.08, 0.0), bipod_mat)
	elif mod_ids.has(&"mod_grip_vertical"):
		var grip_mat := _make_mat(Color(0.12, 0.12, 0.13, 1.0), 0.80, 0.10)
		_add_box(root, Vector3(0.036, 0.11, 0.040), underbarrel_pos + Vector3(0.0, -0.045, 0.0), grip_mat)
	elif mod_ids.has(&"mod_laser_light"):
		var tac_mat := _make_mat(Color(0.16, 0.16, 0.18, 1.0), 0.40, 0.70)
		var laser_tip := _make_mat(Color(0.95, 0.16, 0.16, 1.0), 0.1, 0.0)
		_add_box(root, Vector3(0.040, 0.038, 0.10), underbarrel_pos + Vector3(0.02, -0.01, 0.0), tac_mat)
		_add_box(root, Vector3(0.018, 0.018, 0.02), underbarrel_pos + Vector3(0.02, -0.01, -0.055), laser_tip)

	return muzzle_z


static func build_melee_weapon_mesh(weapon_id: StringName) -> Node3D:
	var root := Node3D.new()
	var model: Node3D = _build_weapon_model(weapon_id, _get_model_spec(weapon_id, false))
	if model != null:
		root.add_child(model)
		return root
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


## Punta del arma en el espacio local de `weapon_root` (el origen es el agarre): la esquina de las cajas de sus mallas
## más alejada del origen. Sirve para la estela del golpe; si no hay mallas, 0.6 m hacia -Z.
static func estimate_weapon_tip(weapon_root: Node3D) -> Vector3:
	var best: Vector3 = Vector3(0.0, 0.0, -0.6)
	var best_d: float = 0.0
	var inv: Transform3D = weapon_root.global_transform.affine_inverse()
	for node: Node in weapon_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var to_root: Transform3D = inv * mi.global_transform
		var box: AABB = mi.mesh.get_aabb()
		for i: int in 8:
			var corner: Vector3 = to_root * box.get_endpoint(i)
			var d: float = corner.length_squared()
			if d > best_d:
				best_d = d
				best = corner
	return best


static func attach_equipped_weapons(
	hand_mount: Node3D,
	back_mount: Node3D,
	muzzle_marker: Marker3D,
	ranged_id: StringName,
	melee_id: StringName,
	previous_meshes: Dictionary = {},
	installed_mods: Dictionary = {},
	skeletal: bool = false,
	hip_mount: Node3D = null
) -> Dictionary:
	if hand_mount == null or back_mount == null:
		return previous_meshes

	for key: String in ["melee_hand", "ranged_hand", "ranged_back"]:
		var prev_node := previous_meshes.get(key, null) as Node3D
		if prev_node != null and is_instance_valid(prev_node):
			prev_node.queue_free()

	var melee_hand: Node3D = build_melee_weapon_mesh(melee_id)
	# Esquelético: el anclaje de mano ya trae la orientación de reposo; 30° deja la hoja colgando junto al muslo sin atravesarlo
	melee_hand.rotation_degrees = melee_hold_rotation(skeletal)
	hand_mount.add_child(melee_hand)

	var ranged_hand: Node3D = null
	var ranged_back: Node3D = null
	if ranged_id != &"":
		var built_hand: Dictionary = build_ranged_weapon_mesh(ranged_id, installed_mods)
		ranged_hand = built_hand["root"] as Node3D
		ranged_hand.rotation_degrees = Vector3.ZERO if skeletal else Vector3(-84.0, 0.0, 0.0)
		if built_hand["offhand"] != null:
			ranged_hand.set_meta("offhand_local", built_hand["offhand"])
			ranged_hand.set_meta("offhand_roll", built_hand["offhand_roll"])
		hand_mount.add_child(ranged_hand)
		if muzzle_marker != null:
			if skeletal:
				muzzle_marker.position = Vector3(0.0, 0.04, float(built_hand["muzzle_z"]))
			else:
				muzzle_marker.position = Vector3(0.0, float(built_hand["muzzle_z"]), -0.10)

		var built_back: Dictionary = build_ranged_weapon_mesh(ranged_id, installed_mods)
		ranged_back = built_back["root"] as Node3D
		# Las pistolas se enfundan en la cadera; el resto de armas largas van a la espalda
		if hip_mount != null and _is_pistol(ranged_id):
			hip_mount.add_child(ranged_back)
		else:
			back_mount.add_child(ranged_back)

	return {
		"melee_hand": melee_hand,
		"ranged_hand": ranged_hand,
		"ranged_back": ranged_back,
	}


## Orientación del arma melee en reposo (relativa al anclaje de mano).
static func melee_hold_rotation(skeletal: bool) -> Vector3:
	return Vector3(30.0, 0.0, 0.0) if skeletal else Vector3(-16.0, 0.0, 0.0)


## Barrido procedural del arma melee durante un golpe (no hay clips de melee con arma): la levanta hacia delante y la
## baja cruzando de un lado a otro. `swing_t` va de 1 (inicio) a 0 (fin); fuera del golpe deja la pose de reposo.
static func apply_melee_swing(melee_node: Node3D, skeletal: bool, swing_t: float) -> void:
	if melee_node == null:
		return
	var base: Vector3 = melee_hold_rotation(skeletal)
	if swing_t <= 0.0:
		melee_node.rotation_degrees = base
		return
	var p: float = clampf(1.0 - swing_t, 0.0, 1.0)  # 0 → 1 a lo largo del golpe
	var lift: float = sin(p * PI)                   # sube a mitad del golpe y vuelve
	melee_node.rotation_degrees = base + Vector3(95.0 * lift, lerpf(-40.0, 40.0, p), 0.0)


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


static func _is_pistol(weapon_id: StringName) -> bool:
	var data := GameDataCatalog.load_ranged_weapon_map().get(weapon_id, null) as RangedWeaponData
	return data != null and data.category == RangedWeaponData.WeaponCategory.PISTOL


## Modelo `.glb` del arma: el override de prueba de `WeaponModelRegistry` (rack de armas de dev) tiene prioridad sobre
## el `WeaponModelSpec` de `data/`. null = sin modelo (se usa la caja procedural).
static func _build_weapon_model(weapon_id: StringName, spec: WeaponModelSpec) -> Node3D:
	if WeaponModelRegistry.has_override(weapon_id):
		return WeaponModelRegistry.build_for(weapon_id)
	return WeaponModelRegistry.build_model(spec.to_registry_spec()) if spec != null else null


## `WeaponModelSpec` del arma (cacheado) o null si el arma no define modelo.
static func _get_model_spec(weapon_id: StringName, ranged: bool) -> WeaponModelSpec:
	var key: String = ("r:" if ranged else "m:") + String(weapon_id)
	if not _model_specs.has(key):
		var data: Resource = null
		if ranged:
			data = GameDataCatalog.load_ranged_weapon_map().get(weapon_id, null) as Resource
		else:
			data = GameDataCatalog.load_melee_weapon_map().get(weapon_id, null) as Resource
		_model_specs[key] = data.get("model_spec") if data != null else null
	return _model_specs[key] as WeaponModelSpec


static func _make_mat(col: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi
