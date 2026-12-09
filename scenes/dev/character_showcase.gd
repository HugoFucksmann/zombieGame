extends Node3D

## Laboratorio 3D interactivo para inspeccionar los mutados y sus animaciones.
## Controles de cámara:
## - Clic derecho + arrastrar: rotar | Clic izq / medio + arrastrar: panear | Rueda / + / -: zoom
## - WASD / Flechas + Z/X: mover cámara libremente (Shift = rápido)
## Panel izquierdo:
## - Selección de modelo, librería de animaciones, lista de clips, velocidad, pausa y modo Solo/Todos.

const BASE_MODELS: Array[Dictionary] = [
	{"label": "Mutado Delgado", "path": "res://assets/models_v3/zombies/mutant_thin.glb", "lib": "scary_zombie"},
	{"label": "Mutado Gordo", "path": "res://assets/models_v3/zombies/mutant_fat.glb", "lib": "scary_zombie"},
	{"label": "Mutado Largo", "path": "res://assets/models_v3/zombies/mutant_long.glb", "lib": "scary_zombie"},
	{"label": "Mutado Delgado (sin ropa)", "path": "res://assets/models_v3/zombies/mutant_thin_nude.glb", "lib": "scary_zombie"},
	{"label": "Mutado Gordo (sin ropa)", "path": "res://assets/models_v3/zombies/mutant_fat_nude.glb", "lib": "scary_zombie"},
	{"label": "Mutado Largo (sin ropa)", "path": "res://assets/models_v3/zombies/mutant_long_nude.glb", "lib": "scary_zombie"},
	{"label": "Mutado v2 Desollado", "path": "res://assets/models_v3/zombies/mutant_v2_flayed.glb", "lib": "scary_zombie"},
	{"label": "Mutado v2 Retorcido", "path": "res://assets/models_v3/zombies/mutant_v2_twisted.glb", "lib": "scary_zombie"},
	{"label": "Mutado v2 Hinchado", "path": "res://assets/models_v3/zombies/mutant_v2_bloater.glb", "lib": "scary_zombie"},
	{"label": "Mutado v2 Portador", "path": "res://assets/models_v3/zombies/mutant_v2_host.glb", "lib": "scary_zombie"},
	{"label": "Mutado Dérmico Delgado", "path": "res://assets/models_v3/zombies/mutant_derm_thin.glb", "lib": "scary_zombie"},
	{"label": "Mutado Dérmico Obeso", "path": "res://assets/models_v3/zombies/mutant_derm_fat.glb", "lib": "scary_zombie"},
	{"label": "Mutado Dérmico Largo", "path": "res://assets/models_v3/zombies/mutant_derm_long.glb", "lib": "scary_zombie"},
	{"label": "Mutado Acechador", "path": "res://assets/models_v3/zombies/mutant_derm_crawler.glb", "lib": "scary_zombie"},
	{"label": "Mutado Necrófago", "path": "res://assets/models_v3/zombies/mutant_derm_ghoul.glb", "lib": "scary_zombie"},
	{"label": "Mutado Sonriente", "path": "res://assets/models_v3/zombies/mutant_derm_grinner.glb", "lib": "scary_zombie"},
	{"label": "Mutado Largo Purulento", "path": "res://assets/models_v3/zombies/mutant_long_boil.glb", "lib": "scary_zombie"},
	# Modelos externos (Sketchfab) riggeados con tools/blender/rig_auto.py; revisar licencia antes de usar en el juego.
	{"label": "Externo Creepy", "path": "res://assets/models_v3/zombies/mutant_ext_creepy.glb", "lib": "scary_zombie"},
	{"label": "Externo Creepy Oscuro", "path": "res://assets/models_v3/zombies/mutant_ext_creepy_dark.glb", "lib": "scary_zombie"},
	{"label": "Externo Cuchillas", "path": "res://assets/models_v3/zombies/mutant_ext_blade.glb", "lib": "scary_zombie"},
]

const LIB_NAMES: Array[String] = [
	"scary_zombie",
	"pro_rifle",
	"pistol",
	"basic_shooter",
	"pro_longbow",
	"loose",
	"creature",
]

