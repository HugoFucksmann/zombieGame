class_name AssetTestWorld
extends Node3D

## Escena de prueba de assets: monta el sandbox real (jugador, HUD, mutantes) sobre un terreno plano y
## ordena alrededor todos los modelos de `assets/models_v4/` por zonas:
##   norte  → pared de armas (elegir y probar con el personaje)
##   sur    → vehículos, destruidos, mutados (modelos candidatos), barreras, props,
##            equipo y accesorios sobre mesas, y entorno de ciudad.
## Controles extra: M = invocar mutantes vivos, N = borrar mutantes.
## Capturas: godot --path . res://scenes/dev/asset_test/asset_test_world.tscn -- --shots --out=C:/carpeta

const MODELS_ROOT: String = AssetTestCatalogLogic.ROOT_DIR
const RACK_Z: float = -12.0
const ZONES: Array[Dictionary] = [
	{"category": "vehiculo", "title": "VEHÍCULOS", "row_depth": 9.0, "gap": 1.5, "collide": true, "align_long": true},
	{"category": "vehiculo_destruido", "title": "VEHÍCULOS DESTRUIDOS", "row_depth": 9.0, "gap": 1.5, "collide": true, "align_long": true},
	{"category": "mutado", "title": "MUTADOS (modelos candidatos)", "row_depth": 3.5, "gap": 1.8},
	{"category": "barrera_cerca", "title": "BARRERAS Y CERCAS", "row_depth": 4.5, "gap": 1.0, "collide": true, "align_long": true},
	{"category": "prop", "title": "PROPS DE MUNDO", "row_depth": 4.5, "gap": 1.0, "collide": true},
	{"category": "equipo_cuerpo", "title": "EQUIPO", "row_depth": 2.2, "gap": 0.5, "table": true},
	{"category": "accesorio_arma", "title": "ACCESORIOS DE ARMA", "row_depth": 2.2, "gap": 0.4, "table": true},
	{"category": "explosivo", "title": "EXPLOSIVOS", "row_depth": 2.2, "gap": 0.4, "table": true},
	{"category": "entorno_ciudad", "title": "ENTORNO / CIUDAD", "row_depth": 48.0, "gap": 6.0},
]
const ZONE_START_Z: float = 12.0
const ZONE_GAP_Z: float = 7.0
const MAX_ROW_WIDTH: float = 70.0
const MUTANT_ARCHETYPES: Array[StringName] = [&"common", &"crawler", &"long", &"tank"]

var _sandbox: Node
var _status: Label
var _help: Label
var _out_dir: String = ""
var _shots: bool = false
var _rack: WeaponRack3D
var _placed: int = 0
var _failed: Array[String] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--shots":
			_shots = true
		elif arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_build_ground()
	_build_overlay()
	_sandbox = (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(_sandbox)
	_boot.call_deferred()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var key: Key = (event as InputEventKey).keycode
	if key == KEY_M:
		_spawn_live_mutants()
	elif key == KEY_N:
		var zombies: Object = _sandbox.get("_zombies") as Object
		if zombies != null:
			zombies.call("_clear_all_zombies")


func _boot() -> void:
	await get_tree().create_timer(1.0).timeout
	var new_game: Button = _find_button(_sandbox, "NUEVA PARTIDA")
	if new_game != null:
		new_game.pressed.emit()
		await get_tree().create_timer(1.0).timeout
	var confirm: Button = _find_button(_sandbox, "ENTRAR A LA ZONA")
	if confirm != null:
		confirm.pressed.emit()
	else:
		push_warning("AssetTestWorld: no se encontró el botón ENTRAR A LA ZONA")
	await get_tree().create_timer(1.0).timeout
	_strip_streamed_world()
	await _build_content()
	if _shots:
		await _run_shots()


## El sandbox genera terreno por chunks al confirmar; aquí se desactiva para que no se mezcle con la prueba.
func _strip_streamed_world() -> void:
	var chunks: Object = _sandbox.get("_world_chunks") as Object
	if chunks != null:
		chunks.set("streaming_enabled", false)
	var terrain: Object = _sandbox.get("_world_terrain") as Object
	if terrain != null:
		terrain.call("_on_world_state_reset")


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "TestGround"
	body.collision_layer = 1
	add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400.0, 1.0, 600.0)
	col.shape = shape
	col.position = Vector3(0.0, -0.5, 200.0)
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 600.0)
	mesh.mesh = plane
	mesh.position = Vector3(0.0, 0.0, 200.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.21, 0.22)
	mat.roughness = 0.95
	mesh.material_override = mat
	body.add_child(mesh)


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_status = Label.new()
	_status.position = Vector2(12.0, 8.0)
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 6)
	layer.add_child(_status)
	_help = Label.new()
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_help.position = Vector2(12.0, -34.0)
	_help.text = "Pared de armas al norte (F equipa)   ·   Vehículos, props y ciudad al sur   ·   M = mutantes, N = borrarlos"
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 5)
	layer.add_child(_help)


func _build_content() -> void:
	_status.text = "Cargando assets..."
	await _build_arsenal()
	var z_cursor: float = ZONE_START_Z
	for zone: Dictionary in ZONES:
		z_cursor = await _build_zone(zone, z_cursor)
		z_cursor += ZONE_GAP_Z
	_status.text = "Listo: %d assets colocados%s" % [
		_placed, ("" if _failed.is_empty() else "  ·  %d con error (ver consola)" % _failed.size())]
	if not _failed.is_empty():
		push_warning("Assets que no cargaron: %s" % ", ".join(_failed))


