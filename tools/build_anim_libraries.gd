extends SceneTree
## Uso: godot --headless --path . -s tools/build_anim_libraries.gd
## Convierte cada pack de assets/animations/fbx/<dominio>/<pack>/*.fbx en una AnimationLibrary retargeteada (huesos humanoides)
## guardada en assets/animations/libs/<dominio>/<pack>.res. Los clips de locomoción/idle quedan en loop.
const SRC := "res://assets/animations/fbx"
const OUT := "res://assets/animations/libs"
const PACK_GROUPS: Dictionary = {
	"survivors": ["basic_shooter", "pistol", "pro_longbow", "pro_rifle"],
	"zombies": ["creature", "scary_zombie"],
	"shared": ["loose"],
}
## Clips que conservan el desplazamiento del Hips (el cuerpo cae/avanza en la animación).
const KEEP_ROOT_MOTION := ["death", "dying", "fall", "stumbling", "dive", "push_up"]
## Clips de traversal: el movimiento lo pone `TraversalMotion`, así que se quita el desplazamiento de raíz del Hips
## (horizontal siempre; vertical solo en los cíclicos, y se guarda `climb_speed` = subida por segundo del clip original).
const TRAVERSAL_INPLACE := {"jump_wall": false, "fall_land": false, "ladder": true}
const LOOP_WORDS := ["walk", "run", "sprint", "idle", "strafe", "crawl", "breathing", "kneeling", "unarmed", "aiming", "stumbling", "block", "loop", "ladder"]

func _init() -> void:
	for group_name: String in PACK_GROUPS.keys():
		var packs: Array = PACK_GROUPS[group_name] as Array
		for pack_var: Variant in packs:
			var pack: String = str(pack_var)
			var src_dir: String = "%s/%s/%s" % [SRC, group_name, pack]
			if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(src_dir)):
				continue
			var lib := AnimationLibrary.new()
			for f in DirAccess.get_files_at(src_dir):
				if not f.ends_with(".fbx") or f.begins_with("X Bot"):
					continue
				var scene := load("%s/%s" % [src_dir, f]) as PackedScene
				if scene == null:
					push_warning("no carga " + f)
					continue
				var root: Node = scene.instantiate()
				var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
				if ap == null:
					root.free()
					continue
				var src_name := ""
				for a in ap.get_animation_list():
					if a != "RESET":
						src_name = a
				var anim: Animation = ap.get_animation(src_name).duplicate()
				var key := f.get_basename().to_lower().replace(" ", "_").replace("(", "").replace(")", "")
				anim.loop_mode = Animation.LOOP_LINEAR if LOOP_WORDS.any(func(w: String) -> bool: return key.contains(w)) else Animation.LOOP_NONE
				_make_in_place(anim, key)
				_strip_traversal_root(anim, key)
				lib.add_animation(key, anim)
				root.free()
			var out_dir: String = "%s/%s" % [OUT, group_name]
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
			ResourceSaver.save(lib, "%s/%s.res" % [out_dir, pack])
			print(group_name, "/", pack, ": ", lib.get_animation_list().size(), " clips")
	quit()


## Quita el desplazamiento horizontal (X/Z) del Hips restando la deriva lineal (conserva el balanceo) y guarda
## la velocidad de avance original en meta `travel_speed` (m/s) para sincronizar el paso con la velocidad real.
func _make_in_place(anim: Animation, key: String) -> void:
	var t: int = anim.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if t < 0 or anim.length <= 0.0:
		return
	var first: Vector3 = anim.track_get_key_value(t, 0)
	var last: Vector3 = anim.track_get_key_value(t, anim.track_get_key_count(t) - 1)
	var drift := Vector3(last.x - first.x, 0.0, last.z - first.z)
	anim.set_meta("travel_speed", drift.length() / anim.length)
	if KEEP_ROOT_MOTION.any(func(w: String) -> bool: return key.contains(w)):
		return
	var n: int = anim.track_get_key_count(t)
	for i in n:
		var k: float = anim.track_get_key_time(t, i) / anim.length
		var v: Vector3 = anim.track_get_key_value(t, i)
		v.x -= drift.x * k + 0.0
		v.z -= drift.z * k
		anim.track_set_key_value(t, i, v)


func _strip_traversal_root(anim: Animation, key: String) -> void:
	var strip_y: bool = false
	var matched: bool = false
	for word: String in TRAVERSAL_INPLACE.keys():
		if key.contains(word):
			matched = true
			strip_y = bool(TRAVERSAL_INPLACE[word])
	if not matched or anim.length <= 0.0:
		return
	var t: int = -1
	for i in anim.get_track_count():
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D and str(anim.track_get_path(i)).ends_with("Hips"):
			t = i
			break
	if t < 0:
		return
	var n: int = anim.track_get_key_count(t)
	var first: Vector3 = anim.track_get_key_value(t, 0)
	var last: Vector3 = anim.track_get_key_value(t, n - 1)
	var drift := Vector3(last.x - first.x, (last.y - first.y) if strip_y else 0.0, last.z - first.z)
	if strip_y:
		anim.set_meta("climb_speed", absf(last.y - first.y) / anim.length)
	for i in n:
		var k: float = anim.track_get_key_time(t, i) / anim.length
		var v: Vector3 = anim.track_get_key_value(t, i)
		v -= drift * k
		anim.track_set_key_value(t, i, v)
