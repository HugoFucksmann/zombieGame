class_name HudReticleCanvas
extends Control

## Lienzo central del HUD: mira por familia de arma, giro de recarga, marcador de impacto y viñeta de daño.

var reticle_type: int = RangedWeaponData.ReticleType.CARBINE_CROSS
var is_aiming: bool = false
var is_reloading: bool = false
var reload_spin: float = 0.0
var hit_flash: float = 0.0
var damage_vignette: float = 0.0


func _draw() -> void:
	if damage_vignette > 0.01:
		var vc := Color(0.55, 0.04, 0.04, clampf(damage_vignette * 0.45, 0.0, 0.5))
		var border: float = 34.0
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, border)), vc)
		draw_rect(Rect2(Vector2(0.0, size.y - border), Vector2(size.x, border)), vc)
		draw_rect(Rect2(Vector2.ZERO, Vector2(border, size.y)), vc)
		draw_rect(Rect2(Vector2(size.x - border, 0.0), Vector2(border, size.y)), vc)

	var c: Vector2 = size * 0.5
	if is_reloading:
		var r_col := Color(0.88, 0.72, 0.36, 0.90)
		draw_arc(c, 18.0, reload_spin, reload_spin + PI * 1.25, 16, r_col, 2.2, true)
	elif is_aiming:
		var col := Color(0.96, 0.98, 0.94, 0.94)
		match reticle_type:
			RangedWeaponData.ReticleType.CARBINE_CROSS:
				draw_circle(c, 2.0, col)
				draw_line(c + Vector2(-15, 0), c + Vector2(-6, 0), col, 2.0)
				draw_line(c + Vector2(6, 0), c + Vector2(15, 0), col, 2.0)
				draw_line(c + Vector2(0, -15), c + Vector2(0, -6), col, 2.0)
				draw_line(c + Vector2(0, 6), c + Vector2(0, 15), col, 2.0)
			RangedWeaponData.ReticleType.SHOTGUN_CIRCLE:
				draw_circle(c, 2.2, col)
				var r: float = 28.0
				for q: int in 4:
					var start_a: float = float(q) * PI * 0.5 + 0.18
					var end_a: float = float(q + 1) * PI * 0.5 - 0.18
					draw_arc(c, r, start_a, end_a, 14, col, 2.0, true)
			RangedWeaponData.ReticleType.PISTOL_COMPACT:
				draw_circle(c, 1.8, col)
				draw_line(c + Vector2(-10, 0), c + Vector2(-4, 0), col, 2.0)
				draw_line(c + Vector2(4, 0), c + Vector2(10, 0), col, 2.0)
				draw_line(c + Vector2(0, 5), c + Vector2(0, 11), col, 2.0)
			RangedWeaponData.ReticleType.SNIPER_SCOPE:
				draw_circle(c, 1.8, Color(1.0, 0.35, 0.3, 0.95))
				draw_line(c + Vector2(-44, 0), c + Vector2(-5, 0), col, 1.5)
				draw_line(c + Vector2(5, 0), c + Vector2(44, 0), col, 1.5)
				draw_line(c + Vector2(0, -44), c + Vector2(0, -5), col, 1.5)
				draw_line(c + Vector2(0, 5), c + Vector2(0, 44), col, 1.5)
				draw_line(c + Vector2(-5, 14), c + Vector2(5, 14), col, 1.5)
				draw_line(c + Vector2(-4, 26), c + Vector2(4, 26), col, 1.5)
			RangedWeaponData.ReticleType.BOW_CROSSHAIR:
				draw_circle(c, 1.8, Color(0.75, 1.0, 0.72, 0.95))
				draw_line(c + Vector2(-12, 8), c, col, 1.8)
				draw_line(c + Vector2(12, 8), c, col, 1.8)
				draw_line(c + Vector2(-7, 14), c + Vector2(7, 14), col, 1.5)
				draw_line(c + Vector2(-5, 22), c + Vector2(5, 22), col, 1.5)
			RangedWeaponData.ReticleType.SMG_COMPACT_CROSS:
				draw_circle(c, 2.0, col)
				draw_arc(c, 16.0, -0.55, 0.55, 8, col, 2.0, true)
				draw_arc(c, 16.0, PI - 0.55, PI + 0.55, 8, col, 2.0, true)
				draw_line(c + Vector2(0, -13), c + Vector2(0, -6), col, 1.8)

	if hit_flash > 0.0:
		var hcol := Color(1.0, 0.32, 0.22, clampf(hit_flash, 0.0, 1.0))
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				draw_line(c + Vector2(sx * 5.0, sy * 5.0), c + Vector2(sx * 11.0, sy * 11.0), hcol, 2.2)
