class_name HudCompassBar
extends Control

## Brújula táctica superior: marcas cardinales y grados cada 15° según el yaw de la cámara.

var yaw_deg: float = 0.0


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 20.0 or h < 8.0:
		return

	var edge_clear := Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.0)
	var mid_dark := Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.54)
	_draw_h_band(Rect2(0.0, 0.0, w * 0.24, h), edge_clear, mid_dark)
	draw_rect(Rect2(w * 0.24, 0.0, w * 0.52, h), mid_dark, true)
	_draw_h_band(Rect2(w * 0.76, 0.0, w * 0.24, h), mid_dark, edge_clear)

	var line_clear := Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.0)
	var line_mid := Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.55)
	_draw_h_band(Rect2(0.0, h - 1.0, w * 0.22, 1.0), line_clear, line_mid)
	draw_rect(Rect2(w * 0.22, h - 1.0, w * 0.56, 1.0), line_mid, true)
	_draw_h_band(Rect2(w * 0.78, h - 1.0, w * 0.22, 1.0), line_mid, line_clear)

	var cx: float = w * 0.5
	var px_per_deg: float = w / 150.0

	# Marcas finas cada 15 grados con desvanecimiento lateral
	for deg_i: int in range(0, 360, 15):
		var d_tick: float = float(deg_i)
		var diff_t: float = fposmod(d_tick - yaw_deg + 540.0, 360.0) - 180.0
		if absf(diff_t) > 74.0:
			continue
		var fade: float = clampf(1.0 - pow(absf(diff_t) / 74.0, 2.0), 0.0, 1.0)
		var tx: float = cx + diff_t * px_per_deg
		draw_line(Vector2(tx, 2.0), Vector2(tx, 5.0), Color(UiPalette.TEXT_MUTED.r, UiPalette.TEXT_MUTED.g, UiPalette.TEXT_MUTED.b, 0.55 * fade), 1.0)

	var marks: Array[Dictionary] = [
		{"deg": 0.0, "lbl": "N", "major": true, "north": true},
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
		var fade: float = clampf(1.0 - pow(absf(diff) / 72.0, 2.1), 0.0, 1.0)
		var x: float = cx + diff * px_per_deg
		var is_major: bool = bool(m["major"])
		var base_col: Color = UiPalette.HORROR_EMBER if bool(m.get("north", false)) else (UiPalette.TEXT_TITLE if is_major else UiPalette.TEXT_SECONDARY)
		var col := Color(base_col.r, base_col.g, base_col.b, base_col.a * fade)
		draw_line(Vector2(x, 2.0), Vector2(x, 8.0 if is_major else 6.0), col, 1.5 if is_major else 1.2)
		draw_string(font, Vector2(x - 12.0, 21.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

	# Marcador triangular superior central
	var tri := PackedVector2Array([
		Vector2(cx - 4.0, 0.0),
		Vector2(cx + 4.0, 0.0),
		Vector2(cx, 5.0),
	])
	draw_colored_polygon(tri, UiPalette.HORROR_EMBER)


func _draw_h_band(rect: Rect2, col_left: Color, col_right: Color) -> void:
	var pts := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	var cols := PackedColorArray([col_left, col_right, col_right, col_left])
	draw_polygon(pts, cols)
