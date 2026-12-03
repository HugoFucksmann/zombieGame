class_name CharacterCreatorPanel
extends PanelContainer

## Pantalla inicial definitiva de creación del personaje principal:
## - Fondo atmosférico a pantalla completa con spotlight radial, grano y viñeta cinematográfica.
## - Lista táctica de clases, retrato circular vivo, armas iniciales y barras graduadas 4d6.

signal character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary)
signal continue_save_requested()


class VignetteOverlay extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.02, 0.025, 0.28), true)
		var bar_h: float = size.y * 0.11
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, bar_h)), Color(0.01, 0.012, 0.016, 0.36), true)
		draw_rect(Rect2(Vector2(0.0, size.y - bar_h), Vector2(size.x, bar_h)), Color(0.01, 0.012, 0.016, 0.44), true)


var _classes: Array[CharacterClassData] = []
var _selected_class_idx: int = 0
var _rolled_stats: Dictionary = {}

var _name_input: LineEdit
var _class_buttons: Array[Button] = []
var _class_badge: Label
var _class_role_pill: Label
var _class_portrait_ring: UiPortraitRing
var _ranged_preview_icon: TextureRect
var _melee_preview_icon: TextureRect
var _class_desc: Label
var _class_kit_label: Label
var _stats_box: VBoxContainer
var _total_label: Label
var _roll_count: int = 0
var _roll_count_label: Label
var _save_error_label: Label
var _continue_btn: Button


