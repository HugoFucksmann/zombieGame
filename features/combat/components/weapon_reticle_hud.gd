class_name WeaponReticleHud
extends CanvasLayer

## HUD minimalista y realista oscuro:
## - Mira dinámica según las 6 familias de armas al apuntar con clic derecho.
## - Retratos circulares en esquina inferior izquierda (activo + acompañantes) con aro radial de vida alrededor.
## - Bloque compacto de arma activa (icono + cargador/reserva), stamina, melee y botiquines.
## - Brújula táctica superior sutil y banner centrado para eventos/notificaciones.


var _reticle_canvas: HudReticleCanvas
var _compass_bar: HudCompassBar
var _squad_row: SquadPortraitRow
var _stamina_bar: ProgressBar
var _ranged_icon: TextureRect
var _melee_icon: TextureRect
var _ammo_main_label: Label
var _ammo_sub_label: Label
var _melee_hint_label: Label
var _medkit_label: Label
var _slot_hint_label: Label
var _stance_label: Label
var _light_label: Label
var _dodge_label: Label
var _melee_event_panel: PanelContainer
var _melee_event_label: Label
var _melee_event_timer: float = 0.0
var _notify_panel: PanelContainer
var _notify_label: Label
var _notify_timer: float = 0.0

var _last_hp: float = -1.0
var _last_entity_id: StringName = &""
var _weapon_name_to_id: Dictionary = {} # String -> StringName
var _melee_count_by_char: Dictionary = {} # char_id -> int


func _ready() -> void:
	layer = 10
	for rw: RangedWeaponData in GameDataCatalog.load_ranged_weapons():
		if not rw.display_name.is_empty():
			_weapon_name_to_id[rw.display_name] = rw.weapon_id
	for mw: MeleeWeaponData in GameDataCatalog.load_melee_weapons():
		if not mw.display_name.is_empty():
			_weapon_name_to_id[mw.display_name] = mw.weapon_id
	for wid: StringName in GameDataCatalog.WEAPON_DISPLAY_NAMES.keys():
		var disp: String = str(GameDataCatalog.WEAPON_DISPLAY_NAMES[wid])
		if not _weapon_name_to_id.has(disp):
			_weapon_name_to_id[disp] = wid

	_build_reticle()
	_build_compass()
	_build_minimal_hud()
	_build_melee_feedback()

	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.damage_requested.connect(_on_damage_requested)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.combat_hud_updated.connect(_on_combat_hud_updated)
	EventBus.player_stance_updated.connect(_on_player_stance_updated)
	EventBus.system_notification.connect(_on_system_notification)

	EventBus.character_recruited.connect(_on_character_recruited)
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.expedition_squad_changed.connect(_on_expedition_squad_changed)
	EventBus.companion_order_changed.connect(_on_companion_order_changed)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _build_reticle() -> void:
	_reticle_canvas = HudReticleCanvas.new()
	_reticle_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle_canvas)


func _build_compass() -> void:
	_compass_bar = HudCompassBar.new()
	_compass_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass_bar.offset_left = -165
	_compass_bar.offset_top = 10
	_compass_bar.offset_right = 165
	_compass_bar.offset_bottom = 34
	_compass_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_compass_bar)


