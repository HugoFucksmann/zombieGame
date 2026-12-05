class_name HudRadialWheel
extends Control

## Rueda radial táctica expandible multi-anillo para PC (mouse + teclado).
## - Anillo interior: 4 categorías cardinales (`ARMAS`, `TÁCTICO`, `ESCUADRÓN`, `SISTEMA`).
## - Anillo exterior dinámico: despliega las sub-opciones de la categoría activa con etiquetas flotantes.
## - Accesible mediante mantener/soltar o toque con `[Q]` / `Clic Central`, ratón, rueda, `WASD/Flechas`, `1-6` y `Enter`.
## Aislada en `features/combat/ui/`: solo depende de `res://core/`.

signal action_triggered(action_id: StringName, payload: Variant)
signal open_state_changed(is_open: bool)

const CAT_ANGLES: Array[float] = [
	-PI * 0.5, # 0: Norte (ARMAS)
	0.0,       # 1: Este  (TÁCTICO)
	PI * 0.5,  # 2: Sur   (ESCUADRÓN)
	PI,        # 3: Oeste (SISTEMA)
]

const INNER_R_IN: float = 36.0
const INNER_R_OUT: float = 102.0
const OUTER_R_IN: float = 110.0
const OUTER_R_OUT: float = 178.0
const DEADZONE_R: float = 32.0
const TAG_RADIUS: float = 192.0
const HOLD_THRESHOLD_MS: int = 210

var _is_open: bool = false
var _open_t: float = 0.0
var _expand_t: float = 0.0
var _active_cat: int = 0
var _hovered_sub: int = -1
var _open_msec: int = 0
var _sticky_mode: bool = false
var _pointer_moved: bool = false
var _open_pointer_pos: Vector2 = Vector2.ZERO
var _tag_rects: Array[Rect2] = []

## Array[Dictionary]: {"id", "title", "icon_id", "items": Array[Dictionary]}
## Item dict: {"id": StringName, "payload": Variant, "label": String, "badge": String,
##             "icon": Texture2D, "icon_id": StringName, "enabled": bool, "active": bool}
var _categories: Array[Dictionary] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func is_open() -> bool:
	return _is_open


func set_categories_data(data: Array[Dictionary]) -> void:
	_categories = data.duplicate(true)
	if _categories.is_empty():
		_active_cat = 0
		_hovered_sub = -1
	else:
		_active_cat = clampi(_active_cat, 0, _categories.size() - 1)
		var items: Array = _get_active_items()
		if _hovered_sub >= items.size():
			_hovered_sub = items.size() - 1
	if _is_open:
		queue_redraw()


func open_wheel(sticky: bool = false) -> void:
	if _categories.is_empty():
		return
	_is_open = true
	_sticky_mode = sticky
	_open_t = 0.0
	_expand_t = 0.0
	_hovered_sub = -1
	_pointer_moved = false
	_open_msec = Time.get_ticks_msec()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	_open_pointer_pos = get_local_mouse_position()
	open_state_changed.emit(true)
	queue_redraw()


func close_wheel(execute_selected: bool = false) -> void:
	if not _is_open:
		return
	var exec_item: Dictionary = {}
	if execute_selected and _hovered_sub >= 0:
		var items: Array = _get_active_items()
		if _hovered_sub < items.size():
			var candidate: Dictionary = items[_hovered_sub] as Dictionary
			if bool(candidate.get("enabled", true)):
				exec_item = candidate
	_is_open = false
	_sticky_mode = false
	_hovered_sub = -1
	_tag_rects.clear()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	open_state_changed.emit(false)
	queue_redraw()
	if not exec_item.is_empty():
		action_triggered.emit(
			StringName(str(exec_item.get("id", &""))),
			exec_item.get("payload", null)
		)


func _process(delta: float) -> void:
	if not _is_open:
		set_process(false)
		return
	var dirty: bool = false
	if _open_t < 1.0:
		_open_t = minf(1.0, _open_t + delta / 0.12)
		dirty = true
	if _expand_t < 1.0:
		_expand_t = minf(1.0, _expand_t + delta / 0.13)
		dirty = true
	if dirty:
		queue_redraw()