func setup(classes: Array[CharacterClassData]) -> void:
	_classes = classes
	_build_ui()
	_reroll_stats()
	_refresh_class_info()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	add_theme_stylebox_override("panel", DarkThemeFactory.make_screen_backdrop_style())

	add_child(DarkThemeFactory.create_grain_overlay())

	var vignette := VignetteOverlay.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 96)
	outer_margin.add_theme_constant_override("margin_top", 44)
	outer_margin.add_theme_constant_override("margin_right", 96)
	outer_margin.add_theme_constant_override("margin_bottom", 32)
	add_child(outer_margin)

	var stage_v := VBoxContainer.new()
	stage_v.add_theme_constant_override("separation", 14)
	outer_margin.add_child(stage_v)

	# Cabecera editorial superior
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	stage_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.TEXT_TITLE
	accent_bar.custom_minimum_size = Vector2(3, 46)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent_bar)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY  //  SUPERVIVIENTE INICIAL"
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = UiPalette.TEXT_TITLE
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Definí tu clase táctica, equipamiento y tirada 4d6 estilo Baldur's Gate antes de entrar en la zona."
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.modulate = UiPalette.TEXT_SECONDARY
	title_box.add_child(subtitle)

	var top_rule := ColorRect.new()
	top_rule.color = UiPalette.SECTION_LINE
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_v.add_child(top_rule)

	# Identidad y clase elegida
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	stage_v.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "NOMBRE DEL SUPERVIVIENTE:"
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.modulate = UiPalette.TEXT_SECTION
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.custom_minimum_size = Vector2(320, 38)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_confirm_pressed())
	name_row.add_child(_name_input)

	_class_role_pill = Label.new()
	_class_role_pill.text = "ROL: COMBATE TÁCTICO"
	_class_role_pill.add_theme_font_size_override("font_size", 12)
	_class_role_pill.modulate = UiPalette.TEXT_SECONDARY
	name_row.add_child(_class_role_pill)

	_class_badge = Label.new()
	_class_badge.text = "[ESPECIALIDAD]"
	_class_badge.add_theme_font_size_override("font_size", 15)
	_class_badge.modulate = UiPalette.TEXT_TITLE
	name_row.add_child(_class_badge)

	# Dos columnas principales flotando sobre el fondo oscuro
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	stage_v.add_child(cols)

	# Izquierda: selector táctico de clases + vista previa retrato/armas
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 1.05
	left_v.add_theme_constant_override("separation", 10)
	cols.add_child(left_v)

	left_v.add_child(UiChrome.make_section_header("ESPECIALIZACIÓN DE CLASE", "%d CLASES" % _classes.size(), 12))

	var class_scroll := ScrollContainer.new()
	class_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(class_scroll)

	var class_list_v := VBoxContainer.new()
	class_list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	class_list_v.add_theme_constant_override("separation", 6)
	class_scroll.add_child(class_list_v)

	_class_buttons.clear()
	for i: int in _classes.size():
		var cls: CharacterClassData = _classes[i]
		var c_idx: int = i
		var btn := Button.new()
		btn.text = "%s   ·   %s" % [cls.display_name.to_upper(), cls.specialty_label]
		btn.icon = DarkThemeFactory.get_portrait_texture(cls.class_id)
		btn.expand_icon = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			_selected_class_idx = c_idx
			_refresh_class_info()
		)
		class_list_v.add_child(btn)
		_class_buttons.append(btn)

	var desc_box := PanelContainer.new()
	desc_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.68, UiPalette.BORDER_SUB, 14))
	left_v.add_child(desc_box)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 14)
	desc_box.add_child(preview_row)

	_class_portrait_ring = UiPortraitRing.new(82.0, false, true)
	_class_portrait_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview_row.add_child(_class_portrait_ring)

	var desc_v := VBoxContainer.new()
	desc_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_v.add_theme_constant_override("separation", 6)
	preview_row.add_child(desc_v)

	_class_desc = Label.new()
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(0, 40)
	_class_desc.add_theme_font_size_override("font_size", 12)
	desc_v.add_child(_class_desc)

	var kit_row := HBoxContainer.new()
	kit_row.add_theme_constant_override("separation", 10)
	desc_v.add_child(kit_row)

	var ranged_slot := PanelContainer.new()
	ranged_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_slot_style(5))
	kit_row.add_child(ranged_slot)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(44, 40)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ranged_slot.add_child(_ranged_preview_icon)

	var melee_slot := PanelContainer.new()
	melee_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_slot_style(5))
	kit_row.add_child(melee_slot)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(40, 40)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	melee_slot.add_child(_melee_preview_icon)

	_class_kit_label = Label.new()
	_class_kit_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_class_kit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_kit_label.add_theme_font_size_override("font_size", 12)
	_class_kit_label.modulate = UiPalette.TEXT_SECONDARY
	kit_row.add_child(_class_kit_label)

	desc_box.add_child(UiChrome.CornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT))

	# Derecha: atributos tirados + resumen de calidad
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 12)
	cols.add_child(right_v)

	var st_hdr := UiChrome.make_section_header("ATRIBUTOS INICIALES (4d6 DESCARTA MENOR)", "Tirada #1", 12)
	_roll_count_label = st_hdr.get_child(2) as Label
	right_v.add_child(st_hdr)

	var stats_panel := PanelContainer.new()
	stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.62, UiPalette.BORDER_RECESSED, 16))
	right_v.add_child(stats_panel)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 14)
	stats_panel.add_child(_stats_box)

	var roll_card := PanelContainer.new()
	roll_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.68, UiPalette.BORDER_SUB, 12))
	right_v.add_child(roll_card)

	var roll_footer := HBoxContainer.new()
	roll_footer.add_theme_constant_override("separation", 12)
	roll_card.add_child(roll_footer)

	_total_label = Label.new()
	_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total_label.add_theme_font_size_override("font_size", 16)
	roll_footer.add_child(_total_label)

	var reroll_btn := Button.new()
	reroll_btn.text = "VOLVER A TIRAR DADOS"
	reroll_btn.custom_minimum_size = Vector2(200, 38)
	DarkThemeFactory.style_tactical_button(reroll_btn, false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_footer.add_child(reroll_btn)

	_save_error_label = Label.new()
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_size_override("font_size", 13)
	_save_error_label.modulate = UiPalette.STATUS_DANGER
	_save_error_label.visible = false
	stage_v.add_child(_save_error_label)

	# CTA principal + barra de atajos
	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 14)
	stage_v.add_child(cta_row)

	_continue_btn = Button.new()
	_continue_btn.text = "CONTINUAR PARTIDA GUARDADA"
	_continue_btn.custom_minimum_size = Vector2(310, 48)
	_continue_btn.add_theme_font_size_override("font_size", 14)
	_continue_btn.visible = false
	DarkThemeFactory.style_tactical_button(_continue_btn, false)
	_continue_btn.pressed.connect(func() -> void: continue_save_requested.emit())
	cta_row.add_child(_continue_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "ENTRAR A LA ZONA CON ESTE SUPERVIVIENTE"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0, 48)
	confirm_btn.add_theme_font_size_override("font_size", 15)
	DarkThemeFactory.style_tactical_button(confirm_btn, true)
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cta_row.add_child(confirm_btn)

	stage_v.add_child(UiChrome.make_footer_bar([
		{"key": "Clic", "label": "Elegir especialización"},
		{"key": "Enter", "label": "Confirmar y desplegar"},
	]))


