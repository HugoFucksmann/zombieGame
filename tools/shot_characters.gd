extends SceneTree
## Captura cada survivor en reposo y en idle, de frente. Uso (con ventana, no headless):
## godot --path . --script res://tools/shot_characters.gd -- <carpeta_salida>
func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame  # el rig esquelético calibra los anclajes con el árbol ya en marcha
	var vp := SubViewport.new()
	vp.size = Vector2i(1500, 520)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -25, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 6.2), Vector3(0, 0.9, 0))
	cam.fov = 30
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(20, 20)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	var visuals: Array[HumanoidActorVisual3D] = []
	var skins: Array[Dictionary] = GameDataCatalog.SURVIVOR_SKINS
	for i in skins.size():
		var v := HumanoidActorVisual3D.new()
		v.configure_model(str(skins[i]["model"]), Color.WHITE)
		v.position = Vector3((i - 2.5) * 1.1, 0, 0)
		v.rotation.y = PI * (0.5 if OS.get_cmdline_user_args().has('side') else 1.0)
		vp.add_child(v)
		visuals.append(v)
	var arm: bool = OS.get_cmdline_user_args().has("arm")
	if OS.get_cmdline_user_args().has("proc"):  # fuerza las armas procedurales de cajas para comparar
		for wid: StringName in [&"pistol", &"smg", &"assault_rifle", &"shotgun", &"sniper", &"crowbar", &"combat_knife", &"machete"]:
			HumanoidRigBuilder._model_specs["r:" + String(wid)] = null
			HumanoidRigBuilder._model_specs["m:" + String(wid)] = null
	var melee_mode: bool = OS.get_cmdline_user_args().has("melee")
	var loadout: Array[StringName] = [&"pistol", &"smg", &"assault_rifle", &"shotgun", &"sniper", &"pistol"]
	var melee_ids: Array[StringName] = [&"crowbar", &"combat_knife", &"machete", &"crowbar", &"combat_knife", &"machete"]
	var stances: Array[String] = []
	for i in visuals.size():
		if arm:
			visuals[i].rebuild_weapons(loadout[i], melee_ids[i], {}, not melee_mode)
			stances.append("melee" if melee_mode else HumanoidActorVisual3D.resolve_weapon_stance(true, loadout[i], true))
		else:
			stances.append("unarmed")
	var rest_only: bool = OS.get_cmdline_user_args().has("rest")
	for f in 20:
		for vi in visuals.size():
			var v: HumanoidActorVisual3D = visuals[vi]
			if rest_only:
				if v.is_skeletal(): v._skeletal.skeleton.reset_bone_poses()
				else: print("NOSKEL ", v._model_path)
			else:
				v.step_motion(0.033, Vector3.ZERO, arm and not melee_mode, false, false, false, false, 0.0, stances[vi])
		await process_frame
	await process_frame
	if arm:
		for v in visuals:
			var n := v._weapon_meshes["ranged_hand"] as Node3D
			print("WPN ", n.visible, " fwd=", n.global_transform.basis * Vector3(0,0,-1), " vfwd=", v.global_transform.basis * Vector3(0,0,-1), " pos=", n.global_position - v.global_position)
	vp.get_texture().get_image().save_png(out_dir.path_join("lineup.png"))
	print("SHOT saved")
	quit()
