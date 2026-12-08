extends Node3D
func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(520, 520)
	var out := ""
	var models: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--m="): models.append(a.substr(4))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-35, 25, 0)
	add_child(l)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 30.0
	for mp: String in models:
		var model: Node3D = (load(mp) as PackedScene).instantiate()
		add_child(model)
		var ms: Array[MeshInstance3D] = []
		for m in model.find_children("*", "MeshInstance3D", true, false): ms.append(m as MeshInstance3D)
		MutantSurfaceSetup.apply(ms)
		for i in 3: await get_tree().process_frame
		var aabb := AABB()
		var first := true
		for m in model.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var b := mi.global_transform * mi.get_aabb()
			aabb = b if first else aabb.merge(b)
			first = false
		var top := aabb.position.y + aabb.size.y
		var hp := Vector3(0, top - 0.12, 0)
		for sk in model.find_children("*", "Skeleton3D", true, false):
			var skel := sk as Skeleton3D
			for bi in skel.get_bone_count():
				if skel.get_bone_name(bi).ends_with("Head"):
					hp = skel.global_transform * skel.get_bone_global_pose(bi).origin + Vector3(0, 0.08, 0)
		print("MODEL ", mp, " height=", aabb.size.y, " width=", aabb.size.x)
		for view in [["full", Vector3(0, aabb.size.y * 0.5, 0), aabb.size.y * 2.0], ["head", hp, 0.9], ["torso", Vector3(0, aabb.size.y * 0.62, 0.15), 1.6], ["chest", Vector3(0.0, aabb.size.y * 0.66, 0.1), 0.75]]:
			cam.position = view[1] + Vector3(0.0, 0.0, view[2])
			cam.look_at(view[1])
			for i in 3: await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, mp.get_file().get_basename(), view[0]])
		model.queue_free()
	get_tree().quit()
