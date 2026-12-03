class_name UiChrome
extends RefCounted

## Componentes y utilidades vectoriales nativas para elevar el acabado táctico de la UI:
## cabeceras editoriales con línea, keycaps de atajo, pestañas iluminadas, barras graduadas y ranuras con profundidad.


static func make_section_header(title_text: String, right_text: String = "", font_size: int = 12) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.text = title_text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.modulate = UiPalette.TEXT_SECTION
	row.add_child(lbl)

	var line := ColorRect.new()
	line.color = UiPalette.SECTION_LINE
	line.custom_minimum_size = Vector2(18.0, 1.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)

	if not right_text.is_empty():
		var r_lbl := Label.new()
		r_lbl.text = right_text
		r_lbl.add_theme_font_size_override("font_size", maxi(10, font_size - 1))
		r_lbl.modulate = UiPalette.TEXT_MUTED
		row.add_child(r_lbl)

	return row


static func make_keycap_badge(key_text: String, font_size: int = 10) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sb := StyleBoxFlat.new()
	sb.bg_color = UiPalette.KEYCAP_BG
	sb.border_color = UiPalette.KEYCAP_BORDER
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_right = 6.0
	sb.content_margin_bottom = 2.0
	pc.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = key_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.modulate = UiPalette.TEXT_TITLE
	pc.add_child(lbl)
	return pc


static func make_keycap_hint(key_text: String, action_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(make_keycap_badge(key_text, 10))

	var lbl := Label.new()
	lbl.text = action_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = UiPalette.TEXT_SECONDARY
	row.add_child(lbl)
	return row


static func make_footer_bar(hints: Array[Dictionary]) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Dictionary in hints:
		bar.add_child(make_keycap_hint(str(item.get("key", "")), str(item.get("label", ""))))
	return bar



static func make_divider_rule(alpha: float = 0.35, base_color: Color = UiPalette.SECTION_LINE) -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Color(base_color.r, base_color.g, base_color.b, alpha)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


static func make_close_button(
	tooltip_txt: String = "Cerrar [ESC]",
	size_px: Vector2 = Vector2(30.0, 30.0)
) -> Button:
	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.tooltip_text = tooltip_txt
	close_btn.custom_minimum_size = size_px
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	DarkThemeFactory.style_tactical_button(close_btn, false)
	return close_btn


static func make_icon_key_chip(
	icon_id: StringName,
	key_text: String,
	tooltip_txt: String = "",
	icon_size: float = 14.0
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE if tooltip_txt.is_empty() else Control.MOUSE_FILTER_PASS
	row.tooltip_text = tooltip_txt

	var ico := TextureRect.new()
	ico.texture = UiIcons.get_icon(icon_id, 28)
	ico.custom_minimum_size = Vector2(icon_size, icon_size)
	ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ico.modulate = UiPalette.ICON_IDLE
	row.add_child(ico)

	var badge: PanelContainer = null
	if not key_text.is_empty():
		badge = make_keycap_badge(key_text, 9)
		row.add_child(badge)

	return {"row": row, "icon": ico, "badge": badge}


static func draw_tactical_slot(
	canvas: Control,
	rect: Rect2,
	bg: Color,
	border: Color,
	border_w: float = 1.0,
	active: bool = false,
	key_badge: String = ""
) -> void:
	# Fondo translúcido con gradiente vertical sutil de profundidad
	canvas.draw_rect(rect, bg, true)
	var top_shade_h: float = minf(16.0, rect.size.y * 0.42)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, top_shade_h)), Color(0.0, 0.0, 0.0, 0.22), true)
	canvas.draw_line(
		Vector2(rect.position.x + 1.0, rect.end.y - 1.0),
		Vector2(rect.end.x - 1.0, rect.end.y - 1.0),
		UiPalette.BORDER_BEVEL_LIGHT,
		1.0
	)
	if active:
		canvas.draw_rect(
			Rect2(rect.position + Vector2(1.0, 1.0), Vector2(rect.size.x - 2.0, minf(14.0, rect.size.y * 0.32))),
			Color(0.88, 0.92, 0.98, 0.08),
			true
		)

	canvas.draw_rect(rect, border, false, border_w)

	if active:
		var t_len: float = minf(5.5, minf(rect.size.x, rect.size.y) * 0.20)
		var tc: Color = UiPalette.TEXT_TITLE
		var tl: Vector2 = rect.position
		var tr := Vector2(rect.end.x, rect.position.y)
		var bl := Vector2(rect.position.x, rect.end.y)
		var br: Vector2 = rect.end
		canvas.draw_line(tl, tl + Vector2(t_len, 0.0), tc, 1.5)
		canvas.draw_line(tl, tl + Vector2(0.0, t_len), tc, 1.5)
		canvas.draw_line(tr, tr + Vector2(-t_len, 0.0), tc, 1.5)
		canvas.draw_line(tr, tr + Vector2(0.0, t_len), tc, 1.5)
		canvas.draw_line(bl, bl + Vector2(t_len, 0.0), tc, 1.5)
		canvas.draw_line(bl, bl + Vector2(0.0, -t_len), tc, 1.5)
		canvas.draw_line(br, br + Vector2(-t_len, 0.0), tc, 1.5)
		canvas.draw_line(br, br + Vector2(0.0, -t_len), tc, 1.5)

	if not key_badge.is_empty():
		var kw: float = maxf(16.0, float(key_badge.length()) * 7.0 + 8.0)
		var kh: float = 15.0
		var krect := Rect2(rect.end - Vector2(kw + 3.0, kh + 3.0), Vector2(kw, kh))
		canvas.draw_rect(krect, Color(0.055, 0.062, 0.072, 0.94), true)
		canvas.draw_rect(krect, Color(0.54, 0.58, 0.65, 0.85), false, 1.0)
		canvas.draw_string(
			ThemeDB.fallback_font,
			krect.position + Vector2(1.0, kh - 3.5),
			key_badge,
			HORIZONTAL_ALIGNMENT_CENTER,
			kw - 2.0,
			9,
			UiPalette.TEXT_TITLE
		)



