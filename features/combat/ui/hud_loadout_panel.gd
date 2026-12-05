class_name HudLoadoutPanel
extends VBoxContainer

## Bloque inferior derecho ultra-minimalista del HUD de combate (PC AAA, sin cajas ni marcos):
## silueta de arma activa, contador limpio de munición, micro-barra de recarga y estado táctico compacto
## con un único indicador `[Q]` para expandir la rueda radial.

var _ranged_icon: TextureRect
var _reload_icon: TextureRect
var _melee_icon: TextureRect
var _ammo_main_label: Label
var _ammo_sub_label: Label
var _slot_index_label: Label
var _reload_progress_bar: ProgressBar
var _medkit_label: Label
var _stance_icon: TextureRect
var _light_icon: TextureRect
var _dodge_icon: TextureRect
var _dodge_bar: ProgressBar
var _radial_hint_chip: HBoxContainer

var _show_hints: bool = true
var _has_multiple_melee: bool = false
var _last_slot_count: int = 1


func _init() -> void:
	size_flags_vertical = Control.SIZE_SHRINK_END
	size_flags_horizontal = Control.SIZE_SHRINK_END
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	# 1. Fila principal: munición limpia + silueta del arma a distancia
	var ranged_row := HBoxContainer.new()
	ranged_row.alignment = BoxContainer.ALIGNMENT_END
	ranged_row.add_theme_constant_override("separation", 10)
	ranged_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ranged_row)

	_reload_icon = TextureRect.new()
	_reload_icon.texture = UiIcons.get_icon(&"action_reset", 28)
	_reload_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_reload_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reload_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reload_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reload_icon.modulate = UiPalette.ACCENT_CRIMSON
	_reload_icon.visible = false
	_reload_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(_reload_icon)

	var ammo_stack := HBoxContainer.new()
	ammo_stack.add_theme_constant_override("separation", 5)
	ammo_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ammo_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(ammo_stack)

	_ammo_main_label = _make_outlined_label("30", 28, UiPalette.TEXT_TITLE, 4)
	ammo_stack.add_child(_ammo_main_label)

	_ammo_sub_label = _make_outlined_label("/ 90", 13, Color(0.74, 0.78, 0.84, 0.88), 3)
	_ammo_sub_label.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_stack.add_child(_ammo_sub_label)

	_slot_index_label = _make_outlined_label("", 10, UiPalette.TEXT_SECONDARY, 2)
	_slot_index_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_slot_index_label.visible = false
	ranged_row.add_child(_slot_index_label)

	_ranged_icon = TextureRect.new()
	_ranged_icon.custom_minimum_size = Vector2(64.0, 32.0)
	_ranged_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ranged_icon.texture = DarkThemeFactory.get_weapon_icon(&"assault_rifle")
	_ranged_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(_ranged_icon)

	# 2. Micro-barra de recarga (solo visible durante recarga)
	_reload_progress_bar = ProgressBar.new()
	_reload_progress_bar.min_value = 0.0
	_reload_progress_bar.max_value = 1.0
	_reload_progress_bar.value = 0.0
	_reload_progress_bar.show_percentage = false
	_reload_progress_bar.custom_minimum_size = Vector2(180.0, 2.0)
	_reload_progress_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_reload_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_progress_bar.visible = false
	var rb_bg := StyleBoxFlat.new()
	rb_bg.bg_color = Color(0.08, 0.09, 0.11, 0.65)
	var rb_fill := StyleBoxFlat.new()
	rb_fill.bg_color = UiPalette.ACCENT_CRIMSON
	_reload_progress_bar.add_theme_stylebox_override("background", rb_bg)
	_reload_progress_bar.add_theme_stylebox_override("fill", rb_fill)
	add_child(_reload_progress_bar)

	# 3. Tira inferior minimalista: melee, botiquín, postura activa y atajo único [Q]
	var sub_row := HBoxContainer.new()
	sub_row.alignment = BoxContainer.ALIGNMENT_END
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub_row)

	_melee_icon = TextureRect.new()
	_melee_icon.custom_minimum_size = Vector2(18.0, 18.0)
	_melee_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_icon.texture = DarkThemeFactory.get_weapon_icon(&"crowbar")
	_melee_icon.modulate = Color(0.88, 0.90, 0.94, 0.86)
	_melee_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(_melee_icon)

	var med_chip := HBoxContainer.new()
	med_chip.add_theme_constant_override("separation", 4)
	med_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(med_chip)

	var med_icon := TextureRect.new()
	med_icon.custom_minimum_size = Vector2(15.0, 15.0)
	med_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	med_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	med_icon.texture = DarkThemeFactory.get_item_icon(&"medkit")
	med_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_chip.add_child(med_icon)

	_medkit_label = _make_outlined_label("0", 12, Color(0.64, 0.90, 0.68, 0.96), 3)
	med_chip.add_child(_medkit_label)

	_stance_icon = TextureRect.new()
	_stance_icon.texture = UiIcons.get_icon(&"stance_stand", 28)
	_stance_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_stance_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stance_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stance_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stance_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(_stance_icon)

	_light_icon = TextureRect.new()
	_light_icon.texture = UiIcons.get_icon(&"stance_flashlight", 28)
	_light_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_light_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_light_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_light_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_light_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(_light_icon)

	var dodge_chip := HBoxContainer.new()
	dodge_chip.add_theme_constant_override("separation", 4)
	dodge_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(dodge_chip)

	_dodge_icon = TextureRect.new()
	_dodge_icon.texture = UiIcons.get_icon(&"stat_dodge", 24)
	_dodge_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_dodge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dodge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dodge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dodge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dodge_chip.add_child(_dodge_icon)

	_dodge_bar = ProgressBar.new()
	_dodge_bar.min_value = 0.0
	_dodge_bar.max_value = 1.0
	_dodge_bar.value = 1.0
	_dodge_bar.show_percentage = false
	_dodge_bar.custom_minimum_size = Vector2(22.0, 3.0)
	_dodge_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dodge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dodge_bar.visible = false
	dodge_chip.add_child(_dodge_bar)

	_radial_hint_chip = UiChrome.make_keycap_hint("Q", "Rueda")
	sub_row.add_child(_radial_hint_chip)

	_apply_hint_visibility()


