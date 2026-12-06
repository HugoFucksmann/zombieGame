class_name CampfireDiorama3D
extends Control

## Diorama 3D nocturno alrededor de una fogata/barril en el claro del bosque:
## - Muestra en 3D a todos los supervivientes vivos de la comunidad con su armadura, armas y tinte reales.
## - El superviviente seleccionado avanza suavemente al frente junto al fuego mientras el resto espera en la niebla.
## - También soporta modo preview individual para la creación de personaje.

const HERO_SLOT: Dictionary = {
	"pos": Vector3(0.42, 0.0, 1.28),
	"yaw": -0.44,
}

const BG_SLOTS: Array[Dictionary] = [
	{"pos": Vector3(-0.30, 0.0, -0.58), "yaw": 0.28},
	{"pos": Vector3(1.22, 0.0, -0.78), "yaw": -0.35},
	{"pos": Vector3(-0.88, 0.0, -1.40), "yaw": 0.44},
	{"pos": Vector3(0.28, 0.0, -1.55), "yaw": -0.10},
	{"pos": Vector3(1.62, 0.0, -1.68), "yaw": -0.48},
	{"pos": Vector3(-0.34, 0.0, -2.28), "yaw": 0.18},
	{"pos": Vector3(0.94, 0.0, -2.38), "yaw": -0.24},
]

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _actors_root: Node3D
var _fire_light: OmniLight3D
var _fire_glow_mesh: MeshInstance3D

# char_id -> {root, rig, motion_driver, motion_state, weapons, tint, armor_sig, ranged_id, melee_id, mods_sig, target_pos, target_yaw}
var _actors: Dictionary = {}
var _selected_id: StringName = &""
var _time_acc: float = 0.0


func _ready() -> void:
	_build_viewport()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time_acc += delta

	# Parpadeo orgánico de la fogata / barril
	if _fire_light != null:
		var flicker: float = 1.0 + 0.12 * sin(_time_acc * 6.3) + 0.07 * cos(_time_acc * 11.7)
		_fire_light.light_energy = 2.85 * flicker
		_fire_light.position.x = -0.55 + sin(_time_acc * 4.1) * 0.025
		_fire_light.position.z = 1.85 + cos(_time_acc * 3.7) * 0.025
	if _fire_glow_mesh != null:
		var s: float = 0.96 + 0.08 * sin(_time_acc * 7.1)
		_fire_glow_mesh.scale = Vector3(s, 1.0, s)

	# Transición suave hacia el frente + respiración idle de cada superviviente
	var lerp_alpha: float = 1.0 - exp(-6.0 * delta)
	for key: Variant in _actors.keys():
		var entry: Dictionary = _actors[key] as Dictionary
		var root := entry.get("root", null) as Node3D
		if root == null or not is_instance_valid(root):
			continue
		var t_pos: Vector3 = entry.get("target_pos", Vector3.ZERO) as Vector3
		var t_yaw: float = float(entry.get("target_yaw", 0.0))
		root.position = root.position.lerp(t_pos, lerp_alpha)
		root.rotation.y = lerp_angle(root.rotation.y, t_yaw, lerp_alpha)

		var rig: Dictionary = entry.get("rig", {}) as Dictionary
		var driver := entry.get("motion_driver", null) as HumanoidMotionDriver
		var mstate: Dictionary = entry.get("motion_state", {}) as Dictionary
		if driver != null and not rig.is_empty():
			driver.step(rig, delta, mstate)


func _build_viewport() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport_container.add_child(_viewport)

	_setup_night_campfire_world()


