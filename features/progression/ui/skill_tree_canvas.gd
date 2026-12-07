class_name SkillTreeCanvas
extends Control

## Lienzo interactivo 360° estilo astrolabio táctico:
## Orquesta `SkillTreeCamera`, `SkillTreeRenderCache` y `SkillTreeRenderer`,
## junto con el inspector flotante superior izquierdo, contador + barra XP inferior central
## y controles discretos abajo a la derecha.

signal node_selected(skill_id: StringName)
signal node_activate_requested(skill_id: StringName)
signal test_xp_requested()

var prog: CharacterProgressionLogic
var selected_skill_id: StringName = &""
var hovered_skill_id: StringName = &""

var _camera := SkillTreeCamera.new()
var _cache := SkillTreeRenderCache.new()
var _last_char_id: StringName = &""
var _known_owned_ranks: Dictionary = {}
var _unlock_fx: Array[Dictionary] = []
var _needs_initial_fit: bool = true

var _overlay: Control
var _inspector: SkillNodeInspector
var _points_num_label: Label
var _points_sub_label: Label
var _xp_bar: UiSegmentedStatBar
var _xp_caption_label: Label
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
	custom_minimum_size = Vector2(420, 320)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	set_process(false)
	_build_overlay_layer()
	_build_floating_inspector()
	_build_bottom_points_hud()
	_build_bottom_right_controls()


func _build_overlay_layer() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_on_overlay_draw)
	add_child(_overlay)


func get_inspector() -> SkillNodeInspector:
	return _inspector


func _build_floating_inspector() -> void:
	_inspector = SkillNodeInspector.new()
	_inspector.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_inspector.offset_left = 26.0
	_inspector.offset_top = 22.0
	_inspector.offset_right = 376.0
	_inspector.offset_bottom = 22.0
	_inspector.grow_vertical = Control.GROW_DIRECTION_END
	add_child(_inspector)


func _build_bottom_points_hud() -> void:
	var hud_panel := PanelContainer.new()
	hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hud_panel.offset_left = -205.0
	hud_panel.offset_top = -84.0
	hud_panel.offset_right = 205.0
	hud_panel.offset_bottom = -14.0
	hud_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.024, 0.027, 0.034, 0.92)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	sb.set_border_width_all(1)
	sb.border_width_top = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 16.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 16.0
	sb.content_margin_bottom = 9.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.70)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0.0, 3.0)
	hud_panel.add_theme_stylebox_override("panel", sb)
	add_child(hud_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(col)

	var top_line := ColorRect.new()
	top_line.color = SkillTreePalette.POINTS_ACCENT_CRIMSON
	top_line.custom_minimum_size = Vector2(0.0, 2.0)
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top_line)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 10)
	info_row.alignment = BoxContainer.ALIGNMENT_CENTER
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(info_row)

	_points_num_label = Label.new()
	_points_num_label.text = "0"
	UiFonts.apply_display(_points_num_label, 22)
	_points_num_label.modulate = SkillTreePalette.POINTS_ACCENT_CRIMSON
	info_row.add_child(_points_num_label)

	_points_sub_label = Label.new()
	_points_sub_label.text = "PUNTOS DISPONIBLES"
	UiFonts.apply_header(_points_sub_label, 11)
	_points_sub_label.modulate = SkillTreePalette.POINTS_SUB_LABEL
	info_row.add_child(_points_sub_label)

	var sep := ColorRect.new()
	sep.color = Color(1.0, 1.0, 1.0, 0.14)
	sep.custom_minimum_size = Vector2(1.0, 14.0)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(sep)

	_xp_caption_label = Label.new()
	_xp_caption_label.text = "NV. 1 · XP 0 / 100"
	UiFonts.apply_numeric(_xp_caption_label, 11)
	_xp_caption_label.modulate = SkillTreePalette.INSPECTOR_META_MUTED
	info_row.add_child(_xp_caption_label)

	_xp_bar = UiSegmentedStatBar.new(0.0, 100.0, 0.0, SkillTreePalette.POINTS_ACCENT_CRIMSON, 10)
	_xp_bar.bg_color = Color(0.052, 0.056, 0.068, 0.92)
	_xp_bar.custom_minimum_size = Vector2(360.0, 6.0)
	col.add_child(_xp_bar)


