extends Node3D
## godot --path . res://scenes/dev/anim_preview.tscn -- --model=res://... --lib=pro_rifle --clips=walk_forward,idle_crouching --out=DIR
func _ready() -> void:
	var model_path := "res://assets/models_v3/characters/breacher_rigged.glb"
	var lib_name := "pro_rifle"
	var clips: PackedStringArray = ["walk_forward", "idle_crouching"]
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="): model_path = a.substr(8)
		elif a.begins_with("--lib="): lib_name = a.substr(6)
		elif a.begins_with("--clips="): clips = a.substr(8).split(",")
		elif a.begins_with("--out="): out = a.substr(6)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-45, 30, 0)
	add_child(l)
	var model: Node3D = (load(model_path) as PackedScene).instantiate()
	add_child(model)
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	var lib: AnimationLibrary = ClipMotionDriver.load_library(lib_name)
	if lib != null:
		ap.add_animation_library("", lib)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 1.0, 3.4)
	cam.current = true
	for c in clips:
		if not ap.has_animation(c):
			print("NO CLIP ", c)
			continue
		ap.play(c)
		ap.seek(ap.get_animation(c).length * 0.3, true)
		for i in 4:
			await get_tree().process_frame
		if out != "":
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, lib_name, c])
	get_tree().quit()
