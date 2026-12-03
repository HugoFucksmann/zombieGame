class_name SkillTreeCanvas
extends Control

## Lienzo interactivo con pan/zoom del árbol radial compartido (174 nodos estilo PoE por clusters):
## Orquesta `SkillTreeCamera`, `SkillTreeRenderCache` y `SkillTreeRenderer` con controles nativos.

signal node_selected(skill_id: StringName)

const ZOOM_MIN: float = SkillTreeCamera.ZOOM_MIN
const ZOOM_MAX: float = SkillTreeCamera.ZOOM_MAX
const ZOOM_STEP: float = SkillTreeCamera.ZOOM_STEP
const DRAG_THRESHOLD: float = SkillTreeCamera.DRAG_THRESHOLD

var prog: CharacterProgressionLogic
var selected_skill_id: StringName = &""
var hovered_skill_id: StringName = &""

var _camera := SkillTreeCamera.new()
var _cache := SkillTreeRenderCache.new()
var _last_char_id: StringName = &""
var _needs_initial_fit: bool = true
var _textures: Dictionary = {}
var _controls_bar: HBoxContainer

var zoom: float:
	get: return _camera.zoom
	set(value):
		_camera.zoom = value
		_cache.mark_projection_dirty()

var pan_offset: Vector2:
	get: return _camera.pan_offset
	set(value):
		_camera.pan_offset = value
		_cache.mark_projection_dirty()


func _init() -> void:
	custom_minimum_size = Vector2(380, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_textures = {
		"bg": DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SKILL_TREE_BG),
		"normal": DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NORMAL),
		"notable": DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_NOTABLE),
		"keystone": DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_KEYSTONE),
	}
	_build_overlay_controls()


func _build_overlay_controls() -> void:
	_controls_bar = HBoxContainer.new()
	_controls_bar.add_theme_constant_override("separation", 4)
	_controls_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_controls_bar.offset_left = -224.0
	_controls_bar.offset_top = 8.0
	_controls_bar.offset_right = -8.0
	_controls_bar.offset_bottom = 34.0
	_controls_bar.alignment = BoxContainer.ALIGNMENT_END
	_controls_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_bar)

	var btn_zoom_out := _make_overlay_btn("-", "Alejar árbol")
	btn_zoom_out.pressed.connect(func() -> void: _zoom_at(size * 0.5, 1.0 / ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_out)

	var btn_zoom_in := _make_overlay_btn("+", "Acercar árbol")
	btn_zoom_in.pressed.connect(func() -> void: _zoom_at(size * 0.5, ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_in)

	var btn_fit := _make_overlay_btn("Todo", "Ver el árbol completo")
	btn_fit.custom_minimum_size = Vector2(52, 24)
	btn_fit.pressed.connect(fit_tree)
	_controls_bar.add_child(btn_fit)

	var btn_start := _make_overlay_btn("Inicio", "Centrar en el inicio de tu clase")
	btn_start.custom_minimum_size = Vector2(58, 24)
	btn_start.pressed.connect(center_on_start)
	_controls_bar.add_child(btn_start)


func _make_overlay_btn(text_val: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(28, 24)
	btn.add_theme_font_size_override("font_size", 11)
	DarkThemeFactory.style_tactical_button(btn, false)
	return btn


func set_data(p_prog: CharacterProgressionLogic, p_selected: StringName) -> void:
	var char_changed: bool = (p_prog != null and p_prog.char_id != _last_char_id)
	prog = p_prog
	selected_skill_id = p_selected
	if prog != null:
		_last_char_id = prog.char_id
	_cache.mark_progression_dirty()
	if char_changed or _needs_initial_fit:
		_needs_initial_fit = false
		center_on_start()
	else:
		_cache.sync(prog, _camera, size)
		queue_redraw()


func fit_tree() -> void:
	if prog == null:
		return
	_cache.sync_topology(prog.skill_tree)
	_camera.fit_tree(_cache.nodes, size)
	_cache.sync(prog, _camera, size)
	queue_redraw()


func center_on_start() -> void:
	if prog == null:
		return
	_cache.sync_topology(prog.skill_tree)
	var start_id: StringName = prog.get_starting_skill_id()
	var start_node: SkillNodeData = prog.find_skill_node(start_id)
	_camera.center_on_start(start_node, _cache.nodes, size, _cache.layout_config)
	_cache.sync(prog, _camera, size)
	queue_redraw()


func _zoom_at(cursor_screen: Vector2, factor: float) -> void:
	if _camera.zoom_at(cursor_screen, size, factor):
		_cache.sync(prog, _camera, size)
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if _needs_initial_fit and prog != null and size.x > 50.0 and size.y > 50.0:
			_needs_initial_fit = false
			center_on_start()
		else:
			_cache.sync(prog, _camera, size)
			queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_camera.reset_pointer_state()
		if hovered_skill_id != &"":
			hovered_skill_id = &""
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if prog == null:
		return

	if event is InputEventMouseButton:
		var res: Dictionary = _camera.handle_mouse_button(event as InputEventMouseButton, size)
		if int(res["cursor"]) >= 0:
			mouse_default_cursor_shape = int(res["cursor"]) as Control.CursorShape
		if bool(res["view_changed"]):
			_cache.sync(prog, _camera, size)
			queue_redraw()
		elif bool(res["clicked"]):
			_cache.sync_screen_positions(_camera, size)
			var hit: StringName = _cache.find_node_at(res["pos"] as Vector2, _camera.zoom)
			if hit != &"":
				selected_skill_id = hit
				node_selected.emit(hit)
				queue_redraw()
		if bool(res["update_hover"]):
			_cache.sync_screen_positions(_camera, size)
			var hover_after: StringName = _cache.find_node_at(res["pos"] as Vector2, _camera.zoom)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover_after != &"" else Control.CURSOR_ARROW
		if bool(res["accepted"]):
			accept_event()

	elif event is InputEventMouseMotion:
		var res: Dictionary = _camera.handle_mouse_motion(event as InputEventMouseMotion)
		if int(res["cursor"]) >= 0:
			mouse_default_cursor_shape = int(res["cursor"]) as Control.CursorShape
		if bool(res["view_changed"]):
			_cache.sync(prog, _camera, size)
			queue_redraw()
		elif bool(res["check_hover"]):
			_cache.sync_screen_positions(_camera, size)
			var hit: StringName = _cache.find_node_at(res["pos"] as Vector2, _camera.zoom)
			if hit != hovered_skill_id:
				hovered_skill_id = hit
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != &"" else Control.CURSOR_ARROW
				queue_redraw()
		if bool(res["accepted"]):
			accept_event()


func _draw() -> void:
	if prog == null:
		return
	_cache.sync(prog, _camera, size)
	SkillTreeRenderer.draw(self, _camera, _cache, selected_skill_id, hovered_skill_id, _textures, ThemeDB.fallback_font)