func _make_outlined_label(text_val: String, font_sz: int, col: Color, outline_sz: int) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	DarkThemeFactory.apply_text_outline(lbl, outline_sz)
	return lbl


func set_hints_visible(show_hints: bool) -> void:
	_show_hints = show_hints
	_apply_hint_visibility()


func _apply_hint_visibility() -> void:
	if _radial_hint_chip != null:
		_radial_hint_chip.visible = _show_hints


func set_melee_hint_visible(visible_hint: bool) -> void:
	_has_multiple_melee = visible_hint


func update_weapon_icons(ranged_id: StringName, melee_id: StringName, allow_clear_ranged: bool = false) -> void:
	if _ranged_icon != null:
		if ranged_id != &"":
			var r_tex: Texture2D = DarkThemeFactory.get_weapon_icon(ranged_id)
			if r_tex != null:
				_ranged_icon.texture = r_tex
			_ranged_icon.modulate = Color.WHITE
			_ranged_icon.visible = true
		elif allow_clear_ranged:
			_ranged_icon.texture = UiIcons.get_icon(&"slot_ranged", 48)
			_ranged_icon.modulate = UiPalette.ICON_GHOST
			_ranged_icon.visible = true
	if _melee_icon != null and melee_id != &"":
		var m_tex: Texture2D = DarkThemeFactory.get_weapon_icon(melee_id)
		if m_tex != null:
			_melee_icon.texture = m_tex


func update_combat_readout(
	_stamina: float,
	_max_stamina: float,
	ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	ranged_id: StringName,
	melee_id: StringName,
	max_ammo: int = 0,
	reload_progress: float = 0.0,
	active_ranged_slot: int = 0
) -> void:
	_last_slot_count = ranged_slot_count

	var show_reload: bool = reloading and ranged_slot_count > 0
	if _reload_icon != null:
		_reload_icon.visible = show_reload
	if _reload_progress_bar != null:
		_reload_progress_bar.visible = show_reload
		_reload_progress_bar.value = clampf(reload_progress, 0.0, 1.0)

	if _ammo_main_label != null:
		if ranged_slot_count <= 0:
			_ammo_main_label.text = "—"
			_ammo_main_label.add_theme_color_override("font_color", UiPalette.TEXT_MUTED)
			_ammo_sub_label.text = ""
			if _slot_index_label != null:
				_slot_index_label.visible = false
		else:
			_ammo_main_label.text = "%d" % ammo
			var ammo_col: Color = UiPalette.TEXT_TITLE
			if reloading:
				ammo_col = UiPalette.ACCENT_CRIMSON
			elif ammo <= 0:
				ammo_col = UiPalette.STATUS_DANGER
			elif max_ammo > 0 and float(ammo) / float(max_ammo) <= 0.25:
				ammo_col = UiPalette.STATUS_WARN
			_ammo_main_label.add_theme_color_override("font_color", ammo_col)

			_ammo_sub_label.text = "/ %d" % reserve_ammo
			_ammo_sub_label.add_theme_color_override(
				"font_color",
				UiPalette.STATUS_DANGER if reserve_ammo <= 0 else Color(0.72, 0.76, 0.82, 0.86)
			)

			if _slot_index_label != null:
				if ranged_slot_count > 1 and active_ranged_slot >= 0:
					_slot_index_label.text = "[%d/%d]" % [active_ranged_slot + 1, ranged_slot_count]
					_slot_index_label.visible = true
				else:
					_slot_index_label.visible = false

	_apply_hint_visibility()
	if _medkit_label != null:
		_medkit_label.text = "×%d" % medkits
		_medkit_label.add_theme_color_override(
			"font_color",
			Color(0.64, 0.90, 0.68, 0.96) if medkits > 0 else UiPalette.TEXT_MUTED
		)
	update_weapon_icons(ranged_id, melee_id, ranged_slot_count <= 0)


func update_stance(is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
	if _stance_icon != null:
		_stance_icon.texture = UiIcons.get_icon(&"stance_crouch" if is_crouching else &"stance_stand", 28)
		_stance_icon.modulate = Color(0.56, 0.88, 0.92, 0.96) if is_crouching else Color(0.68, 0.72, 0.78, 0.55)
	if _light_icon != null:
		_light_icon.modulate = Color(0.98, 0.86, 0.44, 0.98) if flashlight_on else Color(0.42, 0.45, 0.50, 0.42)
	if _dodge_icon != null and _dodge_bar != null:
		var ready: bool = dodge_ready_ratio >= 0.999
		_dodge_icon.modulate = Color(0.74, 0.92, 0.62, 0.82) if ready else UiPalette.ACCENT_CRIMSON
		_dodge_bar.visible = not ready
		_dodge_bar.value = clampf(dodge_ready_ratio, 0.0, 1.0)
