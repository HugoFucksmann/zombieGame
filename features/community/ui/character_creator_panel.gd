class_name CharacterCreatorPanel
extends Control

## Pantalla PC de creación del personaje principal en 2 pasos:
## 1) Nombre + aspecto (preview 3D en vivo junto al fuego y niebla).
## 2) Tirada 3d6 (3..20) de atributos base, resumen de equipo inicial y confirmación.

signal character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary)
signal back_requested()

enum CreatorStep {
	IDENTITY = 0,
	STATS = 1,
}

var _current_step: int = CreatorStep.IDENTITY
var _selected_skin_idx: int = 0
var _rolled_stats: Dictionary = {}

var _diorama: CampfireDiorama3D
var _step_subtitle: Label
var _step_identity_box: VBoxContainer
var _step_stats_box: VBoxContainer

var _name_input: LineEdit
var _skin_buttons: Array[Button] = []
var _skin_selected_label: Label

var _summary_portrait: UiPortraitRing
var _summary_name_label: Label
var _summary_skin_label: Label
var _ranged_preview_icon: TextureRect
var _melee_preview_icon: TextureRect
var _stats_box: VBoxContainer
var _total_label: Label
var _roll_count: int = 0
var _roll_count_label: Label


func setup() -> void:
	_build_ui()
	_reroll_stats()
	_refresh_skin_info()
	_set_step(CreatorStep.IDENTITY)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if visible:
		_set_step(CreatorStep.IDENTITY)
		_refresh_skin_info()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _current_step == CreatorStep.STATS and event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		_set_step(CreatorStep.IDENTITY)
		get_viewport().set_input_as_handled()
		return
	if _current_step == CreatorStep.IDENTITY and event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and (key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER):
			_set_step(CreatorStep.STATS)
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Diorama 3D nocturno a pantalla completa
	_diorama = CampfireDiorama3D.new()
	add_child(_diorama)

	# 2. Niebla atmosférica + gradiente ahumado izquierdo
	add_child(UiChrome.make_menu_fog_layer(0.75, UiPalette.FOG_MIST_TINT, 0.54, 0.0, 0.16))

	var smoky_left := UiChrome.make_smoky_panel_layer(
		Color(0.022, 0.026, 0.034, 0.92),
		0.46,
		0.94,
		0.14
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.58
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# 3. Columna izquierda limpia sin cajas pesadas
	var left_margin := MarginContainer.new()
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 0.48
	left_margin.anchor_bottom = 1.0
	left_margin.add_theme_constant_override("margin_left", 60)
	left_margin.add_theme_constant_override("margin_top", 40)
	left_margin.add_theme_constant_override("margin_right", 24)
	left_margin.add_theme_constant_override("margin_bottom", 32)
	add_child(left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	left_margin.add_child(root_v)

	# Cabecera editorial con barra carmesí
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.ACCENT_CRIMSON
	accent_bar.custom_minimum_size = Vector2(3.0, 42.0)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent_bar)

	var header_titles := VBoxContainer.new()
	header_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_titles.add_theme_constant_override("separation", 2)
	header.add_child(header_titles)

	var title := Label.new()
	title.text = "NUEVO SUPERVIVIENTE"
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	header_titles.add_child(title)

	_step_subtitle = Label.new()
	_step_subtitle.text = "PASO 1 DE 2 · IDENTIDAD Y ASPECTO"
	_step_subtitle.add_theme_font_size_override("font_size", 11)
	_step_subtitle.modulate = UiPalette.ACCENT_CRIMSON
	header_titles.add_child(_step_subtitle)

	root_v.add_child(UiChrome.make_divider_rule(0.18, Color.WHITE))

	_build_step_identity(root_v)
	_build_step_stats(root_v)


func _build_step_identity(parent: VBoxContainer) -> void:
	_step_identity_box = VBoxContainer.new()
	_step_identity_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_identity_box.add_theme_constant_override("separation", 12)
	parent.add_child(_step_identity_box)

	_step_identity_box.add_child(UiChrome.make_section_header("NOMBRE", "", 11))

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.placeholder_text = "Nombre del superviviente..."
	_name_input.custom_minimum_size = Vector2(0.0, 38.0)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_flat_line_edit(_name_input)
	_name_input.text_submitted.connect(func(_t: String) -> void: _set_step(CreatorStep.STATS))
	_step_identity_box.add_child(_name_input)

	var skin_hdr := HBoxContainer.new()
	skin_hdr.add_theme_constant_override("separation", 8)
	_step_identity_box.add_child(skin_hdr)

	var skin_title := Label.new()
	skin_title.text = "ASPECTO"
	skin_title.add_theme_font_size_override("font_size", 11)
	skin_title.modulate = UiPalette.TEXT_SECTION
	skin_hdr.add_child(skin_title)

	var skin_line := ColorRect.new()
	skin_line.color = UiPalette.SECTION_LINE
	skin_line.custom_minimum_size = Vector2(18.0, 1.0)
	skin_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skin_hdr.add_child(skin_line)

	_skin_selected_label = Label.new()
	_skin_selected_label.text = ""
	_skin_selected_label.add_theme_font_size_override("font_size", 11)
	_skin_selected_label.modulate = UiPalette.TEXT_SECONDARY
	skin_hdr.add_child(_skin_selected_label)

	var rand_skin_btn := UiChrome.make_icon_button(&"action_reset", "Elegir aspecto al azar", Vector2(28.0, 26.0), false)
	rand_skin_btn.pressed.connect(_pick_random_skin)
	skin_hdr.add_child(rand_skin_btn)

	var skin_grid := GridContainer.new()
	skin_grid.columns = 2
	skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_grid.add_theme_constant_override("h_separation", 6)
	skin_grid.add_theme_constant_override("v_separation", 4)
	_step_identity_box.add_child(skin_grid)

	_skin_buttons.clear()
	for i: int in GameDataCatalog.SURVIVOR_SKINS.size():
		var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[i]
		var s_id: StringName = skin_entry["id"] as StringName
		var s_idx: int = i
		var btn := Button.new()
		btn.text = str(skin_entry["label"]).to_upper()
		btn.icon = DarkThemeFactory.get_portrait_texture(s_id)
		btn.expand_icon = true
		btn.clip_text = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 42.0)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void:
			_selected_skin_idx = s_idx
			_refresh_skin_info()
		)
		skin_grid.add_child(btn)
		_skin_buttons.append(btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_identity_box.add_child(spacer)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 10)
	_step_identity_box.add_child(cta_row)

	var back_btn := UiHorrorMenuButton.new("VOLVER", &"action_back", false, "ESC", 44.0)
	back_btn.custom_minimum_size = Vector2(154.0, 44.0)
	back_btn.pressed.connect(func() -> void: back_requested.emit())
	cta_row.add_child(back_btn)

	var next_btn := UiHorrorMenuButton.new("SIGUIENTE: TIRADA", &"action_continue", true, "ENTER", 46.0)
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.pressed.connect(func() -> void: _set_step(CreatorStep.STATS))
	cta_row.add_child(next_btn)


