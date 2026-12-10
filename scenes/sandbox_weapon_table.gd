class_name SandboxWeaponTable
extends Node3D

## Mesas de armas del sandbox: muestran sobre mesas de madera el modelo real de cada arma que tiene `model_spec`
## (a distancia en una mesa, cuerpo a cuerpo en otra). Cerca de una mesa: `,` / `.` cambian la selección y
## la acción de interacción (`E`) pide equipar el arma. No toca inventarios: emite `equip_requested`
## y el dueño de la escena decide cómo equipar.

signal equip_requested(weapon_id: StringName, is_melee: bool)

const TABLE_MODEL: String = "res://assets/models_v4/prop/psx_wooden_table.glb"
const TABLE_SIZE: Vector3 = Vector3(3.2, 0.9, 1.5)  # ancho (X), alto, fondo (Z)
const TABLE_GAP: float = 3.8
const ROW_SPACING: float = 0.27
const NEAR_DISTANCE: float = 3.2

var _entries: Array[Dictionary] = []  # {id, is_melee, name, pos (local), label}
var _selected: int = 0
var _near: bool = false
var _highlight: OmniLight3D
var _prompt: Label
var _tag: Label3D


func build() -> void:
	var ranged: Array[Dictionary] = _collect(false)
	var melee: Array[Dictionary] = _collect(true)
	var tables: Array[Array] = [ranged, melee]
	for t: int in tables.size():
		var center := Vector3((float(t) - 0.5) * TABLE_GAP, 0.0, 0.0)
		_build_table(center)
		_place_weapons(tables[t], center)
	_build_prompt()
	_highlight = OmniLight3D.new()
	_highlight.light_color = Color(1.0, 0.82, 0.45)
	_highlight.light_energy = 1.4
	_highlight.omni_range = 1.6
	add_child(_highlight)
	_tag = Label3D.new()
	_tag.font_size = 28
	_tag.pixel_size = 0.004
	_tag.outline_size = 8
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	add_child(_tag)
	_move_highlight()


func get_entry_count() -> int:
	return _entries.size()


func _collect(melee: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var map: Dictionary = GameDataCatalog.load_melee_weapon_map() if melee else GameDataCatalog.load_ranged_weapon_map()
	var ids: Array = map.keys()
	ids.sort()
	for id: Variant in ids:
		var data: Resource = map[id] as Resource
		var spec: WeaponModelSpec = data.get("model_spec") as WeaponModelSpec
		if spec == null or spec.model_path.is_empty():
			continue
		out.append({"id": StringName(id), "is_melee": melee, "spec": spec, "name": GameDataCatalog.get_weapon_display_name(StringName(id))})
	if not melee:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a["spec"] as WeaponModelSpec).length_m < (b["spec"] as WeaponModelSpec).length_m)
	return out


func _build_table(center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Table"
	body.collision_layer = 1
	body.position = center
	add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = TABLE_SIZE
	col.shape = shape
	col.position = Vector3(0.0, TABLE_SIZE.y * 0.5, 0.0)
	body.add_child(col)
	var model: Node3D = _load_model(TABLE_MODEL)
	if model == null:
		# Sin modelo: tablero de cajas para que la escena siga siendo usable
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = TABLE_SIZE
		mesh.mesh = box
		mesh.position = col.position
		body.add_child(mesh)
		return
	body.add_child(model)
	var bounds: Dictionary = WeaponModelRegistry.measure(model)
	if bool(bounds["valid"]):
		var aabb: AABB = bounds["aabb"] as AABB
		var s: float = minf(TABLE_SIZE.x / maxf(aabb.size.x, 0.001), TABLE_SIZE.z / maxf(aabb.size.z, 0.001))
		model.scale = Vector3.ONE * s
		var c: Vector3 = aabb.get_center()
		model.position = -Vector3(c.x, aabb.position.y, c.z) * s
		var top: float = aabb.size.y * s
		if top > 0.01 and absf(top - TABLE_SIZE.y) > 0.01:
			model.scale.y = s * (TABLE_SIZE.y / top)
			model.position.y = -aabb.position.y * model.scale.y


func _place_weapons(items: Array, center: Vector3) -> void:
	var count: int = items.size()
	for i: int in count:
		var entry: Dictionary = items[i]
		var spec: WeaponModelSpec = entry["spec"] as WeaponModelSpec
		var model: Node3D = WeaponModelRegistry.build_model(spec.to_registry_spec())
		if model == null:
			continue
		var z: float = (float(i) - (count - 1) * 0.5) * ROW_SPACING
		var mount := Node3D.new()
		mount.name = "W_%s" % entry["id"]
		mount.position = center + Vector3(-spec.length_m * 0.15, TABLE_SIZE.y, z)
		mount.rotation.y = -PI * 0.5  # cañón/hoja hacia +X, tumbada sobre la mesa
		add_child(mount)
		mount.add_child(model)
		# Apoya la parte más baja del modelo sobre el tablero
		var bounds: Dictionary = WeaponModelRegistry.measure(model)
		if bool(bounds["valid"]):
			model.position.y = -(bounds["aabb"] as AABB).position.y + 0.005
		entry["pos"] = mount.position + Vector3(0.0, 0.15, 0.0)
		_entries.append(entry)


func _load_model(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _process(_delta: float) -> void:
	if _entries.is_empty():
		return
	var player: Node3D = get_tree().get_first_node_in_group(EntityTags.GROUP_PLAYER) as Node3D
	var closest: int = -1
	var best: float = NEAR_DISTANCE
	if player != null:
		for i: int in _entries.size():
			var d: float = player.global_position.distance_to(to_global(_entries[i]["pos"] as Vector3))
			if d < best:
				best = d
				closest = i
	var near: bool = closest >= 0
	if near and not _near:
		_selected = closest
		_move_highlight()
	_near = near
	_prompt.visible = near
	if near:
		var e: Dictionary = _entries[_selected]
		_prompt.text = "%s\n[E] equipar    [,] anterior    [.] siguiente    (%d/%d)" % [str(e["name"]), _selected + 1, _entries.size()]


func _unhandled_input(event: InputEvent) -> void:
	if not _near or _entries.is_empty() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed(InputActions.INTERACT):
		var e: Dictionary = _entries[_selected]
		equip_requested.emit(e["id"] as StringName, bool(e["is_melee"]))
		get_viewport().set_input_as_handled()
		return
	var key_event := event as InputEventKey
	if key_event == null:
		return
	if key_event.keycode == KEY_PERIOD:
		_selected = posmod(_selected + 1, _entries.size())
		_move_highlight()
	elif key_event.keycode == KEY_COMMA:
		_selected = posmod(_selected - 1, _entries.size())
		_move_highlight()


func _move_highlight() -> void:
	if _highlight != null and not _entries.is_empty():
		var pos: Vector3 = _entries[_selected]["pos"] as Vector3
		_highlight.position = pos + Vector3(0.0, 0.7, 0.0)
		_tag.text = str(_entries[_selected]["name"])
		_tag.position = pos + Vector3(0.0, 0.3, 0.0)


func _build_prompt() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.position = Vector2(-340.0, -170.0)
	_prompt.custom_minimum_size = Vector2(680.0, 0.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.visible = false
	layer.add_child(_prompt)
	add_child(layer)
