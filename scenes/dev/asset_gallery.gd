class_name AssetGallery
extends Node3D

## Visor de assets 3D: muestra assets/models_v4/<categoria>/ en grilla, por páginas.
## Cada modelo se escala para caber en su celda; la etiqueta muestra tamaño real, MB y tris.
## Controles: A/D (o flechas) cambian de página, W/S (o flechas arriba/abajo) de categoría.
## Capturas: godot --path . res://scenes/dev/asset_gallery.tscn -- --shots --out=C:/carpeta

const ROOT_DIR: String = "res://assets/models_v4"
const COLUMNS: int = 4
const PAGE_SIZE: int = 12
const CELL_SIZE: float = 3.6
## Tamaño máximo (m) al que se escala cada modelo dentro de su celda, por categoría.
const FIT_SIZE: Dictionary = {
	"vehiculo": 2.8,
	"vehiculo_destruido": 2.8,
	"entorno_ciudad": 2.8,
}
const DEFAULT_FIT: float = 1.8

var _categories: Array[String] = []
var _cat_index: int = 0
var _page: int = 0
var _files: Array[String] = []
var _holder: Node3D
var _camera: Camera3D
var _hud: Label
var _out_dir: String = ""
var _shots: bool = false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--shots":
			_shots = true
		elif arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_setup_world()
	_categories = _list_categories()
	if _shots:
		await _run_shots()
	else:
		_show_page()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or _shots:
		return
	var key: Key = (event as InputEventKey).keycode
	if key == KEY_D or key == KEY_RIGHT:
		_change_page(1)
	elif key == KEY_A or key == KEY_LEFT:
		_change_page(-1)
	elif key == KEY_W or key == KEY_UP:
		_change_category(-1)
	elif key == KEY_S or key == KEY_DOWN:
		_change_category(1)


func _setup_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.22, 0.24, 0.27)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.75)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.2
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.37, 0.4)
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	_holder = Node3D.new()
	add_child(_holder)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	var layer := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(12.0, 8.0)
	_hud.add_theme_font_size_override("font_size", 20)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hud)
	add_child(layer)


func _list_categories() -> Array[String]:
	var result: Array[String] = []
	for dir_name: String in DirAccess.get_directories_at(ROOT_DIR):
		result.append(dir_name)
	result.sort()
	return result


func _list_files(category: String) -> Array[String]:
	var result: Array[String] = []
	var dir_path: String = "%s/%s" % [ROOT_DIR, category]
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".glb"):
			result.append("%s/%s" % [dir_path, file_name])
	result.sort()
	return result


func _page_count() -> int:
	return maxi(1, ceili(float(_files.size()) / float(PAGE_SIZE)))


func _change_page(delta: int) -> void:
	_page = clampi(_page + delta, 0, _page_count() - 1)
	_show_page()


func _change_category(delta: int) -> void:
	_cat_index = clampi(_cat_index + delta, 0, _categories.size() - 1)
	_page = 0
	_show_page()


func _show_page() -> void:
	for child: Node in _holder.get_children():
		child.queue_free()
	var category: String = _categories[_cat_index]
	_files = _list_files(category)
	var start: int = _page * PAGE_SIZE
	var fit: float = float(FIT_SIZE.get(category, DEFAULT_FIT))
	var count: int = mini(PAGE_SIZE, _files.size() - start)
	for i: int in count:
		var cell := Vector3((i % COLUMNS) * CELL_SIZE, 0.0, (i / COLUMNS) * CELL_SIZE)
		_place_asset(_files[start + i], cell, fit)
	var rows: int = ceili(float(count) / float(COLUMNS))
	var center := Vector3((COLUMNS - 1) * CELL_SIZE * 0.5, 0.0, (rows - 1) * CELL_SIZE * 0.5)
	_holder.position = -center
	_camera.position = Vector3(0.0, 3.2 + rows * 1.5, 3.5 + rows * 2.2)
	_camera.look_at(Vector3(0.0, 0.4, 0.4))
	_hud.text = "%s   (%d/%d)   pág %d/%d   [A/D página · W/S categoría]" % [
		category, _cat_index + 1, _categories.size(), _page + 1, _page_count()]


func _place_asset(path: String, cell: Vector3, fit: float) -> void:
	var node := Node3D.new()
	node.position = cell
	_holder.add_child(node)
	var res: Resource = ResourceLoader.load(path)
	var file_mb: float = FileAccess.get_file_as_bytes(path).size() / 1048576.0
	var short_name: String = path.get_file().get_basename()
	if short_name.length() > 30:
		short_name = short_name.substr(0, 30) + "…"
	var label_text: String = "%s\n%.1f MB" % [short_name, file_mb]
	if res is PackedScene:
		var inst: Node3D = (res as PackedScene).instantiate() as Node3D
		node.add_child(inst)
		var aabb: AABB = _merged_aabb(inst)
		var longest: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
		if longest > 0.0001:
			var s: float = fit / longest
			inst.scale = Vector3.ONE * s
			inst.position = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z) * s
		label_text += "  %dk tris\n%.2f×%.2f×%.2f m" % [
			_count_tris(inst) / 1000, aabb.size.x, aabb.size.y, aabb.size.z]
	else:
		label_text += "\nNO CARGA"
	var label := Label3D.new()
	label.text = label_text
	label.font_size = 32
	label.pixel_size = 0.0045
	label.position = Vector3(0.0, 0.02, fit * 0.5 + 0.35)
	label.rotation_degrees = Vector3(-60.0, 0.0, 0.0)
	label.outline_size = 8
	node.add_child(label)


func _merged_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var local: AABB = m.get_aabb()
		var xf: Transform3D = root.global_transform.affine_inverse() * m.global_transform
		var box: AABB = xf * local
		result = box if first else result.merge(box)
		first = false
	return result


func _count_tris(root: Node3D) -> int:
	var total: int = 0
	for mi: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(s)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			if idx != null:
				total += (idx as PackedInt32Array).size() / 3
			else:
				total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _run_shots() -> void:
	for ci: int in _categories.size():
		_cat_index = ci
		_page = 0
		_show_page()
		var pages: int = _page_count()
		for p: int in pages:
			_page = p
			print("[gallery] %s pagina %d/%d" % [_categories[ci], p + 1, pages])
			_show_page()
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			var img: Image = get_viewport().get_texture().get_image()
			if not _out_dir.is_empty():
				img.save_png("%s/%s_p%d.png" % [_out_dir, _categories[ci], p + 1])
	get_tree().quit()
