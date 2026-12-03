class_name UiPortraitRing
extends Control

## Retrato táctico circular con marco nativo dibujado por vector (`_draw()`).
## Opcionalmente renderiza un aro horario de vida alrededor del bisel metálico.

var show_hp_ring: bool = false:
	set(value):
		show_hp_ring = value
		_queue_ring_redraw()

var is_active: bool = false:
	set(value):
		is_active = value
		_queue_ring_redraw()

var _hp_ratio: float = 1.0
var _hp_color: Color = UiPalette.STATUS_OK
var _portrait_rect: TextureRect
var _overlay: _RingOverlay


class _RingOverlay extends Control:
	var owner_badge: UiPortraitRing

	func _draw() -> void:
		if owner_badge == null:
			return
		var sz: Vector2 = size
		var min_dim: float = minf(sz.x, sz.y)
		if min_dim < 10.0:
			return
		var center: Vector2 = sz * 0.5
		var outer_r: float = min_dim * 0.5 - 2.0

		if owner_badge.show_hp_ring:
			var hp_w: float = clampf(min_dim * 0.065, 2.5, 4.5)
			var track_r: float = outer_r - hp_w * 0.5
			draw_arc(center, track_r, 0.0, TAU, 48, Color(0.08, 0.09, 0.11, 0.88), hp_w, true)
			var ratio: float = clampf(owner_badge._hp_ratio, 0.0, 1.0)
			if ratio > 0.005:
				var start_ang: float = -PI * 0.5
				var end_ang: float = start_ang + TAU * ratio
				var segs: int = maxi(8, int(ceilf(48.0 * ratio)))
				draw_arc(center, track_r, start_ang, end_ang, segs, owner_badge._hp_color, hp_w, true)
			outer_r -= hp_w + 1.0

		var bezel_w: float = clampf(min_dim * 0.038, 1.4, 2.4)
		var bezel_col: Color = UiPalette.BORDER_SELECTED if owner_badge.is_active else UiPalette.BORDER_SLOT
		draw_arc(center, outer_r, 0.0, TAU, 48, Color(0.03, 0.035, 0.04, 0.85), bezel_w + 1.4, true)
		draw_arc(center, outer_r, 0.0, TAU, 48, bezel_col, bezel_w, true)
		draw_arc(center, maxf(2.0, outer_r - bezel_w), 0.0, TAU, 40, Color(0.04, 0.045, 0.052, 0.72), 1.0, true)


func _init(size_px: float = 64.0, p_show_hp_ring: bool = false, p_is_active: bool = false) -> void:
	show_hp_ring = p_show_hp_ring
	is_active = p_is_active
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_portrait_rect = TextureRect.new()
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait_rect)

	_overlay = _RingOverlay.new()
	_overlay.owner_badge = self
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	_update_portrait_inset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_portrait_inset()
		_queue_ring_redraw()


func _draw() -> void:
	var min_dim: float = minf(size.x, size.y)
	if min_dim < 10.0:
		return
	var center: Vector2 = size * 0.5
	var bg_r: float = min_dim * 0.5 - 2.0
	draw_circle(center, bg_r, UiPalette.PANEL_RECESSED_BG)


func _update_portrait_inset() -> void:
	if _portrait_rect == null:
		return
	var base_dim: float = minf(size.x, size.y)
	if base_dim <= 1.0:
		base_dim = minf(custom_minimum_size.x, custom_minimum_size.y)
	var ratio: float = 0.14 if show_hp_ring else 0.10
	var inset: float = maxf(3.0, roundf(base_dim * ratio))
	_portrait_rect.offset_left = inset
	_portrait_rect.offset_top = inset
	_portrait_rect.offset_right = -inset
	_portrait_rect.offset_bottom = -inset


func _queue_ring_redraw() -> void:
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func set_portrait(tex: Texture2D) -> void:
	if _portrait_rect != null:
		_portrait_rect.texture = tex


func set_vitals(hp: float, max_hp: float) -> void:
	var safe_max: float = maxf(1.0, max_hp)
	var clamped_hp: float = clampf(hp, 0.0, safe_max)
	_hp_ratio = clamped_hp / safe_max
	if _hp_ratio < 0.30:
		_hp_color = UiPalette.STATUS_DANGER
	elif _hp_ratio < 0.62:
		_hp_color = UiPalette.STATUS_WARN
	else:
		_hp_color = UiPalette.STATUS_OK
	_queue_ring_redraw()
