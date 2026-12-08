extends SceneTree
func _init() -> void:
	for n in ["scary_zombie", "creature"]:
		var lib := ClipMotionDriver.load_library(n)
		print(n, ": ", lib.get_animation_list() if lib else "NULL")
	quit()