func _build_arsenal() -> void:
	_rack = WeaponRack3D.new()
	_rack.name = "WeaponRack"
	_rack.position = Vector3(0.0, 0.0, RACK_Z)
	add_child(_rack)
	for path: String in _list_glb("arma_fuego"):
		var stem: String = path.get_file().get_basename()
		if AssetTestCatalogLogic.is_excluded(stem):
			continue
		var rule: Dictionary = AssetTestCatalogLogic.firearm_spec(stem)
		_rack.add_entry({
			"label": stem, "template": rule["template"], "is_melee": false,
			"spec": AssetTestCatalogLogic.registry_spec(path, rule),
		})
	for path: String in _list_glb("melee"):
		var stem: String = path.get_file().get_basename()
		if AssetTestCatalogLogic.is_excluded(stem):
			continue
		var rule: Dictionary = AssetTestCatalogLogic.melee_spec(stem)
		_rack.add_entry({
			"label": stem, "template": rule["template"], "is_melee": true,
			"spec": AssetTestCatalogLogic.registry_spec(path, rule),
		})
	_rack.build()
	_placed += _rack.get_entry_count()
	await get_tree().process_frame


## Coloca una zona completa y devuelve el Z donde termina.
func _build_zone(zone: Dictionary, z_start: float) -> float:
	var category: String = str(zone["category"])
	var items: Array[Dictionary] = []
	for path: String in _list_glb(category):
		var stem: String = path.get_file().get_basename()
		if AssetTestCatalogLogic.is_excluded(stem):
			continue
		var node: Node3D = _load_model(path)
		if node == null:
			_failed.append(path)
			continue
		var aabb: AABB = AssetTestItemPlacer.merged_aabb(node)
		var scale_f: float = AssetTestCatalogLogic.display_scale(category, aabb.size, stem)
		var yaw: float = 0.0
		var footprint: Vector3 = aabb.size * scale_f
		if bool(zone.get("align_long", false)) and aabb.size.z > aabb.size.x:
			yaw = PI * 0.5
			footprint = Vector3(footprint.z, footprint.y, footprint.x)
		items.append({"path": path, "stem": stem, "node": node, "aabb": aabb, "scale": scale_f, "yaw": yaw, "footprint": footprint})
		await get_tree().process_frame
	if items.is_empty():
		return z_start

	var widths := PackedFloat32Array()
	for it: Dictionary in items:
		widths.append((it["footprint"] as Vector3).x)
	var gap: float = float(zone["gap"])
	var slots: Array[Vector2] = AssetTestCatalogLogic.pack_rows(widths, gap, MAX_ROW_WIDTH)
	var row_depth: float = float(zone["row_depth"])
	var rows: int = int(slots[slots.size() - 1].y) + 1
	var is_table: bool = bool(zone.get("table", false))

	AssetTestItemPlacer.add_zone_title(self, str(zone["title"]), Vector3(0.0, 0.0, z_start - 2.0))
	for i: int in items.size():
		var it: Dictionary = items[i]
		var pos := Vector3(slots[i].x, 0.0, z_start + slots[i].y * row_depth)
		AssetTestItemPlacer.place_item(self, it, pos, bool(zone.get("collide", false)), 0.9 if is_table else 0.0)
		_placed += 1
	if is_table:
		for r: int in rows:
			AssetTestItemPlacer.add_table(self, Vector3(0.0, 0.0, z_start + r * row_depth), MAX_ROW_WIDTH + 4.0, row_depth * 0.8)
	return z_start + rows * row_depth


func _spawn_live_mutants() -> void:
	var zombies: Object = _sandbox.get("_zombies") as Object
	var player: Node3D = get_tree().get_first_node_in_group(EntityTags.GROUP_PLAYER) as Node3D
	if zombies == null or player == null:
		return
	for i: int in 6:
		var angle: float = TAU * float(i) / 6.0
		var pos: Vector3 = player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 16.0
		pos.y = 0.1
		zombies.call("spawn_zombie", MUTANT_ARCHETYPES[i % MUTANT_ARCHETYPES.size()], pos)
	EventBus.system_notification.emit("6 mutantes invocados alrededor")


func _list_glb(category: String) -> Array[String]:
	var result: Array[String] = []
	var dir_path: String = "%s/%s" % [MODELS_ROOT, category]
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".glb"):
			result.append("%s/%s" % [dir_path, file_name])
	result.sort()
	return result


func _load_model(path: String) -> Node3D:
	var scene: PackedScene = ResourceLoader.load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _find_button(root: Node, prefix: String) -> Button:
	if root is Button and (root as Button).text.begins_with(prefix):
		return root as Button
	for child: Node in root.get_children():
		var found: Button = _find_button(child, prefix)
		if found != null:
			return found
	return null


func _run_shots() -> void:
	var cam := Camera3D.new()
	cam.current = true
	cam.far = 800.0
	add_child(cam)
	var views: Array[Dictionary] = [
		{"name": "arsenal", "pos": Vector3(0.0, 4.0, 6.0), "look": Vector3(0.0, 2.2, RACK_Z)},
		{"name": "zona_sur_1", "pos": Vector3(0.0, 22.0, -2.0), "look": Vector3(0.0, 0.0, 28.0)},
		{"name": "zona_sur_2", "pos": Vector3(0.0, 26.0, 50.0), "look": Vector3(0.0, 0.0, 78.0)},
		{"name": "zona_sur_3", "pos": Vector3(0.0, 40.0, 95.0), "look": Vector3(0.0, 0.0, 130.0)},
	]
	for v: Dictionary in views:
		cam.global_position = v["pos"] as Vector3
		cam.look_at(v["look"] as Vector3)
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		if not _out_dir.is_empty():
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out_dir, v["name"]])
	get_tree().quit()
