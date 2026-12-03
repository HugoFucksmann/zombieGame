class_name HudCompassBar
extends Control

## Brújula táctica superior: marcas cardinales y grados cada 15° según el yaw de la cámara.

var yaw_deg: float = 0.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.56), true)
	draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x, size.y - 1.0), UiPalette.SECTION_LINE, 1.0)

	var cx: float = size.x * 0.5
	var px_per_deg: float = size.x / 150.0

	# Marcas finas cada 15 grados
	for deg_i: int in range(0, 360, 15):
		var d_tick: float = float(deg_i)
		var diff_t: float = fposmod(d_tick - yaw_deg + 540.0, 360.0) - 180.0
		if absf(diff_t) > 74.0:
			continue
		var tx: float = cx + diff_t * px_per_deg
		draw_line(Vector2(tx, 2.0), Vector2(tx, 5.0), Color(UiPalette.TEXT_MUTED.r, UiPalette.TEXT_MUTED.g, UiPalette.TEXT_MUTED.b, 0.55), 1.0)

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
	for m: Dictionary in marks:
		var d: float = float(m["deg"])
		var diff: float = fposmod(d - yaw_deg + 540.0, 360.0) - 180.0
		if absf(diff) > 72.0:
			continue
		var x: float = cx + diff * px_per_deg
		var is_major: bool = bool(m["major"])
		var col: Color = UiPalette.TEXT_TITLE if is_major else UiPalette.TEXT_SECONDARY
		draw_line(Vector2(x, 2.0), Vector2(x, 8.0 if is_major else 6.0), col, 1.5 if is_major else 1.2)
		draw_string(font, Vector2(x - 12.0, 21.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

	# Retícula central
	draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), UiPalette.XP_BAR_FILL, 1.5)