func _build_minimal_hud() -> void:
	var root := HBoxContainer.new()
	root.theme = DarkThemeFactory.get_survival_theme()
	root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	root.offset_left = 22
	root.offset_top = -128
	root.offset_right = 580
	root.offset_bottom = -20
	root.add_theme_constant_override("separation", 16)
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Círculos de retrato con aro radial de vida (activo + acompañantes)
	_squad_row = SquadPortraitRow.new()
	root.add_child(_squad_row)

	# 2. Bloque minimalista de arma activa, munición, stamina y consumibles
	var gear_col := VBoxContainer.new()
	gear_col.size_flags_vertical = Control.SIZE_SHRINK_END
	gear_col.add_theme_constant_override("separation", 5)
	gear_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gear_col)

	var ranged_row := HBoxContainer.new()
	ranged_row.add_theme_constant_override("separation", 10)
	ranged_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(ranged_row)

	_ranged_icon = TextureRect.new()
	_ranged_icon.custom_minimum_size = Vector2(64, 34)
	_ranged_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ranged_icon.texture = DarkThemeFactory.get_weapon_icon(&"assault_rifle")
	_ranged_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(_ranged_icon)

	var ammo_stack := HBoxContainer.new()
	ammo_stack.add_theme_constant_override("separation", 4)
	ammo_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ammo_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(ammo_stack)

	_ammo_main_label = Label.new()
	_ammo_main_label.text = "30"
	_ammo_main_label.add_theme_font_size_override("font_size", 24)
	_ammo_main_label.add_theme_color_override("font_color", Color(0.97, 0.94, 0.84, 1.0))
	DarkThemeFactory.apply_text_outline(_ammo_main_label, 4)
	ammo_stack.add_child(_ammo_main_label)

	_ammo_sub_label = Label.new()
	_ammo_sub_label.text = "/ 90"
	_ammo_sub_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_ammo_sub_label.add_theme_font_size_override("font_size", 13)
	_ammo_sub_label.add_theme_color_override("font_color", Color(0.76, 0.78, 0.74, 0.94))
	DarkThemeFactory.apply_text_outline(_ammo_sub_label, 3)
	ammo_stack.add_child(_ammo_sub_label)

	_slot_hint_label = Label.new()
	_slot_hint_label.text = "[1/Tab]"
	_slot_hint_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_slot_hint_label.add_theme_font_size_override("font_size", 10)
	_slot_hint_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.66, 0.80))
	DarkThemeFactory.apply_text_outline(_slot_hint_label, 2)
	ranged_row.add_child(_slot_hint_label)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(168, 6)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DarkThemeFactory.style_progress_bar(_stamina_bar, Color(0.84, 0.64, 0.24, 0.96))
	gear_col.add_child(_stamina_bar)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(sub_row)

	var melee_chip := HBoxContainer.new()
	melee_chip.add_theme_constant_override("separation", 5)
	melee_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(melee_chip)

	_melee_icon = TextureRect.new()
	_melee_icon.custom_minimum_size = Vector2(22, 22)
	_melee_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_icon.texture = DarkThemeFactory.get_weapon_icon(&"crowbar")
	_melee_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	melee_chip.add_child(_melee_icon)

	_melee_hint_label = Label.new()
	_melee_hint_label.text = "[V]"
	_melee_hint_label.visible = false
	_melee_hint_label.add_theme_font_size_override("font_size", 11)
	_melee_hint_label.add_theme_color_override("font_color", Color(0.84, 0.85, 0.82, 0.92))
	DarkThemeFactory.apply_text_outline(_melee_hint_label, 3)
	melee_chip.add_child(_melee_hint_label)

	var med_chip := HBoxContainer.new()
	med_chip.add_theme_constant_override("separation", 5)
	med_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(med_chip)

	var med_icon := TextureRect.new()
	med_icon.custom_minimum_size = Vector2(20, 20)
	med_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	med_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	med_icon.texture = DarkThemeFactory.get_item_icon(&"medkit")
	med_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_chip.add_child(med_icon)

	_medkit_label = Label.new()
	_medkit_label.text = "0 [H]"
	_medkit_label.add_theme_font_size_override("font_size", 11)
	_medkit_label.add_theme_color_override("font_color", Color(0.64, 0.90, 0.68, 0.96))
	DarkThemeFactory.apply_text_outline(_medkit_label, 3)
	med_chip.add_child(_medkit_label)

	var stance_row := HBoxContainer.new()
	stance_row.add_theme_constant_override("separation", 10)
	stance_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(stance_row)

	_stance_label = Label.new()
	_stance_label.text = "DE PIE [Ctrl]"
	_stance_label.add_theme_font_size_override("font_size", 10)
	_stance_label.add_theme_color_override("font_color", Color(0.76, 0.78, 0.74, 0.85))
	DarkThemeFactory.apply_text_outline(_stance_label, 2)
	stance_row.add_child(_stance_label)

	_light_label = Label.new()
	_light_label.text = "LINTERNA ON [T]"
	_light_label.add_theme_font_size_override("font_size", 10)
	_light_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56, 0.96))
	DarkThemeFactory.apply_text_outline(_light_label, 2)
	stance_row.add_child(_light_label)

	_dodge_label = Label.new()
	_dodge_label.text = "ESQUIVE LISTO [Espacio]"
	_dodge_label.add_theme_font_size_override("font_size", 10)
	_dodge_label.add_theme_color_override("font_color", Color(0.74, 0.92, 0.62, 0.95))
	DarkThemeFactory.apply_text_outline(_dodge_label, 2)
	stance_row.add_child(_dodge_label)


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
		DarkThemeFactory.make_sub_panel_style(6, Color(1.0, 0.86, 0.72, 0.94))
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
	_notify_panel.offset_left = -260
	_notify_panel.offset_top = 44
	_notify_panel.offset_right = 260
	_notify_panel.offset_bottom = 78
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notify_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(8, Color(0.94, 0.92, 0.86, 0.94))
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


