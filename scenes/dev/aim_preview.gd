extends Node3D

## Dev: prueba del rig esquelético con arma y poses de estado (aim/idle/walk/melee). Capturas desde varios ángulos.
## Uso: godot --path . res://scenes/dev/aim_preview.tscn -- --out=C:/carpeta [--weapon=shotgun]

const MODEL: String = "res://assets/models_v3/characters/breacher_rigged.glb"


func _ready() -> void:
	var out_dir: String = ""
	var weapon: StringName = &"shotgun"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--weapon="):
			weapon = StringName(arg.trim_prefix("--weapon="))

	var root := Node3D.new()
	add_child(root)
	SandboxArenaBuilder.build(self)
	var light := DirectionalLight3D.new()
	light.light_energy = 1.2
	light.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(light)

	var rig: SkeletalCharacterRig = SkeletalCharacterRig.try_build(root, MODEL)
	var libs: Array[String] = ["pro_rifle", "pro_longbow", "basic_shooter", "pistol"]
	var driver: ClipMotionDriver = ClipMotionDriver.new(rig.model, libs)
	driver.pose_reference(&"pro_rifle/idle_aiming")
	rig.calibrate_follower(rig.hand_mount, Basis.IDENTITY, Vector3(0.0, 0.0, -0.05))

	var camera := Camera3D.new()
	camera.fov = 50.0
	camera.current = true
	add_child(camera)

	var states: Array[Dictionary] = [
		{"name": "aim", "state": {"is_aiming": true}},
		{"name": "idle_ranged", "state": {}},
		{"name": "walk", "state": {"flat_speed": 3.5, "local_vel_z": -3.5}},
		{"name": "melee", "state": {"melee_swing_t": 0.55}},
	]
	var views: Dictionary = {
		"side": [Vector3(3.2, 1.3, 0.0), Vector3(0.0, 1.0, 0.0)],
		"front": [Vector3(0.5, 1.4, -3.0), Vector3(0.0, 1.0, 0.0)],
		"back": [Vector3(0.6, 1.5, 3.0), Vector3(0.0, 1.0, 0.0)],
	}
	for entry: Dictionary in states:
		var holding_ranged: bool = entry["name"] != "melee"
		var meshes: Dictionary = HumanoidRigBuilder.attach_equipped_weapons(rig.hand_mount, rig.back_mount, rig.muzzle, weapon, &"crowbar", {}, {}, true)
		HumanoidRigBuilder.sync_weapon_visibility(meshes, holding_ranged)
		driver.player.queue_free()
		driver = ClipMotionDriver.new(rig.model, libs)
		for i: int in 90:
			driver.step(0.016, entry["state"])
			rig.update_mounts()
		for view_name: String in views:
			var cfg: Array = views[view_name]
			camera.global_position = cfg[0]
			camera.look_at(cfg[1])
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if not out_dir.is_empty():
				get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, entry["name"], view_name])
		for key: String in meshes:
			var node := meshes[key] as Node
			if node != null:
				node.queue_free()
	get_tree().quit()