class SegmentedStatBar extends Control:
	var min_value: float = 0.0
	var max_value: float = 100.0
	var value: float = 50.0
	var fill_color: Color = UiPalette.STATUS_OK
	var bg_color: Color = UiPalette.PANEL_RECESSED_BG
	var segments: int = 5

	func _init(p_min: float = 0.0, p_max: float = 100.0, p_val: float = 50.0, p_fill: Color = UiPalette.STATUS_OK, p_segments: int = 5) -> void:
		min_value = p_min
		max_value = p_max
		value = p_val
		fill_color = p_fill
		segments = maxi(1, p_segments)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(60.0, 10.0)

	func set_values(p_min: float, p_max: float, p_val: float, p_fill: Color, p_segments: int = -1) -> void:
		min_value = p_min
		max_value = p_max
		value = p_val
		fill_color = p_fill
		if p_segments > 0:
			segments = p_segments
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, bg_color, true)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(3.0, rect.size.y * 0.3))), UiPalette.SLOT_INNER_SHADOW, true)
		draw_rect(rect, UiPalette.BORDER_SUB, false, 1.0)

		var span: float = maxf(0.0001, max_value - min_value)
		var ratio: float = clampf((value - min_value) / span, 0.0, 1.0)
		var inner_w: float = maxf(0.0, (size.x - 2.0) * ratio)
		if inner_w > 0.5:
			var fill_rect := Rect2(Vector2(1.0, 1.0), Vector2(inner_w, maxf(1.0, size.y - 2.0)))
			draw_rect(fill_rect, fill_color, true)
			draw_line(
				Vector2(1.0, 1.5),
				Vector2(1.0 + inner_w, 1.5),
				Color(1.0, 1.0, 1.0, 0.24),
				1.0
			)

		if segments > 1 and size.x >= 28.0:
			for i: int in range(1, segments):
				var tx: float = (size.x * float(i)) / float(segments)
				draw_line(Vector2(tx, 1.0), Vector2(tx, size.y - 1.0), UiPalette.BAR_TICK, 1.0)


class CornerReticleFrame extends Control:
	var bracket_len: float = 10.0
	var bracket_color: Color = UiPalette.BRACKET_ACCENT
	var line_width: float = 1.4

	func _init(p_len: float = 10.0, p_color: Color = UiPalette.BRACKET_ACCENT) -> void:
		bracket_len = p_len
		bracket_color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var l: float = minf(bracket_len, minf(size.x, size.y) * 0.22)
		var c: Color = bracket_color
		var w: float = line_width
		# Superior izquierdo
		draw_line(Vector2(0.0, 0.0), Vector2(l, 0.0), c, w)
		draw_line(Vector2(0.0, 0.0), Vector2(0.0, l), c, w)
		# Superior derecho
		draw_line(Vector2(size.x, 0.0), Vector2(size.x - l, 0.0), c, w)
		draw_line(Vector2(size.x, 0.0), Vector2(size.x, l), c, w)
		# Inferior izquierdo
		draw_line(Vector2(0.0, size.y), Vector2(l, size.y), c, w)
		draw_line(Vector2(0.0, size.y), Vector2(0.0, size.y - l), c, w)
		# Inferior derecho
		draw_line(Vector2(size.x, size.y), Vector2(size.x - l, size.y), c, w)
		draw_line(Vector2(size.x, size.y), Vector2(size.x, size.y - l), c, w)


static func make_smoky_panel_layer(
	base_col: Color = UiPalette.SMOKY_PANEL_DARK,
	fade_start: float = 0.56,
	fade_end: float = 0.98,
	smoke_strength: float = 0.14
) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = UiShaders.make_smoky_panel_material(
		base_col,
		fade_start,
		fade_end,
		smoke_strength,
		UiPalette.SMOKY_PANEL_TINT
	)
	return rect


static func make_horror_atmosphere_layer(
	vignette_strength: float = 0.62,
	crimson_tint: float = 0.0
) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = UiShaders.make_horror_atmosphere_material(
		vignette_strength,
		UiPalette.HORROR_FOG_COLD,
		0.024,
		crimson_tint
	)
	return rect


