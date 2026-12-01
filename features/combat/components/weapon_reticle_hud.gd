class_name WeaponReticleHud
extends CanvasLayer

## HUD de combate realista oscuro:
## - Mira dinámica según las 6 familias de armas al apuntar con clic derecho.
## - Placa táctica inferior izquierda con textura metálica, barras HP/Stamina, contador de munición y botiquines.
## - Banner superior centrado para notificaciones tácticas y feedback melee.
## - Brújula táctica superior vinculada a la cámara 3D activa.


class CompassBar extends Control:
	var yaw_deg: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.04, 0.048, 0.72), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.36, 0.25, 0.85), false, 1.0)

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
			var col: Color = Color(0.95, 0.80, 0.42, 0.96) if is_major else Color(0.72, 0.74, 0.72, 0.78)
			draw_line(Vector2(x, 2.0), Vector2(x, 7.0 if is_major else 5.0), col, 1.5)
			draw_string(font, Vector2(x - 12.0, 21.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

		# Puntero central
		draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), Color(0.96, 0.78, 0.34, 0.65), 1.4)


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


var _reticle_canvas: ReticleCanvas
var _compass_bar: CompassBar
var _hp_bar: ProgressBar
var _hp_num_label: Label
var _stamina_bar: ProgressBar
var _ammo_main_label: Label
var _ammo_sub_label: Label
var _medkit_label: Label
var _weapon_label: Label
var _mode_label: Label
var _melee_event_panel: PanelContainer
var _melee_event_label: Label
var _melee_event_timer: float = 0.0
var _notify_panel: PanelContainer
var _notify_label: Label
var _notify_timer: float = 0.0
var _last_hp: float = -1.0
var _last_entity_id: StringName = &""


func _ready() -> void:
	layer = 10
	_build_reticle()
	_build_compass()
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


func _build_compass() -> void:
	_compass_bar = CompassBar.new()
	_compass_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass_bar.offset_left = -160
	_compass_bar.offset_top = 12
	_compass_bar.offset_right = 160
	_compass_bar.offset_bottom = 38
	_compass_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_compass_bar)


func _build_status_panel() -> void:
	var outer_plate := PanelContainer.new()
	outer_plate.theme = DarkThemeFactory.get_survival_theme()
	outer_plate.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	outer_plate.offset_left = 18
	outer_plate.offset_top = -148
	outer_plate.offset_right = 504
	outer_plate.offset_bottom = -18
	outer_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_plate.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_textured_style(DarkThemeFactory.TEX_HUD_PLATE_BG, Color(0.50, 0.51, 0.54, 0.95), 4)
	)
	add_child(outer_plate)

	var inner := PanelContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.74, Color(0.46, 0.39, 0.27, 0.94), 10)
	)
	outer_plate.add_child(inner)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	inner.add_child(vbox)

	# Fila superior: emblema + modo + botiquín
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SURVIVAL_CREST)
	crest.custom_minimum_size = Vector2(24, 24)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(crest)

	_mode_label = Label.new()
	_mode_label.text = "MODO: EXPLORACIÓN / MELEE"
	_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_label.add_theme_font_size_override("font_size", 12)
	_mode_label.modulate = Color(0.92, 0.80, 0.46, 1.0)
	top_row.add_child(_mode_label)

	_medkit_label = Label.new()
	_medkit_label.text = "BOTIQUÍN [H]: 0"
	_medkit_label.add_theme_font_size_override("font_size", 12)
	_medkit_label.modulate = Color(0.58, 0.88, 0.64, 1.0)
	top_row.add_child(_medkit_label)

	# Fila central: Barras HP/Stamina (izq) + Lectura de munición (der)
	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 12)
	vbox.add_child(mid_row)

	var bars_col := VBoxContainer.new()
	bars_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars_col.add_theme_constant_override("separation", 5)
	mid_row.add_child(bars_col)

	var hp_line := HBoxContainer.new()
	hp_line.add_theme_constant_override("separation", 6)
	bars_col.add_child(hp_line)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.custom_minimum_size = Vector2(220, 15)
	DarkThemeFactory.style_progress_bar(_hp_bar, Color(0.66, 0.16, 0.16, 0.96))
	hp_line.add_child(_hp_bar)

	_hp_num_label = Label.new()
	_hp_num_label.text = "100/100"
	_hp_num_label.custom_minimum_size = Vector2(64, 0)
	_hp_num_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hp_num_label.add_theme_font_size_override("font_size", 12)
	hp_line.add_child(_hp_num_label)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(0, 9)
	DarkThemeFactory.style_progress_bar(_stamina_bar, Color(0.76, 0.58, 0.22, 0.96))
	bars_col.add_child(_stamina_bar)

	var ammo_card := PanelContainer.new()
	ammo_card.custom_minimum_size = Vector2(128, 0)
	ammo_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.86, Color(0.38, 0.34, 0.26, 0.90), 6)
	)
	mid_row.add_child(ammo_card)

	var ammo_v := VBoxContainer.new()
	ammo_v.add_theme_constant_override("separation", 0)
	ammo_card.add_child(ammo_v)

	_ammo_main_label = Label.new()
	_ammo_main_label.text = "30 / 30"
	_ammo_main_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_main_label.add_theme_font_size_override("font_size", 19)
	_ammo_main_label.modulate = Color(0.96, 0.92, 0.76, 1.0)
	ammo_v.add_child(_ammo_main_label)

	_ammo_sub_label = Label.new()
	_ammo_sub_label.text = "RES: --"
	_ammo_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ammo_sub_label.add_theme_font_size_override("font_size", 11)
	_ammo_sub_label.modulate = Color(0.72, 0.74, 0.72, 1.0)
	ammo_v.add_child(_ammo_sub_label)

	# Fila inferior: Armas equipadas
	_weapon_label = Label.new()
	_weapon_label.text = "Melee [V]: Palanca  |  Fuego [1-6/Tab]: Rifle de Asalto"
	_weapon_label.add_theme_font_size_override("font_size", 12)
	_weapon_label.modulate = Color(0.84, 0.85, 0.82, 1.0)
	vbox.add_child(_weapon_label)