func handle_radial_input(event: InputEvent) -> bool:
	if event.is_action_pressed(InputActions.RADIAL_WHEEL):
		if _is_open:
			close_wheel(false)
		else:
			open_wheel(false)
		return true

	if event.is_action_released(InputActions.RADIAL_WHEEL):
		if not _is_open:
			return false
		var elapsed: int = Time.get_ticks_msec() - _open_msec
		if _sticky_mode:
			return true
		if elapsed < HOLD_THRESHOLD_MS and not _pointer_moved and _hovered_sub < 0:
			_sticky_mode = true
			return true
		close_wheel(_hovered_sub >= 0)
		return true

	if not _is_open:
		return false

	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		close_wheel(false)
		return true

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var local_pos: Vector2 = mm.position
		if local_pos.distance_to(_open_pointer_pos) > 10.0:
			_pointer_moved = true
		_update_hover_from_point(local_pos)
		return true

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_update_hover_from_point(mb.position)
			if _hovered_sub >= 0:
				close_wheel(true)
			elif mb.position.distance_to(size * 0.5) > OUTER_R_OUT + 150.0:
				close_wheel(false)
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			close_wheel(false)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_step_sub_selection(-1)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_step_sub_selection(1)
			return true
		return true

	if event is InputEventKey:
		var ek := event as InputEventKey
		if not ek.pressed or ek.echo:
			return true
		match ek.keycode:
			KEY_W, KEY_UP:
				_select_cat_keyboard(0)
				return true
			KEY_D, KEY_RIGHT:
				_select_cat_keyboard(1)
				return true
			KEY_S, KEY_DOWN:
				_select_cat_keyboard(2)
				return true
			KEY_A, KEY_LEFT:
				_select_cat_keyboard(3)
				return true
			KEY_TAB, KEY_E:
				_step_sub_selection(1)
				return true
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _hovered_sub < 0 and not _get_active_items().is_empty():
					_hovered_sub = _first_enabled_sub_index()
				close_wheel(_hovered_sub >= 0)
				return true
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				var idx: int = int(ek.keycode) - int(KEY_1)
				var items: Array = _get_active_items()
				if idx >= 0 and idx < items.size() and bool((items[idx] as Dictionary).get("enabled", true)):
					_hovered_sub = idx
					close_wheel(true)
				return true
		return true

	return false


func _select_cat_keyboard(cat_idx: int) -> void:
	if _categories.is_empty():
		return
	var clamped: int = clampi(cat_idx, 0, _categories.size() - 1)
	if clamped != _active_cat:
		_set_active_cat(clamped)
		_hovered_sub = _first_enabled_sub_index()
	else:
		_step_sub_selection(1)
	queue_redraw()


func _step_sub_selection(delta: int) -> void:
	var items: Array = _get_active_items()
	if items.is_empty():
		_hovered_sub = -1
		return
	if _hovered_sub < 0:
		_hovered_sub = _first_enabled_sub_index()
		queue_redraw()
		return
	for step_i: int in items.size():
		var cand: int = posmod(_hovered_sub + delta * (step_i + 1), items.size())
		if bool((items[cand] as Dictionary).get("enabled", true)):
			_hovered_sub = cand
			queue_redraw()
			return


func _first_enabled_sub_index() -> int:
	var items: Array = _get_active_items()
	for i: int in items.size():
		if bool((items[i] as Dictionary).get("enabled", true)):
			return i
	return -1


func _set_active_cat(cat_idx: int) -> void:
	if _active_cat == cat_idx:
		return
	_active_cat = cat_idx
	_expand_t = 0.0
	_hovered_sub = -1
	set_process(true)


func _update_hover_from_point(local_pos: Vector2) -> void:
	for i: int in _tag_rects.size():
		if _tag_rects[i].has_point(local_pos):
			if _hovered_sub != i:
				_hovered_sub = i
				queue_redraw()
			return

	var center: Vector2 = size * 0.5
	var offset: Vector2 = local_pos - center
	var dist: float = offset.length()
	if dist < DEADZONE_R:
		if _hovered_sub != -1:
			_hovered_sub = -1
			queue_redraw()
		return

	var ang: float = atan2(offset.y, offset.x)
	if dist <= INNER_R_OUT + 6.0:
		var best_q: int = _nearest_category(ang)
		var changed: bool = (best_q != _active_cat) or (_hovered_sub != -1)
		_set_active_cat(best_q)
		_hovered_sub = -1
		if changed:
			queue_redraw()
		return

	# Anillo exterior: mantener la categoría actual si el ángulo está dentro de su abanico con margen
	var items: Array = _get_active_items()
	if not items.is_empty():
		var fan: Dictionary = _compute_sub_fan(_active_cat, items.size())
		var cat_a: float = CAT_ANGLES[_active_cat]
		var half_span: float = float(fan["total_span"]) * 0.5 + deg_to_rad(24.0)
		if absf(wrapf(ang - cat_a, -PI, PI)) <= half_span:
			var best_sub: int = _nearest_sub_in_fan(ang, fan, items.size())
			if best_sub != _hovered_sub:
				_hovered_sub = best_sub
				queue_redraw()
			return

	# Si el ratón cruzó claramente a otra dirección, cambiar de categoría
	var new_q: int = _nearest_category(ang)
	if new_q != _active_cat:
		_set_active_cat(new_q)
		var new_items: Array = _get_active_items()
		if not new_items.is_empty():
			var new_fan: Dictionary = _compute_sub_fan(_active_cat, new_items.size())
			_hovered_sub = _nearest_sub_in_fan(ang, new_fan, new_items.size())
		else:
			_hovered_sub = -1
		queue_redraw()


