class_name WeaponRack3D
extends Node3D

## Pared de armas colgadas para la escena de prueba de assets (composición, sin lógica de combate).
## Cada arma muestra su modelo real; al elegirla se registra como visual de su arma base
## (`WeaponModelRegistry`) y se equipa en el jugador con `PlayerCombatController.force_equip_weapon`.
##
## Controles cerca de la pared: `,` / `.` cambian la selección, `F` equipa.

const COLUMNS: int = 14
const COLUMN_SPACING: float = 1.3
const ROW_SPACING: float = 0.7
const TOP_Y: float = 3.4
const NEAR_MARGIN_X: float = 2.5
const NEAR_DISTANCE_Z: float = 4.5

var _entries: Array[Dictionary] = []
var _anchors: Array[Vector3] = []
var _selected: int = 0
var _was_near: bool = false
var _wall_half_width: float = COLUMNS * COLUMN_SPACING * 0.5
var _highlight: OmniLight3D
var _prompt: Label


## `entry`: {label, template, is_melee, spec}
func add_entry(entry: Dictionary) -> void:
	_entries.append(entry)


func build() -> void:
	_build_wall()
	_build_weapons()
	_build_prompt()
	_highlight = OmniLight3D.new()
	_highlight.light_color = Color(1.0, 0.82, 0.45)
	_highlight.light_energy = 1.6
	_highlight.omni_range = 2.4
	add_child(_highlight)
	_move_highlight()


func get_entry_count() -> int:
	return _entries.size()


func _process(_delta: float) -> void:
	var player: Node3D = _find_player()
	var near: bool = player != null and _is_near(player.global_position)
	if near and not _was_near:
		_selected = _closest_in_top_row(player.global_position.x)
		_move_highlight()
	_was_near = near
	_prompt.visible = near
	if near and not _entries.is_empty():
		var e: Dictionary = _entries[_selected]
		_prompt.text = "%s   →  usa stats de: %s\n[F] equipar    [,] anterior    [.] siguiente    (%d/%d)" % [
			str(e["label"]), str(e["template"]), _selected + 1, _entries.size()]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or _entries.is_empty() or not _was_near:
		return
	var key: Key = (event as InputEventKey).keycode
	if key == KEY_PERIOD:
		_selected = posmod(_selected + 1, _entries.size())
		_move_highlight()
	elif key == KEY_COMMA:
		_selected = posmod(_selected - 1, _entries.size())
		_move_highlight()
	elif key == KEY_F:
		_equip_selected()


func _equip_selected() -> void:
	var player: Node = _find_player()
	if player == null or not player.has_method("force_equip_weapon"):
		return
	var e: Dictionary = _entries[_selected]
	var template: StringName = e["template"] as StringName
	WeaponModelRegistry.set_override(template, e["spec"] as Dictionary)
	var ok: bool = bool(player.call("force_equip_weapon", bool(e["is_melee"]), template))
	EventBus.system_notification.emit(
		("Equipado: %s" % str(e["label"])) if ok else ("No se pudo equipar %s" % str(e["label"]))
	)


func _build_wall() -> void:
	var rows: int = _row_count()
	var height: float = TOP_Y + 0.6
	var wall := StaticBody3D.new()
	wall.name = "Wall"
	wall.collision_layer = 1
	wall.position = Vector3(0.0, height * 0.5, -0.15)
	add_child(wall)
	var size := Vector3(_wall_half_width * 2.0 + 1.0, height, 0.3)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	wall.add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.14, 0.16)
	mat.roughness = 0.9
	mesh.material_override = mat
	wall.add_child(mesh)
	var title := Label3D.new()
	title.text = "ARSENAL  ·  %d armas  ·  %d filas" % [_entries.size(), rows]
	title.font_size = 96
	title.pixel_size = 0.01
	title.position = Vector3(0.0, height + 0.5, 0.0)
	title.outline_size = 16
	add_child(title)


func _build_weapons() -> void:
	_anchors.clear()
	# Armas a distancia primero, melee a continuación (cada grupo empieza en una fila nueva)
	var ordered: Array[Dictionary] = []
	for e: Dictionary in _entries:
		if not bool(e["is_melee"]):
			ordered.append(e)
	var ranged_count: int = ordered.size()
	for e: Dictionary in _entries:
		if bool(e["is_melee"]):
			ordered.append(e)
	_entries = ordered
	var melee_row_start: int = ceili(float(ranged_count) / float(COLUMNS))
	for i: int in _entries.size():
		var is_melee: bool = bool(_entries[i]["is_melee"])
		var local: int = i if not is_melee else i - ranged_count
		var row: int = (local / COLUMNS) + (melee_row_start if is_melee else 0)
		var col: int = local % COLUMNS
		var x: float = (col - (COLUMNS - 1) * 0.5) * COLUMN_SPACING
		var pos := Vector3(x, TOP_Y - row * ROW_SPACING, 0.2)
		_anchors.append(pos)
		_place_weapon(_entries[i], pos)


func _place_weapon(entry: Dictionary, pos: Vector3) -> void:
	var mount := Node3D.new()
	mount.position = pos
	mount.rotation.y = -PI * 0.5  # cañón/hoja hacia +X: queda horizontal sobre la pared
	add_child(mount)
	var model: Node3D = WeaponModelRegistry.build_model(entry["spec"] as Dictionary)
	if model == null:
		var fallback := Label3D.new()
		fallback.text = "NO CARGA"
		mount.add_child(fallback)
		return
	mount.add_child(model)
	var tag := Label3D.new()
	tag.text = str(entry["label"]).left(22)
	tag.font_size = 22
	tag.pixel_size = 0.005
	tag.position = Vector3(0.0, -0.2, 0.0)
	tag.rotation.y = PI * 0.5
	tag.outline_size = 6
	mount.add_child(tag)


func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_prompt.position = Vector2(-340.0, 24.0)
	_prompt.custom_minimum_size = Vector2(680.0, 0.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.visible = false
	layer.add_child(_prompt)
	add_child(layer)


func _move_highlight() -> void:
	if _highlight == null or _anchors.is_empty():
		return
	_highlight.position = _anchors[clampi(_selected, 0, _anchors.size() - 1)] + Vector3(0.0, 0.0, 0.9)


func _row_count() -> int:
	var ranged: int = 0
	for e: Dictionary in _entries:
		if not bool(e["is_melee"]):
			ranged += 1
	var melee: int = _entries.size() - ranged
	return ceili(float(ranged) / float(COLUMNS)) + ceili(float(melee) / float(COLUMNS))


func _closest_in_top_row(player_x: float) -> int:
	var best: int = 0
	var best_d: float = INF
	for i: int in mini(COLUMNS, _anchors.size()):
		var d: float = absf(_anchors[i].x + global_position.x - player_x)
		if d < best_d:
			best_d = d
			best = i
	return best


func _is_near(world_pos: Vector3) -> bool:
	var local: Vector3 = to_local(world_pos)
	return absf(local.x) <= _wall_half_width + NEAR_MARGIN_X and local.z > -1.0 and local.z < NEAR_DISTANCE_Z


func _find_player() -> Node3D:
	return get_tree().get_first_node_in_group(EntityTags.GROUP_PLAYER) as Node3D