static func make_icon_button(
	icon_id: StringName,
	tooltip_txt: String,
	size_px: Vector2 = Vector2(36.0, 36.0),
	is_accent: bool = false
) -> Button:
	var btn := Button.new()
	btn.icon = UiIcons.get_icon(icon_id, 32)
	btn.expand_icon = true
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.tooltip_text = tooltip_txt
	btn.custom_minimum_size = size_px
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = DarkThemeFactory.make_button_style(is_accent, state)
		sb.content_margin_left = 6.0
		sb.content_margin_right = 6.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		btn.add_theme_stylebox_override(state, sb)
		if state == "hover":
			btn.add_theme_stylebox_override("focus", sb)
	var txt_col: Color = UiPalette.TEXT_TITLE if is_accent else UiPalette.TEXT_PRIMARY
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
	btn.add_theme_color_override("icon_normal_color", UiPalette.ICON_ACTIVE if is_accent else UiPalette.ICON_IDLE)
	btn.add_theme_color_override("icon_hover_color", UiPalette.ICON_ACTIVE)
	btn.add_theme_color_override("icon_pressed_color", UiPalette.ICON_ACTIVE)
	return btn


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


class HorrorMenuButton extends Button:
	var is_primary_action: bool = false
	var key_hint: String = ""
	var _icon_rect: TextureRect
	var _label: Label
	var _key_badge: PanelContainer

	func _init(
		p_text: String,
		p_icon_id: StringName = &"",
		p_primary: bool = false,
		p_key_hint: String = "",
		p_height: float = 46.0
	) -> void:
		is_primary_action = p_primary
		key_hint = p_key_hint
		flat = true
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(0.0, p_height)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var empty_sb := StyleBoxEmpty.new()
		add_theme_stylebox_override("normal", empty_sb)
		add_theme_stylebox_override("hover", empty_sb)
		add_theme_stylebox_override("pressed", empty_sb)
		add_theme_stylebox_override("disabled", empty_sb)
		add_theme_stylebox_override("focus", empty_sb)

		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 14.0
		row.offset_right = -12.0
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)

		if p_icon_id != &"":
			_icon_rect = TextureRect.new()
			_icon_rect.texture = UiIcons.get_icon(p_icon_id, 40)
			_icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
			_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(_icon_rect)

		_label = Label.new()
		_label.text = p_text
		_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_label.add_theme_font_size_override("font_size", 15 if p_primary else 14)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(_label)

		if not key_hint.is_empty():
			_key_badge = UiChrome.make_keycap_badge(key_hint, 10)
			row.add_child(_key_badge)

		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		_sync_colors()

	func set_label_text(p_text: String) -> void:
		if _label != null:
			_label.text = p_text

	func set_primary(p_primary: bool) -> void:
		is_primary_action = p_primary
		if _label != null:
			_label.add_theme_font_size_override("font_size", 15 if p_primary else 14)
		_sync_colors()
		queue_redraw()

	func _sync_colors() -> void:
		var col: Color = UiPalette.TEXT_TITLE if is_primary_action else UiPalette.TEXT_PRIMARY
		if disabled:
			col = UiPalette.TEXT_DISABLED
		if _label != null and _label.modulate != col:
			_label.modulate = col
		if _icon_rect != null:
			var icon_col: Color = col if not disabled else UiPalette.TEXT_DISABLED
			if _icon_rect.modulate != icon_col:
				_icon_rect.modulate = icon_col

	func _draw() -> void:
		_sync_colors()
		var hot: bool = (not disabled) and (is_hovered() or has_focus())
		var bar_col: Color = UiPalette.HORROR_EMBER if is_primary_action else UiPalette.RAIL_ACTIVE_BAR
		if disabled:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.06, 0.35), true)
			return

		var bg_left: Color = Color(0.14, 0.18, 0.22, 0.62) if hot else (Color(0.09, 0.12, 0.15, 0.42) if is_primary_action else Color(0.04, 0.05, 0.06, 0.24))
		var bg_right: Color = Color(bg_left.r, bg_left.g, bg_left.b, 0.04)
		var poly := PackedVector2Array([
			Vector2.ZERO,
			Vector2(size.x, 0.0),
			size,
			Vector2(0.0, size.y),
		])
		var cols := PackedColorArray([bg_left, bg_right, bg_right, bg_left])
		draw_polygon(poly, cols)

		if hot:
			draw_rect(Rect2(Vector2(0.0, 2.0), Vector2(3.0, size.y - 4.0)), bar_col, true)
			draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x * 0.72, size.y - 1.0), Color(bar_col.r, bar_col.g, bar_col.b, 0.35), 1.0)
		elif is_primary_action:
			draw_rect(Rect2(Vector2(0.0, 6.0), Vector2(2.0, size.y - 12.0)), Color(bar_col.r, bar_col.g, bar_col.b, 0.72), true)


class IconRailPanel extends PanelContainer:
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


