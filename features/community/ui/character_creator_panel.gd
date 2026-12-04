class_name CharacterCreatorPanel
extends Control

## Pantalla de creación del personaje principal en 2 pasos sencillos:
## 1) Nombre + elección de aspecto/skin (con preview 3D en vivo junto a la fogata).
## 2) Tirada 4d6 de atributos base, resumen de identidad y confirmación.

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

	# 2. Capa atmosférica horror + panel izquierdo ahumado
	add_child(UiChrome.make_horror_atmosphere_layer(0.52, 0.0))

	var smoky_left := UiChrome.make_smoky_panel_layer(
		Color(0.032, 0.044, 0.056, 0.94),
		0.56,
		0.98,
		0.15
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.62
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# 3. Columna de creación a la izquierda
	var left_margin := MarginContainer.new()
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 0.50
	left_margin.anchor_bottom = 1.0
	left_margin.add_theme_constant_override("margin_left", 44)
	left_margin.add_theme_constant_override("margin_top", 32)
	left_margin.add_theme_constant_override("margin_right", 20)
	left_margin.add_theme_constant_override("margin_bottom", 28)
	add_child(left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 14)
	left_margin.add_child(root_v)

	# Cabecera
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_v.add_child(header)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.HORROR_EMBER
	accent_bar.custom_minimum_size = Vector2(3.0, 38.0)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent_bar)

	var header_titles := VBoxContainer.new()
	header_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_titles.add_theme_constant_override("separation", 2)
	header.add_child(header_titles)

	var title := Label.new()
	title.text = "NUEVO SUPERVIVIENTE"
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	header_titles.add_child(title)

	_step_subtitle = Label.new()
	_step_subtitle.text = "PASO 1 DE 2 · IDENTIDAD Y ASPECTO"
	_step_subtitle.add_theme_font_size_override("font_size", 11)
	_step_subtitle.modulate = UiPalette.HORROR_EMBER
	header_titles.add_child(_step_subtitle)

	root_v.add_child(UiChrome.make_divider_rule(0.35))

	_build_step_identity(root_v)
	_build_step_stats(root_v)


func _build_step_identity(parent: VBoxContainer) -> void:
	_step_identity_box = VBoxContainer.new()
	_step_identity_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_identity_box.add_theme_constant_override("separation", 12)
	parent.add_child(_step_identity_box)

	var name_title := Label.new()
	name_title.text = "NOMBRE"
	name_title.add_theme_font_size_override("font_size", 11)
	name_title.modulate = UiPalette.TEXT_SECTION
	_step_identity_box.add_child(name_title)

	_name_input = LineEdit.new()
	_name_input.text = "Rick"
	_name_input.placeholder_text = "Nombre del superviviente..."
	_name_input.custom_minimum_size = Vector2(0.0, 38.0)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.text_submitted.connect(func(_t: String) -> void: _set_step(CreatorStep.STATS))
	_step_identity_box.add_child(_name_input)

	var skin_hdr := HBoxContainer.new()
	skin_hdr.add_theme_constant_override("separation", 8)
	_step_identity_box.add_child(skin_hdr)

	var skin_title := Label.new()
	skin_title.text = "ASPECTO"
	skin_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_title.add_theme_font_size_override("font_size", 11)
	skin_title.modulate = UiPalette.TEXT_SECTION
	skin_hdr.add_child(skin_title)

	_skin_selected_label = Label.new()
	_skin_selected_label.text = ""
	_skin_selected_label.add_theme_font_size_override("font_size", 11)
	_skin_selected_label.modulate = UiPalette.TEXT_SECONDARY
	skin_hdr.add_child(_skin_selected_label)

	var rand_skin_btn := UiChrome.make_icon_button(&"action_reset", "Elegir aspecto al azar", Vector2(28.0, 26.0), false)
	rand_skin_btn.pressed.connect(_pick_random_skin)
	skin_hdr.add_child(rand_skin_btn)

	var skin_card := PanelContainer.new()
	skin_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 12)
	)
	_step_identity_box.add_child(skin_card)

	var skin_grid := GridContainer.new()
	skin_grid.columns = 2
	skin_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_grid.add_theme_constant_override("h_separation", 8)
	skin_grid.add_theme_constant_override("v_separation", 8)
	skin_card.add_child(skin_grid)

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
		btn.custom_minimum_size = Vector2(0.0, 44.0)
		btn.focus_mode = Control.FOCUS_NONE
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

	var back_btn := UiChrome.HorrorMenuButton.new("VOLVER", &"action_back", false, "ESC", 44.0)
	back_btn.custom_minimum_size = Vector2(150.0, 44.0)
	back_btn.pressed.connect(func() -> void: back_requested.emit())
	cta_row.add_child(back_btn)

	var next_btn := UiChrome.HorrorMenuButton.new("SIGUIENTE: TIRADA", &"action_continue", true, "ENTER", 46.0)
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.pressed.connect(func() -> void: _set_step(CreatorStep.STATS))
	cta_row.add_child(next_btn)


