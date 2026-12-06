class_name UiHorrorMenuButton
extends Button

## Botón editorial de menú PC: superficie limpia sin cajas, barra vertical carmesí/brasa al foco/hover,
## micro-desplazamiento fluido, ícono sutil y keycap opcional alineado a la derecha.

var is_primary_action: bool = false
var key_hint: String = ""
var _icon_rect: TextureRect
var _label: Label
var _key_badge: PanelContainer
var _row: HBoxContainer
var _hot_amount: float = 0.0
var _press_flash: float = 0.0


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

	_row = HBoxContainer.new()
	_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_row.offset_left = 14.0
	_row.offset_right = -12.0
	_row.add_theme_constant_override("separation", 12)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)

	if p_icon_id != &"":
		_icon_rect = TextureRect.new()
		_icon_rect.texture = UiIcons.get_icon(p_icon_id, 40)
		_icon_rect.custom_minimum_size = Vector2(18.0, 18.0)
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_child(_icon_rect)

	_label = Label.new()
	_label.text = p_text
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiFonts.apply_header(_label, 16 if p_primary else 14)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_label)

	if not key_hint.is_empty():
		_key_badge = UiChrome.make_keycap_badge(key_hint, 10)
		_row.add_child(_key_badge)

	mouse_entered.connect(_on_state_changed)
	mouse_exited.connect(_on_state_changed)
	focus_entered.connect(_on_state_changed)
	focus_exited.connect(_on_state_changed)
	button_down.connect(_on_button_down)
	_sync_colors()


func _process(delta: float) -> void:
	var target: float = 1.0 if ((not disabled) and (is_hovered() or has_focus())) else 0.0
	var need_redraw: bool = false
	if not is_equal_approx(_hot_amount, target):
		var speed: float = 14.0 if target > _hot_amount else 10.0
		_hot_amount = lerpf(_hot_amount, target, clampf(delta * speed, 0.0, 1.0))
		if absf(_hot_amount - target) < 0.005:
			_hot_amount = target
		need_redraw = true
	if _press_flash > 0.0:
		_press_flash = maxf(0.0, _press_flash - delta * 4.5)
		need_redraw = true
	if need_redraw:
		if _row != null:
			_row.offset_left = 14.0 + _hot_amount * 9.0
		_sync_colors()
		queue_redraw()


func _on_state_changed() -> void:
	_sync_colors()
	queue_redraw()


func _on_button_down() -> void:
	_press_flash = 1.0
	queue_redraw()


func set_label_text(p_text: String) -> void:
	if _label != null:
		_label.text = p_text


func set_primary(p_primary: bool) -> void:
	is_primary_action = p_primary
	if _label != null:
		UiFonts.apply_header(_label, 16 if p_primary else 14)
	_sync_colors()
	queue_redraw()


func _sync_colors() -> void:
	var hot: bool = (not disabled) and (is_hovered() or has_focus())
	var col: Color
	if disabled:
		col = UiPalette.TEXT_DISABLED
	else:
		var base_col: Color = UiPalette.TEXT_TITLE if is_primary_action else UiPalette.TEXT_PRIMARY
		col = base_col.lerp(Color(1.0, 0.98, 0.97, 1.0), _hot_amount)
	if _label != null and _label.modulate != col:
		_label.modulate = col
	if _icon_rect != null:
		var icon_col: Color = UiPalette.TEXT_DISABLED if disabled else col
		if hot and not disabled:
			icon_col = UiPalette.ACCENT_CRIMSON.lerp(UiPalette.TEXT_TITLE, 0.45)
		if _icon_rect.modulate != icon_col:
			_icon_rect.modulate = icon_col


func _draw() -> void:
	_sync_colors()
	if disabled:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.045, 0.055, 0.22), true)
		return

	var t: float = _hot_amount
	var base_alpha: float = 0.38 if is_primary_action else 0.0
	var bg_alpha: float = lerpf(base_alpha, 0.90, t)

	if bg_alpha > 0.01:
		var bg_left: Color = Color(0.08, 0.09, 0.105, bg_alpha).lerp(
			Color(0.145, 0.042, 0.048, 0.92),
			t * 0.65 + _press_flash * 0.35
		)
		var bg_right: Color = Color(bg_left.r, bg_left.g, bg_left.b, 0.0)
		var poly := PackedVector2Array([
			Vector2.ZERO,
			Vector2(size.x, 0.0),
			size,
			Vector2(0.0, size.y),
		])
		var cols := PackedColorArray([bg_left, bg_right, bg_right, bg_left])
		draw_polygon(poly, cols)

	# Barra vertical carmesí con expansión fluida desde el centro
	if t > 0.01 or is_primary_action:
		var bar_w: float = lerpf(2.0 if is_primary_action else 0.0, 3.0, t)
		var bar_h: float = lerpf(size.y * 0.56 if is_primary_action else 0.0, size.y - 4.0, t)
		var bar_y: float = (size.y - bar_h) * 0.5
		var bar_col: Color = UiPalette.ACCENT_CRIMSON
		bar_col.a = lerpf(0.68 if is_primary_action else 0.0, 1.0, t)
		draw_rect(Rect2(Vector2(0.0, bar_y), Vector2(bar_w, bar_h)), bar_col, true)

		# Resplandor sutil carmesí junto a la barra
		if t > 0.02:
			var glow_col := Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.14 * t)
			draw_rect(Rect2(Vector2(bar_w, bar_y), Vector2(18.0 * t, bar_h)), glow_col, true)

	# Línea inferior sutil que se ilumina al pasar el cursor
	var line_alpha: float = lerpf(0.075, 0.24, t)
	var line_col := Color(1.0, 1.0, 1.0, line_alpha).lerp(
		Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.45),
		t * 0.55
	)
	var line_w: float = size.x * lerpf(0.70, 0.92, t)
	draw_line(
		Vector2(0.0, size.y - 1.0),
		Vector2(line_w, size.y - 1.0),
		line_col,
		1.0
	)