func _nearest_category(ang: float) -> int:
	var best_q: int = 0
	var best_diff: float = INF
	for q: int in mini(CAT_ANGLES.size(), _categories.size()):
		var d: float = absf(wrapf(ang - CAT_ANGLES[q], -PI, PI))
		if d < best_diff:
			best_diff = d
			best_q = q
	return best_q


func _nearest_sub_in_fan(ang: float, fan: Dictionary, count: int) -> int:
	var start_a: float = float(fan["start_a"])
	var step_a: float = float(fan["step_a"])
	var best_i: int = -1
	var best_d: float = INF
	for i: int in count:
		var mid_a: float = start_a + (float(i) + 0.5) * step_a
		var d: float = absf(wrapf(ang - mid_a, -PI, PI))
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _get_active_items() -> Array:
	if _active_cat < 0 or _active_cat >= _categories.size():
		return []
	return (_categories[_active_cat] as Dictionary).get("items", []) as Array


func _compute_sub_fan(cat_idx: int, count: int) -> Dictionary:
	var center_a: float = CAT_ANGLES[clampi(cat_idx, 0, CAT_ANGLES.size() - 1)]
	if count <= 1:
		var single_span: float = deg_to_rad(46.0)
		return {"start_a": center_a - single_span * 0.5, "step_a": single_span, "total_span": single_span}
	var step_a: float = clampf(deg_to_rad(32.0), deg_to_rad(22.0), deg_to_rad(156.0) / float(count))
	var total_span: float = step_a * float(count)
	return {"start_a": center_a - total_span * 0.5, "step_a": step_a, "total_span": total_span}