func _setup_night_campfire_world() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.022, 0.030, 0.040, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.14, 0.19, 0.26, 1.0)
	env.ambient_light_energy = 0.36
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.075, 0.105, 0.135, 1.0)
	env.fog_density = 0.058
	env.glow_enabled = true
	env.glow_intensity = 0.38
	env.glow_bloom = 0.16
	env_node.environment = env
	_viewport.add_child(env_node)

	# Luz fría lunar desde atrás-izquierda para recortar siluetas en la niebla
	var moon_light := DirectionalLight3D.new()
	moon_light.rotation_degrees = Vector3(-22.0, 134.0, 0.0)
	moon_light.light_color = Color(0.42, 0.58, 0.78, 1.0)
	moon_light.light_energy = 0.95
	_viewport.add_child(moon_light)

	# Relleno suave nocturno
	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-18.0, -34.0, 0.0)
	fill_light.light_color = Color(0.32, 0.38, 0.46, 1.0)
	fill_light.light_energy = 0.26
	_viewport.add_child(fill_light)

	# Cámara desplazada hacia la izquierda para encuadrar a la comunidad en el 55% derecho
	var cam := Camera3D.new()
	var cam_pos := Vector3(-0.74, 1.38, 4.55)
	cam.position = cam_pos
	cam.look_at_from_position(cam_pos, Vector3(-0.54, 1.02, 0.0), Vector3.UP)
	cam.fov = 38.0
	_viewport.add_child(cam)

	_build_ground_and_props()

	_actors_root = Node3D.new()
	_viewport.add_child(_actors_root)


func _build_ground_and_props() -> void:
	# Suelo húmedo nocturno
	var ground_mat := StandardMaterial3D.new()
	var asphalt_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	if asphalt_tex != null:
		ground_mat.albedo_texture = asphalt_tex
		ground_mat.uv1_scale = Vector3(10.0, 10.0, 1.0)
	ground_mat.albedo_color = Color(0.22, 0.22, 0.25, 1.0)
	ground_mat.roughness = 0.70

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(32.0, 32.0)
	ground.mesh = plane
	ground.material_override = ground_mat
	_viewport.add_child(ground)

	# Barril / fogata cálida al frente-izquierda del héroe
	var barrel_pos := Vector3(-0.55, 0.0, 1.85)
	var barrel_mat := StandardMaterial3D.new()
	var rust_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	if rust_tex != null:
		barrel_mat.albedo_texture = rust_tex
	barrel_mat.albedo_color = Color(0.34, 0.26, 0.22, 1.0)
	barrel_mat.metallic = 0.55
	barrel_mat.roughness = 0.80

	var barrel := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.27
	b_cyl.bottom_radius = 0.29
	b_cyl.height = 0.74
	barrel.mesh = b_cyl
	barrel.position = barrel_pos + Vector3(0.0, 0.37, 0.0)
	barrel.material_override = barrel_mat
	_viewport.add_child(barrel)

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.44, 0.10, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.06, 1.0)
	ember_mat.emission_energy_multiplier = 3.6

	_fire_glow_mesh = MeshInstance3D.new()
	var glow_cyl := CylinderMesh.new()
	glow_cyl.top_radius = 0.22
	glow_cyl.bottom_radius = 0.18
	glow_cyl.height = 0.14
	_fire_glow_mesh.mesh = glow_cyl
	_fire_glow_mesh.position = barrel_pos + Vector3(0.0, 0.72, 0.0)
	_fire_glow_mesh.material_override = ember_mat
	_viewport.add_child(_fire_glow_mesh)

	_fire_light = OmniLight3D.new()
	_fire_light.position = barrel_pos + Vector3(0.0, 0.94, 0.0)
	_fire_light.light_color = Color(1.0, 0.55, 0.22, 1.0)
	_fire_light.light_energy = 2.85
	_fire_light.omni_range = 8.5
	_fire_light.omni_attenuation = 1.25
	_fire_light.shadow_enabled = true
	_viewport.add_child(_fire_light)

	# Brasas ascendentes nativas
	var embers := CPUParticles3D.new()
	embers.position = barrel_pos + Vector3(0.0, 0.78, 0.0)
	embers.amount = 26
	embers.lifetime = 2.6
	embers.explosiveness = 0.0
	embers.direction = Vector3(0.08, 1.0, -0.05)
	embers.spread = 28.0
	embers.initial_velocity_min = 0.45
	embers.initial_velocity_max = 1.15
	embers.gravity = Vector3(0.0, 0.08, 0.0)

	var p_mesh := QuadMesh.new()
	p_mesh.size = Vector2(0.032, 0.032)
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.albedo_color = Color(1.0, 0.54, 0.16, 0.88)
	p_mesh.material = p_mat
	embers.mesh = p_mesh
	_viewport.add_child(embers)

	# Cajas y barricada de refugio al fondo
	var crate_mat := StandardMaterial3D.new()
	var crate_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	if crate_tex != null:
		crate_mat.albedo_texture = crate_tex
	crate_mat.albedo_color = Color(0.32, 0.28, 0.24, 1.0)
	crate_mat.roughness = 0.88

	_add_prop_box(Vector3(2.35, 0.34, 0.55), Vector3(0.76, 0.68, 0.62), 0.35, crate_mat)
	_add_prop_box(Vector3(2.65, 0.22, -0.15), Vector3(0.48, 0.44, 0.48), -0.22, crate_mat)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.18, 0.19, 0.21, 1.0)
	concrete_mat.roughness = 0.94
	_add_prop_box(Vector3(-2.15, 0.46, -2.10), Vector3(1.9, 0.92, 0.45), 0.28, concrete_mat)
	_add_prop_box(Vector3(2.75, 0.46, -2.55), Vector3(2.1, 0.92, 0.45), -0.32, concrete_mat)

	# Siluetas de pinos oscuros en el perímetro trasero
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.06, 0.05, 0.045, 1.0)
	trunk_mat.roughness = 0.95
	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.albedo_color = Color(0.045, 0.065, 0.060, 1.0)
	foliage_mat.roughness = 0.96

	var tree_positions: Array[Vector3] = [
		Vector3(-3.2, 0.0, -3.6),
		Vector3(-1.4, 0.0, -4.8),
		Vector3(0.4, 0.0, -5.2),
		Vector3(2.2, 0.0, -4.6),
		Vector3(3.6, 0.0, -3.4),
		Vector3(-2.5, 0.0, -6.5),
		Vector3(1.5, 0.0, -6.8),
		Vector3(3.9, 0.0, -5.8),
	]
	for idx: int in tree_positions.size():
		var tp: Vector3 = tree_positions[idx]
		var scale_f: float = 0.85 + float(idx % 3) * 0.22
		_add_pine_silhouette(tp, scale_f, trunk_mat, foliage_mat)


