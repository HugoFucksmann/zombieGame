class_name HudReticleCanvas
extends Control

## Lienzo central del HUD: mira por familia de arma, giro de recarga, marcador de impacto y viñeta de daño.

var reticle_type: int = RangedWeaponData.ReticleType.CARBINE_CROSS
var is_aiming: bool = false
var is_reloading: bool = false
var reload_spin: float = 0.0
var hit_flash: float = 0.0


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var shadow := Color(0.02, 0.025, 0.03, 0.70)

	if is_reloading:
		var track_col := Color(0.06, 0.07, 0.09, 0.65)
		var r_col := Color(0.92, 0.64, 0.24, 0.94)
		draw_arc(c, 18.0, 0.0, TAU, 28, track_col, 3.0, true)
		draw_arc(c, 18.0, reload_spin, reload_spin + PI * 1.15, 20, r_col, 2.2, true)
	elif is_aiming:
		var col := Color(0.96, 0.98, 0.94, 0.95)
		match reticle_type:
			RangedWeaponData.ReticleType.CARBINE_CROSS:
				_draw_shadow_line(c + Vector2(-15, 0), c + Vector2(-6, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(6, 0), c + Vector2(15, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, -15), c + Vector2(0, -6), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, 6), c + Vector2(0, 15), col, shadow, 2.0)
				draw_circle(c, 2.6, shadow)
				draw_circle(c, 1.8, col)
			RangedWeaponData.ReticleType.SHOTGUN_CIRCLE:
				var r: float = 28.0
				for q: int in 4:
					var start_a: float = float(q) * PI * 0.5 + 0.18
					var end_a: float = float(q + 1) * PI * 0.5 - 0.18
					draw_arc(c, r, start_a, end_a, 14, shadow, 3.6, true)
					draw_arc(c, r, start_a, end_a, 14, col, 2.0, true)
				draw_circle(c, 2.8, shadow)
				draw_circle(c, 2.0, col)
			RangedWeaponData.ReticleType.PISTOL_COMPACT:
				_draw_shadow_line(c + Vector2(-10, 0), c + Vector2(-4, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(4, 0), c + Vector2(10, 0), col, shadow, 2.0)
				_draw_shadow_line(c + Vector2(0, 5), c + Vector2(0, 11), col, shadow, 2.0)
				draw_circle(c, 2.5, shadow)
				draw_circle(c, 1.7, col)
			RangedWeaponData.ReticleType.SNIPER_SCOPE:
				_draw_shadow_line(c + Vector2(-44, 0), c + Vector2(-5, 0), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(5, 0), c + Vector2(44, 0), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(0, -44), c + Vector2(0, -5), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(0, 5), c + Vector2(0, 44), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(-5, 14), c + Vector2(5, 14), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(-4, 26), c + Vector2(4, 26), col, shadow, 1.5)
				draw_circle(c, 2.6, shadow)
				draw_circle(c, 1.8, Color(1.0, 0.35, 0.3, 0.96))
			RangedWeaponData.ReticleType.BOW_CROSSHAIR:
				_draw_shadow_line(c + Vector2(-12, 8), c, col, shadow, 1.8)
				_draw_shadow_line(c + Vector2(12, 8), c, col, shadow, 1.8)
				_draw_shadow_line(c + Vector2(-7, 14), c + Vector2(7, 14), col, shadow, 1.5)
				_draw_shadow_line(c + Vector2(-5, 22), c + Vector2(5, 22), col, shadow, 1.5)
				draw_circle(c, 2.5, shadow)
				draw_circle(c, 1.8, Color(0.75, 1.0, 0.72, 0.96))
			RangedWeaponData.ReticleType.SMG_COMPACT_CROSS:
				draw_arc(c, 16.0, -0.55, 0.55, 8, shadow, 3.6, true)
				draw_arc(c, 16.0, PI - 0.55, PI + 0.55, 8, shadow, 3.6, true)
				draw_arc(c, 16.0, -0.55, 0.55, 8, col, 2.0, true)
				draw_arc(c, 16.0, PI - 0.55, PI + 0.55, 8, col, 2.0, true)
				_draw_shadow_line(c + Vector2(0, -13), c + Vector2(0, -6), col, shadow, 1.8)
				draw_circle(c, 2.6, shadow)
				draw_circle(c, 1.8, col)

	if hit_flash > 0.0:
		var a: float = clampf(hit_flash, 0.0, 1.0)
		var hcol := Color(0.98, 0.42, 0.24, a)
		var hshad := Color(0.02, 0.02, 0.02, a * 0.7)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				_draw_shadow_line(c + Vector2(sx * 5.0, sy * 5.0), c + Vector2(sx * 11.5, sy * 11.5), hcol, hshad, 2.2)


func _draw_shadow_line(a: Vector2, b: Vector2, col: Color, shadow: Color, w: float) -> void:
	draw_line(a, b, shadow, w + 1.6, true)
	draw_line(a, b, col, w, true)
