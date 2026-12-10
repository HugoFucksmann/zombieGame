extends SceneTree
## Captura el trazador de bala y el tajo melee a mitad de vida. Uso: godot --path . --script res://tools/shot_vfx.gd -- <carpeta>
func _init() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 500)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.25)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	vp.add_child(env)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(3.0, 2.0, 5.0), Vector3(0, 1.1, -3.0))
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	vp.add_child(floor_mi)
	var fx: Array[Node] = [
		ShotTracer.spawn(vp, Vector3(0.3, 1.3, 0.0), Vector3(0.0, 1.2, -12.0), true),
		ShotTracer.spawn(vp, Vector3(-0.3, 1.3, 0.0), Vector3(-1.5, 1.0, -12.0), false),
	]
	MeleeSlashVfx.spawn(vp, Vector3(-2.0, 0.0, 0.0), 0.0, 1.8)
	await process_frame
	for n in vp.get_children():  # congela cada efecto a mitad de vida
		if n is ShotTracer or n is MeleeSlashVfx:
			n.set_process(false)
			n._life = n.get("MAX_LIFE") * 0.45 if n is ShotTracer else n._max_life * 0.5
			n._process(0.0)
	await process_frame
	await process_frame
	vp.get_texture().get_image().save_png(out_dir + "/vfx.png")
	print("SHOT saved")
	quit()
