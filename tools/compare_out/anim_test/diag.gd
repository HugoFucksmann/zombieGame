extends Node3D
func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(500, 650)
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-45, 30, 0)
	add_child(l)
	var model: Node3D = (load("res://tools/compare_out/anim_test/mutant_thin.glb") as PackedScene).instantiate()
	add_child(model)
	var meshes: Array[MeshInstance3D] = []
	_collect(model, meshes)
	for m in meshes:
		var mat := m.mesh.surface_get_material(0) as BaseMaterial3D
		var info := "%s verts surf=%d" % [m.name, m.mesh.get_surface_count()]
		if mat:
			info += " albedo_tex=%s normal_tex=%s rough_tex=%s vcol=%s" % [mat.albedo_texture != null, mat.normal_texture != null, mat.roughness_texture != null, mat.vertex_color_use_as_albedo]
		var skin_info := ""
		if m.skin: skin_info = " skin_binds=%d" % m.skin.get_bind_count()
		print("MESH ", info, skin_info, " aabb=", m.get_aabb().size)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(2.6, 1.3, 0.2) if "--side" in OS.get_cmdline_user_args() else Vector3(0.0, 1.45, 1.4)
	cam.look_at(Vector3(0,1.4,0.2))
	cam.fov = 30.0
	cam.current = true
	for m in meshes:
		for o in meshes: o.visible = (o == m or m.name == "MutantBody" and false)
		for i in 4: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/diag_%s.png" % [out, m.name])
	get_tree().quit()
func _collect(n: Node, arr: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D: arr.append(n)
	for c in n.get_children(): _collect(c, arr)
