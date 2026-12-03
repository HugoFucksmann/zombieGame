class_name SandboxArenaBuilder
extends RefCounted

## Constructor de entorno 3D, iluminación, coberturas y perímetro base para GameSandbox.


static func build(parent: Node3D, base_radius: float = 22.0) -> void:
	_setup_sky_and_sun(parent)
	_setup_ground(parent)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	concrete_mat.albedo_color = Color(0.56, 0.56, 0.54, 1.0)
	concrete_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	concrete_mat.roughness = 0.92

	var rust_mat := StandardMaterial3D.new()
	rust_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	rust_mat.albedo_color = Color(0.58, 0.36, 0.28, 1.0)
	rust_mat.roughness = 0.82
	rust_mat.metallic = 0.42

	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	crate_mat.albedo_color = Color(0.52, 0.45, 0.34, 1.0)
	crate_mat.roughness = 0.88

	# Coberturas urbanas/industriales variadas
	var cover_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.0, 0.9, -6.5), "size": Vector3(3.4, 1.8, 0.7), "mat": concrete_mat, "rot": 0.12},
		{"pos": Vector3(5.4, 0.9, -10.5), "size": Vector3(3.8, 1.8, 0.7), "mat": concrete_mat, "rot": -0.25},
		{"pos": Vector3(-8.5, 1.35, -18.5), "size": Vector3(6.0, 2.7, 2.4), "mat": rust_mat, "rot": 0.35}, # Contenedor
		{"pos": Vector3(0.5, 0.75, -24.0), "size": Vector3(4.2, 1.5, 1.9), "mat": rust_mat, "rot": 0.08}, # Vehículo abandonado
		{"pos": Vector3(17.5, 1.35, -15.0), "size": Vector3(5.6, 2.7, 2.4), "mat": concrete_mat, "rot": -0.45},
		{"pos": Vector3(-20.0, 0.9, 13.0), "size": Vector3(4.0, 1.8, 0.8), "mat": concrete_mat, "rot": 0.4},
		{"pos": Vector3(15.5, 0.75, 19.0), "size": Vector3(4.2, 1.5, 1.9), "mat": rust_mat, "rot": -0.6},
		{"pos": Vector3(-28.0, 1.35, -35.0), "size": Vector3(6.0, 2.7, 2.4), "mat": rust_mat, "rot": 0.2},
	]
	for spec: Dictionary in cover_specs:
		_spawn_static_box(
			parent,
			spec["pos"],
			spec["size"],
			spec["mat"],
			float(spec["rot"]),
			EntityTags.GROUP_HIGH_OBSTACLE
		)

	# Reja baja salteable de prueba frente al corredor norte con flancos abiertos en ambos extremos
	_spawn_vaultable_fence(parent, Vector3(0.0, 0.0, -20.5), 7.4, rust_mat)

	var dummy_positions: Array[Vector3] = [
		Vector3(-6.0, 0.0, -3.5),
		Vector3(6.2, 0.0, -3.5),
	]
	for i: int in dummy_positions.size():
		var dummy := CombatTargetDummy.new()
		dummy.dummy_id = StringName("dummy_%02d" % (i + 1))
		dummy.position = dummy_positions[i]
		parent.add_child(dummy)

	_build_base_perimeter(parent, base_radius, concrete_mat, crate_mat, rust_mat)


static func _setup_sky_and_sun(parent: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	sun.light_color = Color(0.68, 0.72, 0.80, 1.0)
	sun.light_energy = 0.65
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	parent.add_child(sun)

	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.055, 0.072, 0.098, 1.0)
	sky_mat.sky_horizon_color = Color(0.14, 0.16, 0.19, 1.0)
	sky_mat.ground_bottom_color = Color(0.04, 0.04, 0.045, 1.0)
	sky_mat.ground_horizon_color = Color(0.10, 0.11, 0.13, 1.0)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.11, 0.13, 0.155, 1.0)
	env.fog_density = 0.015
	env.fog_height = 1.65
	env.fog_height_density = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.ssao_enabled = true
	env_node.environment = env
	parent.add_child(env_node)


