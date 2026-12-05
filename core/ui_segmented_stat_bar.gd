class_name UiSegmentedStatBar
extends Control

## Barra graduada segmentada nativa para atributos, XP, vida y stamina.

var min_value: float = 0.0
var max_value: float = 100.0
var value: float = 50.0
var fill_color: Color = UiPalette.STATUS_OK
var bg_color: Color = UiPalette.PANEL_RECESSED_BG
var segments: int = 5


func _init(
	p_min: float = 0.0,
	p_max: float = 100.0,
	p_val: float = 50.0,
	p_fill: Color = UiPalette.STATUS_OK,
	p_segments: int = 5
) -> void:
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
