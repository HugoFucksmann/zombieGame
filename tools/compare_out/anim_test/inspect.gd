extends SceneTree
func _init() -> void:
	var m: Node = (load("res://tools/compare_out/anim_test/mutant_thin.glb") as PackedScene).instantiate()
	_dump(m, 0)
	quit()
func _dump(n: Node, d: int) -> void:
	var extra := ""
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		var names := []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		extra = " BONES(%d): %s" % [sk.get_bone_count(), ", ".join(names)]
	print("  ".repeat(d), n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, d + 1)