func _on_character_recruited(char_id: StringName, _community_id: StringName, class_id: StringName) -> void:
	_squad_row.register_class(char_id, class_id)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_squad_row.set_active(new_active_id)
	_refresh_melee_hint(new_active_id)


func _on_expedition_squad_changed(_community_id: StringName, active_id: StringName, companion_ids: Array[StringName]) -> void:
	_squad_row.set_squad(active_id, companion_ids)


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	_squad_row.set_order(char_id, order_id)


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	_squad_row.set_vitals(char_id, current_hp, max_hp)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, _ranged_slot_idx: int = -1) -> void:
	if _is_active_or_unset(char_id):
		_update_weapon_icons(ranged_id, melee_id, true)


func _on_character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary) -> void:
	if loadout_snapshot.has("melee_slot_weapon_ids"):
		var raw_melee: Variant = loadout_snapshot["melee_slot_weapon_ids"]
		if raw_melee is Array:
			_melee_count_by_char[char_id] = (raw_melee as Array).size()
	if _is_active_or_unset(char_id):
		var r_id: StringName = StringName(str(loadout_snapshot.get("equipped_ranged_id", &"")))
		var m_id: StringName = StringName(str(loadout_snapshot.get("equipped_melee_id", &"")))
		_update_weapon_icons(r_id, m_id, true)
		_refresh_melee_hint(char_id)


func _refresh_melee_hint(char_id: StringName) -> void:
	if _melee_hint_label == null:
		return
	_melee_hint_label.visible = int(_melee_count_by_char.get(char_id, 1)) > 1


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_melee_count_by_char.erase(dead_id)
	_squad_row.remove_character(dead_id)


func _on_world_state_reset() -> void:
	_melee_count_by_char.clear()
	_squad_row.clear_all()
	_last_hp = -1.0
	_last_entity_id = &""
	if _melee_hint_label != null:
		_melee_hint_label.visible = false
	if _reticle_canvas != null:
		_reticle_canvas.is_aiming = false
		_reticle_canvas.is_reloading = false
		_reticle_canvas.hit_flash = 0.0
		_reticle_canvas.damage_vignette = 0.0
		_reticle_canvas.queue_redraw()


## True si el ID es el del personaje que controla el jugador (el que emite `combat_hud_updated`);
## mientras no se conozca, se usa el personaje activo del retrato.
func _is_player_entity(entity_id: StringName) -> bool:
	if _last_entity_id != &"":
		return entity_id == _last_entity_id
	return _is_active_or_unset(entity_id)


