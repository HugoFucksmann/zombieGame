extends Node3D

## Visor de desarrollo: muestra uno o más .glb lado a lado con luz neutra, y gira con el mouse/teclas.
## En el editor: abrir res://scenes/dev/model_viewer.tscn y ejecutar (F6). Cambiar `model_paths` en el Inspector.
## Línea de comandos: godot --path . res://scenes/dev/model_viewer.tscn -- --out=C:/carpeta

@export var model_paths: Array[String] = [
	"res://assets/models_v3/zombies/simple_zombie_female_a_rigged.glb",
	"res://assets/models_v3/zombies/simple_zombie_female_b_rigged.glb",
	"res://assets/models_v3/zombies/simple_zombie_male_a_rigged.glb",
	"res://assets/models_v3/zombies/simple_zombie_male_b_rigged.glb",
	"res://assets/models_v3/zombies/simple_zombie_runner_rigged.glb",
	"res://assets/models_v3/zombies/simple_zombie_tank_rigged.glb",
	"res://assets/myModel/out_quadriflow.glb",
	"res://assets/myModel/out_raycast_quadriflow.glb",
]
@export var spacing: float = 1.4
@export var spin_speed_deg: float = 20.0

var _pivots: Array[Node3D] = []
var _camera: Camera3D


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.19)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.56, 0.6)
	env.environment.ambient_light_energy = 0.7
	add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	key.light_energy = 1.4
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, 150.0, 0.0)
	fill.light_energy = 0.6
	add_child(fill)

	var count: int = model_paths.size()
	for i: int in count:
		var scene := load(model_paths[i]) as PackedScene
		if scene == null:
			push_warning("No se pudo cargar %s" % model_paths[i])
			continue
		var pivot := Node3D.new()
		pivot.position = Vector3((i - (count - 1) * 0.5) * spacing, 0.0, 0.0)
		add_child(pivot)
		var model := scene.instantiate() as Node3D
		pivot.add_child(model)
		_fit_to_height(model, 1.8)
		_pivots.append(pivot)

	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.position = Vector3(0.0, 1.0, 4.6)
	_camera.current = true
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 0.9, 0.0))

	var out_dir: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	if not out_dir.is_empty():
		_capture(out_dir)


func _process(delta: float) -> void:
	for pivot: Node3D in _pivots:
		pivot.rotate_y(deg_to_rad(spin_speed_deg) * delta)


## Escala el modelo a `target_height` metros y apoya su base en y = 0.
func _fit_to_height(model: Node3D, target_height: float) -> void:
	var box: AABB = _merged_aabb(model)
	if box.size.y <= 0.0001:
		return
	var s: float = target_height / box.size.y
	model.scale = Vector3.ONE * s
	model.position = Vector3(-(box.position.x + box.size.x * 0.5) * s, -box.position.y * s, -(box.position.z + box.size.z * 0.5) * s)


func _merged_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


func _capture(out_dir: String) -> void:
	for view: Dictionary in [
		{"name": "front", "yaw": 0.0}, {"name": "three_q", "yaw": 35.0}, {"name": "side", "yaw": 90.0}
	]:
		spin_speed_deg = 0.0
		for pivot: Node3D in _pivots:
			pivot.rotation_degrees.y = float(view["yaw"])
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, view["name"]])
	get_tree().quit()
