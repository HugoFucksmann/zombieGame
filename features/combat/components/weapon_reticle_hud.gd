class_name WeaponReticleHud
extends CanvasLayer

## HUD de combate:
## - La mira aparece SOLO al apuntar/equipar el arma con clic derecho y cambia según el tipo de arma.
## - Muestra salud, stamina, arma melee activa y arma de fuego equipada + munición.


class ReticleCanvas extends Control:
	var reticle_type: int = RangedWeaponData.ReticleType.CARBINE_CROSS
	var is_aiming: bool = false
	var hit_flash: float = 0.0

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		if is_aiming:
			var col := Color(0.96, 0.98, 0.94, 0.94)
			match reticle_type:
				RangedWeaponData.ReticleType.CARBINE_CROSS:
					# Cruz táctica de precisión + punto central
					draw_circle(c, 2.0, col)
					draw_line(c + Vector2(-15, 0), c + Vector2(-6, 0), col, 2.0)
					draw_line(c + Vector2(6, 0), c + Vector2(15, 0), col, 2.0)
					draw_line(c + Vector2(0, -15), c + Vector2(0, -6), col, 2.0)
					draw_line(c + Vector2(0, 6), c + Vector2(0, 15), col, 2.0)
				RangedWeaponData.ReticleType.SHOTGUN_CIRCLE:
					# Anillo segmentado ancho de dispersión + punto central
					draw_circle(c, 2.2, col)
					var r: float = 28.0
					for q: int in 4:
						var start_a: float = float(q) * PI * 0.5 + 0.18
						var end_a: float = float(q + 1) * PI * 0.5 - 0.18
						draw_arc(c, r, start_a, end_a, 14, col, 2.0, true)
				RangedWeaponData.ReticleType.PISTOL_COMPACT:
					# Mira compacta de 3 marcas + punto fino
					draw_circle(c, 1.8, col)
					draw_line(c + Vector2(-10, 0), c + Vector2(-4, 0), col, 2.0)
					draw_line(c + Vector2(4, 0), c + Vector2(10, 0), col, 2.0)
					draw_line(c + Vector2(0, 5), c + Vector2(0, 11), col, 2.0)
				RangedWeaponData.ReticleType.SNIPER_SCOPE:
					# Cruz larga de precisión con marcas de caída
					draw_circle(c, 1.6, Color(1.0, 0.35, 0.3, 0.95))
					draw_line(c + Vector2(-36, 0), c + Vector2(-5, 0), col, 1.5)
					draw_line(c + Vector2(5, 0), c + Vector2(36, 0), col, 1.5)
					draw_line(c + Vector2(0, -36), c + Vector2(0, -5), col, 1.5)
					draw_line(c + Vector2(0, 5), c + Vector2(0, 36), col, 1.5)
					draw_line(c + Vector2(-4, 14), c + Vector2(4, 14), col, 1.5)
					draw_line(c + Vector2(-3, 24), c + Vector2(3, 24), col, 1.5)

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
var _capture_hint: Label


func _ready() -> void:
	layer = 10
	_build_reticle()
	_build_status_panel()
	_build_controls_panel()

	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.combat_hud_updated.connect(_on_combat_hud_updated)


func _build_reticle() -> void:
	_reticle_canvas = ReticleCanvas.new()
	_reticle_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle_canvas)


func _build_status_panel() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 18
	panel.offset_top = -124
	panel.offset_right = 330
	panel.offset_bottom = -18
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	_mode_label = Label.new()
	_mode_label.text = "MODO: MELEE"
	vbox.add_child(_mode_label)

	_weapon_label = Label.new()
	_weapon_label.text = "Palanca | Carabina (30/30)"
	vbox.add_child(_weapon_label)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(280, 14)
	vbox.add_child(_hp_bar)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(280, 10)
	vbox.add_child(_stamina_bar)


func _build_controls_panel() -> void:
	_capture_hint = Label.new()
	_capture_hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_capture_hint.offset_left = -430
	_capture_hint.offset_top = 16
	_capture_hint.offset_right = -16
	_capture_hint.offset_bottom = 90
	_capture_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_capture_hint.text = "Click izq: Melee | Mantener click der: Apuntar y equipar arma\n1/2/3 o Tab: Cambiar arma | R: Recargar | Esc: Ratón"
	add_child(_capture_hint)


func _process(delta: float) -> void:
	if _reticle_canvas.hit_flash > 0.0:
		_reticle_canvas.hit_flash = maxf(0.0, _reticle_canvas.hit_flash - delta * 6.0)
		_reticle_canvas.queue_redraw()


func _on_aim_state_changed(_entity_id: StringName, is_aiming: bool, _weapon_id: StringName, reticle_type: int) -> void:
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()


func _on_hit_confirmed(_target_id: StringName, _amount: float, _killed: bool, _hit_pos: Vector3) -> void:
	_reticle_canvas.hit_flash = 1.0
	_reticle_canvas.queue_redraw()


func _on_combat_hud_updated(
	_entity_id: StringName,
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
	_hp_bar.max_value = max_hp
	_hp_bar.value = hp
	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	_mode_label.text = "MODO: APUNTANDO (%s)" % ranged_name.to_upper() if is_aiming else "MODO: EXPLORACIÓN / MELEE"
	var reload_txt: String = " [RECARGANDO]" if reloading else ""
	_weapon_label.text = "Melee: %s  |  Arma: %s (%d/%d)%s" % [melee_name, ranged_name, ammo, max_ammo, reload_txt]