func _build_step_stats(parent: VBoxContainer) -> void:
	_step_stats_box = VBoxContainer.new()
	_step_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_stats_box.add_theme_constant_override("separation", 12)
	parent.add_child(_step_stats_box)

	# Banda de resumen plana sin caja pesada
	var summary_band := PanelContainer.new()
	summary_band.add_theme_stylebox_override("panel", _make_flat_row_style(true))
	_step_stats_box.add_child(summary_band)

	var summary_row := HBoxContainer.new()
	summary_row.add_theme_constant_override("separation", 12)
	summary_band.add_child(summary_row)

	_summary_portrait = UiPortraitRing.new(42.0, false, true)
	_summary_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary_row.add_child(_summary_portrait)

	var id_col := VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_col.add_theme_constant_override("separation", 2)
	summary_row.add_child(id_col)

	_summary_name_label = Label.new()
	_summary_name_label.text = "RICK"
	_summary_name_label.add_theme_font_size_override("font_size", 15)
	_summary_name_label.modulate = UiPalette.TEXT_TITLE
	id_col.add_child(_summary_name_label)

	_summary_skin_label = Label.new()
	_summary_skin_label.text = "Aspecto: Azul Acero"
	_summary_skin_label.add_theme_font_size_override("font_size", 11)
	_summary_skin_label.modulate = UiPalette.TEXT_SECONDARY
	id_col.add_child(_summary_skin_label)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(36.0, 28.0)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ranged_preview_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary_row.add_child(_ranged_preview_icon)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(28.0, 28.0)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_preview_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	summary_row.add_child(_melee_preview_icon)

	var kit_lbl := Label.new()
	kit_lbl.text = "Equipo inicial: Pistola 9mm · Cuchillo · 45 balas · 2 vendas · 1 analgésico"
	kit_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kit_lbl.add_theme_font_size_override("font_size", 11)
	kit_lbl.modulate = UiPalette.TEXT_SECONDARY
	_step_stats_box.add_child(kit_lbl)

	# Cabecera + lista plana de atributos 3d6
	var roll_hdr := HBoxContainer.new()
	roll_hdr.add_theme_constant_override("separation", 10)
	_step_stats_box.add_child(roll_hdr)

	var roll_title := Label.new()
	roll_title.text = "ATRIBUTOS 3d6"
	roll_title.add_theme_font_size_override("font_size", 11)
	roll_title.modulate = UiPalette.TEXT_SECTION
	roll_hdr.add_child(roll_title)

	var roll_line := ColorRect.new()
	roll_line.color = UiPalette.SECTION_LINE
	roll_line.custom_minimum_size = Vector2(18.0, 1.0)
	roll_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	roll_hdr.add_child(roll_line)

	_roll_count_label = Label.new()
	_roll_count_label.text = "#1"
	_roll_count_label.add_theme_font_size_override("font_size", 11)
	_roll_count_label.modulate = UiPalette.TEXT_MUTED
	roll_hdr.add_child(_roll_count_label)

	_total_label = Label.new()
	_total_label.add_theme_font_size_override("font_size", 12)
	roll_hdr.add_child(_total_label)

	var reroll_btn := UiChrome.make_icon_button(&"action_reset", "Volver a tirar dados 3d6", Vector2(28.0, 26.0), false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_hdr.add_child(reroll_btn)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 4)
	_step_stats_box.add_child(_stats_box)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 10)
	_step_stats_box.add_child(cta_row)

	var prev_step_btn := UiHorrorMenuButton.new("ATRÁS", &"action_back", false, "ESC", 44.0)
	prev_step_btn.custom_minimum_size = Vector2(154.0, 44.0)
	prev_step_btn.pressed.connect(func() -> void: _set_step(CreatorStep.IDENTITY))
	cta_row.add_child(prev_step_btn)

	var confirm_btn := UiHorrorMenuButton.new("ENTRAR A LA ZONA", &"action_continue", true, "", 46.0)
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cta_row.add_child(confirm_btn)