var _cam: Camera3D
var _orbit_target: Vector3 = Vector3(0.0, 1.0, 0.0)
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = -0.20
var _orbit_dist: float = 10.5
var _target_orbit_pos: Vector3 = Vector3(0.0, 1.0, 0.0)
var _target_orbit_dist: float = 10.5
var _dragging_orbit: bool = false
var _dragging_pan: bool = false
var _paused: bool = false
var _solo_mode: bool = false
var _anim_speed: float = 1.0

var _entries: Array[Dictionary] = []
var _selected_idx: int = 0

var _model_list: ItemList
var _lib_option: OptionButton
var _clip_list: ItemList
var _solo_btn: Button
var _pause_btn: Button
var _speed_btn: Button
var _status_lbl: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_setup_environment()
	_spawn_all_models()
	_setup_hud()
	if not _entries.is_empty():
		_select_model(0, true)
	_update_camera()


func _process(delta: float) -> void:
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_X) or Input.is_key_pressed(KEY_PAGEUP):
		move.y += 1.0
	if Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_PAGEDOWN):
		move.y -= 1.0

	if move.length_squared() > 0.0:
		var speed: float = 14.0 if Input.is_key_pressed(KEY_SHIFT) else 6.5
		var horiz := Vector3(move.x, 0.0, move.z)
		var basis_y := Basis(Vector3.UP, _orbit_yaw)
		var world_move := (basis_y * horiz) + Vector3(0.0, move.y, 0.0)
		if world_move.length_squared() > 0.0:
			_target_orbit_pos += world_move.normalized() * delta * speed
			_target_orbit_pos.y = clampf(_target_orbit_pos.y, 0.2, 8.0)

	var damp: float = 1.0 - exp(-14.0 * delta)
	_orbit_target = _orbit_target.lerp(_target_orbit_pos, damp)
	_orbit_dist = lerpf(_orbit_dist, _target_orbit_dist, damp)
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_orbit = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_pan = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			var step: float = maxf(0.22, _target_orbit_dist * 0.12)
			_target_orbit_dist = maxf(0.8, _target_orbit_dist - step)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var step: float = maxf(0.22, _target_orbit_dist * 0.12)
			_target_orbit_dist = minf(36.0, _target_orbit_dist + step)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging_orbit:
			_orbit_yaw -= mm.relative.x * 0.006
			_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.006, -1.42, 1.25)
		elif _dragging_pan and _cam != null:
			var pan_scale: float = 0.0022 * maxf(1.5, _orbit_dist)
			var cam_right: Vector3 = _cam.global_transform.basis.x
			var cam_up: Vector3 = _cam.global_transform.basis.y
			_target_orbit_pos -= cam_right * (mm.relative.x * pan_scale)
			_target_orbit_pos += cam_up * (mm.relative.y * pan_scale)
			_target_orbit_pos.y = clampf(_target_orbit_pos.y, 0.2, 8.0)
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if not ek.pressed or ek.echo:
			return
		match ek.keycode:
			KEY_Q:
				_step_selected_clip(-1)
			KEY_E:
				_step_selected_clip(1)
			KEY_R:
				_randomize_all_clips()
			KEY_SPACE:
				_toggle_pause()
			KEY_F:
				_focus_selected()
			KEY_EQUAL, KEY_KP_ADD:
				_target_orbit_dist = maxf(0.8, _target_orbit_dist - 0.8)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_target_orbit_dist = minf(36.0, _target_orbit_dist + 0.8)
			KEY_0:
				_focus_all()
			KEY_ESCAPE:
				get_tree().quit()


