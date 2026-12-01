class_name WeaponReticleHud
extends CanvasLayer

## HUD de combate:
## - La mira aparece SOLO al apuntar/equipar el arma con clic derecho y cambia según las 6 familias de armas.
## - Muestra feedback de golpes melee especiales (desmembrado, derribado, muerte instantánea).
## - Muestra salud, stamina, arma melee y arma a distancia equipada.


class ReticleCanvas extends Control:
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
					# Mira de arco/ballesta: triángulo/chevron + marcas de distancia vertical
					draw_circle(c, 1.8, Color(0.75, 1.0, 0.72, 0.95))
					draw_line(c + Vector2(-12, 8), c, col, 1.8)
					draw_line(c + Vector2(12, 8), c, col, 1.8)
					draw_line(c + Vector2(-7, 14), c + Vector2(7, 14), col, 1.5)
					draw_line(c + Vector2(-5, 22), c + Vector2(5, 22), col, 1.5)
				RangedWeaponData.ReticleType.SMG_COMPACT_CROSS:
					# Mira de subfusil: paréntesis laterales dinámicos + punto
					draw_circle(c, 2.0, col)
					draw_arc(c, 16.0, -0.55, 0.55, 8, col, 2.0, true)
					draw_arc(c, 16.0, PI - 0.55, PI + 0.55, 8, col, 2.0, true)
					draw_line(c + Vector2(0, -13), c + Vector2(0, -6), col, 1.8)

		if hit_flash > 0.0:
			var hcol := Color(1.0, 0.32, 0.22, clampf(hit_flash, 0.0, 1.0))
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					draw_line(c + Vector2(sx * 5.0, sy * 5.0), c + Vector2(sx * 11.0, sy * 11.0), hcol, 2.2)


var _reticle_canvas: ReticleCanvas
var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar
var _weapon_label: Label
var _mode_label: Label
var _melee_event_label: Label
var _melee_event_timer: float = 0.0
var _notify_label: Label
var _notify_timer: float = 0.0
var _last_hp: float = -1.0
var _last_entity_id: StringName = &""


func _ready() -> void:
	layer = 10
	_build_reticle()
	_build_status_panel()
	_build_melee_feedback()

	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.combat_hud_updated.connect(_on_combat_hud_updated)
	EventBus.system_notification.connect(_on_system_notification)


func _build_reticle() -> void:
	_reticle_canvas = ReticleCanvas.new()
	_reticle_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle_canvas)


func _build_status_panel() -> void:
	var panel := PanelContainer.new()
	panel.theme = DarkThemeFactory.get_survival_theme()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 18
	panel.offset_top = -126
	panel.offset_right = 448
	panel.offset_bottom = -18
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	_mode_label = Label.new()
	_mode_label.text = "MODO: EXPLORACIÓN / MELEE"
	_mode_label.modulate = Color(0.86, 0.80, 0.62, 1.0)
	vbox.add_child(_mode_label)

	_weapon_label = Label.new()
	_weapon_label.text = "Melee: Palanca | Arma: Rifle de Asalto (30/30)"
	vbox.add_child(_weapon_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(390, 14)
	DarkThemeFactory.style_progress_bar(_hp_bar, Color(0.56, 0.14, 0.14, 0.96))
	vbox.add_child(_hp_bar)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(390, 9)
	DarkThemeFactory.style_progress_bar(_stamina_bar, Color(0.68, 0.54, 0.22, 0.95))
	vbox.add_child(_stamina_bar)


func _build_melee_feedback() -> void:
	_melee_event_label = Label.new()
	_melee_event_label.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_label.offset_left = -160
	_melee_event_label.offset_top = 42
	_melee_event_label.offset_right = 160
	_melee_event_label.offset_bottom = 72
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.modulate = Color(1.0, 0.82, 0.32, 1.0)
	_melee_event_label.visible = false
	_melee_event_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_melee_event_label)

	_notify_label = Label.new()
	_notify_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_notify_label.offset_top = 48
	_notify_label.offset_bottom = 78
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.modulate = Color(0.95, 0.92, 0.65, 1.0)
	_notify_label.visible = false
	_notify_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notify_label)


func _process(delta: float) -> void:
	var needs_redraw: bool = false
	if _reticle_canvas.hit_flash > 0.0:
		_reticle_canvas.hit_flash = maxf(0.0, _reticle_canvas.hit_flash - delta * 6.0)
		needs_redraw = true
	if _reticle_canvas.damage_vignette > 0.0:
		_reticle_canvas.damage_vignette = maxf(0.0, _reticle_canvas.damage_vignette - delta * 2.2)
		needs_redraw = true
	if _reticle_canvas.is_reloading:
		_reticle_canvas.reload_spin += delta * 6.8
		needs_redraw = true
	if needs_redraw:
		_reticle_canvas.queue_redraw()
	if _melee_event_timer > 0.0:
		_melee_event_timer -= delta
		if _melee_event_timer <= 0.0:
			_melee_event_label.visible = false
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			_notify_label.visible = false


func _on_system_notification(message: String) -> void:
	_notify_label.text = message
	_notify_label.visible = true
	_notify_timer = 2.6


func _on_aim_state_changed(_entity_id: StringName, is_aiming: bool, _weapon_id: StringName, reticle_type: int) -> void:
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()


func _on_hit_confirmed(_target_id: StringName, _amount: float, _killed: bool, _hit_pos: Vector3) -> void:
	_reticle_canvas.hit_flash = 1.0
	_reticle_canvas.queue_redraw()


func _on_melee_outcome_triggered(_target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, _hit_pos: Vector3) -> void:
	var tags: Array[String] = []
	if instant_kill:
		tags.append("¡MUERTE INSTANTÁNEA!")
	if dismembered:
		tags.append("¡DESMEMBRADO!")
	if knocked_down:
		tags.append("¡DERRIBADO!")
	if tags.is_empty():
		return
	_melee_event_label.text = " ".join(tags)
	_melee_event_label.visible = true
	_melee_event_timer = 1.1


func _on_combat_hud_updated(
	p_entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	max_ammo: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String
) -> void:
	if p_entity_id != _last_entity_id:
		_last_entity_id = p_entity_id
		_last_hp = hp
	elif _last_hp > hp + 0.5:
		_reticle_canvas.damage_vignette = 1.0
	_last_hp = hp

	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	_mode_label.text = ("MODO: APUNTANDO (%s)" % ranged_name.to_upper()) if is_aiming else "MODO: EXPLORACIÓN / MELEE"
	var reload_txt: String = " [RECARGANDO]" if reloading else ""
	_weapon_label.text = "Melee [V]: %s  |  Arma [1-6/Tab]: %s (%d/%d)%s" % [melee_name, ranged_name, ammo, max_ammo, reload_txt]
