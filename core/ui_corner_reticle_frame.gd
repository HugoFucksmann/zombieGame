class_name UiCornerReticleFrame
extends Control

## Marco ornamental de esquinas tácticas (retícula L) superpuesto a paneles y modales.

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
