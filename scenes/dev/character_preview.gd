extends Node3D

## Escena de desarrollo: muestra un modelo .glb de personaje dentro del entorno del sandbox.
## Uso: godot --path . res://scenes/dev/character_preview.tscn -- --model=res://ruta.glb --out=C:/carpeta

const DEFAULT_MODEL: String = "res://assets/models_v3/characters/breacher_rigged.glb"
const GAME_FOV: float = 66.0

var _out_dir: String = ""


func _ready() -> void:
	var model_path: String = DEFAULT_MODEL
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):
			model_path = arg.trim_prefix("--model=")
		elif arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")

	SandboxArenaBuilder.build(self)

	var scene := load(model_path) as PackedScene
	var model := scene.instantiate() as Node3D
	model.rotation.y = PI  # el glTF mira a +Z; el juego usa -Z como frente
	add_child(model)

	var skeleton: Skeleton3D = _find_skeleton(model)
	var driver: SkeletonPoseDriver = null
	if skeleton != null:
		driver = SkeletonPoseDriver.new(skeleton)
		print("SKELETON bones=", skeleton.get_bone_count())

	var camera := Camera3D.new()
	camera.fov = GAME_FOV
	camera.current = true
	add_child(camera)

	if _out_dir.is_empty():
		camera.global_position = Vector3(0.3, 2.1, 3.25)
		camera.look_at(Vector3(0.0, 1.2, 0.0))
		return

	var shots: Array[Dictionary] = [
		{"name": "game_back_idle", "pos": Vector3(0.3, 2.1, 3.25), "look": Vector3(0.0, 1.2, 0.0), "pose": "idle"},
		{"name": "game_back_walk", "pos": Vector3(0.3, 2.1, 3.25), "look": Vector3(0.0, 1.2, 0.0), "pose": "walk", "phase": 0.9},
		{"name": "side_walk_a", "pos": Vector3(3.6, 1.3, 0.0), "look": Vector3(0.0, 0.9, 0.0), "pose": "walk", "phase": 1.2},
		{"name": "side_walk_b", "pos": Vector3(3.6, 1.3, 0.0), "look": Vector3(0.0, 0.9, 0.0), "pose": "walk", "phase": 4.3},
		{"name": "side_crouch", "pos": Vector3(3.6, 1.1, 0.0), "look": Vector3(0.0, 0.7, 0.0), "pose": "crouch"},
		{"name": "three_q_run", "pos": Vector3(2.2, 1.5, -2.6), "look": Vector3(0.0, 0.95, 0.0), "pose": "run"},
	]
	for shot: Dictionary in shots:
		_apply_pose(driver, shot)
		camera.global_position = shot["pos"]
		camera.look_at(shot["look"])
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [_out_dir, shot["name"]])
	get_tree().quit()


func _apply_pose(driver: SkeletonPoseDriver, shot: Dictionary) -> void:
	if driver == null:
		return
	match String(shot.get("pose", "idle")):
		"walk":
			driver.pose_walk(float(shot.get("phase", 0.0)), 0.8)
		"run":
			driver.pose_walk(1.2, 1.5)
		"crouch":
			driver.pose_walk(0.0, 0.0, 1.0)
		_:
			driver.pose_idle()


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child: Node in root.get_children():
		var found: Skeleton3D = _find_skeleton(child)
		if found != null:
			return found
	return null
