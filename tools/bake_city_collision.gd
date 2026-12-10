extends SceneTree

## Hornea la colisión simplificada de cada modelo de la ciudad con colisión.
## Uso: Godot --headless --path . --script res://tools/bake_city_collision.gd
## Escribe `<collision_dir>/<id>.res` (ConcavePolygonShape3D sin los detalles menores al área configurada).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var data: WorldCityData = load("res://data/world_city.tres") as WorldCityData
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(data.manifest_path))
	if not (manifest is Array):
		push_error("manifest ilegible")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(data.collision_dir)
	var baked: int = 0
	var tris_before: int = 0
	var tris_after: int = 0
	for entry_var: Variant in manifest as Array:
		var entry: Dictionary = entry_var as Dictionary
		var size: Array = entry["size"] as Array
		var mode: StringName = WorldCityLayoutLogic.collision_mode(
			StringName(String(entry["category"])), String(entry["family"]), float(size[1])
		)
		if mode == WorldCityLayoutLogic.COLLISION_NONE or mode == WorldCityLayoutLogic.COLLISION_TRUNK:
			continue
		var path: String = "%s/%s" % [data.models_dir.trim_suffix("/"), String(entry["file"])]
		var packed: PackedScene = load(path) as PackedScene
		if packed == null:
			continue
		var inst: Node3D = packed.instantiate() as Node3D
		var all_faces: PackedVector3Array = WorldMeshCollisionBuilder.collect_faces(inst, false)
		var faces: PackedVector3Array = WorldMeshCollisionBuilder.drop_small_faces(all_faces, data.collision_min_area_m2)
		inst.free()
		if faces.size() < 3:
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		ResourceSaver.save(shape, WorldCityLayoutLogic.baked_collision_path(data.collision_dir, String(entry["file"])))
		baked += 1
		tris_before += all_faces.size() / 3
		tris_after += faces.size() / 3
	print("BAKE modelos=", baked, " tris ", tris_before, " -> ", tris_after)
	quit()
