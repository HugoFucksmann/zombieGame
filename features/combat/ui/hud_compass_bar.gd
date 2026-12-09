class_name HudCompassBar
extends Control

## Brújula táctica superior minimalista: marcas cardinales limpias cada 15°,
## marcador carmesí central y baliza verde hacia el campamento base.

var yaw_deg: float = 0.0
var has_base_beacon: bool = false
var base_bearing_deg: float = 0.0
var base_distance_m: float = 0.0


func set_base_beacon(active: bool, bearing_deg: float = 0.0, distance_m: float = 0.0) -> void:
	var clean_dist: float = maxf(0.0, distance_m)
	var clean_bearing: float = fposmod(bearing_deg, 360.0)
	if (
		active == has_base_beacon
		and (not active or (absf(clean_bearing - base_bearing_deg) <= 0.12 and absf(clean_dist - base_distance_m) < 0.5))
	):
		return
	has_base_beacon = active
	base_bearing_deg = clean_bearing
	base_distance_m = clean_dist
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 20.0 or h < 8.0:
		return

	var edge_clear := Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.0)
	var mid_dark := Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.24)
	_draw_h_band(Rect2(0.0, 0.0, w * 0.26, h), edge_clear, mid_dark)
	draw_rect(Rect2(w * 0.26, 0.0, w * 0.48, h), mid_dark, true)
	_draw_h_band(Rect2(w * 0.74, 0.0, w * 0.26, h), mid_dark, edge_clear)

	var line_clear := Color(1.0, 1.0, 1.0, 0.0)
	var line_mid := Color(1.0, 1.0, 1.0, 0.14)
	_draw_h_band(Rect2(0.0, h - 1.0, w * 0.24, 1.0), line_clear, line_mid)
	draw_rect(Rect2(w * 0.24, h - 1.0, w * 0.52, 1.0), line_mid, true)
	_draw_h_band(Rect2(w * 0.76, h - 1.0, w * 0.24, 1.0), line_mid, line_clear)

	var cx: float = w * 0.5
	var px_per_deg: float = w / 150.0
	var ticks_top: float = 7.0

	for deg_i: int in range(0, 360, 15):
		var d_tick: float = float(deg_i)
		var diff_t: float = fposmod(d_tick - yaw_deg + 540.0, 360.0) - 180.0
		if absf(diff_t) > 74.0:
			continue
		var fade: float = clampf(1.0 - pow(absf(diff_t) / 74.0, 2.0), 0.0, 1.0)
		var tx: float = cx + diff_t * px_per_deg
		draw_line(
			Vector2(tx, ticks_top + 1.0),
			Vector2(tx, ticks_top + 4.0),
			Color(UiPalette.TEXT_MUTED.r, UiPalette.TEXT_MUTED.g, UiPalette.TEXT_MUTED.b, 0.45 * fade),
			1.0
		)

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
		var base_col: Color = UiPalette.ACCENT_CRIMSON if bool(m.get("north", false)) else (UiPalette.TEXT_TITLE if is_major else UiPalette.TEXT_SECONDARY)
		var col := Color(base_col.r, base_col.g, base_col.b, base_col.a * fade)
		draw_line(Vector2(x, ticks_top), Vector2(x, ticks_top + (6.0 if is_major else 4.0)), col, 1.5 if is_major else 1.2)
		draw_string(font, Vector2(x - 12.0, h - 4.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

	if has_base_beacon:
		_draw_base_beacon(w, cx, px_per_deg, font)

	var tri := PackedVector2Array([
		Vector2(cx - 4.0, 0.0),
		Vector2(cx + 4.0, 0.0),
		Vector2(cx, 5.0),
	])
	draw_colored_polygon(tri, UiPalette.ACCENT_CRIMSON)


func _draw_base_beacon(w: float, cx: float, px_per_deg: float, font: Font) -> void:
	var diff_b: float = fposmod(base_bearing_deg - yaw_deg + 540.0, 360.0) - 180.0
	var clamped: bool = absf(diff_b) > 72.0
	var bx: float = clampf(cx + diff_b * px_per_deg, 16.0, w - 16.0)
	var by: float = 6.5
	var fade: float = 0.88 if clamped else clampf(1.0 - pow(absf(diff_b) / 76.0, 2.5), 0.55, 1.0)
	var col := Color(UiPalette.STATUS_OK.r, UiPalette.STATUS_OK.g, UiPalette.STATUS_OK.b, fade)
	var shadow := Color(UiPalette.BG_OBSIDIAN.r, UiPalette.BG_OBSIDIAN.g, UiPalette.BG_OBSIDIAN.b, 0.88 * fade)

	# Rombo de baliza de refugio
	var outer := PackedVector2Array([
		Vector2(bx, by - 4.2),
		Vector2(bx + 4.2, by),
		Vector2(bx, by + 4.2),
		Vector2(bx - 4.2, by),
	])
	draw_colored_polygon(outer, shadow)
	var inner := PackedVector2Array([
		Vector2(bx, by - 3.0),
		Vector2(bx + 3.0, by),
		Vector2(bx, by + 3.0),
		Vector2(bx - 3.0, by),
	])
	draw_colored_polygon(inner, col)

	if clamped:
		var dir_sign: float = -1.0 if diff_b < 0.0 else 1.0
		var ax: float = bx + dir_sign * 7.5
		var arrow := PackedVector2Array([
			Vector2(ax + dir_sign * 3.5, by),
			Vector2(ax - dir_sign * 1.0, by - 2.6),
			Vector2(ax - dir_sign * 1.0, by + 2.6),
		])
		draw_colored_polygon(arrow, col)

	var dist_txt: String = "%dm" % int(roundf(base_distance_m))
	if clamped and diff_b > 0.0:
		draw_string(font, Vector2(bx - 40.0, by + 3.0), dist_txt, HORIZONTAL_ALIGNMENT_RIGHT, 33.0, 9, col)
	else:
		draw_string(font, Vector2(bx + (11.0 if clamped and diff_b < 0.0 else 6.0), by + 3.0), dist_txt, HORIZONTAL_ALIGNMENT_LEFT, 36.0, 9, col)


func _draw_h_band(rect: Rect2, col_left: Color, col_right: Color) -> void:
	var pts := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	var cols := PackedColorArray([col_left, col_right, col_right, col_left])
	draw_polygon(pts, cols)