func _build_step_stats(parent: VBoxContainer) -> void:
	_step_stats_box = VBoxContainer.new()
	_step_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_step_stats_box.add_theme_constant_override("separation", 10)
	parent.add_child(_step_stats_box)

	# Resumen compacto del superviviente elegido + kit inicial común
	var summary_card := PanelContainer.new()
	summary_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 10)
	)
	_step_stats_box.add_child(summary_card)

	var summary_row := HBoxContainer.new()
	summary_row.add_theme_constant_override("separation", 10)
	summary_card.add_child(summary_row)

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

	var ranged_slot := PanelContainer.new()
	ranged_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.45, 0.42, 4))
	summary_row.add_child(ranged_slot)

	_ranged_preview_icon = TextureRect.new()
	_ranged_preview_icon.custom_minimum_size = Vector2(34.0, 28.0)
	_ranged_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ranged_slot.add_child(_ranged_preview_icon)

	var melee_slot := PanelContainer.new()
	melee_slot.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.45, 0.42, 4))
	summary_row.add_child(melee_slot)

	_melee_preview_icon = TextureRect.new()
	_melee_preview_icon.custom_minimum_size = Vector2(28.0, 28.0)
	_melee_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	melee_slot.add_child(_melee_preview_icon)

	var kit_lbl := Label.new()
	kit_lbl.text = "Kit inicial común: Pistola 9mm · Cuchillo · 45 balas · 2 vendas · 1 analgésico"
	kit_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kit_lbl.add_theme_font_size_override("font_size", 11)
	kit_lbl.modulate = UiPalette.TEXT_SECONDARY
	_step_stats_box.add_child(kit_lbl)

	# Tarjeta de atributos 4d6
	var stats_card := PanelContainer.new()
	stats_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stats_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 12)
	)
	_step_stats_box.add_child(stats_card)

	var stats_v := VBoxContainer.new()
	stats_v.add_theme_constant_override("separation", 10)
	stats_card.add_child(stats_v)

	var roll_hdr := HBoxContainer.new()
	roll_hdr.add_theme_constant_override("separation", 8)
	stats_v.add_child(roll_hdr)

	var roll_title := Label.new()
	roll_title.text = "ATRIBUTOS 4d6"
	roll_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_title.add_theme_font_size_override("font_size", 12)
	roll_title.modulate = UiPalette.TEXT_SECTION
	roll_hdr.add_child(roll_title)

	_roll_count_label = Label.new()
	_roll_count_label.text = "#1"
	_roll_count_label.add_theme_font_size_override("font_size", 11)
	_roll_count_label.modulate = UiPalette.TEXT_MUTED
	roll_hdr.add_child(_roll_count_label)

	_total_label = Label.new()
	_total_label.add_theme_font_size_override("font_size", 12)
	roll_hdr.add_child(_total_label)

	var reroll_btn := UiChrome.make_icon_button(&"action_reset", "Volver a tirar dados 4d6", Vector2(30.0, 28.0), false)
	reroll_btn.pressed.connect(_reroll_stats)
	roll_hdr.add_child(reroll_btn)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 8)
	stats_v.add_child(_stats_box)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 10)
	_step_stats_box.add_child(cta_row)

	var prev_step_btn := UiChrome.HorrorMenuButton.new("ATRÁS", &"action_back", false, "ESC", 44.0)
	prev_step_btn.custom_minimum_size = Vector2(150.0, 44.0)
	prev_step_btn.pressed.connect(func() -> void: _set_step(CreatorStep.IDENTITY))
	cta_row.add_child(prev_step_btn)

	var confirm_btn := UiChrome.HorrorMenuButton.new("ENTRAR A LA ZONA", &"action_continue", true, "", 46.0)
	confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_btn.pressed.connect(_on_confirm_pressed)
	cta_row.add_child(confirm_btn)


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
			else "PASO 2 DE 2 · TIRADA DE ATRIBUTOS 4d6"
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
		lbl.custom_minimum_size = Vector2(142.0, 0.0)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar_col := Color(0.46, 0.58, 0.38, 0.96)
		var num_col := UiPalette.TEXT_TITLE
		if val >= 15:
			bar_col = UiPalette.HORROR_EMBER
			num_col = Color(0.98, 0.86, 0.45, 1.0)
		elif val <= 9:
			bar_col = UiPalette.STATUS_DANGER
			num_col = Color(0.90, 0.55, 0.52, 1.0)

		var bar := UiChrome.SegmentedStatBar.new(3.0, 18.0, float(val), bar_col, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0.0, 12.0)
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
		tier_col = Color(0.98, 0.84, 0.40, 1.0)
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
		DarkThemeFactory.style_tactical_button(_skin_buttons[i], i == _selected_skin_idx)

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
