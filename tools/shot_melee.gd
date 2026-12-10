extends SceneTree
## Barrido melee en 5 instantes (vista lateral): godot --path . --script res://tools/shot_melee.gd -- <carpeta> [melee_id]
func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	var melee: StringName = StringName(args[1]) if args.size() > 1 else &"machete"
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(1800, 560)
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
	cam.look_at_from_position(Vector3(0, 1.0, 7.0), Vector3(0, 0.95, 0))
	cam.fov = 30
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	var times: Array[float] = [0.0, 0.9, 0.65, 0.4, 0.15]
	var vs: Array[HumanoidActorVisual3D] = []
	for i in times.size():
		var v := HumanoidActorVisual3D.new()
		v.configure_model("res://assets/models_v3/characters/survivor_male_strong_opt.glb", Color.WHITE)
		v.position = Vector3((i - 2) * 1.5, 0, 0)
		v.rotation.y = PI * 0.5
		vp.add_child(v)
		v.rebuild_weapons(&"pistol", melee, {}, false)
		vs.append(v)
	await process_frame
	await process_frame
	for f in 30:
		for i in vs.size():
			vs[i].step_motion(0.033, Vector3.ZERO, false, false, false, false, false, times[i], "melee")
		await process_frame
	vp.get_texture().get_image().save_png(out + "/melee.png")
	quit()
