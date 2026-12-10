extends SceneTree
## Captura todas las armas con modelo (lateral, boca hacia la izquierda) con una marca roja en el punto de agarre.
## godot --path . --script res://tools/shot_weapons.gd -- <carpeta_salida> [front]
func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 800)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.32, 0.36)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.85, 0.9)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	vp.add_child(cam)
	var ids: Array[StringName] = [&"pistol", &"smg", &"assault_rifle", &"shotgun", &"sniper", &"combat_knife", &"machete", &"crowbar"]
	var front: bool = OS.get_cmdline_user_args().has("front")
	var idx: int = 0
	for id: StringName in ids:
		var x: float = float(idx % 4) * 1.7
		var y: float = -float(idx / 4) * 0.9
		var is_ranged: bool = GameDataCatalog.load_ranged_weapon_map().has(id)
		var node: Node3D
		if is_ranged:
			node = HumanoidRigBuilder.build_ranged_weapon_mesh(id)["root"] as Node3D
		else:
			node = HumanoidRigBuilder.build_melee_weapon_mesh(id)
		node.position = Vector3(x, y, 0)
		node.rotation.y = PI * 0.5 if not front else 0.0  # lateral: boca hacia la izquierda de la imagen
		vp.add_child(node)
		var dot := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.012; sm.height = 0.024
		dot.mesh = sm
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color.RED; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot.material_override = mat
		dot.position = Vector3(x, y, 0.0)
		vp.add_child(dot)
		idx += 1
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.0
	cam.look_at_from_position(Vector3(2.55, -0.45, 5.0), Vector3(2.55, -0.45, 0), Vector3.UP)
	for i in 12:
		await process_frame
	vp.get_texture().get_image().save_png(out_dir.path_join("weapons.png"))
	print("SHOT saved")
	quit()
