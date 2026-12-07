class_name SkillTreeVectorIcons
extends RefCounted

## Dibujado vectorial nativo 2D liso y con antialiasing para los símbolos internos de cada nodo.
## Cero imágenes/texturas rasterizadas; trazos suaves sin relieve ni bordes pixelados.


static func draw_symbol(
	canvas: CanvasItem,
	icon_id: StringName,
	center: Vector2,
	half_size: float,
	col: Color,
	stroke_w: float
) -> void:
	if canvas == null or half_size < 2.5:
		return
	var s: float = half_size
	var w: float = maxf(1.0, stroke_w)

	match icon_id:
		&"skill_ranged":
			canvas.draw_arc(center, s * 0.64, 0.0, TAU, 20, col, w, true)
			canvas.draw_line(center + Vector2(0.0, -s * 0.92), center + Vector2(0.0, -s * 0.42), col, w, true)
			canvas.draw_line(center + Vector2(0.0, s * 0.42), center + Vector2(0.0, s * 0.92), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.92, 0.0), center + Vector2(-s * 0.42, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.42, 0.0), center + Vector2(s * 0.92, 0.0), col, w, true)
			canvas.draw_circle(center, maxf(1.2, s * 0.14), col)
		&"skill_headshot":
			var hc: Vector2 = center + Vector2(0.0, -s * 0.10)
			canvas.draw_arc(hc, s * 0.50, 0.0, TAU, 18, col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.28, s * 0.40), center + Vector2(-s * 0.28, s * 0.78), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.28, s * 0.40), center + Vector2(s * 0.28, s * 0.78), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.28, s * 0.78), center + Vector2(s * 0.28, s * 0.78), col, w, true)
			canvas.draw_line(center + Vector2(0.0, -s * 0.92), center + Vector2(0.0, -s * 0.42), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.70, -s * 0.10), center + Vector2(-s * 0.30, -s * 0.10), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.30, -s * 0.10), center + Vector2(s * 0.70, -s * 0.10), col, w, true)
		&"skill_ammo":
			for i: int in 3:
				var ox: float = (-0.52 + float(i) * 0.52) * s
				var top_y: float = -s * (0.42 if i < 2 else 0.25)
				canvas.draw_line(center + Vector2(ox - s * 0.14, s * 0.78), center + Vector2(ox - s * 0.14, top_y), col, w, true)
				canvas.draw_line(center + Vector2(ox + s * 0.14, s * 0.78), center + Vector2(ox + s * 0.14, top_y), col, w, true)
				canvas.draw_line(center + Vector2(ox - s * 0.14, top_y), center + Vector2(ox, top_y - s * 0.34), col, w, true)
				canvas.draw_line(center + Vector2(ox + s * 0.14, top_y), center + Vector2(ox, top_y - s * 0.34), col, w, true)
				canvas.draw_line(center + Vector2(ox - s * 0.14, s * 0.78), center + Vector2(ox + s * 0.14, s * 0.78), col, w, true)
		&"skill_reload":
			canvas.draw_arc(center, s * 0.68, -PI * 0.85, -PI * 0.08, 14, col, w, true)
			canvas.draw_arc(center, s * 0.68, PI * 0.15, PI * 0.92, 14, col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.72, -s * 0.36), center + Vector2(-s * 0.40, -s * 0.36), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.72, -s * 0.36), center + Vector2(-s * 0.72, -s * 0.68), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.72, s * 0.36), center + Vector2(s * 0.40, s * 0.36), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.72, s * 0.36), center + Vector2(s * 0.72, s * 0.68), col, w, true)
		&"skill_recoil":
			canvas.draw_line(center + Vector2(-s * 0.78, s * 0.65), center + Vector2(s * 0.78, s * 0.65), col, w, true)
			var pts := PackedVector2Array([
				center + Vector2(-s * 0.56, s * 0.25),
				center + Vector2(-s * 0.12, -s * 0.52),
				center + Vector2(s * 0.22, -s * 0.08),
				center + Vector2(s * 0.70, -s * 0.68),
			])
			canvas.draw_polyline(pts, col, w, true)
			canvas.draw_line(center + Vector2(s * 0.36, -s * 0.68), center + Vector2(s * 0.70, -s * 0.68), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.70, -s * 0.34), center + Vector2(s * 0.70, -s * 0.68), col, w, true)
		&"skill_pierce":
			canvas.draw_line(center + Vector2(-s * 0.85, 0.0), center + Vector2(s * 0.85, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.42, -s * 0.42), center + Vector2(s * 0.85, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.42, s * 0.42), center + Vector2(s * 0.85, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.18, -s * 0.66), center + Vector2(-s * 0.18, s * 0.66), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.28, -s * 0.56), center + Vector2(s * 0.28, s * 0.56), col, w, true)
		&"skill_rifle":
			var r_pts := PackedVector2Array([
				center + Vector2(-s * 0.90, -s * 0.10),
				center + Vector2(s * 0.42, -s * 0.10),
				center + Vector2(s * 0.56, s * 0.10),
				center + Vector2(s * 0.10, s * 0.16),
				center + Vector2(-s * 0.08, s * 0.62),
				center + Vector2(-s * 0.34, s * 0.62),
				center + Vector2(-s * 0.24, s * 0.16),
				center + Vector2(-s * 0.90, s * 0.16),
			])
			canvas.draw_polyline(r_pts, col, w, true)
			canvas.draw_line(center + Vector2(s * 0.42, -s * 0.10), center + Vector2(s * 0.92, -s * 0.10), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.14, -s * 0.32), center + Vector2(s * 0.22, -s * 0.32), col, w, true)
		&"skill_sniper":
			canvas.draw_line(center + Vector2(-s * 0.92, 0.0), center + Vector2(s * 0.92, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.92, s * 0.22), center + Vector2(s * 0.32, s * 0.22), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.18, s * 0.22), center + Vector2(-s * 0.34, s * 0.62), col, w, true)
			canvas.draw_rect(Rect2(center + Vector2(-s * 0.38, -s * 0.40), Vector2(s * 0.64, s * 0.22)), col, false, w)
		&"skill_shotgun":
			canvas.draw_line(center + Vector2(-s * 0.90, -s * 0.06), center + Vector2(s * 0.90, -s * 0.06), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.90, s * 0.18), center + Vector2(s * 0.45, s * 0.18), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.0, s * 0.34), center + Vector2(s * 0.42, s * 0.34), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.30, s * 0.18), center + Vector2(-s * 0.56, s * 0.64), col, w, true)
		&"skill_pistol":
			var p_pts := PackedVector2Array([
				center + Vector2(-s * 0.68, -s * 0.30),
				center + Vector2(s * 0.62, -s * 0.30),
				center + Vector2(s * 0.62, s * 0.04),
				center + Vector2(-s * 0.14, s * 0.04),
				center + Vector2(-s * 0.36, s * 0.68),
				center + Vector2(-s * 0.62, s * 0.68),
				center + Vector2(-s * 0.48, s * 0.04),
				center + Vector2(-s * 0.68, s * 0.04),
				center + Vector2(-s * 0.68, -s * 0.30),
			])
			canvas.draw_polyline(p_pts, col, w, true)
			canvas.draw_line(center + Vector2(s * 0.62, -s * 0.18), center + Vector2(s * 0.86, -s * 0.18), col, w, true)
		&"skill_smg":
			var smg_pts := PackedVector2Array([
				center + Vector2(-s * 0.82, -s * 0.20),
				center + Vector2(s * 0.46, -s * 0.20),
				center + Vector2(s * 0.62, 0.0),
				center + Vector2(s * 0.46, s * 0.16),
				center + Vector2(-s * 0.82, s * 0.16),
				center + Vector2(-s * 0.82, -s * 0.20),
			])
			canvas.draw_polyline(smg_pts, col, w, true)
			canvas.draw_line(center + Vector2(s * 0.0, s * 0.16), center + Vector2(s * 0.12, s * 0.72), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.36, s * 0.16), center + Vector2(-s * 0.50, s * 0.62), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.58, 0.0), center + Vector2(s * 0.88, 0.0), col, w, true)
		&"skill_bow":
			canvas.draw_arc(center + Vector2(-s * 0.42, 0.0), s * 0.78, -PI * 0.46, PI * 0.46, 16, col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.38, -s * 0.76), center + Vector2(-s * 0.38, s * 0.76), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.64, 0.0), center + Vector2(s * 0.82, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.50, -s * 0.26), center + Vector2(s * 0.82, 0.0), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.50, s * 0.26), center + Vector2(s * 0.82, 0.0), col, w, true)
		&"skill_melee":
			canvas.draw_line(center + Vector2(-s * 0.74, s * 0.74), center + Vector2(s * 0.74, -s * 0.74), col, w * 1.15, true)
			canvas.draw_line(center + Vector2(-s * 0.54, s * 0.14), center + Vector2(-s * 0.14, s * 0.54), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.70, -s * 0.70), center + Vector2(s * 0.70, s * 0.70), col, w, true)
		&"skill_execute":
			var sc: Vector2 = center + Vector2(0.0, -s * 0.16)
			canvas.draw_arc(sc, s * 0.50, 0.0, TAU, 18, col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.26, s * 0.34), center + Vector2(-s * 0.26, s * 0.72), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.26, s * 0.34), center + Vector2(s * 0.26, s * 0.72), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.26, s * 0.72), center + Vector2(s * 0.26, s * 0.72), col, w, true)
			canvas.draw_circle(sc + Vector2(-s * 0.18, 0.0), maxf(1.0, s * 0.09), col)
			canvas.draw_circle(sc + Vector2(s * 0.18, 0.0), maxf(1.0, s * 0.09), col)
		&"skill_hp":
			var h_pts := PackedVector2Array([
				center + Vector2(0.0, s * 0.76),
				center + Vector2(-s * 0.74, s * 0.04),
				center + Vector2(-s * 0.74, -s * 0.38),
				center + Vector2(-s * 0.36, -s * 0.66),
				center + Vector2(0.0, -s * 0.36),
				center + Vector2(s * 0.36, -s * 0.66),
				center + Vector2(s * 0.74, -s * 0.38),
				center + Vector2(s * 0.74, s * 0.04),
				center + Vector2(0.0, s * 0.76),
			])
			canvas.draw_polyline(h_pts, col, w, true)
		&"skill_armor":
			var a_pts := PackedVector2Array([
				center + Vector2(0.0, -s * 0.80),
				center + Vector2(s * 0.68, -s * 0.50),
				center + Vector2(s * 0.64, s * 0.12),
				center + Vector2(0.0, s * 0.82),
				center + Vector2(-s * 0.64, s * 0.12),
				center + Vector2(-s * 0.68, -s * 0.50),
				center + Vector2(0.0, -s * 0.80),
			])
			canvas.draw_polyline(a_pts, col, w, true)
			canvas.draw_line(center + Vector2(0.0, -s * 0.44), center + Vector2(0.0, s * 0.46), col, w, true)
		&"skill_heal":
			canvas.draw_arc(center, s * 0.76, 0.0, TAU, 20, col, w, true)
			canvas.draw_line(center + Vector2(0.0, -s * 0.42), center + Vector2(0.0, s * 0.42), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.42, 0.0), center + Vector2(s * 0.42, 0.0), col, w, true)
		&"skill_carry":
			canvas.draw_rect(Rect2(center + Vector2(-s * 0.66, -s * 0.34), Vector2(s * 1.32, s * 1.06)), col, false, w)
			canvas.draw_arc(center + Vector2(0.0, -s * 0.34), s * 0.34, PI, TAU, 12, col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.34, s * 0.16), center + Vector2(s * 0.34, s * 0.16), col, w, true)
		&"skill_stamina":
			var st_pts := PackedVector2Array([
				center + Vector2(s * 0.16, -s * 0.84),
				center + Vector2(-s * 0.56, s * 0.08),
				center + Vector2(s * 0.0, s * 0.08),
				center + Vector2(-s * 0.16, s * 0.84),
				center + Vector2(s * 0.56, -s * 0.08),
				center + Vector2(0.0, -s * 0.08),
				center + Vector2(s * 0.16, -s * 0.84),
			])
			canvas.draw_polyline(st_pts, col, w, true)
		&"skill_speed":
			canvas.draw_line(center + Vector2(-s * 0.78, -s * 0.28), center + Vector2(s * 0.10, -s * 0.28), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.78, s * 0.16), center + Vector2(s * 0.68, s * 0.16), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.34, -s * 0.18), center + Vector2(s * 0.70, s * 0.16), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.34, s * 0.50), center + Vector2(s * 0.70, s * 0.16), col, w, true)
			canvas.draw_line(center + Vector2(-s * 0.56, s * 0.56), center + Vector2(s * 0.28, s * 0.56), col, w, true)
		&"skill_dodge":
			canvas.draw_arc(center + Vector2(0.0, s * 0.42), s * 0.64, PI, TAU * 0.75, 12, col, w, true)
			canvas.draw_line(center + Vector2(0.0, -s * 0.22), center + Vector2(s * 0.72, -s * 0.22), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.38, -s * 0.54), center + Vector2(s * 0.72, -s * 0.22), col, w, true)
			canvas.draw_line(center + Vector2(s * 0.38, s * 0.10), center + Vector2(s * 0.72, -s * 0.22), col, w, true)
			canvas.draw_circle(center + Vector2(-s * 0.44, s * 0.52), maxf(1.3, s * 0.18), col)
		&"skill_stealth":
			canvas.draw_arc(center + Vector2(0.0, s * 0.36), s * 0.86, -PI * 0.82, -PI * 0.18, 14, col, w, true)
			canvas.draw_arc(center + Vector2(0.0, -s * 0.36), s * 0.86, PI * 0.18, PI * 0.82, 14, col, w, true)
			canvas.draw_circle(center, maxf(1.5, s * 0.24), col)
		&"skill_craft":
			canvas.draw_line(center + Vector2(-s * 0.68, s * 0.68), center + Vector2(s * 0.38, -s * 0.38), col, w, true)
			canvas.draw_arc(center + Vector2(s * 0.46, -s * 0.46), s * 0.32, 0.3, TAU - 0.6, 14, col, w, true)
		&"skill_hub":
			canvas.draw_arc(center, s * 0.72, 0.0, TAU, 18, col, w, true)
			var h_pts := PackedVector2Array([
				center + Vector2(0.0, -s * 0.44),
				center + Vector2(s * 0.44, 0.0),
				center + Vector2(0.0, s * 0.44),
				center + Vector2(-s * 0.44, 0.0),
				center + Vector2(0.0, -s * 0.44),
			])
			canvas.draw_polyline(h_pts, col, w, true)
		_:
			var star_pts := PackedVector2Array([
				center + Vector2(0.0, -s * 0.82),
				center + Vector2(s * 0.24, -s * 0.24),
				center + Vector2(s * 0.82, 0.0),
				center + Vector2(s * 0.24, s * 0.24),
				center + Vector2(0.0, s * 0.82),
				center + Vector2(-s * 0.24, s * 0.24),
				center + Vector2(-s * 0.82, 0.0),
				center + Vector2(-s * 0.24, -s * 0.24),
				center + Vector2(0.0, -s * 0.82),
			])
			canvas.draw_polyline(star_pts, col, w, true)