func _is_active_or_unset(char_id: StringName) -> bool:
	var active: StringName = _squad_row.get_active_char_id()
	return active == &"" or char_id == active


func _update_weapon_icons(ranged_id: StringName, melee_id: StringName, allow_clear_ranged: bool = false) -> void:
	if ranged_id != &"":
		var r_tex: Texture2D = DarkThemeFactory.get_weapon_icon(ranged_id)
		if r_tex != null:
			_ranged_icon.texture = r_tex
		_ranged_icon.visible = true
	elif allow_clear_ranged:
		_ranged_icon.visible = false
	if melee_id != &"":
		var m_tex: Texture2D = DarkThemeFactory.get_weapon_icon(melee_id)
		if m_tex != null:
			_melee_icon.texture = m_tex


func _on_system_notification(message: String) -> void:
	_notify_label.text = message
	_notify_panel.visible = true
	_notify_timer = 2.6


func _on_aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int) -> void:
	# La mira es del personaje activo: los acompañantes también emiten este evento al apuntar
	# y no deben encender, apagar ni cambiar la mira del jugador.
	if not _is_player_entity(entity_id):
		return
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()
	if weapon_id != &"":
		_update_weapon_icons(weapon_id, &"")


## Marcador de impacto: solo cuando el golpe lo da el personaje activo (no los de acompañantes ni el daño recibido).
func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, _hit_pos: Vector3, _is_melee: bool) -> void:
	if amount <= 0.0 or target_id == source_id:
		return
	if source_id == &"" or not _is_player_entity(source_id):
		return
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
	_max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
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

	_squad_row.update_from_hud(p_entity_id, hp, max_hp)

	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	if ranged_slot_count <= 0:
		_ammo_main_label.text = "SIN ARMA"
		_ammo_main_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.66, 0.85))
		_ammo_sub_label.text = ""
		_slot_hint_label.text = ""
	else:
		_ammo_main_label.text = "RECARGA" if reloading else "%d" % ammo
		_ammo_main_label.add_theme_color_override(
			"font_color",
			Color(0.95, 0.70, 0.28, 1.0) if reloading else Color(0.97, 0.94, 0.84, 1.0)
		)
		_ammo_sub_label.text = "/ %d" % reserve_ammo
		_slot_hint_label.text = "[1/Tab]" if ranged_slot_count <= 1 else "[1-%d/Tab]" % ranged_slot_count

	_medkit_label.text = "%d [H]" % medkits
	var r_id: StringName = StringName(_weapon_name_to_id.get(ranged_name, &""))
	var m_id: StringName = StringName(_weapon_name_to_id.get(melee_name, &""))
	_update_weapon_icons(r_id, m_id, ranged_slot_count <= 0)


func _on_player_stance_updated(_p_entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
	if _stance_label != null:
		_stance_label.text = "SIGILO [Ctrl]" if is_crouching else "DE PIE [Ctrl]"
		_stance_label.add_theme_color_override(
			"font_color",
			Color(0.56, 0.88, 0.92, 0.96) if is_crouching else Color(0.76, 0.78, 0.74, 0.85)
		)
	if _light_label != null:
		_light_label.text = "LINTERNA ON [T]" if flashlight_on else "LINTERNA OFF [T]"
		_light_label.add_theme_color_override(
			"font_color",
			Color(0.98, 0.90, 0.56, 0.96) if flashlight_on else Color(0.56, 0.58, 0.60, 0.75)
		)
	if _dodge_label != null:
		if dodge_ready_ratio >= 0.999:
			_dodge_label.text = "ESQUIVE LISTO [Espacio]"
			_dodge_label.add_theme_color_override("font_color", Color(0.74, 0.92, 0.62, 0.95))
		else:
			_dodge_label.text = "ESQUIVE %d%%" % int(roundf(dodge_ready_ratio * 100.0))
			_dodge_label.add_theme_color_override("font_color", Color(0.86, 0.68, 0.34, 0.92))