func _setup_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.030, 0.036, 0.046, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.28, 0.32, 0.38, 1.0)
	env.ambient_light_energy = 0.72
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.05, 0.07, 0.09, 1.0)
	env.fog_density = 0.014
	env_node.environment = env
	add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	key_light.light_energy = 1.45
	key_light.shadow_enabled = true
	add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	rim_light.light_color = Color(0.55, 0.72, 0.95, 1.0)
	rim_light.light_energy = 0.90
	add_child(rim_light)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(44.0, 44.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.085, 0.095, 0.115, 1.0)
	floor_mat.roughness = 0.84
	floor_mesh.position.y = -0.03
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	_cam = Camera3D.new()
	_cam.fov = 42.0
	_cam.current = true
	add_child(_cam)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# Panel lateral izquierdo compacto estilo dark horror PC
	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_right = 310.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.018, 0.022, 0.028, 0.90)
	sb.border_color = UiPalette.ACCENT_CRIMSON
	sb.border_width_right = 2
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "LABORATORIO 3D"
	UiFonts.apply_display(title, 20)
	title.modulate = UiPalette.TEXT_TITLE
	vbox.add_child(title)

	_status_lbl = Label.new()
	_status_lbl.text = "WASD+Z/X: Mover · Der: Rotar · Rueda: Zoom"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_override("font", UiFonts.get_body_font())
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.modulate = UiPalette.TEXT_SECONDARY
	vbox.add_child(_status_lbl)

	# Controles rápidos de vista
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(btn_row)

	_solo_btn = Button.new()
	_solo_btn.text = "SOLO: OFF"
	_solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solo_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(_solo_btn, false)
	_solo_btn.pressed.connect(_toggle_solo_mode)
	btn_row.add_child(_solo_btn)

	_pause_btn = Button.new()
	_pause_btn.text = "PAUSA"
	_pause_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(_pause_btn, false)
	_pause_btn.pressed.connect(_toggle_pause)
	btn_row.add_child(_pause_btn)

	_speed_btn = Button.new()
	_speed_btn.text = "1.0x"
	_speed_btn.custom_minimum_size = Vector2(54.0, 0.0)
	_speed_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(_speed_btn, false)
	_speed_btn.pressed.connect(_cycle_speed)
	btn_row.add_child(_speed_btn)

	var mdl_lbl := Label.new()
	mdl_lbl.text = "MODELOS"
	UiFonts.apply_header(mdl_lbl, 11)
	mdl_lbl.modulate = UiPalette.TEXT_SECTION
	vbox.add_child(mdl_lbl)

	_model_list = ItemList.new()
	_model_list.custom_minimum_size = Vector2(0.0, 170.0)
	_model_list.focus_mode = Control.FOCUS_NONE
	for e: Dictionary in _entries:
		_model_list.add_item(str(e["name"]))
	_model_list.item_selected.connect(func(idx: int) -> void: _select_model(idx, true))
	vbox.add_child(_model_list)

	var lib_lbl := Label.new()
	lib_lbl.text = "LIBRERÍA DE ANIMACIONES"
	UiFonts.apply_header(lib_lbl, 11)
	lib_lbl.modulate = UiPalette.TEXT_SECTION
	vbox.add_child(lib_lbl)

	_lib_option = OptionButton.new()
	_lib_option.focus_mode = Control.FOCUS_NONE
	for ln: String in LIB_NAMES:
		_lib_option.add_item(ln)
	_lib_option.item_selected.connect(_on_library_selected)
	vbox.add_child(_lib_option)

	var clip_lbl := Label.new()
	clip_lbl.text = "CLIPS ([Q / E])"
	UiFonts.apply_header(clip_lbl, 11)
	clip_lbl.modulate = UiPalette.TEXT_SECTION
	vbox.add_child(clip_lbl)

	_clip_list = ItemList.new()
	_clip_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clip_list.focus_mode = Control.FOCUS_NONE
	_clip_list.item_selected.connect(func(idx: int) -> void:
		if _selected_idx >= 0 and _selected_idx < _entries.size():
			_play_entry_clip(_entries[_selected_idx], idx)
	)
	vbox.add_child(_clip_list)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 6)
	vbox.add_child(bot_row)

	var focus_all_btn := Button.new()
	focus_all_btn.text = "VER TODOS [0]"
	focus_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_all_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(focus_all_btn, false)
	focus_all_btn.pressed.connect(_focus_all)
	bot_row.add_child(focus_all_btn)

	var mix_btn := Button.new()
	mix_btn.text = "MEZCLAR [R]"
	mix_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mix_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(mix_btn, false)
	mix_btn.pressed.connect(_randomize_all_clips)
	bot_row.add_child(mix_btn)


func _collect_models() -> Array[Dictionary]:
	return BASE_MODELS.duplicate()


