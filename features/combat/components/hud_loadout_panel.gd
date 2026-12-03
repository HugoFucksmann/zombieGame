class_name HudLoadoutPanel
extends VBoxContainer

## Bloque inferior izquierdo del HUD de combate:
## muestra icono/munición del arma activa, barra de stamina, melee, botiquines y estado de postura/linterna/esquive.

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


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	size_flags_vertical = Control.SIZE_SHRINK_END
	add_theme_constant_override("separation", 5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var ranged_row := HBoxContainer.new()
	ranged_row.add_theme_constant_override("separation", 10)
	ranged_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ranged_row)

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

	_ammo_main_label = _make_outlined_label("30", 24, Color(0.97, 0.94, 0.84, 1.0), 4)
	ammo_stack.add_child(_ammo_main_label)

	_ammo_sub_label = _make_outlined_label("/ 90", 13, Color(0.76, 0.78, 0.74, 0.94), 3)
	_ammo_sub_label.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_stack.add_child(_ammo_sub_label)

	_slot_hint_label = _make_outlined_label("[1/Tab]", 10, Color(0.68, 0.70, 0.66, 0.80), 2)
	_slot_hint_label.size_flags_vertical = Control.SIZE_SHRINK_END
	ranged_row.add_child(_slot_hint_label)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(168, 6)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DarkThemeFactory.style_progress_bar(_stamina_bar, Color(0.84, 0.64, 0.24, 0.96))
	add_child(_stamina_bar)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sub_row)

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

	_melee_hint_label = _make_outlined_label("[V]", 11, Color(0.84, 0.85, 0.82, 0.92), 3)
	_melee_hint_label.visible = false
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

	_medkit_label = _make_outlined_label("0 [H]", 11, Color(0.64, 0.90, 0.68, 0.96), 3)
	med_chip.add_child(_medkit_label)

	var stance_row := HBoxContainer.new()
	stance_row.add_theme_constant_override("separation", 10)
	stance_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stance_row)

	_stance_label = _make_outlined_label("DE PIE [Ctrl]", 10, Color(0.76, 0.78, 0.74, 0.85), 2)
	stance_row.add_child(_stance_label)

	_light_label = _make_outlined_label("LINTERNA ON [T]", 10, Color(0.98, 0.90, 0.56, 0.96), 2)
	stance_row.add_child(_light_label)

	_dodge_label = _make_outlined_label("ESQUIVE LISTO [Espacio]", 10, Color(0.74, 0.92, 0.62, 0.95), 2)
	stance_row.add_child(_dodge_label)


func _make_outlined_label(text_val: String, font_sz: int, col: Color, outline_sz: int) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	DarkThemeFactory.apply_text_outline(lbl, outline_sz)
	return lbl


func set_melee_hint_visible(visible_hint: bool) -> void:
	if _melee_hint_label != null:
		_melee_hint_label.visible = visible_hint


func update_weapon_icons(ranged_id: StringName, melee_id: StringName, allow_clear_ranged: bool = false) -> void:
	if _ranged_icon != null:
		if ranged_id != &"":
			var r_tex: Texture2D = DarkThemeFactory.get_weapon_icon(ranged_id)
			if r_tex != null:
				_ranged_icon.texture = r_tex
			_ranged_icon.visible = true
		elif allow_clear_ranged:
			_ranged_icon.visible = false
	if _melee_icon != null and melee_id != &"":
		var m_tex: Texture2D = DarkThemeFactory.get_weapon_icon(melee_id)
		if m_tex != null:
			_melee_icon.texture = m_tex


func update_combat_readout(
	stamina: float,
	max_stamina: float,
	ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	ranged_id: StringName,
	melee_id: StringName
) -> void:
	if _stamina_bar != null:
		_stamina_bar.max_value = max_stamina
		_stamina_bar.value = stamina

	if _ammo_main_label != null:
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

	if _medkit_label != null:
		_medkit_label.text = "%d [H]" % medkits
	update_weapon_icons(ranged_id, melee_id, ranged_slot_count <= 0)


func update_stance(is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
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
