class_name CommunityPanel
extends PanelContainer

## Pantalla de comunidad (tecla C):
## - Fondo de acero táctico y cuero oscuro, cabecera con emblema y acciones de rol.
## - Tarjetas de supervivientes con barra de vida, rol y control de cercanía.
## - Almacén propio del personaje seleccionado + hueco derecho para el árbol de habilidades.

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal medic_heal_base_requested()
signal mechanic_craft_ammo_requested(char_id: StringName)
signal close_requested()

var _roster_header: Label
var _roster_box: VBoxContainer
var _storage_label: Label
var _dead_label: Label
var _right_slot: VBoxContainer
var _selected_char_id: StringName = &""
var _medic_heal_btn: Button
var _craft_ammo_btn: Button


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(1160, 660)
	offset_left = -580
	offset_top = -330
	offset_right = 580
	offset_bottom = 330
	add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_textured_style(DarkThemeFactory.TEX_COMMUNITY_BG, Color(0.56, 0.56, 0.58, 0.98), 16)
	)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# Cabecera táctica
	var top_card := PanelContainer.new()
	top_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.84, Color(0.46, 0.38, 0.24, 0.95), 10)
	)
	root_v.add_child(top_card)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	top_card.add_child(top_bar)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_SURVIVAL_CREST)
	crest.custom_minimum_size = Vector2(38, 38)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_bar.add_child(crest)

	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 1)
	top_bar.add_child(title_stack)

	var title := Label.new()
	title.text = "COMUNIDAD, ALMACÉN Y PROGRESIÓN"
	title.add_theme_font_size_override("font_size", 17)
	title.modulate = Color(0.95, 0.80, 0.44, 1.0)
	title_stack.add_child(title)

	var hint := Label.new()
	hint.text = "[C] Cerrar menú   ·   [F] Cambiar al acompañante cercano   ·   [H] Usar botiquín"
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(0.70, 0.72, 0.70, 1.0)
	title_stack.add_child(hint)

	_medic_heal_btn = Button.new()
	_medic_heal_btn.text = "Médico: Curar Base"
	DarkThemeFactory.style_accent_button(_medic_heal_btn, Color(0.10, 0.24, 0.16, 0.95), Color(0.36, 0.72, 0.46, 0.95))
	_medic_heal_btn.pressed.connect(func() -> void: medic_heal_base_requested.emit())
	top_bar.add_child(_medic_heal_btn)

	_craft_ammo_btn = Button.new()
	_craft_ammo_btn.text = "Mecánico: Fabricar Munición (5 chatarra)"
	DarkThemeFactory.style_accent_button(_craft_ammo_btn, Color(0.24, 0.18, 0.09, 0.95), Color(0.80, 0.60, 0.26, 0.95))
	_craft_ammo_btn.pressed.connect(func() -> void: mechanic_craft_ammo_requested.emit(_selected_char_id))
	top_bar.add_child(_craft_ammo_btn)

	var close_btn := Button.new()
	close_btn.text = "Cerrar [C]"
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	# Cuerpo principal
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root_v.add_child(body)

	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(465, 0)
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.78, Color(0.30, 0.31, 0.34, 0.90), 10)
	)
	body.add_child(left_panel)

	var left_v := VBoxContainer.new()
	left_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_v)

	_roster_header = Label.new()
	_roster_header.add_theme_font_size_override("font_size", 13)
	_roster_header.modulate = Color(0.90, 0.78, 0.48, 1.0)
	left_v.add_child(_roster_header)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(left_scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_roster_box)

	var storage_panel := PanelContainer.new()
	storage_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.86, Color(0.35, 0.42, 0.34, 0.92), 10)
	)
	left_v.add_child(storage_panel)

	_storage_label = Label.new()
	_storage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_storage_label.add_theme_font_size_override("font_size", 12)
	_storage_label.text = "Almacén del personaje seleccionado"
	storage_panel.add_child(_storage_label)

	_dead_label = Label.new()
	_dead_label.modulate = Color(0.88, 0.44, 0.40, 1.0)
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead_label.add_theme_font_size_override("font_size", 12)
	left_v.add_child(_dead_label)

	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.76, Color(0.30, 0.31, 0.34, 0.90), 10)
	)
	body.add_child(right_card)

	_right_slot = VBoxContainer.new()
	_right_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_child(_right_slot)