func _spawn_all_models() -> void:
	var models: Array[Dictionary] = _collect_models()
	var cols: int = maxi(1, mini(6, models.size()))
	var spacing_x: float = 2.2
	var spacing_z: float = 2.6

	for i: int in models.size():
		var spec: Dictionary = models[i]
		var path: String = str(spec["path"])
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue

		var row: int = i / cols
		var col: int = i % cols
		var row_count: int = mini(cols, models.size() - row * cols)
		var x: float = (float(col) - float(row_count - 1) * 0.5) * spacing_x + 1.5
		var z: float = float(row) * spacing_z - 1.2

		var holder := Node3D.new()
		holder.position = Vector3(x, 0.0, z)
		add_child(holder)

		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		holder.add_child(inst)
		_fix_vertex_color_materials(inst)
		var top_y: float = _ground_snap(inst)

		var ap := AnimationPlayer.new()
		inst.add_child(ap)
		ap.root_node = ap.get_path_to(inst)

		var lbl3d := Label3D.new()
		lbl3d.position = Vector3(0.0, top_y + 0.25, 0.0)
		lbl3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl3d.font_size = 26
		lbl3d.modulate = UiPalette.TEXT_TITLE
		holder.add_child(lbl3d)

		var entry: Dictionary = {
			"name": str(spec["label"]),
			"root": holder,
			"ap": ap,
			"clips": PackedStringArray(),
			"cur_clip_idx": 0,
			"label_3d": lbl3d,
			"pos": holder.position,
			"inst": inst,
			"snap_y": inst.position.y,
			"lib_name": str(spec["lib"]),
		}
		_entries.append(entry)
		_load_library_for_entry(entry, str(spec["lib"]), i)


## Apoya el punto más bajo de la malla (pose de reposo) en y=0 y devuelve la altura del punto más alto.
func _lowest_bone_y(inst: Node3D) -> float:
	return SkinnedBounds.lowest_y(inst)


## Apoya en y=0 la malla ya deformada (la pose del esqueleto la desplaza respecto al AABB de reposo).
func _ground_pose(entry: Dictionary) -> void:
	var inst := entry["inst"] as Node3D
	var ap := entry["ap"] as AnimationPlayer
	if inst == null or ap.current_animation == "":
		return
	var snap_y: float = float(entry["snap_y"])
	inst.position.y = snap_y
	ap.advance(0.0)
	var posed: float = _lowest_bone_y(inst)
	inst.position.y = snap_y - posed


func _ground_snap(inst: Node3D) -> float:
	var min_y: float = INF
	var max_y: float = -INF
	var inv: Transform3D = inst.global_transform.affine_inverse()
	for m: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = (inv * mi.global_transform) * mi.mesh.get_aabb()
		min_y = minf(min_y, box.position.y)
		max_y = maxf(max_y, box.end.y)
	if min_y == INF:
		return 2.0
	inst.position.y = -min_y
	return max_y - min_y


