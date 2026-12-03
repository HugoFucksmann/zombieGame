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


static func draw_recessed_slot(
	canvas: Control,
	rect: Rect2,
	bg: Color,
	border: Color,
	border_w: float = 1.0,
	active: bool = false,
	stripe_color: Color = Color.TRANSPARENT,
	key_badge: String = ""
) -> void:
	canvas.draw_rect(rect, bg, true)

	# Sombra interior superior (efecto ranura tallada)
	var shadow_h: float = minf(4.0, rect.size.y * 0.16)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, shadow_h)), UiPalette.SLOT_INNER_SHADOW, true)

	# Bisel sutil inferior
	canvas.draw_line(
		Vector2(rect.position.x + 1.0, rect.end.y - 1.0),
		Vector2(rect.end.x - 1.0, rect.end.y - 1.0),
		UiPalette.BORDER_BEVEL_LIGHT,
		1.0
	)

	# Franja lateral de categoría
	if stripe_color.a > 0.01:
		var stripe_h: float = maxf(2.0, rect.size.y - 4.0)
		canvas.draw_rect(
			Rect2(rect.position + Vector2(1.0, 2.0), Vector2(2.0, stripe_h)),
			Color(stripe_color.r, stripe_color.g, stripe_color.b, 0.85),
			true
		)

	canvas.draw_rect(rect, border, false, border_w)

	if active:
		var t_len: float = minf(6.0, minf(rect.size.x, rect.size.y) * 0.24)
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
		var kw: float = maxf(15.0, float(key_badge.length()) * 7.0 + 7.0)
		var kh: float = 14.0
		var krect := Rect2(rect.end - Vector2(kw + 3.0, kh + 3.0), Vector2(kw, kh))
		canvas.draw_rect(krect, UiPalette.KEYCAP_BG, true)
		canvas.draw_rect(krect, UiPalette.KEYCAP_BORDER, false, 1.0)
		canvas.draw_string(
			ThemeDB.fallback_font,
			krect.position + Vector2(1.0, kh - 3.5),
			key_badge,
			HORIZONTAL_ALIGNMENT_CENTER,
			kw - 2.0,
			9,
			UiPalette.TEXT_TITLE
		)


