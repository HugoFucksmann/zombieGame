class_name HudCompassBar
extends Control

## Brújula táctica superior: marcas cardinales según el yaw de la cámara.

var yaw_deg: float = 0.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.03, 0.036, 0.36), true)
	draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x, size.y - 1.0), Color(0.45, 0.39, 0.28, 0.42), 1.0)

	var cx: float = size.x * 0.5
	var marks: Array[Dictionary] = [
		{"deg": 0.0, "lbl": "N", "major": true},
		{"deg": 45.0, "lbl": "NE", "major": false},
		{"deg": 90.0, "lbl": "E", "major": true},
		{"deg": 135.0, "lbl": "SE", "major": false},
		{"deg": 180.0, "lbl": "S", "major": true},
		{"deg": 225.0, "lbl": "SO", "major": false},
		{"deg": 270.0, "lbl": "O", "major": true},
		{"deg": 315.0, "lbl": "NO", "major": false},
	]
	var font: Font = ThemeDB.fallback_font
	var px_per_deg: float = size.x / 150.0
	for m: Dictionary in marks:
		var d: float = float(m["deg"])
		var diff: float = fposmod(d - yaw_deg + 540.0, 360.0) - 180.0
		if absf(diff) > 72.0:
			continue
		var x: float = cx + diff * px_per_deg
		var is_major: bool = bool(m["major"])
		var col: Color = Color(0.95, 0.80, 0.42, 0.94) if is_major else Color(0.76, 0.78, 0.76, 0.72)
		draw_line(Vector2(x, 2.0), Vector2(x, 7.0 if is_major else 5.0), col, 1.4)
		draw_string(font, Vector2(x - 12.0, 20.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

	draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), Color(0.96, 0.78, 0.34, 0.65), 1.4)
