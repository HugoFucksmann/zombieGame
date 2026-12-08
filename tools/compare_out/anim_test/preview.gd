extends Node3D
## godot --path . res://tools/compare_out/anim_test/preview.tscn -- --model=res://...glb --tag=thin --lib=scary_zombie --clips=zombie_walk,... --out=ABS_DIR
func _ready() -> void:
	var model_path := "res://tools/compare_out/anim_test/mutant_thin.glb"
	var tag := "thin"
	var lib_name := "scary_zombie"
	var clips: PackedStringArray = ["zombie_walk"]
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="): model_path = a.substr(8)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a.begins_with("--lib="): lib_name = a.substr(6)
		elif a.begins_with("--clips="): clips = a.substr(8).split(",")
		elif a.begins_with("--out="): out = a.substr(6)
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(700, 900)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.5)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-45, 30, 0)
	l.light_energy = 0.9
	add_child(l)
	var model: Node3D = (load(model_path) as PackedScene).instantiate()
	add_child(model)
	model.rotation_degrees.y = 30.0
	var skel: Skeleton3D = _find_skel(model)
	print("SKELETON ", skel.name if skel else "NONE", " bones=", skel.get_bone_count() if skel else 0, " unique=", skel.unique_name_in_owner if skel else false)
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	var lib: AnimationLibrary = ClipMotionDriver.load_library(lib_name)
	if lib != null:
		ap.add_animation_library("", lib)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 0.95, 3.0)
	cam.fov = 38.0
	cam.current = true
	if "_rest" in clips:
		for i in 4:
			await get_tree().process_frame
		if out != "":
			get_viewport().get_texture().get_image().save_png("%s/%s__rest.png" % [out, tag])
		clips.remove_at(clips.find("_rest"))
	for c in clips:
		if not ap.has_animation(c):
			print("NO CLIP ", c)
			continue
		ap.play(c)
		var length: float = ap.get_animation(c).length
		var k := 0
		for t in [0.05, 0.3, 0.55, 0.8]:
			ap.seek(length * t, true)
			ap.advance(0.0)
			for i in 3:
				await get_tree().process_frame
			if out != "":
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, tag, c, k])
			k += 1
	get_tree().quit()

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null
