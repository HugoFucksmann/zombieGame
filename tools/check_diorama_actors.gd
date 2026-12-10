extends SceneTree
## Comprueba que el diorama de selección instancia el modelo esquelético de cada skin (no el rig de bloques).
## godot --headless --path . --script res://tools/check_diorama_actors.gd

func _init() -> void:
	await process_frame
	_run()


func _run() -> void:
	var ok := true
	var host := Control.new()
	root.add_child(host)
	var dio := CampfireDiorama3D.new()
	host.add_child(dio)
	dio.sync_creation_lineup(GameDataCatalog.SURVIVOR_SKINS, &"survivor_01", &"pistol", &"combat_knife")
	for entry: Dictionary in GameDataCatalog.SURVIVOR_SKINS:
		var actor: Dictionary = dio._actors.get(entry["id"], {})
		var vis := actor.get("root", null) as HumanoidActorVisual3D
		var skel: bool = vis != null and vis.is_skeletal()
		print("%s %s skeletal=%s" % [entry["id"], "ok" if skel else "FAIL", skel])
		ok = ok and skel
	quit(0 if ok else 1)