func _style_flat_line_edit(le: LineEdit) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = UiPalette.ROW_IDLE_BG
	norm.border_color = Color(1.0, 1.0, 1.0, 0.14)
	norm.border_width_left = 2
	norm.border_width_bottom = 1
	norm.set_corner_radius_all(0)
	norm.content_margin_left = 12.0
	norm.content_margin_right = 12.0
	norm.content_margin_top = 6.0
	norm.content_margin_bottom = 6.0
	var foc := norm.duplicate() as StyleBoxFlat
	foc.bg_color = UiPalette.ROW_HOT_BG
	foc.border_color = UiPalette.ACCENT_CRIMSON
	foc.border_width_left = 3
	le.add_theme_stylebox_override("normal", norm)
	le.add_theme_stylebox_override("focus", foc)


func _make_flat_row_style(accent_left: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiPalette.ROW_IDLE_BG
	sb.border_color = UiPalette.ACCENT_CRIMSON if accent_left else Color(1.0, 1.0, 1.0, 0.08)
	sb.border_width_left = 3 if accent_left else 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 8.0
	return sb


func _style_skin_row_button(btn: Button, is_selected: bool) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = UiPalette.ROW_HOT_BG if is_selected else UiPalette.ROW_IDLE_BG
	norm.border_color = UiPalette.ACCENT_CRIMSON if is_selected else Color(1.0, 1.0, 1.0, 0.07)
	norm.border_width_left = 3 if is_selected else 0
	norm.border_width_bottom = 1
	norm.set_corner_radius_all(0)
	norm.content_margin_left = 10.0
	norm.content_margin_top = 4.0
	norm.content_margin_right = 8.0
	norm.content_margin_bottom = 4.0
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = UiPalette.ROW_HOT_BG
	hov.border_color = UiPalette.ACCENT_CRIMSON if is_selected else Color(1.0, 1.0, 1.0, 0.24)
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_color_override("font_color", UiPalette.TEXT_TITLE if is_selected else UiPalette.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)


func _set_step(step: int) -> void:
	_current_step = step
	var is_identity: bool = (_current_step == CreatorStep.IDENTITY)
	if _step_identity_box != null:
		_step_identity_box.visible = is_identity
	if _step_stats_box != null:
		_step_stats_box.visible = not is_identity
	if _step_subtitle != null:
		_step_subtitle.text = (
			"PASO 1 DE 2 · IDENTIDAD Y ASPECTO"
			if is_identity
			else "PASO 2 DE 2 · TIRADA DE ATRIBUTOS 3d6"
		)
	if not is_identity:
		_refresh_summary_header()


func _refresh_summary_header() -> void:
	if _summary_name_label != null:
		_summary_name_label.text = _get_sanitized_name().to_upper()
	if not GameDataCatalog.SURVIVOR_SKINS.is_empty():
		var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]
		var skin_id: StringName = skin_entry["id"] as StringName
		if _summary_skin_label != null:
			_summary_skin_label.text = "Aspecto: %s" % str(skin_entry["label"])
		if _summary_portrait != null:
			_summary_portrait.set_portrait(DarkThemeFactory.get_portrait_texture(skin_id))