func _reroll_stats() -> void:
	_roll_count += 1
	if _roll_count_label != null:
		_roll_count_label.text = "Tirada #%d" % _roll_count
	_rolled_stats = StatDefinitionData.roll_all_4d6()
	var total: int = 0
	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		total += int(_rolled_stats[k])

	for c: Node in _stats_box.get_children():
		c.queue_free()

	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		var val: int = int(_rolled_stats[k])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.text = StatDefinitionData.get_stat_label(k)
		lbl.custom_minimum_size = Vector2(168, 0)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar_col := Color(0.46, 0.58, 0.38, 0.96)
		var num_col := UiPalette.TEXT_TITLE
		if val >= 15:
			bar_col = Color(0.84, 0.65, 0.24, 0.98)
			num_col = Color(0.98, 0.86, 0.45, 1.0)
		elif val <= 9:
			bar_col = Color(0.64, 0.24, 0.22, 0.94)
			num_col = Color(0.90, 0.55, 0.52, 1.0)

		var bar := UiChrome.SegmentedStatBar.new(3.0, 18.0, float(val), bar_col, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0, 16)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(36, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.add_theme_font_size_override("font_size", 15)
		num.modulate = num_col
		row.add_child(num)

	var dr_note := Label.new()
	dr_note.text = "Reducción de daño %: 0% base (mejora con equipamiento y puntos al subir de nivel)"
	dr_note.add_theme_font_size_override("font_size", 12)
	dr_note.modulate = UiPalette.TEXT_SECONDARY
	_stats_box.add_child(dr_note)

	var tier_tag: String = "Superviviente"
	var tier_col := UiPalette.TEXT_PRIMARY
	if total >= 82:
		tier_tag = "Élite"
		tier_col = Color(0.98, 0.84, 0.40, 1.0)
	elif total >= 74:
		tier_tag = "Veterano"
		tier_col = Color(0.62, 0.88, 0.56, 1.0)
	_total_label.text = "Total (6 stats): %d  ·  %s" % [total, tier_tag]
	_total_label.modulate = tier_col


func _refresh_class_info() -> void:
	if _classes.is_empty():
		return
	for i: int in _class_buttons.size():
		DarkThemeFactory.style_tactical_button(_class_buttons[i], i == _selected_class_idx)

	var cls: CharacterClassData = _classes[_selected_class_idx]
	_class_badge.text = "[%s]" % cls.specialty_label.to_upper()
	_class_role_pill.text = "ROL: COMBATE TÁCTICO"
	_class_role_pill.modulate = UiPalette.TEXT_SECONDARY

	if _class_portrait_ring != null:
		_class_portrait_ring.set_portrait(DarkThemeFactory.get_portrait_texture(cls.class_id))
	_ranged_preview_icon.texture = DarkThemeFactory.get_weapon_icon(cls.preferred_weapon_id)
	_melee_preview_icon.texture = DarkThemeFactory.get_weapon_icon(cls.starting_melee_id)

	var med_total: int = 0
	for m_cnt: Variant in cls.starting_medicines.values():
		med_total += int(m_cnt)

	_class_desc.text = cls.description
	_class_kit_label.text = "Categorías: %s  ·  Melee: %s\nEquipo inicial: %d pzs  ·  Medicinas: %d" % [
		cls.format_allowed_categories(),
		GameDataCatalog.get_weapon_display_name(cls.starting_melee_id),
		cls.starting_equipment_ids.size(),
		med_total,
	]


func show_save_error(message: String) -> void:
	if _save_error_label == null:
		return
	var clean: String = message.strip_edges()
	_save_error_label.text = clean
	_save_error_label.visible = not clean.is_empty()


func clear_save_error() -> void:
	show_save_error("")


func set_continue_available(available: bool, info_text: String = "") -> void:
	if _continue_btn == null:
		return
	_continue_btn.visible = available
	_continue_btn.disabled = false
	if available:
		clear_save_error()
	if available and not info_text.is_empty():
		_continue_btn.text = "CONTINUAR (%s)" % info_text
	else:
		_continue_btn.text = "CONTINUAR PARTIDA GUARDADA"


func set_continue_incompatible(error_text: String) -> void:
	if _continue_btn != null:
		_continue_btn.visible = true
		_continue_btn.disabled = true
		_continue_btn.text = "GUARDADO INCOMPATIBLE"
	show_save_error(error_text)


func _on_confirm_pressed() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	var final_name: String = _name_input.text.strip_edges()
	if final_name.is_empty():
		final_name = "Superviviente"
	character_confirmed.emit(final_name, cls.class_id, _rolled_stats.duplicate())