static func _setup_ground(parent: Node3D) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	parent.add_child(ground)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(320.0, 1.0, 320.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(320.0, 320.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	floor_mat.albedo_color = Color(0.56, 0.57, 0.55, 1.0)
	floor_mat.uv1_scale = Vector3(36.0, 36.0, 1.0)
	floor_mat.roughness = 0.94
	floor_mesh.material_override = floor_mat
	ground.add_child(floor_mesh)


static func _build_base_perimeter(
	parent: Node3D,
	base_radius: float,
	concrete_mat: Material,
	wood_mat: Material,
	rust_mat: Material
) -> void:
	var segments: int = 16
	for i: int in segments:
		var ang: float = float(i) * (TAU / float(segments))
		var pos := Vector3(cos(ang) * base_radius, 0.0, sin(ang) * base_radius)
		# Dejar 4 accesos abiertos (0, 4, 8, 12) con postes iluminados
		if i % 4 == 0:
			_spawn_static_box(parent, pos + Vector3(0.0, 1.3, 0.0), Vector3(0.24, 2.6, 0.24), rust_mat, 0.0)

			var camp_light := OmniLight3D.new()
			camp_light.position = pos + Vector3(0.0, 2.45, 0.0)
			camp_light.light_color = Color(0.98, 0.72, 0.36, 1.0)
			camp_light.light_energy = 1.35
			camp_light.omni_range = 12.0
			parent.add_child(camp_light)
		else:
			# Muro bajo del perímetro: obstáculo escalable (contrato de core/README.md)
			_spawn_static_box(
				parent,
				pos + Vector3(0.0, 0.24, 0.0),
				Vector3(3.2, 0.48, 0.45),
				concrete_mat if (i % 2 == 0) else wood_mat,
				-ang + PI * 0.5,
				EntityTags.GROUP_CLIMBABLE_OBSTACLE,
				EntityTags.OBSTACLE_KIND_BARRICADE
			)

	# Fogata/barril en campamento central y cartel identificador
	var barrel_body := StaticBody3D.new()
	barrel_body.collision_layer = 1
	barrel_body.position = Vector3(3.0, 0.46, 3.2)
	parent.add_child(barrel_body)
	var barrel_col := CollisionShape3D.new()
	var barrel_shape := CylinderShape3D.new()
	barrel_shape.radius = 0.38
	barrel_shape.height = 0.92
	barrel_col.shape = barrel_shape
	barrel_body.add_child(barrel_col)
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.36
	cyl.bottom_radius = 0.38
	cyl.height = 0.92
	barrel.mesh = cyl
	barrel.material_override = rust_mat
	barrel_body.add_child(barrel)

	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(3.0, 1.25, 3.2)
	fire_light.light_color = Color(1.0, 0.52, 0.18, 1.0)
	fire_light.light_energy = 2.4
	fire_light.omni_range = 14.0
	parent.add_child(fire_light)

	var base_sign := Label3D.new()
	base_sign.text = "CAMPAMENTO BASE"
	base_sign.position = Vector3(3.0, 2.1, 3.2)
	base_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	base_sign.font_size = 30
	base_sign.modulate = Color(0.88, 0.78, 0.56, 1.0)
	parent.add_child(base_sign)


static func _spawn_vaultable_fence(
	parent: Node3D,
	center_pos: Vector3,
	width: float,
	mat: Material
) -> void:
	var fence_height: float = 0.96
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.position = center_pos + Vector3(0.0, fence_height * 0.5, 0.0)
	# Contrato de obstáculo escalable (ver core/README.md): grupo + tipo; la altura la mide la sonda.
	wall.add_to_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
	wall.set_meta(EntityTags.META_OBSTACLE_KIND, EntityTags.OBSTACLE_KIND_FENCE)
	parent.add_child(wall)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, fence_height, 0.28)
	col.shape = box
	wall.add_child(col)

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.46, 0.48, 0.50, 1.0)
	rail_mat.metallic = 0.65
	rail_mat.roughness = 0.55

	# Postes y travesaños visuales estilo reja metálica
	for post_x: float in [-width * 0.48, 0.0, width * 0.48]:
		var post_mi := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, fence_height, 0.14)
		post_mi.mesh = pm
		post_mi.position = Vector3(post_x, 0.0, 0.0)
		post_mi.material_override = mat
		wall.add_child(post_mi)

	for bar_y: float in [-0.24, 0.16, 0.40]:
		var bar_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.09, 0.08)
		bar_mi.mesh = bm
		bar_mi.position = Vector3(0.0, bar_y, 0.0)
		bar_mi.material_override = rail_mat
		wall.add_child(bar_mi)


static func _spawn_static_box(
	parent: Node3D,
	pos: Vector3,
	size_vec: Vector3,
	mat: Material,
	yaw_rad: float,
	group_tag: StringName = &"",
	obstacle_kind: StringName = &""
) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.position = pos
	wall.rotation.y = yaw_rad
	if group_tag != &"":
		wall.add_to_group(group_tag)
	if obstacle_kind != &"":
		wall.set_meta(EntityTags.META_OBSTACLE_KIND, obstacle_kind)
	parent.add_child(wall)
	var w_col := CollisionShape3D.new()
	var w_box := BoxShape3D.new()
	w_box.size = size_vec
	w_col.shape = w_box
	wall.add_child(w_col)
	var w_mesh := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = size_vec
	w_mesh.mesh = wm
	w_mesh.material_override = mat
	wall.add_child(w_mesh)
