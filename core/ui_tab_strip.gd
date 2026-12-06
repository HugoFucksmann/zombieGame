class_name UiTabStrip
extends VBoxContainer

## Barra horizontal de pestañas PC con atajos `[Q/E]`, línea inferior limpia y acento carmesí activo.

signal tab_selected(index: int)

var _buttons: Array[TabStripButton] = []
var _active_index: int = 0


func _init(tab_titles: Array[String], show_qe_hints: bool = true) -> void:
	add_theme_constant_override("separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	if show_qe_hints:
		var q_badge := UiChrome.make_keycap_badge("Q", 10)
		q_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(q_badge)

		var q_gap := Control.new()
		q_gap.custom_minimum_size = Vector2(4.0, 1.0)
		q_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(q_gap)

	for i: int in tab_titles.size():
		var idx: int = i
		var btn := TabStripButton.new(tab_titles[i])
		btn.pressed.connect(func() -> void: tab_selected.emit(idx))
		row.add_child(btn)
		_buttons.append(btn)

	if show_qe_hints:
		var e_gap := Control.new()
		e_gap.custom_minimum_size = Vector2(4.0, 1.0)
		e_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(e_gap)

		var e_badge := UiChrome.make_keycap_badge("E", 10)
		e_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(e_badge)

	add_child(UiChrome.make_divider_rule(0.14, Color.WHITE))
	set_active_index(0)


func set_active_index(index: int) -> void:
	_active_index = clampi(index, 0, maxi(0, _buttons.size() - 1))
	for i: int in _buttons.size():
		_buttons[i].set_tab_active(i == _active_index)


func set_badge(index: int, badge_text: String) -> void:
	if index >= 0 and index < _buttons.size():
		_buttons[index].set_badge(badge_text)


func resolve_qe_step(event: InputEvent, current_index: int, viewport: Viewport = null) -> int:
	if _buttons.is_empty() or not (event is InputEventKey):
		return -1
	var ek := event as InputEventKey
	if not ek.pressed or ek.echo:
		return -1
	if viewport != null and viewport.gui_get_focus_owner() is LineEdit:
		return -1
	if ek.keycode == KEY_Q:
		return posmod(current_index - 1, _buttons.size())
	if ek.keycode == KEY_E:
		return posmod(current_index + 1, _buttons.size())
	return -1


class TabStripButton extends Button:
	var is_tab_active: bool = false
	var _badge: String = ""

	func _init(p_title: String) -> void:
		text = p_title.to_upper()
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0.0, 34.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UiFonts.apply_header(self, 13)

		var empty_sb := StyleBoxEmpty.new()
		empty_sb.content_margin_left = 16.0
		empty_sb.content_margin_right = 16.0
		empty_sb.content_margin_top = 6.0
		empty_sb.content_margin_bottom = 6.0
		add_theme_stylebox_override("normal", empty_sb)
		add_theme_stylebox_override("hover", empty_sb)
		add_theme_stylebox_override("pressed", empty_sb)
		add_theme_stylebox_override("focus", empty_sb)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		_sync_colors()

	func set_tab_active(active: bool) -> void:
		is_tab_active = active
		_sync_colors()
		queue_redraw()

	func set_badge(badge_text: String) -> void:
		_badge = badge_text.strip_edges()
		queue_redraw()

	func _sync_colors() -> void:
		add_theme_color_override("font_color", UiPalette.TEXT_TITLE if is_tab_active else UiPalette.TEXT_SECONDARY)
		add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
		add_theme_color_override("font_pressed_color", UiPalette.TEXT_TITLE)

	func _draw() -> void:
		if is_tab_active:
			var top_col := Color(0.11, 0.12, 0.14, 0.25)
			var bot_col := Color(0.18, 0.055, 0.06, 0.58)
			var poly := PackedVector2Array([
				Vector2.ZERO,
				Vector2(size.x, 0.0),
				size,
				Vector2(0.0, size.y),
			])
			draw_polygon(poly, PackedColorArray([top_col, top_col, bot_col, bot_col]))
			draw_rect(Rect2(Vector2(0.0, size.y - 2.0), Vector2(size.x, 2.0)), UiPalette.ACCENT_CRIMSON, true)
		elif is_hovered():
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.045), true)
			draw_rect(Rect2(Vector2(0.0, size.y - 1.0), Vector2(size.x, 1.0)), Color(1.0, 1.0, 1.0, 0.28), true)

		if not _badge.is_empty():
			var dot_c := Vector2(size.x - 6.0, 6.0)
			draw_circle(dot_c, 3.0, UiPalette.ACCENT_CRIMSON)