static func draw_tactical_slot(
	canvas: Control,
	rect: Rect2,
	bg: Color,
	border: Color,
	border_w: float = 1.0,
	active: bool = false,
	top_tab_text: String = "",
	top_tab_centered: bool = false,
	key_badge: String = ""
) -> void:
	var body_top: float = rect.position.y
	var has_tab: bool = not top_tab_text.is_empty()
	var tab_h: float = 14.0 if has_tab else 0.0
	var body_rect := Rect2(
		Vector2(rect.position.x, body_top + (tab_h * 0.5 if has_tab else 0.0)),
		Vector2(rect.size.x, maxf(4.0, rect.size.y - (tab_h * 0.5 if has_tab else 0.0)))
	)

	# Fondo translúcido con gradiente vertical sutil de profundidad
	canvas.draw_rect(body_rect, bg, true)
	var top_shade_h: float = minf(16.0, body_rect.size.y * 0.42)
	canvas.draw_rect(Rect2(body_rect.position, Vector2(body_rect.size.x, top_shade_h)), Color(0.0, 0.0, 0.0, 0.22), true)
	canvas.draw_line(
		Vector2(body_rect.position.x + 1.0, body_rect.end.y - 1.0),
		Vector2(body_rect.end.x - 1.0, body_rect.end.y - 1.0),
		UiPalette.BORDER_BEVEL_LIGHT,
		1.0
	)
	if active:
		canvas.draw_rect(
			Rect2(body_rect.position + Vector2(1.0, 1.0), Vector2(body_rect.size.x - 2.0, minf(14.0, body_rect.size.y * 0.32))),
			Color(0.88, 0.92, 0.98, 0.08),
			true
		)

	canvas.draw_rect(body_rect, border, false, border_w)

	if active:
		var t_len: float = minf(5.5, minf(body_rect.size.x, body_rect.size.y) * 0.20)
		var tc: Color = UiPalette.TEXT_TITLE
		var bl := Vector2(body_rect.position.x, body_rect.end.y)
		var br: Vector2 = body_rect.end
		canvas.draw_line(bl, bl + Vector2(t_len, 0.0), tc, 1.5)
		canvas.draw_line(bl, bl + Vector2(0.0, -t_len), tc, 1.5)
		canvas.draw_line(br, br + Vector2(-t_len, 0.0), tc, 1.5)
		canvas.draw_line(br, br + Vector2(0.0, -t_len), tc, 1.5)
		if not has_tab:
			var tl: Vector2 = body_rect.position
			var tr := Vector2(body_rect.end.x, body_rect.position.y)
			canvas.draw_line(tl, tl + Vector2(t_len, 0.0), tc, 1.5)
			canvas.draw_line(tl, tl + Vector2(0.0, t_len), tc, 1.5)
			canvas.draw_line(tr, tr + Vector2(-t_len, 0.0), tc, 1.5)
			canvas.draw_line(tr, tr + Vector2(0.0, t_len), tc, 1.5)

	if has_tab:
		var font: Font = ThemeDB.fallback_font
		var txt_sz: Vector2 = font.get_string_size(top_tab_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		var tab_w: float = clampf(txt_sz.x + 14.0, 42.0, body_rect.size.x - 8.0)
		var tab_x: float = body_rect.position.x + ((body_rect.size.x - tab_w) * 0.5 if top_tab_centered else 6.0)
		var tab_rect := Rect2(Vector2(tab_x, rect.position.y), Vector2(tab_w, tab_h))
		var tab_bg: Color = UiPalette.SLOT_TAB_HEADER_ACTIVE_BG if active else UiPalette.SLOT_TAB_HEADER_BG
		canvas.draw_rect(tab_rect, tab_bg, true)
		canvas.draw_rect(tab_rect, border if active else Color(border.r, border.g, border.b, 0.65), false, 1.0)
		canvas.draw_string(
			font,
			Vector2(tab_rect.position.x + 2.0, tab_rect.position.y + 10.5),
			top_tab_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			tab_rect.size.x - 4.0,
			9,
			UiPalette.TEXT_TITLE
		)

	if not key_badge.is_empty():
		var kw: float = maxf(16.0, float(key_badge.length()) * 7.0 + 8.0)
		var kh: float = 15.0
		var krect := Rect2(body_rect.end - Vector2(kw + 3.0, kh + 3.0), Vector2(kw, kh))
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


class TacticalTabButton extends Button:
	var is_active_tab: bool = false
	var has_left_divider: bool = false

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty_sb := StyleBoxEmpty.new()
		empty_sb.content_margin_left = 16.0
		empty_sb.content_margin_right = 16.0
		empty_sb.content_margin_top = 8.0
		empty_sb.content_margin_bottom = 8.0
		add_theme_stylebox_override("normal", empty_sb)
		add_theme_stylebox_override("hover", empty_sb)
		add_theme_stylebox_override("pressed", empty_sb)
		add_theme_stylebox_override("focus", empty_sb)

	func set_active_tab(active: bool) -> void:
		is_active_tab = active
		add_theme_color_override("font_color", UiPalette.TEXT_TAB_ACTIVE if active else UiPalette.TEXT_TAB_INACTIVE)
		add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
		add_theme_color_override("font_pressed_color", UiPalette.TEXT_TITLE)
		add_theme_color_override("icon_normal_color", UiPalette.TEXT_TAB_ACTIVE if active else UiPalette.TEXT_TAB_INACTIVE)
		add_theme_color_override("icon_hover_color", UiPalette.TEXT_TITLE)
		queue_redraw()

	func _draw() -> void:
		if has_left_divider:
			draw_line(
				Vector2(0.0, 9.0),
				Vector2(0.0, size.y - 9.0),
				UiPalette.TAB_DIVIDER,
				1.0
			)

		if is_active_tab:
			var top_c: Vector2 = Vector2(size.x * 0.5, 0.0)
			# Haz de luz superior suave
			var cone := PackedVector2Array([
				Vector2(size.x * 0.14, 0.0),
				Vector2(size.x * 0.86, 0.0),
				Vector2(size.x * 0.98, size.y),
				Vector2(size.x * 0.02, size.y),
			])
			var cols := PackedColorArray([
				UiPalette.TAB_SPOTLIGHT,
				UiPalette.TAB_SPOTLIGHT,
				Color(UiPalette.TAB_SPOTLIGHT.r, UiPalette.TAB_SPOTLIGHT.g, UiPalette.TAB_SPOTLIGHT.b, 0.0),
				Color(UiPalette.TAB_SPOTLIGHT.r, UiPalette.TAB_SPOTLIGHT.g, UiPalette.TAB_SPOTLIGHT.b, 0.0),
			])
			draw_polygon(cone, cols)
			draw_line(Vector2(6.0, 1.0), Vector2(size.x - 6.0, 1.0), UiPalette.TAB_ACTIVE_TOP, 2.0)
			draw_circle(top_c + Vector2(0.0, 1.5), 14.0, Color(1.0, 1.0, 1.0, 0.06))
		elif is_hovered():
			draw_rect(Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0)), Color(1.0, 1.0, 1.0, 0.03), true)
			draw_line(Vector2(10.0, 1.0), Vector2(size.x - 10.0, 1.0), Color(0.75, 0.80, 0.86, 0.28), 1.0)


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
