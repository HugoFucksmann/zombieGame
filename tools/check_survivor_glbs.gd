extends SceneTree
## Comprueba que los GLB de personajes survivor importan bien en Godot.
## godot --headless --path . --script res://tools/check_survivor_glbs.gd

const DIR := "res://assets/models_v3/characters/"


func _init() -> void:
	var ok := true
	var names: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.begins_with("survivor_") and f.ends_with(".glb"):
			names.append(f)
	names.sort()
	for f in names:
		var ps: PackedScene = load(DIR + f)
		if ps == null:
			print("FAIL ", f, " no carga")
			ok = false
			continue
		var root: Node = ps.instantiate()
		var skel: Skeleton3D = _find_skel(root)
		var tris := 0
		var meshes := 0
		var untextured := 0
		for mi in _meshes(root):
			meshes += 1
			var m: Mesh = mi.mesh
			for s in m.get_surface_count():
				var arr: Array = m.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				tris += (idx.size() if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
				var mat: Material = m.surface_get_material(s)
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture == null and not f.ends_with("_mid.glb"):
					untextured += 1
		var bones: int = skel.get_bone_count() if skel else 0
		var bad := skel == null or bones != 52 or meshes == 0
		if bad:
			ok = false
		print("%s %-34s meshes=%d tris=%d bones=%d sin_albedo=%d" % ["FAIL" if bad else "ok  ", f, meshes, tris, bones, untextured])
		root.free()
	quit(0 if ok else 1)


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r:
			return r
	return null


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out