func _fix_vertex_color_materials(node: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		meshes.append(m as MeshInstance3D)
	MutantSurfaceSetup.apply(meshes)


func _load_library_for_entry(entry: Dictionary, lib_name: String, default_offset: int = 0) -> void:
	var ap := entry["ap"] as AnimationPlayer
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	var lib: AnimationLibrary = ClipMotionDriver.load_library(lib_name)
	var clip_names: PackedStringArray = []
	if lib != null:
		ap.add_animation_library("", lib)
		clip_names = ap.get_animation_list()
	entry["lib_name"] = lib_name
	entry["clips"] = clip_names
	var start_idx: int = 0
	for ci: int in clip_names.size():
		if clip_names[ci].contains("idle"):
			start_idx = ci
			break
	_play_entry_clip(entry, start_idx)
	_ground_pose(entry)


func _select_model(idx: int, focus_cam: bool) -> void:
	if idx < 0 or idx >= _entries.size():
		return
	_selected_idx = idx
	if _model_list != null:
		_model_list.select(idx)
	var entry: Dictionary = _entries[idx]
	if _lib_option != null:
		var lib_idx: int = LIB_NAMES.find(str(entry["lib_name"]))
		if lib_idx >= 0:
			_lib_option.select(lib_idx)
	_refresh_clip_list(entry)
	_apply_solo_visibility()
	if focus_cam:
		_focus_selected()


func _refresh_clip_list(entry: Dictionary) -> void:
	if _clip_list == null:
		return
	_clip_list.clear()
	var clips: PackedStringArray = entry["clips"]
	for c: String in clips:
		_clip_list.add_item(c)
	var cur_idx: int = int(entry["cur_clip_idx"])
	if cur_idx >= 0 and cur_idx < clips.size():
		_clip_list.select(cur_idx)
		_clip_list.ensure_current_is_visible()


func _on_library_selected(lib_idx: int) -> void:
	if _selected_idx < 0 or _selected_idx >= _entries.size():
		return
	if lib_idx < 0 or lib_idx >= LIB_NAMES.size():
		return
	var entry: Dictionary = _entries[_selected_idx]
	_load_library_for_entry(entry, LIB_NAMES[lib_idx], 0)
	_refresh_clip_list(entry)


func _step_selected_clip(delta_idx: int) -> void:
	if _selected_idx < 0 or _selected_idx >= _entries.size():
		return
	var entry: Dictionary = _entries[_selected_idx]
	var clips: PackedStringArray = entry["clips"]
	if clips.is_empty():
		return
	var next_idx: int = posmod(int(entry["cur_clip_idx"]) + delta_idx, clips.size())
	_play_entry_clip(entry, next_idx)
	if _clip_list != null:
		_clip_list.select(next_idx)
		_clip_list.ensure_current_is_visible()


func _randomize_all_clips() -> void:
	for entry: Dictionary in _entries:
		var clips: PackedStringArray = entry["clips"]
		if not clips.is_empty():
			_play_entry_clip(entry, randi() % clips.size())
	if _selected_idx >= 0 and _selected_idx < _entries.size():
		_refresh_clip_list(_entries[_selected_idx])


func _play_entry_clip(entry: Dictionary, idx: int) -> void:
	var clips: PackedStringArray = entry["clips"]
	var lbl3d := entry["label_3d"] as Label3D
	if clips.is_empty():
		lbl3d.text = "%s\n[sin anim]" % str(entry["name"])
		return
	var clamped: int = clampi(idx, 0, clips.size() - 1)
	entry["cur_clip_idx"] = clamped
	var clip: String = clips[clamped]
	var ap := entry["ap"] as AnimationPlayer
	ap.speed_scale = _anim_speed
	ap.play(clip)
	if _paused:
		ap.pause()
	lbl3d.text = "%s\n[%s]" % [str(entry["name"]), clip]


func _toggle_solo_mode() -> void:
	_solo_mode = not _solo_mode
	if _solo_btn != null:
		_solo_btn.text = "SOLO: ON" if _solo_mode else "SOLO: OFF"
	_apply_solo_visibility()
	if _solo_mode:
		_focus_selected()


func _apply_solo_visibility() -> void:
	for i: int in _entries.size():
		var root := _entries[i]["root"] as Node3D
		if root != null:
			root.visible = (not _solo_mode) or (i == _selected_idx)


func _toggle_pause() -> void:
	_paused = not _paused
	if _pause_btn != null:
		_pause_btn.text = "REANUDAR" if _paused else "PAUSA"
	for entry: Dictionary in _entries:
		var ap := entry["ap"] as AnimationPlayer
		if _paused:
			ap.pause()
		else:
			ap.play()


func _cycle_speed() -> void:
	if is_equal_approx(_anim_speed, 1.0):
		_anim_speed = 0.5
	elif is_equal_approx(_anim_speed, 0.5):
		_anim_speed = 0.25
	else:
		_anim_speed = 1.0
	if _speed_btn != null:
		_speed_btn.text = "%.2gx" % _anim_speed
	for entry: Dictionary in _entries:
		var ap := entry["ap"] as AnimationPlayer
		ap.speed_scale = _anim_speed


func _focus_selected() -> void:
	if _selected_idx < 0 or _selected_idx >= _entries.size():
		return
	var pos: Vector3 = _entries[_selected_idx]["pos"] as Vector3
	_target_orbit_pos = pos + Vector3(0.0, 0.95, 0.0)
	_target_orbit_dist = 3.0


func _focus_all() -> void:
	_solo_mode = false
	if _solo_btn != null:
		_solo_btn.text = "SOLO: OFF"
	_apply_solo_visibility()
	_target_orbit_pos = Vector3(1.5, 1.0, 0.0)
	_target_orbit_dist = 11.5


func _update_camera() -> void:
	if _cam == null:
		return
	var offset := Vector3(
		sin(_orbit_yaw) * cos(_orbit_pitch),
		-sin(_orbit_pitch),
		cos(_orbit_yaw) * cos(_orbit_pitch)
	) * _orbit_dist
	_cam.look_at_from_position(_orbit_target + offset, _orbit_target, Vector3.UP)
