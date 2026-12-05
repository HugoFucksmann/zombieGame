class_name UiHorrorMenuButton
extends Button

## Botón editorial de menú PC: superficie limpia sin cajas, barra vertical carmesí/brasa al foco/hover,
## ícono sutil y keycap opcional alineado a la derecha.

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
	p_height: float = 44.0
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
		_icon_rect.custom_minimum_size = Vector2(18.0, 18.0)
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
	var hot: bool = (not disabled) and (is_hovered() or has_focus())
	var col: Color = UiPalette.TEXT_TITLE if (hot or is_primary_action) else UiPalette.TEXT_PRIMARY
	if disabled:
		col = UiPalette.TEXT_DISABLED
	if _label != null and _label.modulate != col:
		_label.modulate = col
	if _icon_rect != null:
		var icon_col: Color = col if not disabled else UiPalette.TEXT_DISABLED
		if hot and not disabled:
			icon_col = UiPalette.TEXT_TITLE
		if _icon_rect.modulate != icon_col:
			_icon_rect.modulate = icon_col


func _draw() -> void:
	_sync_colors()
	var hot: bool = (not disabled) and (is_hovered() or has_focus())
	var bar_col: Color = UiPalette.ACCENT_CRIMSON if (hot or is_primary_action) else UiPalette.RAIL_ACTIVE_BAR
	if disabled:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.055, 0.25), true)
		return

	if hot or is_primary_action:
		var bg_left: Color = UiPalette.ROW_HOT_BG if hot else Color(0.08, 0.09, 0.105, 0.46)
		var bg_right: Color = Color(bg_left.r, bg_left.g, bg_left.b, 0.02)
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
		draw_line(
			Vector2(0.0, size.y - 1.0),
			Vector2(size.x * 0.78, size.y - 1.0),
			Color(1.0, 1.0, 1.0, 0.08),
			1.0
		)
	elif is_primary_action:
		draw_rect(Rect2(Vector2(0.0, 6.0), Vector2(2.0, size.y - 12.0)), Color(bar_col.r, bar_col.g, bar_col.b, 0.72), true)
	else:
		draw_line(
			Vector2(0.0, size.y - 1.0),
			Vector2(size.x * 0.72, size.y - 1.0),
			UiPalette.ROW_DIVIDER,
			1.0
		)
