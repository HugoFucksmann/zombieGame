extends SceneTree
## Un survivor por clip (vista lateral, mitad del ciclo) y altura de cadera relativa al idle.
## godot --path . --script res://tools/shot_clips.gd -- <carpeta> clip1 clip2 ...
func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	var clips: Array[StringName] = []
	for i in range(1, args.size()):
		clips.append(StringName(args[i]))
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
	cam.look_at_from_position(Vector3(0, 1.0, 9.0), Vector3(0, 0.95, 0))
	cam.fov = 30
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	var vs: Array[HumanoidActorVisual3D] = []
	for i in clips.size():
		var v := HumanoidActorVisual3D.new()
		v.configure_model("res://assets/models_v3/characters/survivor_male_strong_opt.glb", Color.WHITE)
		v.position = Vector3((i - (clips.size() - 1) * 0.5) * 1.5, 0, 0)
		v.rotation.y = PI * 0.5
		vp.add_child(v)
		vs.append(v)
	await process_frame
	await process_frame
	for f in 24:
		for i in vs.size():
			var d: ClipMotionDriver = vs[i]._clip_driver
			d._clock += 0.033
			d._set_clip(clips[i], 1.0)
			d._advance(0.033)
			if OS.get_cmdline_user_args().has("fix"):
				ClipMotionDriver.straighten_torso(vs[i]._skeletal.skeleton)
			vs[i]._skeletal.update_mounts()
		await process_frame
	for i in vs.size():
		var sk: Skeleton3D = vs[i]._skeletal.skeleton
		var hip: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
		var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
		print("CLIP ", clips[i], " hips_y=", snappedf(hip.y, 0.01), " head_y=", snappedf(head.y, 0.01))
	vp.get_texture().get_image().save_png(out + "/clips.png")
	quit()
