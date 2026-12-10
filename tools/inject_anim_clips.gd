extends SceneTree
## Inyecta clips sueltos en una AnimationLibrary YA EXISTENTE sin reconstruir las demás (reconstruir todo con
## `build_anim_libraries.gd` deja las librerías antiguas sin retarget, ver `assets/animations/README.md`).
## El .fbx debe importarse con `retarget/bone_map` = mixamo_bonemap.tres (ruta `PATH:Skeleton3D`).
## Uso: godot --headless --path . -s tools/inject_anim_clips.gd -- <lib.res> <fbx>=<clave>[:loop][:stripy] ...
## `:loop` = en bucle; `:stripy` = quita también la deriva vertical del Hips (guarda `climb_speed`).
## El desplazamiento horizontal del Hips siempre se quita (lo pone `TraversalMotion`).

func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("uso: <lib.res> <fbx>=<clave>[:loop][:stripy] ...")
		quit(1)
		return
	var lib_path: String = args[0]
	var lib: AnimationLibrary = load(lib_path) as AnimationLibrary
	if lib == null:
		push_error("no carga " + lib_path)
		quit(1)
		return
	for i in range(1, args.size()):
		var spec: PackedStringArray = args[i].split("=")
		var opts: PackedStringArray = spec[1].split(":")
		var key: String = opts[0]
		var scene := load(spec[0]) as PackedScene
		if scene == null:
			push_error("no carga " + spec[0])
			continue
		var root: Node = scene.instantiate()
		var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var src_name := ""
		for a in ap.get_animation_list():
			if a != "RESET":
				src_name = a
		var anim: Animation = ap.get_animation(src_name).duplicate()
		anim.loop_mode = Animation.LOOP_LINEAR if opts.has("loop") else Animation.LOOP_NONE
		_strip_root(anim, opts.has("stripy"))
		if lib.has_animation(key):
			lib.remove_animation(key)
		lib.add_animation(key, anim)
		print("INJECTED ", key, " len=", anim.length, " loop=", anim.loop_mode)
		root.free()
	ResourceSaver.save(lib, lib_path)
	quit()


func _strip_root(anim: Animation, strip_y: bool) -> void:
	if anim.length <= 0.0:
		return
	var t: int = -1
	for i in anim.get_track_count():
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D and str(anim.track_get_path(i)).ends_with("Hips"):
			t = i
			break
	if t < 0:
		push_warning("sin pista de Hips")
		return
	var n: int = anim.track_get_key_count(t)
	var first: Vector3 = anim.track_get_key_value(t, 0)
	var last: Vector3 = anim.track_get_key_value(t, n - 1)
	var drift := Vector3(last.x - first.x, (last.y - first.y) if strip_y else 0.0, last.z - first.z)
	if strip_y:
		anim.set_meta("climb_speed", absf(last.y - first.y) / anim.length)
	for i in n:
		var k: float = anim.track_get_key_time(t, i) / anim.length
		anim.track_set_key_value(t, i, (anim.track_get_key_value(t, i) as Vector3) - drift * k)
