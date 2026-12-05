class_name UiTacticalSlider
extends Control

## Deslizador táctico estilo PC minimalista:
## riel fino de 2px, relleno limpio, marcador vertical carmesí y soporte completo de ratón/rueda/teclado.

signal value_changed(new_value: float)

var min_value: float = 0.0
var max_value: float = 100.0
var step: float = 1.0
var value: float = 0.0:
	set(v):
		var clamped: float = _snap_clamp(v)
		if is_equal_approx(clamped, value):
			return
		value = clamped
		queue_redraw()

var _dragging: bool = false
var _hovered: bool = false


func _init(p_min: float = 0.0, p_max: float = 100.0, p_step: float = 1.0, p_value: float = 0.0) -> void:
	min_value = p_min
	max_value = p_max
	step = maxf(0.0001, p_step)
	value = _snap_clamp(p_value)
	custom_minimum_size = Vector2(200.0, 22.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func set_value_no_signal(v: float) -> void:
	value = _snap_clamp(v)
	queue_redraw()


func _snap_clamp(v: float) -> float:
	var c: float = clampf(v, min_value, max_value)
	if step > 0.0:
		c = min_value + roundf((c - min_value) / step) * step
		c = clampf(c, min_value, max_value)
	return c


func _get_ratio() -> float:
	var span: float = maxf(0.0001, max_value - min_value)
	return clampf((value - min_value) / span, 0.0, 1.0)


func _set_from_local_x(local_x: float) -> void:
	var pad_x: float = 4.0
	var track_w: float = maxf(1.0, size.x - pad_x * 2.0)
	var ratio: float = clampf((local_x - pad_x) / track_w, 0.0, 1.0)
	var next_val: float = _snap_clamp(min_value + ratio * (max_value - min_value))
	if not is_equal_approx(next_val, value):
		value = next_val
		value_changed.emit(value)
		queue_redraw()


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				grab_focus()
				_set_from_local_x(mb.position.x)
				accept_event()
			elif _dragging:
				_dragging = false
				queue_redraw()
				accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_step_by(step)
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_step_by(-step)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_set_from_local_x((event as InputEventMouseMotion).position.x)
		accept_event()
	elif event is InputEventKey:
		var ek := event as InputEventKey
		if not ek.pressed:
			return
		var mult: float = 5.0 if ek.shift_pressed else 1.0
		if ek.keycode == KEY_LEFT or ek.is_action("ui_left"):
			_step_by(-step * mult)
			accept_event()
		elif ek.keycode == KEY_RIGHT or ek.is_action("ui_right"):
			_step_by(step * mult)
			accept_event()


func _step_by(delta_val: float) -> void:
	var next_val: float = _snap_clamp(value + delta_val)
	if not is_equal_approx(next_val, value):
		value = next_val
		value_changed.emit(value)
		queue_redraw()


func _draw() -> void:
	var pad_x: float = 4.0
	var track_w: float = maxf(1.0, size.x - pad_x * 2.0)
	var cy: float = size.y * 0.5
	var ratio: float = _get_ratio()
	var thumb_x: float = pad_x + track_w * ratio
	var hot: bool = _hovered or _dragging or has_focus()

	# Track completo (2px)
	var track_rect := Rect2(Vector2(pad_x, cy - 1.0), Vector2(track_w, 2.0))
	draw_rect(track_rect, UiPalette.SLIDER_TRACK_BG, true)

	# Relleno izquierdo
	var fill_w: float = maxf(0.0, thumb_x - pad_x)
	if fill_w > 0.5:
		var fill_col: Color = UiPalette.TEXT_PRIMARY if hot else UiPalette.SLIDER_FILL_BG
		draw_rect(Rect2(Vector2(pad_x, cy - 1.0), Vector2(fill_w, 2.0)), fill_col, true)

	# Marcador vertical carmesí estilo PC
	var tick_w: float = 3.0 if hot else 2.0
	var tick_h: float = 14.0 if hot else 11.0
	var tick_col: Color = Color(0.95, 0.24, 0.26, 1.0) if hot else UiPalette.ACCENT_CRIMSON
	draw_rect(
		Rect2(Vector2(thumb_x - tick_w * 0.5, cy - tick_h * 0.5), Vector2(tick_w, tick_h)),
		tick_col,
		true
	)