func _build_bottom_right_controls() -> void:
	var dock_panel := PanelContainer.new()
	dock_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dock_panel.offset_left = -356.0
	dock_panel.offset_top = -74.0
	dock_panel.offset_right = -18.0
	dock_panel.offset_bottom = -14.0
	dock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.024, 0.027, 0.034, 0.90)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 7.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.60)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0.0, 2.0)
	dock_panel.add_theme_stylebox_override("panel", sb)
	add_child(dock_panel)

	var br_col := VBoxContainer.new()
	br_col.alignment = BoxContainer.ALIGNMENT_END
	br_col.add_theme_constant_override("separation", 5)
	br_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_panel.add_child(br_col)

	_controls_bar = HBoxContainer.new()
	_controls_bar.add_theme_constant_override("separation", 5)
	_controls_bar.alignment = BoxContainer.ALIGNMENT_END
	_controls_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br_col.add_child(_controls_bar)

	if OS.is_debug_build():
		var xp_btn := _make_overlay_btn("+50 XP", "Otorgar 50 XP de prueba al personaje activo")
		xp_btn.custom_minimum_size = Vector2(62.0, 26.0)
		xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
		_controls_bar.add_child(xp_btn)

	var btn_zoom_out := _make_overlay_btn("-", "Alejar árbol")
	btn_zoom_out.pressed.connect(func() -> void: _zoom_at(size * 0.5, 1.0 / SkillTreeCamera.ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_out)

	var btn_zoom_in := _make_overlay_btn("+", "Acercar árbol")
	btn_zoom_in.pressed.connect(func() -> void: _zoom_at(size * 0.5, SkillTreeCamera.ZOOM_STEP))
	_controls_bar.add_child(btn_zoom_in)

	var btn_fit := _make_overlay_btn("Ver todo", "Ajustar altura completa del árbol")
	btn_fit.custom_minimum_size = Vector2(72.0, 26.0)
	btn_fit.pressed.connect(fit_tree)
	_controls_bar.add_child(btn_fit)

	var btn_start := _make_overlay_btn("Inicio", "Centrar en tu sector de inicio")
	btn_start.custom_minimum_size = Vector2(64.0, 26.0)
	btn_start.pressed.connect(center_on_start)
	_controls_bar.add_child(btn_start)

	var hint_lbl := Label.new()
	hint_lbl.text = "Arrastrar: mover  ·  Rueda: zoom  ·  Doble clic: adquirir"
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_lbl.add_theme_font_size_override("font_size", 10)
	hint_lbl.modulate = SkillTreePalette.INSPECTOR_META_MUTED
	br_col.add_child(hint_lbl)


func _make_overlay_btn(text_val: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(28.0, 26.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiFonts.apply_header(btn, 11)
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.068, 0.075, 0.088, 0.96)
	norm.border_color = Color(1.0, 1.0, 1.0, 0.16)
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(2)
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.125, 0.136, 0.158, 0.98)
	hov.border_color = UiPalette.ACCENT_CRIMSON
	var pressed_sb := norm.duplicate() as StyleBoxFlat
	pressed_sb.bg_color = Color(0.050, 0.055, 0.064, 0.98)
	pressed_sb.border_color = Color(0.95, 0.96, 0.98, 0.90)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", UiPalette.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
	return btn


func set_data(p_prog: CharacterProgressionLogic, p_selected: StringName) -> void:
	var char_changed: bool = (p_prog != null and p_prog.char_id != _last_char_id)
	var prev_ranks: Dictionary = {}
	if not char_changed and p_prog != null and p_prog.char_id == _last_char_id:
		prev_ranks = _known_owned_ranks.duplicate()
	prog = p_prog
	selected_skill_id = p_selected
	if prog != null:
		_last_char_id = prog.char_id
		if char_changed:
			_unlock_fx.clear()
			set_process(false)
		else:
			_spawn_unlock_fx_if_needed(prev_ranks, prog)
		_known_owned_ranks = prog.skill_ranks.duplicate()
	else:
		_known_owned_ranks.clear()
		_unlock_fx.clear()
		set_process(false)
	_cache.mark_progression_dirty()
	if prog != null:
		_cache.sync_topology(prog.skill_tree)
		_camera.set_world_bounds(_cache.nodes)
	if char_changed or _needs_initial_fit:
		_needs_initial_fit = false
		center_on_start()
	else:
		_camera.clamp_zoom(size)
		_cache.sync(prog, _camera, size)
		_queue_all_redraw()
	_sync_hud_overlays()


func _spawn_unlock_fx_if_needed(prev_ranks: Dictionary, active_prog: CharacterProgressionLogic) -> void:
	if active_prog == null or active_prog.skill_tree == null:
		return
	var tree: SkillTreeData = active_prog.skill_tree
	for sid_var: Variant in active_prog.skill_ranks.keys():
		var sid: StringName = sid_var as StringName
		var new_r: int = int(active_prog.skill_ranks.get(sid, 0))
		var old_r: int = int(prev_ranks.get(sid, 0))
		if new_r <= old_r:
			continue
		var source_ids: Array[StringName] = []
		var awakened_ids: Array[StringName] = []
		for nb_id: StringName in tree.get_neighbors(sid):
			if int(prev_ranks.get(nb_id, 0)) > 0:
				source_ids.append(nb_id)
			elif int(active_prog.skill_ranks.get(nb_id, 0)) <= 0:
				var nb_st: Dictionary = active_prog.get_skill_status(nb_id)
				if bool(nb_st.get("can_buy", false)):
					awakened_ids.append(nb_id)
		_unlock_fx.append({
			"skill_id": sid,
			"elapsed": 0.0,
			"duration": 0.65,
			"source_ids": source_ids,
			"awakened_ids": awakened_ids,
		})
	if not _unlock_fx.is_empty():
		set_process(true)


func _process(delta: float) -> void:
	if _unlock_fx.is_empty():
		set_process(false)
		return
	for i: int in range(_unlock_fx.size() - 1, -1, -1):
		var fx: Dictionary = _unlock_fx[i]
		var next_elapsed: float = float(fx.get("elapsed", 0.0)) + delta
		var dur: float = float(fx.get("duration", 0.65))
		if next_elapsed >= dur:
			_unlock_fx.remove_at(i)
		else:
			fx["elapsed"] = next_elapsed
	_queue_overlay_redraw()
	if _unlock_fx.is_empty():
		set_process(false)


func _sync_hud_overlays() -> void:
	if _inspector != null:
		_inspector.refresh(prog, selected_skill_id)
	if prog == null:
		return
	var pts: int = prog.available_skill_points
	if _points_num_label != null:
		_points_num_label.text = str(pts)
		_points_num_label.modulate = SkillTreePalette.POINTS_ACCENT_CRIMSON if pts > 0 else SkillTreePalette.INSPECTOR_META_MUTED
	if _points_sub_label != null:
		if pts == 1:
			_points_sub_label.text = "PUNTO DISPONIBLE"
		elif pts > 1:
			_points_sub_label.text = "PUNTOS DISPONIBLES"
		else:
			_points_sub_label.text = "SIN PUNTOS"
	if _xp_bar != null:
		_xp_bar.set_values(0.0, float(maxi(1, prog.xp_to_next)), float(prog.xp), SkillTreePalette.POINTS_ACCENT_CRIMSON, 10)
	if _xp_caption_label != null:
		var cap_tag: String = " · MÁX" if prog.level >= prog.get_max_level() else ""
		_xp_caption_label.text = "NV. %d%s · %d/%d XP" % [prog.level, cap_tag, prog.xp, prog.xp_to_next]


func fit_tree() -> void:
	if prog == null:
		return
	_cache.sync_topology(prog.skill_tree)
	_camera.fit_tree(_cache.nodes, size)
	_cache.sync(prog, _camera, size)
	_queue_all_redraw()


func center_on_start() -> void:
	if prog == null:
		return
	_cache.sync_topology(prog.skill_tree)
	var start_id: StringName = prog.get_starting_skill_id()
	var start_node: SkillNodeData = prog.find_skill_node(start_id)
	_camera.center_on_start(start_node, _cache.nodes, size, _cache.layout_config)
	_cache.sync(prog, _camera, size)
	_queue_all_redraw()


func _zoom_at(cursor_screen: Vector2, factor: float) -> void:
	if _camera.zoom_at(cursor_screen, size, factor):
		_cache.sync(prog, _camera, size)
		_queue_all_redraw()


func _queue_all_redraw() -> void:
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func _queue_overlay_redraw() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if prog != null:
			_camera.set_world_bounds(_cache.nodes)
		if _needs_initial_fit and prog != null and size.x > 50.0 and size.y > 50.0:
			_needs_initial_fit = false
			center_on_start()
		else:
			if _camera.clamp_zoom(size):
				_cache.mark_projection_dirty()
			_cache.sync(prog, _camera, size)
			_queue_all_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_camera.reset_pointer_state()
		if hovered_skill_id != &"":
			hovered_skill_id = &""
			mouse_default_cursor_shape = Control.CURSOR_ARROW
			_queue_overlay_redraw()


func _gui_input(event: InputEvent) -> void:
	if prog == null:
		return

	if event is InputEventMouseButton:
		var res: Dictionary = _camera.handle_mouse_button(event as InputEventMouseButton, size)
		if int(res["cursor"]) >= 0:
			mouse_default_cursor_shape = int(res["cursor"]) as Control.CursorShape
		if bool(res["view_changed"]):
			_cache.sync(prog, _camera, size)
			_queue_all_redraw()
		elif bool(res["clicked"]):
			_cache.sync_screen_positions(_camera, size)
			var hit: StringName = _cache.find_node_at(res["pos"] as Vector2, _camera.zoom)
			if hit != &"":
				selected_skill_id = hit
				node_selected.emit(hit)
				_sync_hud_overlays()
				if bool(res["double_clicked"]):
					node_activate_requested.emit(hit)
				_queue_overlay_redraw()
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
			_queue_all_redraw()
		elif bool(res["check_hover"]):
			_cache.sync_screen_positions(_camera, size)
			var hit: StringName = _cache.find_node_at(res["pos"] as Vector2, _camera.zoom)
			if hit != hovered_skill_id:
				hovered_skill_id = hit
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != &"" else Control.CURSOR_ARROW
				_queue_overlay_redraw()
		if bool(res["accepted"]):
			accept_event()


func _draw() -> void:
	if prog == null:
		draw_rect(Rect2(Vector2.ZERO, size), SkillTreePalette.BG_OBSIDIAN, true)
		return
	_cache.sync(prog, _camera, size)
	SkillTreeRenderer.draw_base(self, _camera, _cache, ThemeDB.fallback_font)


func _on_overlay_draw() -> void:
	if prog == null or _overlay == null:
		return
	SkillTreeRenderer.draw_overlay(_overlay, _camera, _cache, selected_skill_id, hovered_skill_id, ThemeDB.fallback_font, _unlock_fx)
