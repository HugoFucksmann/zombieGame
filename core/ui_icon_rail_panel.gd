class_name UiIconRailPanel
extends PanelContainer

## Rail lateral vertical icónico reutilizable con atajos `[Q/E]`, badges y botón inferior opcional.

signal tab_selected(index: int)
signal bottom_action_pressed()

var _buttons: Array[IconRailButton] = []


func _init(
	tab_specs: Array[Dictionary],
	panel_width: float = 66.0,
	btn_size: float = 48.0,
	center_vertically: bool = false,
	bottom_icon_id: StringName = &"",
	bottom_tooltip: String = ""
) -> void:
	custom_minimum_size = Vector2(panel_width, 0.0)
	add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_flat_style(UiPalette.RAIL_BG, UiPalette.BORDER_SUB, 6, 0, 1)
	)

	var rail_v := VBoxContainer.new()
	rail_v.add_theme_constant_override("separation", 8)
	if center_vertically:
		rail_v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(rail_v)

	if not center_vertically:
		var top_pad := Control.new()
		top_pad.custom_minimum_size = Vector2(0.0, 14.0)
		top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail_v.add_child(top_pad)

	var q_badge := UiChrome.make_keycap_badge("Q", 10)
	q_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rail_v.add_child(q_badge)

	for t_idx: int in tab_specs.size():
		var spec: Dictionary = tab_specs[t_idx]
		var target_idx: int = t_idx
		var rbtn := IconRailButton.new(
			spec.get("icon", &"") as StringName,
			str(spec.get("tooltip", "")),
			btn_size
		)
		rbtn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rbtn.pressed.connect(func() -> void: tab_selected.emit(target_idx))
		rail_v.add_child(rbtn)
		_buttons.append(rbtn)

	var e_badge := UiChrome.make_keycap_badge("E", 10)
	e_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rail_v.add_child(e_badge)

	if bottom_icon_id != &"":
		var rail_sp := Control.new()
		rail_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rail_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail_v.add_child(rail_sp)

		var bot_btn := IconRailButton.new(bottom_icon_id, bottom_tooltip, maxf(44.0, btn_size - 2.0))
		bot_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bot_btn.pressed.connect(func() -> void: bottom_action_pressed.emit())
		rail_v.add_child(bot_btn)

		var bot_pad := Control.new()
		bot_pad.custom_minimum_size = Vector2(0.0, 10.0)
		bot_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail_v.add_child(bot_pad)


func set_active_index(index: int) -> void:
	for i: int in _buttons.size():
		_buttons[i].set_active_rail(i == index)


func set_badge(index: int, text_val: String) -> void:
	if index >= 0 and index < _buttons.size():
		_buttons[index].set_badge(text_val)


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


class IconRailButton extends Button:
	var is_active_rail: bool = false
	var badge_text: String = ""
	var _icon_rect: TextureRect

	func _init(p_icon_id: StringName, p_tooltip: String = "", p_size: float = 52.0) -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		tooltip_text = p_tooltip
		custom_minimum_size = Vector2(p_size, p_size)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var empty_sb := StyleBoxEmpty.new()
		add_theme_stylebox_override("normal", empty_sb)
		add_theme_stylebox_override("hover", empty_sb)
		add_theme_stylebox_override("pressed", empty_sb)
		add_theme_stylebox_override("focus", empty_sb)

		_icon_rect = TextureRect.new()
		_icon_rect.texture = UiIcons.get_icon(p_icon_id, 48)
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var inset: float = maxf(10.0, roundf(p_size * 0.24))
		_icon_rect.offset_left = inset
		_icon_rect.offset_top = inset
		_icon_rect.offset_right = -inset
		_icon_rect.offset_bottom = -inset
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon_rect.modulate = UiPalette.ICON_IDLE
		add_child(_icon_rect)

	func set_active_rail(active: bool) -> void:
		is_active_rail = active
		if _icon_rect != null:
			_icon_rect.modulate = UiPalette.ICON_ACTIVE if active else UiPalette.ICON_IDLE
		queue_redraw()

	func set_badge(text_val: String) -> void:
		badge_text = text_val.strip_edges()
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if is_active_rail:
			draw_rect(rect, Color(0.76, 0.84, 0.94, 0.12), true)
			draw_rect(Rect2(Vector2(0.0, 5.0), Vector2(3.0, size.y - 10.0)), UiPalette.RAIL_ACTIVE_BAR, true)
			draw_rect(rect, Color(0.68, 0.76, 0.86, 0.28), false, 1.0)
		elif is_hovered():
			draw_rect(rect, Color(1.0, 1.0, 1.0, 0.055), true)
			draw_rect(Rect2(Vector2(0.0, 10.0), Vector2(2.0, size.y - 20.0)), Color(0.82, 0.86, 0.92, 0.45), true)

		if not badge_text.is_empty():
			var r: float = 7.5 if badge_text.length() <= 1 else 9.0
			var center := Vector2(size.x - r - 4.0, r + 4.0)
			draw_circle(center, r, UiPalette.RAIL_ALERT_BG)
			draw_arc(center, r, 0.0, TAU, 16, Color(0.98, 0.85, 0.85, 0.72), 1.0, true)
			draw_string(
				ThemeDB.fallback_font,
				Vector2(center.x - r, center.y + 3.5),
				badge_text,
				HORIZONTAL_ALIGNMENT_CENTER,
				r * 2.0,
				9,
				UiPalette.TEXT_TITLE
			)