func _build_melee_feedback() -> void:
	_melee_event_panel = PanelContainer.new()
	_melee_event_panel.theme = DarkThemeFactory.get_survival_theme()
	_melee_event_panel.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_panel.offset_left = -165
	_melee_event_panel.offset_top = 42
	_melee_event_panel.offset_right = 165
	_melee_event_panel.offset_bottom = 76
	_melee_event_panel.visible = false
	_melee_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.84, Color(0.82, 0.48, 0.18, 0.94), 6)
	)
	add_child(_melee_event_panel)

	_melee_event_label = Label.new()
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.add_theme_font_size_override("font_size", 14)
	_melee_event_label.modulate = Color(1.0, 0.84, 0.36, 1.0)
	_melee_event_panel.add_child(_melee_event_label)

	_notify_panel = PanelContainer.new()
	_notify_panel.theme = DarkThemeFactory.get_survival_theme()
	_notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notify_panel.offset_left = -280
	_notify_panel.offset_top = 56
	_notify_panel.offset_right = 280
	_notify_panel.offset_bottom = 92
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notify_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.88, Color(0.76, 0.62, 0.28, 0.95), 8)
	)
	add_child(_notify_panel)

	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.add_theme_font_size_override("font_size", 13)
	_notify_label.modulate = Color(0.96, 0.90, 0.66, 1.0)
	_notify_panel.add_child(_notify_label)


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and _compass_bar != null:
		var fwd: Vector3 = -cam.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			var ang: float = rad_to_deg(atan2(fwd.x, -fwd.z))
			_compass_bar.yaw_deg = fposmod(ang, 360.0)
			_compass_bar.queue_redraw()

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
			_melee_event_panel.visible = false
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			_notify_panel.visible = false


func _on_system_notification(message: String) -> void:
	_notify_label.text = message
	_notify_panel.visible = true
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
	_melee_event_panel.visible = true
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
	_hp_num_label.text = "%.0f/%.0f" % [hp, max_hp]
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	# Extraer reserva y botiquines si vienen formateados en ranged_name
	var clean_weapon: String = ranged_name
	var res_txt: String = "--"
	var med_txt: String = "--"
	var bracket_idx: int = ranged_name.find(" [Res:")
	if bracket_idx != -1:
		clean_weapon = ranged_name.substr(0, bracket_idx)
		var tail: String = ranged_name.substr(bracket_idx + 6).trim_suffix("]")
		var parts: PackedStringArray = tail.split(" | Botq[H]:")
		if parts.size() >= 1:
			res_txt = parts[0].strip_edges()
		if parts.size() >= 2:
			med_txt = parts[1].strip_edges()

	_mode_label.text = ("MODO: APUNTANDO (%s)" % clean_weapon.to_upper()) if is_aiming else "MODO: EXPLORACIÓN / MELEE"
	_mode_label.modulate = Color(0.98, 0.84, 0.42, 1.0) if is_aiming else Color(0.76, 0.80, 0.74, 1.0)

	_ammo_main_label.text = "RECARGA" if reloading else "%d / %d" % [ammo, max_ammo]
	_ammo_main_label.modulate = Color(0.95, 0.70, 0.28, 1.0) if reloading else Color(0.96, 0.92, 0.78, 1.0)
	_ammo_sub_label.text = "RESERVA: %s" % res_txt
	_medkit_label.text = "BOTIQUÍN [H]: %s" % med_txt
	_weapon_label.text = "Melee [V]: %s   |   Fuego [1-6/Tab]: %s" % [melee_name, clean_weapon]