func _add_prop_box(pos: Vector3, bsize: Vector3, yaw: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bsize
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = yaw
	mi.material_override = mat
	_viewport.add_child(mi)


func _add_pine_silhouette(pos: Vector3, scale_f: float, trunk_mat: Material, foliage_mat: Material) -> void:
	var tree := Node3D.new()
	tree.position = pos
	_viewport.add_child(tree)

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.11 * scale_f
	tm.bottom_radius = 0.16 * scale_f
	tm.height = 2.6 * scale_f
	trunk.mesh = tm
	trunk.position = Vector3(0.0, 1.3 * scale_f, 0.0)
	trunk.material_override = trunk_mat
	tree.add_child(trunk)

	for tier: int in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04 * scale_f
		cm.bottom_radius = (1.15 - float(tier) * 0.24) * scale_f
		cm.height = (1.65 - float(tier) * 0.18) * scale_f
		cone.mesh = cm
		cone.position = Vector3(0.0, (2.2 + float(tier) * 0.95) * scale_f, 0.0)
		cone.material_override = foliage_mat
		tree.add_child(cone)


func sync_roster(roster: CommunityRosterLogic, inventories: Dictionary, selected_id: StringName) -> void:
	if _actors_root == null or roster == null:
		return
	var alive_ids: Array[StringName] = roster.get_alive_ids()

	# Limpiar bajas o actores del modo preview
	var to_remove: Array[Variant] = []
	for key: Variant in _actors.keys():
		if not (key is StringName) or not alive_ids.has(key as StringName):
			to_remove.append(key)
	for rem_key: Variant in to_remove:
		_remove_actor(rem_key)

	for idx: int in alive_ids.size():
		var cid: StringName = alive_ids[idx]
		var rec: Dictionary = roster.members.get(cid, {}) as Dictionary
		var tint_col: Color = rec.get("tint_color", Color(0.24, 0.36, 0.52, 1.0)) as Color
		var inv: CharacterInventoryLogic = inventories.get(cid, null) as CharacterInventoryLogic
		var sig: Dictionary = InventoryItemVisuals.extract_3d_loadout_signature(inv)
		var armor_sig: Dictionary = sig["armor_sig"] as Dictionary
		var r_raw: StringName = sig["ranged_id"] as StringName
		var m_raw: StringName = sig["melee_id"] as StringName
		var ranged_id: StringName = r_raw if r_raw != &"" else &"pistol"
		var melee_id: StringName = m_raw if m_raw != &"" else &"combat_knife"
		var mods_sig: Dictionary = sig["mods_sig"] as Dictionary

		_upsert_actor(cid, tint_col, armor_sig, ranged_id, melee_id, mods_sig, float(idx) * 0.9)

	set_selected_char(selected_id, alive_ids)


func set_selected_char(selected_id: StringName, ordered_alive: Array[StringName] = []) -> void:
	_selected_id = selected_id
	var keys_list: Array[StringName] = []
	if not ordered_alive.is_empty():
		keys_list = ordered_alive
	else:
		for k: Variant in _actors.keys():
			if k is StringName:
				keys_list.append(k as StringName)

	var bg_idx: int = 0
	for cid: StringName in keys_list:
		if not _actors.has(cid):
			continue
		var entry: Dictionary = _actors[cid] as Dictionary
		var slot_data: Dictionary
		if cid == _selected_id:
			slot_data = HERO_SLOT
		else:
			slot_data = BG_SLOTS[mini(bg_idx, BG_SLOTS.size() - 1)]
			bg_idx += 1
		var t_pos: Vector3 = slot_data["pos"] as Vector3
		var t_yaw: float = float(slot_data["yaw"])
		entry["target_pos"] = t_pos
		entry["target_yaw"] = t_yaw
		var root := entry.get("root", null) as Node3D
		if root != null and bool(entry.get("fresh", false)):
			root.position = t_pos
			root.rotation.y = t_yaw
			entry["fresh"] = false


func show_single_preview(
	tint_color: Color,
	armor_ids: Dictionary,
	ranged_id: StringName,
	melee_id: StringName
) -> void:
	if _actors_root == null:
		return
	var preview_id: StringName = &"__preview__"
	var to_remove: Array[Variant] = []
	for key: Variant in _actors.keys():
		if key != preview_id:
			to_remove.append(key)
	for rem_key: Variant in to_remove:
		_remove_actor(rem_key)

	_upsert_actor(
		preview_id,
		tint_color,
		armor_ids,
		ranged_id if ranged_id != &"" else &"pistol",
		melee_id if melee_id != &"" else &"combat_knife",
		{},
		0.0
	)
	var entry: Dictionary = _actors[preview_id] as Dictionary
	var t_pos: Vector3 = HERO_SLOT["pos"] as Vector3
	var t_yaw: float = float(HERO_SLOT["yaw"])
	entry["target_pos"] = t_pos
	entry["target_yaw"] = t_yaw
	var root := entry.get("root", null) as Node3D
	if root != null:
		root.position = t_pos
		root.rotation.y = t_yaw
		entry["fresh"] = false


func sync_creation_lineup(
	skins: Array[Dictionary],
	selected_id: StringName,
	ranged_id: StringName,
	melee_id: StringName
) -> void:
	if _actors_root == null:
		return
	var ordered_ids: Array[StringName] = []
	for skin_entry: Dictionary in skins:
		ordered_ids.append(skin_entry["id"] as StringName)

	var to_remove: Array[Variant] = []
	for key: Variant in _actors.keys():
		if not (key is StringName) or not ordered_ids.has(key as StringName):
			to_remove.append(key)
	for rem_key: Variant in to_remove:
		_remove_actor(rem_key)

	var r_id: StringName = ranged_id if ranged_id != &"" else &"pistol"
	var m_id: StringName = melee_id if melee_id != &"" else &"combat_knife"
	for idx: int in skins.size():
		var skin_entry: Dictionary = skins[idx]
		var sid: StringName = skin_entry["id"] as StringName
		var tint_col: Color = skin_entry.get("tint", Color(0.24, 0.36, 0.52, 1.0)) as Color
		_upsert_actor(sid, tint_col, {}, r_id, m_id, {}, float(idx) * 0.85)

	set_selected_char(selected_id, ordered_ids)


func _upsert_actor(
	actor_key: Variant,
	tint_col: Color,
	armor_sig: Dictionary,
	ranged_id: StringName,
	melee_id: StringName,
	mods_sig: Dictionary,
	phase_offset: float
) -> void:
	if not _actors.has(actor_key):
		var root := Node3D.new()
		_actors_root.add_child(root)
		var rig: Dictionary = HumanoidRigBuilder.build_survivor_rig(root, tint_col)
		var driver := HumanoidMotionDriver.new()
		driver.anim_phase = phase_offset
		driver.set_base_tint(tint_col)
		var mstate: Dictionary = {
			"flat_speed": 0.0,
			"is_aiming": false,
			"is_crouching": false,
			"is_sprinting": false,
			"is_dodging": false,
			"is_reloading": false,
			"melee_swing_t": 0.0,
		}
		HumanoidRigBuilder.apply_equipped_armor(rig, armor_sig)
		var weapons: Dictionary = HumanoidRigBuilder.attach_equipped_weapons(
			rig["hand_mount"] as Node3D,
			rig["back_mount"] as Node3D,
			rig["muzzle"] as Marker3D,
			ranged_id,
			melee_id,
			{},
			mods_sig
		)
		HumanoidRigBuilder.sync_weapon_visibility(weapons, true)
		_actors[actor_key] = {
			"root": root,
			"rig": rig,
			"motion_driver": driver,
			"motion_state": mstate,
			"weapons": weapons,
			"tint": tint_col,
			"armor_sig": armor_sig.duplicate(true),
			"ranged_id": ranged_id,
			"melee_id": melee_id,
			"mods_sig": mods_sig.duplicate(true),
			"target_pos": Vector3.ZERO,
			"target_yaw": 0.0,
			"fresh": true,
		}
		return

	var entry: Dictionary = _actors[actor_key] as Dictionary
	var rig: Dictionary = entry["rig"] as Dictionary
	var driver := entry["motion_driver"] as HumanoidMotionDriver
	if entry["tint"] != tint_col:
		entry["tint"] = tint_col
		HumanoidRigBuilder.set_rig_tint(rig, tint_col)
		driver.set_base_tint(tint_col)
	if entry["armor_sig"] != armor_sig:
		entry["armor_sig"] = armor_sig.duplicate(true)
		HumanoidRigBuilder.apply_equipped_armor(rig, entry["armor_sig"] as Dictionary)
	if entry["ranged_id"] != ranged_id or entry["melee_id"] != melee_id or entry["mods_sig"] != mods_sig:
		entry["ranged_id"] = ranged_id
		entry["melee_id"] = melee_id
		entry["mods_sig"] = mods_sig.duplicate(true)
		var new_weapons: Dictionary = HumanoidRigBuilder.attach_equipped_weapons(
			rig["hand_mount"] as Node3D,
			rig["back_mount"] as Node3D,
			rig["muzzle"] as Marker3D,
			ranged_id,
			melee_id,
			entry["weapons"] as Dictionary,
			entry["mods_sig"] as Dictionary
		)
		HumanoidRigBuilder.sync_weapon_visibility(new_weapons, true)
		entry["weapons"] = new_weapons


func _remove_actor(actor_key: Variant) -> void:
	if not _actors.has(actor_key):
		return
	var entry: Dictionary = _actors[actor_key] as Dictionary
	var root := entry.get("root", null) as Node3D
	if root != null and is_instance_valid(root):
		root.queue_free()
	_actors.erase(actor_key)
