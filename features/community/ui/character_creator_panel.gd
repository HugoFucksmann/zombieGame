class_name CharacterCreatorPanel
extends PanelContainer

## Pantalla inicial definitiva de creación del personaje principal:
## - Fondo atmosférico a pantalla completa con viñeta cinematográfica.
## - Marco 9-slice metálico, emblema transparente, retrato circular vivo de clase y preview de armas.

signal character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary)
signal continue_save_requested()


class VignetteOverlay extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.02, 0.025, 0.34), true)
		var bar_h: float = size.y * 0.14
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, bar_h)), Color(0.01, 0.012, 0.016, 0.42), true)
		draw_rect(Rect2(Vector2(0.0, size.y - bar_h), Vector2(size.x, bar_h)), Color(0.01, 0.012, 0.016, 0.50), true)


var _classes: Array[CharacterClassData] = []
var _selected_class_idx: int = 0
var _rolled_stats: Dictionary = {}

var _name_input: LineEdit
var _class_list: ItemList
var _class_badge: Label
var _class_role_pill: Label
var _class_portrait_rect: TextureRect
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
	add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_textured_style(DarkThemeFactory.TEX_CREATOR_BG, Color(0.80, 0.80, 0.84, 1.0), 0)
	)

	var vignette := VignetteOverlay.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(960, 610)
	card.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(22))
	center.add_child(card)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	card.add_child(root_vbox)

	# Cabecera
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_UI_CREST_SANCTUARY)
	crest.custom_minimum_size = Vector2(58, 58)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(crest)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	header.add_child(title_box)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY  //  SUPERVIVIENTE INICIAL"
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.95, 0.80, 0.44, 1.0)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Define tu clase táctica, equipamiento y tirada 4d6 estilo Baldur's Gate antes de entrar en la zona."
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.modulate = Color(0.72, 0.74, 0.73, 1.0)
	title_box.add_child(subtitle)

	root_vbox.add_child(HSeparator.new())

	# Identidad y clase elegida
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = "Nombre:"
	name_lbl.modulate = Color(0.86, 0.84, 0.78, 1.0)
	name_row.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.custom_minimum_size = Vector2(260, 34)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_confirm_pressed())
	name_row.add_child(_name_input)

	_class_role_pill = Label.new()
	_class_role_pill.text = "COMBATE"
	_class_role_pill.add_theme_font_size_override("font_size", 12)
	_class_role_pill.modulate = Color(0.72, 0.82, 0.88, 1.0)
	name_row.add_child(_class_role_pill)

	_class_badge = Label.new()
	_class_badge.text = "[ESPECIALIDAD]"
	_class_badge.add_theme_font_size_override("font_size", 14)
	_class_badge.modulate = Color(0.94, 0.78, 0.40, 1.0)
	name_row.add_child(_class_badge)

	# Dos columnas principales
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root_vbox.add_child(cols)

	# Izquierda: clases + vista previa retrato/armas
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.08
	left_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))
	cols.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_v)

	var cls_lbl := Label.new()
	cls_lbl.text = "ESPECIALIZACIÓN DE CLASE (%d)" % _classes.size()
	cls_lbl.add_theme_font_size_override("font_size", 12)
	cls_lbl.modulate = Color(0.88, 0.76, 0.48, 1.0)
	left_v.add_child(cls_lbl)

	_class_list = ItemList.new()
	_class_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for cls: CharacterClassData in _classes:
		_class_list.add_item("%s  ·  %s" % [cls.display_name, cls.specialty_label], DarkThemeFactory.get_portrait_texture(cls.class_id))
	_class_list.fixed_icon_size = Vector2i(26, 26)
	if not _classes.is_empty():
		_class_list.select(0)
	_class_list.item_selected.connect(func(idx: int) -> void:
		_selected_class_idx = idx
		_refresh_class_info()
	)
	left_v.add_child(_class_list)

	var desc_box := PanelContainer.new()
	desc_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, Color(0.84, 0.85, 0.88, 0.96)))
	left_v.add_child(desc_box)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 12)
	desc_box.add_child(preview_row)

	# Retrato circular vivo + aro metálico
	var portrait_frame := Control.new()
	portrait_frame.custom_minimum_size = Vector2(72, 72)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview_row.add_child(portrait_frame)

	_class_portrait_rect = TextureRect.new()
	_class_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_class_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_class_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_class_portrait_rect.offset_left = 7
	_class_portrait_rect.offset_top = 7
	_class_portrait_rect.offset_right = -7
	_class_portrait_rect.offset_bottom = -7
	portrait_frame.add_child(_class_portrait_rect)

	var ring := TextureRect.new()
	ring.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_PORTRAIT_RING)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_frame.add_child(ring)

	var desc_v := VBoxContainer.new()
	desc_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_v.add_theme_constant_override("separation", 5)
	preview_row.add_child(desc_v)

	_class_desc = Label.new()
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(0, 38)
	_class_desc.add_theme_font_size_override("font_size", 12)
	desc_v.add_child(_class_desc)

	var kit_row := HBoxContainer.new()
	kit_row.add_theme_constant_override("separation", 8)
	desc_v.add_child(kit_row)

	var ranged_slot := PanelContainer.new()
	ranged_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_slot_style(4))
	kit_row.add_child(ranged_slot)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(36, 36)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ranged_slot.add_child(_ranged_preview_icon)

	var melee_slot := PanelContainer.new()
	melee_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_slot_style(4))
	kit_row.add_child(melee_slot)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(36, 36)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	melee_slot.add_child(_melee_preview_icon)

	_class_kit_label = Label.new()
	_class_kit_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_class_kit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_kit_label.add_theme_font_size_override("font_size", 11)
	_class_kit_label.modulate = Color(0.80, 0.86, 0.78, 1.0)
	kit_row.add_child(_class_kit_label)

	# Derecha: atributos tirados + resumen de calidad
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))
	cols.add_child(right_panel)

	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 10)
	right_panel.add_child(right_v)

	var st_header := HBoxContainer.new()
	right_v.add_child(st_header)

	var st_lbl := Label.new()
	st_lbl.text = "ATRIBUTOS INICIALES (4d6 descarta menor)"
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.add_theme_font_size_override("font_size", 12)
	st_lbl.modulate = Color(0.88, 0.76, 0.48, 1.0)
	st_header.add_child(st_lbl)

	_roll_count_label = Label.new()
	_roll_count_label.text = "Tirada #1"
	_roll_count_label.add_theme_font_size_override("font_size", 12)
	_roll_count_label.modulate = Color(0.68, 0.70, 0.70, 1.0)
	st_header.add_child(_roll_count_label)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 9)
	right_v.add_child(_stats_box)

	var roll_card := PanelContainer.new()
	roll_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, Color(0.84, 0.85, 0.88, 0.96)))
	right_v.add_child(roll_card)

	var roll_footer := HBoxContainer.new()
	roll_footer.add_theme_constant_override("separation", 10)
	roll_card.add_child(roll_footer)

	_total_label = Label.new()
	_total_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_total_label.add_theme_font_size_override("font_size", 15)
	roll_footer.add_child(_total_label)

	var reroll_btn := Button.new()
	reroll_btn.text = "Tirar dados"
	reroll_btn.custom_minimum_size = Vector2(150, 36)
	DarkThemeFactory.style_tactical_button(reroll_btn, false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_footer.add_child(reroll_btn)

	_save_error_label = Label.new()
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_size_override("font_size", 13)
	_save_error_label.modulate = Color(0.96, 0.44, 0.36, 1.0)
	_save_error_label.visible = false
	root_vbox.add_child(_save_error_label)

	# CTA principal
	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(cta_row)

	_continue_btn = Button.new()
	_continue_btn.text = "CONTINUAR PARTIDA GUARDADA"
	_continue_btn.custom_minimum_size = Vector2(280, 46)
	_continue_btn.add_theme_font_size_override("font_size", 14)
	_continue_btn.visible = false
	DarkThemeFactory.style_tactical_button(_continue_btn, false)
	_continue_btn.pressed.connect(func() -> void: continue_save_requested.emit())
	cta_row.add_child(_continue_btn)

	var confirm_btn := Button.new()
	confirm_btn.text = "ENTRAR A LA ZONA CON ESTE SUPERVIVIENTE"
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.custom_minimum_size = Vector2(0, 46)
	confirm_btn.add_theme_font_size_override("font_size", 15)
	DarkThemeFactory.style_tactical_button(confirm_btn, true)
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cta_row.add_child(confirm_btn)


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
		row.add_theme_constant_override("separation", 10)
		_stats_box.add_child(row)

		var lbl := Label.new()
		lbl.text = StatDefinitionData.get_stat_label(k)
		lbl.custom_minimum_size = Vector2(155, 0)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.min_value = 3.0
		bar.max_value = 18.0
		bar.value = float(val)
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 14)

		var bar_col := Color(0.46, 0.56, 0.36, 0.96)
		var num_col := Color(0.88, 0.88, 0.85, 1.0)
		if val >= 15:
			bar_col = Color(0.84, 0.65, 0.24, 0.98)
			num_col = Color(0.98, 0.86, 0.45, 1.0)
		elif val <= 9:
			bar_col = Color(0.62, 0.24, 0.22, 0.94)
			num_col = Color(0.90, 0.55, 0.52, 1.0)
		DarkThemeFactory.style_progress_bar(bar, bar_col)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(32, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.modulate = num_col
		row.add_child(num)

	var dr_note := Label.new()
	dr_note.text = "Reducción de daño %: 0% base (mejora con equipo y puntos)"
	dr_note.add_theme_font_size_override("font_size", 11)
	dr_note.modulate = Color(0.68, 0.74, 0.78, 1.0)
	_stats_box.add_child(dr_note)

	var tier_tag: String = "Superviviente"
	var tier_col := Color(0.84, 0.85, 0.82, 1.0)
	if total >= 82:
		tier_tag = "Élite"
		tier_col = Color(0.98, 0.84, 0.40, 1.0)
	elif total >= 74:
		tier_tag = "Veterano"
		tier_col = Color(0.62, 0.88, 0.56, 1.0)
	_total_label.text = "Total (6 stats): %d (%s)" % [total, tier_tag]
	_total_label.modulate = tier_col


func _refresh_class_info() -> void:
	if _classes.is_empty():
		return
	var cls: CharacterClassData = _classes[_selected_class_idx]
	_class_badge.text = "[%s]" % cls.specialty_label.to_upper()
	_class_role_pill.text = "ROL: COMBATE TÁCTICO"
	_class_role_pill.modulate = Color(0.72, 0.82, 0.88, 1.0)

	_class_portrait_rect.texture = DarkThemeFactory.get_portrait_texture(cls.class_id)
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
