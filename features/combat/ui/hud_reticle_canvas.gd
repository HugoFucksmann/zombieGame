class_name HudReticleCanvas
extends Control

## Lienzo central del HUD (minimalista):
## - Cero retícula hasta apuntar con clic derecho (`is_aiming == true`).
## - Arco de progreso real de recarga (`reload_progress`), expansión sutil por retroceso (`shot_bloom`)
##   y diferenciación visual de impacto normal vs baja confirmada (`hit_killed`).

var reticle_type: int = RangedWeaponData.ReticleType.CARBINE_CROSS
var is_aiming: bool = false
var is_reloading: bool = false
var reload_progress: float = 0.0
var reload_spin: float = 0.0
var shot_bloom: float = 0.0
var hit_flash: float = 0.0
var hit_killed: bool = false
var hit_headshot: bool = false
## Posición del cursor de apuntado (px del lienzo); (-1,-1) = centro de pantalla.
var cursor_pos: Vector2 = Vector2(-1.0, -1.0)


func _draw() -> void:
	var c: Vector2 = size * 0.5 if cursor_pos.x < 0.0 else cursor_pos
	var shadow := Color(0.02, 0.025, 0.03, 0.72)

	if is_reloading:
		var r_rad: float = 16.0
		var track_col := Color(0.06, 0.07, 0.09, 0.62)
		var r_col := Color(UiPalette.HORROR_EMBER.r, UiPalette.HORROR_EMBER.g, UiPalette.HORROR_EMBER.b, 0.94)
		draw_arc(c, r_rad, 0.0, TAU, 28, track_col, 2.6, true)
		if reload_progress > 0.001:
			var start_a: float = -PI * 0.5
			var sweep_a: float = TAU * clampf(reload_progress, 0.03, 1.0)
			var segs: int = maxi(8, int(ceilf(28.0 * clampf(reload_progress, 0.05, 1.0))))
			draw_arc(c, r_rad, start_a, start_a + sweep_a, segs, r_col, 2.2, true)
		else:
			draw_arc(c, r_rad, reload_spin, reload_spin + PI * 0.95, 18, r_col, 2.0, true)
		draw_circle(c, 2.2, shadow)
		draw_circle(c, 1.4, r_col)
	elif is_aiming:
		var col := Color(0.96, 0.98, 0.94, 0.95)
		var bloom: float = clampf(shot_bloom, 0.0, 1.0) * 5.0
		match reticle_type:
			RangedWeaponData.ReticleType.CARBINE_CROSS:
				_draw_shadow_line(c + Vector2(-(15.0 + bloom), 0), c + Vector2(-(6.0 + bloom), 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(6.0 + bloom, 0), c + Vector2(15.0 + bloom, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, -(15.0 + bloom)), c + Vector2(0, -(6.0 + bloom)), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, 6.0 + bloom), c + Vector2(0, 15.0 + bloom), col, shadow, 2.0)
				draw_circle(c, 2.5, shadow)
				draw_circle(c, 1.7, col)
			RangedWeaponData.ReticleType.SHOTGUN_CIRCLE:
				var r: float = 26.0 + bloom * 1.4
				for q: int in 4:
					var start_a: float = float(q) * PI * 0.5 + 0.18
					var end_a: float = float(q + 1) * PI * 0.5 - 0.18
					draw_arc(c, r, start_a, end_a, 14, shadow, 3.4, true)
					draw_arc(c, r, start_a, end_a, 14, col, 1.9, true)
				draw_circle(c, 2.6, shadow)
				draw_circle(c, 1.8, col)
			RangedWeaponData.ReticleType.PISTOL_COMPACT:
				_draw_shadow_line(c + Vector2(-(10.0 + bloom), 0), c + Vector2(-(4.0 + bloom), 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(4.0 + bloom, 0), c + Vector2(10.0 + bloom, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, 5.0 + bloom), c + Vector2(0, 11.0 + bloom), col, shadow, 2.0)
				draw_circle(c, 2.4, shadow)
				draw_circle(c, 1.6, col)
			RangedWeaponData.ReticleType.SNIPER_SCOPE:
				var g: float = 5.0 + bloom * 0.6
				var outer: float = 42.0 + bloom
				_draw_shadow_line(c + Vector2(-outer, 0), c + Vector2(-g, 0), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(g, 0), c + Vector2(outer, 0), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(0, -outer), c + Vector2(0, -g), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(0, g), c + Vector2(0, outer), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(-5, 14), c + Vector2(5, 14), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(-4, 26), c + Vector2(4, 26), col, shadow, 1.4)
				draw_circle(c, 2.5, shadow)
				draw_circle(c, 1.7, Color(1.0, 0.35, 0.3, 0.96))
			RangedWeaponData.ReticleType.BOW_CROSSHAIR:
				_draw_shadow_line(c + Vector2(-(12.0 + bloom * 0.5), 8.0 + bloom * 0.5), c, col, shadow, 1.8)
				_draw_shadow_line(c + Vector2(12.0 + bloom * 0.5, 8.0 + bloom * 0.5), c, col, shadow, 1.8)
				_draw_shadow_line(c + Vector2(-7, 14), c + Vector2(7, 14), col, shadow, 1.4)
				_draw_shadow_line(c + Vector2(-5, 22), c + Vector2(5, 22), col, shadow, 1.4)
				draw_circle(c, 2.4, shadow)
				draw_circle(c, 1.7, Color(0.75, 1.0, 0.72, 0.96))
			RangedWeaponData.ReticleType.SMG_COMPACT_CROSS:
				var smg_r: float = 15.0 + bloom
				draw_arc(c, smg_r, -0.55, 0.55, 8, shadow, 3.4, true)
				draw_arc(c, smg_r, PI - 0.55, PI + 0.55, 8, shadow, 3.4, true)
				draw_arc(c, smg_r, -0.55, 0.55, 8, col, 1.9, true)
				draw_arc(c, smg_r, PI - 0.55, PI + 0.55, 8, col, 1.9, true)
				_draw_shadow_line(c + Vector2(0, -(13.0 + bloom)), c + Vector2(0, -(6.0 + bloom)), col, shadow, 1.8)
				draw_circle(c, 2.5, shadow)
				draw_circle(c, 1.7, col)
	elif cursor_pos.x >= 0.0:
		# Cursor discreto fuera de apuntado: se ve dónde está el cursor virtual (el ratón está capturado).
		draw_arc(c, 6.0, 0.0, TAU, 20, shadow, 2.6, true)
		draw_arc(c, 6.0, 0.0, TAU, 20, Color(0.96, 0.98, 0.94, 0.7), 1.4, true)

	if hit_flash > 0.0:
		var a: float = clampf(hit_flash, 0.0, 1.0)
		var hcol := Color(0.98, 0.26, 0.24, a) if hit_killed else Color(0.98, 0.54, 0.26, a)
		var hshad := Color(0.02, 0.02, 0.02, a * 0.74)
		var outer_r: float = 13.0 if hit_killed else 11.0
		var stroke_w: float = 2.4 if hit_killed else 2.0
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				_draw_shadow_line(c + Vector2(sx * 5.0, sy * 5.0), c + Vector2(sx * outer_r, sy * outer_r), hcol, hshad, stroke_w)
				if hit_killed:
					_draw_shadow_line(c + Vector2(sx * 15.5, sy * 15.5), c + Vector2(sx * 18.0, sy * 18.0), hcol, hshad, 1.4)
		if hit_headshot:
			# Headshot: anillo dorado alrededor de la marca.
			var gold := Color(1.0, 0.84, 0.3, a)
			draw_arc(c, 21.0, 0.0, TAU, 28, hshad, 3.6, true)
			draw_arc(c, 21.0, 0.0, TAU, 28, gold, 2.0, true)


func _draw_shadow_line(a: Vector2, b: Vector2, col: Color, shadow: Color, w: float) -> void:
	draw_line(a, b, shadow, w + 1.6, true)
	draw_line(a, b, col, w, true)