func _reroll_stats() -> void:
	_roll_count += 1
	if _roll_count_label != null:
		_roll_count_label.text = "#%d" % _roll_count
	_rolled_stats = StatDefinitionData.roll_all_3d6_rare_20()
	var total: int = 0
	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		total += int(_rolled_stats[k])

	for c: Node in _stats_box.get_children():
		c.queue_free()

	for k: StringName in StatDefinitionData.ROLLED_STAT_ORDER:
		var val: int = int(_rolled_stats[k])
		var row_wrap := PanelContainer.new()
		row_wrap.add_theme_stylebox_override("panel", _make_flat_row_style(val >= 15))
		_stats_box.add_child(row_wrap)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_wrap.add_child(row)

		var lbl := Label.new()
		lbl.text = StatDefinitionData.get_stat_label(k)
		lbl.custom_minimum_size = Vector2(142.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar_col := Color(0.52, 0.58, 0.64, 0.92)
		var num_col := UiPalette.TEXT_TITLE
		if val >= 15:
			bar_col = UiPalette.ACCENT_CRIMSON
			num_col = UiPalette.TEXT_TITLE
		elif val <= 9:
			bar_col = Color(0.56, 0.30, 0.30, 0.88)
			num_col = Color(0.86, 0.54, 0.52, 1.0)

		var bar := UiSegmentedStatBar.new(3.0, 20.0, float(val), bar_col, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 8.0)
		row.add_child(bar)

		var num := Label.new()
		num.text = "%2d" % val
		num.custom_minimum_size = Vector2(28.0, 0.0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.add_theme_font_size_override("font_size", 13)
		num.modulate = num_col
		row.add_child(num)

	var tier_tag: String = "Superviviente"
	var tier_col := UiPalette.TEXT_PRIMARY
	if total >= 82:
		tier_tag = "Élite"
		tier_col = UiPalette.ACCENT_CRIMSON
	elif total >= 74:
		tier_tag = "Veterano"
		tier_col = UiPalette.STATUS_OK
	_total_label.text = "%d · %s" % [total, tier_tag]
	_total_label.modulate = tier_col


func _pick_random_skin() -> void:
	if GameDataCatalog.SURVIVOR_SKINS.is_empty():
		return
	var next_idx: int = randi() % GameDataCatalog.SURVIVOR_SKINS.size()
	if GameDataCatalog.SURVIVOR_SKINS.size() > 1 and next_idx == _selected_skin_idx:
		next_idx = (next_idx + 1) % GameDataCatalog.SURVIVOR_SKINS.size()
	_selected_skin_idx = next_idx
	_refresh_skin_info()


func _refresh_skin_info() -> void:
	if GameDataCatalog.SURVIVOR_SKINS.is_empty():
		return
	for i: int in _skin_buttons.size():
		_style_skin_row_button(_skin_buttons[i], i == _selected_skin_idx)

	var skin_entry: Dictionary = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]
	var skin_id: StringName = skin_entry["id"] as StringName
	if _skin_selected_label != null:
		_skin_selected_label.text = str(skin_entry["label"]).to_upper()

	var ranged_id: StringName = GameDataCatalog.STARTER_RANGED_ID
	var melee_id: StringName = GameDataCatalog.STARTER_MELEE_ID
	if _ranged_preview_icon != null:
		_ranged_preview_icon.texture = DarkThemeFactory.get_weapon_icon(ranged_id)
		_ranged_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(ranged_id)
	if _melee_preview_icon != null:
		_melee_preview_icon.texture = DarkThemeFactory.get_weapon_icon(melee_id)
		_melee_preview_icon.tooltip_text = GameDataCatalog.get_weapon_display_name(melee_id)

	if _diorama != null:
		var tint_col: Color = GameDataCatalog.get_skin_tint(skin_id)
		_diorama.show_single_preview(tint_col, {}, ranged_id, melee_id)

	if _current_step == CreatorStep.STATS:
		_refresh_summary_header()


func _get_sanitized_name() -> String:
	if _name_input == null:
		return "Superviviente"
	var final_name: String = _name_input.text.strip_edges()
	return final_name if not final_name.is_empty() else "Superviviente"


func _on_confirm_pressed() -> void:
	var skin_id: StringName = GameDataCatalog.DEFAULT_SKIN_ID
	if _selected_skin_idx >= 0 and _selected_skin_idx < GameDataCatalog.SURVIVOR_SKINS.size():
		skin_id = GameDataCatalog.SURVIVOR_SKINS[_selected_skin_idx]["id"] as StringName
	character_confirmed.emit(_get_sanitized_name(), skin_id, _rolled_stats.duplicate())