func _draw() -> void:
	if not _is_open or size.x < 10.0 or size.y < 10.0:
		return
	var open_ease: float = 1.0 - pow(1.0 - clampf(_open_t, 0.0, 1.0), 3.0)
	var exp_ease: float = 1.0 - pow(1.0 - clampf(_expand_t, 0.0, 1.0), 3.0)
	var center: Vector2 = size * 0.5
	var font: Font = ThemeDB.fallback_font

	# Fondo sutil oscurecido
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.015, 0.020, 0.44 * open_ease), true)

	var scale_r: float = lerpf(0.92, 1.0, open_ease)
	var r1_in: float = INNER_R_IN * scale_r
	var r1_out: float = INNER_R_OUT * scale_r

	# Anillo interior: 4 categorías
	for q: int in mini(4, _categories.size()):
		var cat: Dictionary = _categories[q]
		var a_mid: float = CAT_ANGLES[q]
		var gap_a: float = 0.032
		var a0: float = a_mid - PI * 0.25 + gap_a
		var a1: float = a_mid + PI * 0.25 - gap_a
		var is_active: bool = (q == _active_cat)
		var fill_col: Color = Color(0.145, 0.162, 0.190, 0.94 * open_ease) if is_active else Color(0.062, 0.070, 0.082, 0.88 * open_ease)
		var rim_col: Color = UiPalette.ACCENT_CRIMSON if is_active else Color(UiPalette.BORDER_SUB.r, UiPalette.BORDER_SUB.g, UiPalette.BORDER_SUB.b, 0.80 * open_ease)
		_draw_ring_sector(center, r1_in, r1_out, a0, a1, fill_col, rim_col, 1.5 if is_active else 1.0)

		if is_active:
			_draw_arc_band(center, r1_out - 2.0, a0 + 0.02, a1 - 0.02, UiPalette.ACCENT_CRIMSON, 3.0)

		var icon_r: float = (r1_in + r1_out) * 0.5 - 5.0
		var icon_pos: Vector2 = center + Vector2(cos(a_mid), sin(a_mid)) * icon_r
		var ico_id := StringName(str(cat.get("icon_id", &"")))
		var ico_tex: Texture2D = UiIcons.get_icon(ico_id, 36)
		if ico_tex != null:
			var ico_sz := Vector2(20.0, 20.0)
			var ico_col: Color = UiPalette.TEXT_TITLE if is_active else UiPalette.ICON_IDLE
			ico_col.a *= open_ease
			draw_texture_rect(ico_tex, Rect2(icon_pos - ico_sz * 0.5, ico_sz), false, ico_col)

		var title_pos: Vector2 = center + Vector2(cos(a_mid), sin(a_mid)) * (icon_r + 17.0)
		var title_col: Color = UiPalette.TEXT_TITLE if is_active else UiPalette.TEXT_SECONDARY
		title_col.a *= open_ease
		draw_string(font, title_pos + Vector2(-34.0, 4.0), str(cat.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 68.0, 9, title_col)

	# Anillo exterior expandido de la categoría activa
	_tag_rects.clear()
	var items: Array = _get_active_items()
	if not items.is_empty():
		var fan: Dictionary = _compute_sub_fan(_active_cat, items.size())
		var start_a: float = float(fan["start_a"])
		var step_a: float = float(fan["step_a"])
		var r2_in: float = lerpf(r1_out + 2.0, OUTER_R_IN * scale_r, exp_ease)
		var r2_out: float = lerpf(r1_out + 12.0, OUTER_R_OUT * scale_r, exp_ease)
		var gap_sub: float = 0.022

		for i: int in items.size():
			var item: Dictionary = items[i] as Dictionary
			var a0: float = start_a + float(i) * step_a + gap_sub
			var a1: float = start_a + float(i + 1) * step_a - gap_sub
			var a_mid: float = (a0 + a1) * 0.5
			var enabled: bool = bool(item.get("enabled", true))
			var is_current: bool = bool(item.get("active", false))
			var is_hot: bool = (i == _hovered_sub) and enabled

			var sub_bg: Color
			var sub_rim: Color
			if not enabled:
				sub_bg = Color(0.045, 0.050, 0.058, 0.65 * open_ease * exp_ease)
				sub_rim = Color(UiPalette.BORDER_RECESSED.r, UiPalette.BORDER_RECESSED.g, UiPalette.BORDER_RECESSED.b, 0.5 * exp_ease)
			elif is_hot:
				sub_bg = Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.92 * open_ease * exp_ease)
				sub_rim = Color(1.0, 0.84, 0.84, 0.96 * exp_ease)
			elif is_current:
				sub_bg = Color(0.145, 0.165, 0.195, 0.92 * open_ease * exp_ease)
				sub_rim = Color(UiPalette.TEXT_TITLE.r, UiPalette.TEXT_TITLE.g, UiPalette.TEXT_TITLE.b, 0.72 * exp_ease)
			else:
				sub_bg = Color(0.080, 0.090, 0.105, 0.88 * open_ease * exp_ease)
				sub_rim = Color(UiPalette.BORDER_SUB.r, UiPalette.BORDER_SUB.g, UiPalette.BORDER_SUB.b, 0.84 * exp_ease)

			_draw_ring_sector(center, r2_in, r2_out, a0, a1, sub_bg, sub_rim, 1.5 if is_hot else 1.0)

			var mid_r: float = (r2_in + r2_out) * 0.5
			var sub_ico_pos: Vector2 = center + Vector2(cos(a_mid), sin(a_mid)) * mid_r
			var tex: Texture2D = item.get("icon", null) as Texture2D
			if tex == null:
				var iid := StringName(str(item.get("icon_id", &"")))
				if iid != &"":
					tex = UiIcons.get_icon(iid, 36)
			if tex != null:
				var t_sz := Vector2(22.0, 22.0)
				var t_col: Color = Color.WHITE if (is_hot or is_current) else (UiPalette.ICON_IDLE if enabled else UiPalette.TEXT_DISABLED)
				t_col.a *= open_ease * exp_ease
				draw_texture_rect(tex, Rect2(sub_ico_pos - t_sz * 0.5, t_sz), false, t_col)

			if i < 6 and enabled:
				var num_pos: Vector2 = center + Vector2(cos(a_mid), sin(a_mid)) * (r2_in + 10.0)
				var num_col := Color(1.0, 1.0, 1.0, (0.95 if is_hot else 0.52) * exp_ease)
				draw_string(font, num_pos + Vector2(-8.0, 3.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 16.0, 9, num_col)

			# Anillo 3: Etiqueta flotante limpia fuera de la cuña
			var tag_r: float = lerpf(r2_out + 6.0, TAG_RADIUS * scale_r, exp_ease)
			var tag_anchor: Vector2 = center + Vector2(cos(a_mid), sin(a_mid)) * tag_r
			var lbl_txt: String = str(item.get("label", "")).to_upper()
			var badge_txt: String = str(item.get("badge", ""))
			var full_txt: String = lbl_txt if badge_txt.is_empty() else "%s  ·  %s" % [lbl_txt, badge_txt]
			var txt_w: float = maxf(96.0, float(full_txt.length()) * 6.8 + 20.0)
			var tag_h: float = 24.0
			var cos_a: float = cos(a_mid)
			var sin_a: float = sin(a_mid)
			var tag_x: float = tag_anchor.x
			if cos_a < -0.25:
				tag_x = tag_anchor.x - txt_w
			elif absf(cos_a) <= 0.25:
				tag_x = tag_anchor.x - txt_w * 0.5
			var tag_y: float = tag_anchor.y - tag_h * 0.5
			if sin_a < -0.75:
				tag_y -= 6.0
			elif sin_a > 0.75:
				tag_y += 6.0
			var tag_rect := Rect2(Vector2(tag_x, tag_y), Vector2(txt_w, tag_h))
			_tag_rects.append(tag_rect)

			var tag_bg: Color = Color(0.115, 0.128, 0.148, 0.94 * exp_ease) if is_hot else Color(0.052, 0.058, 0.068, 0.88 * exp_ease)
			var tag_brd: Color = UiPalette.ACCENT_CRIMSON if is_hot else Color(UiPalette.BORDER_SUB.r, UiPalette.BORDER_SUB.g, UiPalette.BORDER_SUB.b, 0.72 * exp_ease)
			draw_rect(tag_rect, tag_bg, true)
			draw_rect(tag_rect, tag_brd, false, 1.0)
			if is_hot or is_current:
				var bar_c: Color = UiPalette.ACCENT_CRIMSON if is_hot else UiPalette.TEXT_TITLE
				draw_rect(Rect2(tag_rect.position, Vector2(3.0, tag_rect.size.y)), bar_c, true)

			var text_col: Color = UiPalette.TEXT_TITLE if (is_hot or is_current) else (UiPalette.TEXT_PRIMARY if enabled else UiPalette.TEXT_DISABLED)
			text_col.a *= exp_ease
			draw_string(font, Vector2(tag_rect.position.x + 9.0, tag_rect.position.y + 16.0), full_txt, HORIZONTAL_ALIGNMENT_LEFT, txt_w - 14.0, 11, text_col)

	# Centro: disco oscuro + puntero de dirección
	draw_circle(center, 31.0 * scale_r, Color(0.045, 0.050, 0.060, 0.94 * open_ease))
	draw_arc(center, 31.0 * scale_r, 0.0, TAU, 36, Color(UiPalette.BORDER_SUB.r, UiPalette.BORDER_SUB.g, UiPalette.BORDER_SUB.b, 0.85 * open_ease), 1.2, true)
	var active_dir: float = CAT_ANGLES[clampi(_active_cat, 0, CAT_ANGLES.size() - 1)]
	var tip: Vector2 = center + Vector2(cos(active_dir), sin(active_dir)) * (25.0 * scale_r)
	draw_circle(tip, 3.2, Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, open_ease))
	draw_string(font, center + Vector2(-24.0, 4.0), "ESC", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(UiPalette.TEXT_SECONDARY.r, UiPalette.TEXT_SECONDARY.g, UiPalette.TEXT_SECONDARY.b, 0.85 * open_ease))

	# Pie de atajos discretos abajo al centro
	var hint_str: String = "WASD/Flechas: Sección   ·   1-6 / Rueda / Ratón: Elegir   ·   Q / Esc: Cerrar"
	draw_string(font, Vector2(0.0, size.y - 26.0), hint_str, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(UiPalette.TEXT_SECONDARY.r, UiPalette.TEXT_SECONDARY.g, UiPalette.TEXT_SECONDARY.b, 0.86 * open_ease))


func _draw_ring_sector(
	center: Vector2,
	r_in: float,
	r_out: float,
	a0: float,
	a1: float,
	fill_col: Color,
	border_col: Color,
	border_w: float
) -> void:
	var segs: int = 18
	var pts := PackedVector2Array()
	for i: int in segs + 1:
		var a: float = lerpf(a0, a1, float(i) / float(segs))
		pts.append(center + Vector2(cos(a), sin(a)) * r_out)
	for i: int in range(segs, -1, -1):
		var a: float = lerpf(a0, a1, float(i) / float(segs))
		pts.append(center + Vector2(cos(a), sin(a)) * r_in)
	draw_colored_polygon(pts, fill_col)
	var border_pts := PackedVector2Array(pts)
	border_pts.append(pts[0])
	draw_polyline(border_pts, border_col, border_w, true)


func _draw_arc_band(center: Vector2, radius: float, a0: float, a1: float, col: Color, width: float) -> void:
	draw_arc(center, radius, a0, a1, 20, col, width, true)
