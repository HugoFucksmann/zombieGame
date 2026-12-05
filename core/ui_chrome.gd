class_name UiChrome
extends RefCounted

## Utilidades y fábricas vectoriales nativas para elevar el acabado táctico de la UI:
## cabeceras editoriales con línea, keycaps de atajo, capas shader y ranuras con profundidad.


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


static func make_left_footer_bar(hints: Array[Dictionary]) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_theme_constant_override("separation", 20)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Dictionary in hints:
		bar.add_child(make_keycap_hint(str(item.get("key", "")), str(item.get("label", ""))))
	return bar


static func make_menu_header(
	title_text: String,
	subtitle_text: String = "",
	accent_col: Color = UiPalette.ACCENT_CRIMSON,
	title_size: int = 30
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bar := ColorRect.new()
	bar.color = accent_col
	bar.custom_minimum_size = Vector2(3.0, float(title_size + (14 if not subtitle_text.is_empty() else 6)))
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)

	var title := Label.new()
	title.text = title_text.to_upper()
	title.add_theme_font_size_override("font_size", title_size)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	col.add_child(title)

	if not subtitle_text.is_empty():
		var sub := Label.new()
		sub.text = subtitle_text.to_upper()
		sub.add_theme_font_size_override("font_size", 11)
		sub.modulate = UiPalette.TEXT_SECONDARY
		col.add_child(sub)

	return row


static func make_menu_fog_layer(
	fog_intensity: float = 0.85,
	fog_tint: Color = UiPalette.FOG_MIST_TINT,
	vignette_strength: float = 0.68,
	crimson_tint: float = 0.0,
	base_veil_alpha: float = 0.42
) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = UiShaders.make_menu_fog_material(
		fog_intensity,
		fog_tint,
		vignette_strength,
		crimson_tint,
		base_veil_alpha
	)
	return rect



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


static func animate_panel_enter(
	fade_target: Control,
	card_target: Control = null,
	duration: float = 0.16
) -> void:
	if fade_target == null:
		return
	if fade_target.has_meta(&"_ui_enter_tween"):
		var prev_var: Variant = fade_target.get_meta(&"_ui_enter_tween")
		if prev_var is Tween and is_instance_valid(prev_var):
			(prev_var as Tween).kill()
	if not fade_target.is_inside_tree() or DisplayServer.get_name() == "headless":
		fade_target.modulate.a = 1.0
		if card_target != null:
			card_target.scale = Vector2.ONE
		return

	fade_target.modulate.a = 0.0
	var tw: Tween = fade_target.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(fade_target, "modulate:a", 1.0, duration)
	if card_target != null:
		var sz: Vector2 = card_target.size if card_target.size.x > 1.0 else card_target.get_combined_minimum_size()
		card_target.pivot_offset = sz * 0.5
		card_target.scale = Vector2(0.975, 0.975)
		tw.tween_property(card_target, "scale", Vector2.ONE, duration)
	fade_target.set_meta(&"_ui_enter_tween", tw)


static func wire_vertical_focus(controls: Array[Control], wrap: bool = true) -> void:
	var active: Array[Control] = []
	for ctrl: Control in controls:
		if ctrl == null or not ctrl.visible:
			continue
		if ctrl is BaseButton and (ctrl as BaseButton).disabled:
			continue
		if ctrl.focus_mode == Control.FOCUS_NONE:
			continue
		active.append(ctrl)
	var count: int = active.size()
	if count == 0:
		return
	for i: int in count:
		var cur: Control = active[i]
		var prev_idx: int = posmod(i - 1, count) if wrap else maxi(0, i - 1)
		var next_idx: int = posmod(i + 1, count) if wrap else mini(count - 1, i + 1)
		cur.focus_neighbor_top = cur.get_path_to(active[prev_idx])
		cur.focus_neighbor_bottom = cur.get_path_to(active[next_idx])


static func format_duration(seconds: float) -> String:
	var total: int = maxi(0, int(floorf(seconds)))
	var hrs: int = int(total / 3600)
	var mins: int = int((total % 3600) / 60)
	var secs: int = total % 60
	if hrs > 0:
		return "%d:%02d:%02d" % [hrs, mins, secs]
	return "%02d:%02d" % [mins, secs]