func get_right_slot() -> VBoxContainer:
	return _right_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	inventories: Dictionary = {},
	switch_checks: Dictionary = {},
	has_medic: bool = false,
	has_mechanic: bool = false
) -> void:
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	_medic_heal_btn.disabled = not has_medic
	_craft_ammo_btn.disabled = not has_mechanic

	for c: Node in _roster_box.get_children():
		c.queue_free()

	_roster_header.text = "SUPERVIVIENTES VIVOS: %d/%d   ·   ACOMPAÑANTES: %d/%d" % [
		roster.get_alive_count(),
		CommunityRosterLogic.MAX_ALIVE_MEMBERS,
		roster.companion_ids.size(),
		CommunityRosterLogic.MAX_COMPANIONS,
	]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_name: String = str(class_names.get(rec["class_id"], rec["class_id"]))
		var role_tag: String = "EN BASE"
		var role_col := Color(0.68, 0.72, 0.75, 1.0)
		if cid == roster.active_char_id:
			role_tag = "ACTIVO"
			role_col = Color(0.95, 0.80, 0.38, 1.0)
		elif roster.companion_ids.has(cid):
			role_tag = "ACOMPAÑANTE"
			role_col = Color(0.54, 0.86, 0.62, 1.0)

		var hp: float = float(rec.get("hp", 100.0))
		var max_hp: float = float(rec.get("max_hp", 100.0))
		var hp_ratio: float = hp / maxf(1.0, max_hp)
		var is_sel: bool = (cid == _selected_char_id)
		var cls_id: StringName = StringName(rec.get("class_id", &""))
		var accent_col := Color(0.46, 0.56, 0.68, 0.90)
		if cls_id == &"medic":
			accent_col = Color(0.36, 0.78, 0.48, 0.94)
		elif cls_id == &"mechanic":
			accent_col = Color(0.86, 0.64, 0.26, 0.94)
		elif cls_id == &"breacher" or cls_id == &"raider":
			accent_col = Color(0.82, 0.36, 0.28, 0.92)

		var card := PanelContainer.new()
		var border_col: Color = Color(0.92, 0.72, 0.28, 0.98) if is_sel else Color(accent_col.r * 0.65, accent_col.g * 0.65, accent_col.b * 0.65, 0.85)
		var bg_alpha: float = 0.90 if is_sel else 0.72
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(bg_alpha, border_col, 8))
		_roster_box.add_child(card)

		var card_v := VBoxContainer.new()
		card_v.add_theme_constant_override("separation", 5)
		card.add_child(card_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 6)
		card_v.add_child(top_row)

		var badge_dot := ColorRect.new()
		badge_dot.color = accent_col
		badge_dot.custom_minimum_size = Vector2(5, 22)
		top_row.add_child(badge_dot)

		var target_id: StringName = cid
		var inspect_btn := Button.new()
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "▶ " if is_sel else ""
		inspect_btn.text = "%s%s  ·  %s" % [prefix, str(rec["name"]), cls_name]
		inspect_btn.pressed.connect(func() -> void:
			_selected_char_id = target_id
			inspect_character_requested.emit(target_id)
		)
		top_row.add_child(inspect_btn)

		var role_lbl := Label.new()
		role_lbl.text = "[%s]" % role_tag
		role_lbl.add_theme_font_size_override("font_size", 11)
		role_lbl.modulate = role_col
		top_row.add_child(role_lbl)

		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 8)
		card_v.add_child(hp_row)

		var hp_bar := ProgressBar.new()
		hp_bar.min_value = 0.0
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.show_percentage = false
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.custom_minimum_size = Vector2(0, 8)
		var bar_fill := Color(0.32, 0.64, 0.36, 0.95)
		if hp_ratio < 0.38:
			bar_fill = Color(0.76, 0.20, 0.20, 0.96)
		elif hp_ratio < 0.72:
			bar_fill = Color(0.80, 0.58, 0.22, 0.96)
		DarkThemeFactory.style_progress_bar(hp_bar, bar_fill)
		hp_row.add_child(hp_bar)

		var hp_txt := Label.new()
		hp_txt.text = "%.0f/%.0f HP" % [hp, max_hp]
		hp_txt.add_theme_font_size_override("font_size", 11)
		hp_txt.custom_minimum_size = Vector2(72, 0)
		hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_row.add_child(hp_txt)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 6)
		card_v.add_child(btn_row)

		if cid != roster.active_char_id:
			var switch_btn := Button.new()
			var chk: Dictionary = switch_checks.get(cid, {"allowed": true, "reason": ""})
			var allowed: bool = bool(chk.get("allowed", true))
			switch_btn.text = "Controlar" if allowed else "Muy lejos"
			switch_btn.disabled = not allowed
			switch_btn.tooltip_text = str(chk.get("reason", ""))
			switch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			switch_btn.pressed.connect(func() -> void: switch_character_requested.emit(target_id))
			btn_row.add_child(switch_btn)

			var comp_btn := Button.new()
			comp_btn.text = "Quitar acompañante" if roster.companion_ids.has(cid) else "+ Acompañante"
			comp_btn.disabled = (not roster.companion_ids.has(cid)) and roster.companion_ids.size() >= CommunityRosterLogic.MAX_COMPANIONS
			comp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			comp_btn.pressed.connect(func() -> void: toggle_companion_requested.emit(target_id))
			btn_row.add_child(comp_btn)
		else:
			var active_note := Label.new()
			active_note.text = "Personaje bajo tu control actual"
			active_note.add_theme_font_size_override("font_size", 11)
			active_note.modulate = Color(0.72, 0.72, 0.66, 0.9)
			active_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn_row.add_child(active_note)

		var kill_btn := Button.new()
		kill_btn.text = "Baja"
		kill_btn.tooltip_text = "Simular muerte permanente"
		kill_btn.disabled = roster.get_alive_count() <= 1
		kill_btn.pressed.connect(func() -> void: simulate_permadeath_requested.emit(target_id))
		btn_row.add_child(kill_btn)

	# Almacén propio del personaje seleccionado
	var inv: CharacterInventoryLogic = inventories.get(_selected_char_id, null) as CharacterInventoryLogic
	if inv != null:
		var sel_name: String = str(roster.members.get(_selected_char_id, {}).get("name", ""))
		var ammo_parts: Array[String] = []
		for wid: StringName in inv.allowed_ranged_ids:
			ammo_parts.append("%s %d/%d" % [GameDataCatalog.get_weapon_display_name(wid), inv.get_mag(wid), inv.get_reserve(wid)])
		_storage_label.text = "ALMACÉN PERSONAL — %s\nEquipada: %s  |  Melee: %s\nMunición: %s\nBotiquines: %d  |  Chatarra: %d" % [
			sel_name.to_upper(),
			GameDataCatalog.get_weapon_display_name(inv.equipped_ranged_id),
			GameDataCatalog.get_weapon_display_name(inv.equipped_melee_id),
			" · ".join(ammo_parts),
			inv.medkits,
			inv.scrap,
		]
	else:
		_storage_label.text = ""

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_label.text = ""
		_dead_label.visible = false
	else:
		_dead_label.visible = true
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas permanentes: " + ", ".join(names)
