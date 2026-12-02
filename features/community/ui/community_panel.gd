class_name CommunityPanel
extends PanelContainer

## Centro de Mando por pestañas (tecla C):
## - Pestaña 0: INVENTARIO (ranuras visuales 9-slice con iconos de armas, munición, botiquines y acciones de base).
## - Pestaña 1: COMUNIDAD (roster con retratos circulares, barra de vida, relevo y acompañantes).
## - Pestaña 2 / 3: HABILIDADES y ATRIBUTOS (alojan el slot de progresión desacoplado).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal medic_heal_base_requested()
signal mechanic_craft_ammo_requested(char_id: StringName)
signal tab_changed(tab_index: int)
signal close_requested()

enum TabIndex {
	INVENTORY = 0,
	COMMUNITY = 1,
	SKILLS = 2,
	ATTRIBUTES = 3,
}

var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.INVENTORY

var _tab_buttons: Array[Button] = []
var _inspected_chip: Label

var _inventory_tab: VBoxContainer
var _inv_char_strip: HBoxContainer
var _inv_selected_header: Label
var _inv_equip_grid: GridContainer
var _inv_ammo_grid: GridContainer
var _medic_heal_btn: Button
var _craft_ammo_btn: Button

var _community_tab: VBoxContainer
var _roster_header: Label
var _roster_box: VBoxContainer
var _dead_row: HBoxContainer
var _dead_label: Label

var _progression_tab: VBoxContainer
var _right_slot: VBoxContainer


func _ready() -> void:
	_build_ui()
	_select_tab(_active_tab)


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(980, 620)
	offset_left = -490
	offset_top = -310
	offset_right = 490
	offset_bottom = 310
	add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(20))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# 1. Cabecera limpia con emblema transparente + personaje inspeccionado + cerrar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_v.add_child(top_bar)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_UI_CREST_SANCTUARY)
	crest.custom_minimum_size = Vector2(40, 40)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_bar.add_child(crest)

	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 1)
	top_bar.add_child(title_stack)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY  //  CENTRO DE MANDO"
	title.add_theme_font_size_override("font_size", 17)
	title.modulate = Color(0.95, 0.82, 0.48, 1.0)
	title_stack.add_child(title)

	_inspected_chip = Label.new()
	_inspected_chip.text = "Superviviente seleccionado"
	_inspected_chip.add_theme_font_size_override("font_size", 12)
	_inspected_chip.modulate = Color(0.76, 0.80, 0.76, 1.0)
	title_stack.add_child(_inspected_chip)

	var close_btn := Button.new()
	close_btn.text = "Cerrar [C]"
	close_btn.custom_minimum_size = Vector2(108, 34)
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	# 2. Barra de 4 pestañas ordenadas
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 8)
	root_v.add_child(tab_bar)

	var tab_specs: Array[Dictionary] = [
		{"idx": TabIndex.INVENTORY, "label": "INVENTARIO", "icon": DarkThemeFactory.get_item_icon(&"backpack")},
		{"idx": TabIndex.COMMUNITY, "label": "COMUNIDAD", "icon": DarkThemeFactory.get_item_icon(&"shield")},
		{"idx": TabIndex.SKILLS, "label": "HABILIDADES", "icon": DarkThemeFactory.load_texture(DarkThemeFactory.TEX_NODE_KEYSTONE)},
		{"idx": TabIndex.ATTRIBUTES, "label": "ATRIBUTOS", "icon": DarkThemeFactory.get_item_icon(&"wrench")},
	]
	for spec: Dictionary in tab_specs:
		var t_idx: int = int(spec["idx"])
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.icon = spec["icon"] as Texture2D
		btn.expand_icon = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_tab(t_idx))
		tab_bar.add_child(btn)
		_tab_buttons.append(btn)

	root_v.add_child(HSeparator.new())

	# 3. Contenedor de pestañas
	var tab_stage := Control.new()
	tab_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(tab_stage)

	_build_inventory_tab(tab_stage)
	_build_community_tab(tab_stage)
	_build_progression_tab(tab_stage)


func _build_inventory_tab(parent: Control) -> void:
	_inventory_tab = VBoxContainer.new()
	_inventory_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	_inventory_tab.add_theme_constant_override("separation", 10)
	parent.add_child(_inventory_tab)

	# Selector rápido de superviviente con retratos circulares
	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8))
	_inventory_tab.add_child(strip_panel)

	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 10)
	strip_panel.add_child(strip_row)

	_inv_selected_header = Label.new()
	_inv_selected_header.text = "MOCHILA"
	_inv_selected_header.custom_minimum_size = Vector2(210, 0)
	_inv_selected_header.add_theme_font_size_override("font_size", 13)
	_inv_selected_header.modulate = Color(0.92, 0.80, 0.46, 1.0)
	strip_row.add_child(_inv_selected_header)

	var strip_scroll := ScrollContainer.new()
	strip_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.custom_minimum_size = Vector2(0, 44)
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_row.add_child(strip_scroll)

	_inv_char_strip = HBoxContainer.new()
	_inv_char_strip.add_theme_constant_override("separation", 6)
	strip_scroll.add_child(_inv_char_strip)

	# Dos columnas limpias: Equipo Activo + Munición y Acciones de Base
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	_inventory_tab.add_child(cols)

	var equip_panel := PanelContainer.new()
	equip_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_panel.size_flags_stretch_ratio = 0.95
	equip_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))
	cols.add_child(equip_panel)

	var equip_v := VBoxContainer.new()
	equip_v.add_theme_constant_override("separation", 10)
	equip_panel.add_child(equip_v)

	var eq_title := Label.new()
	eq_title.text = "EQUIPO EQUIPADO Y SUMINISTROS"
	eq_title.add_theme_font_size_override("font_size", 12)
	eq_title.modulate = Color(0.90, 0.78, 0.46, 1.0)
	equip_v.add_child(eq_title)

	_inv_equip_grid = GridContainer.new()
	_inv_equip_grid.columns = 2
	_inv_equip_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inv_equip_grid.add_theme_constant_override("h_separation", 10)
	_inv_equip_grid.add_theme_constant_override("v_separation", 10)
	equip_v.add_child(_inv_equip_grid)

	var ammo_panel := PanelContainer.new()
	ammo_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ammo_panel.size_flags_stretch_ratio = 1.15
	ammo_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))
	cols.add_child(ammo_panel)

	var ammo_v := VBoxContainer.new()
	ammo_v.add_theme_constant_override("separation", 10)
	ammo_panel.add_child(ammo_v)

	var am_title := Label.new()
	am_title.text = "MUNICIÓN POR ARMA PERMITIDA"
	am_title.add_theme_font_size_override("font_size", 12)
	am_title.modulate = Color(0.90, 0.78, 0.46, 1.0)
	ammo_v.add_child(am_title)

	var ammo_scroll := ScrollContainer.new()
	ammo_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ammo_v.add_child(ammo_scroll)

	_inv_ammo_grid = GridContainer.new()
	_inv_ammo_grid.columns = 2
	_inv_ammo_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_ammo_grid.add_theme_constant_override("h_separation", 10)
	_inv_ammo_grid.add_theme_constant_override("v_separation", 10)
	ammo_scroll.add_child(_inv_ammo_grid)

	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 10)
	ammo_v.add_child(actions_row)

	_medic_heal_btn = Button.new()
	_medic_heal_btn.text = "Médico: Curar Base"
	_medic_heal_btn.icon = DarkThemeFactory.get_item_icon(&"medkit")
	_medic_heal_btn.expand_icon = true
	_medic_heal_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_medic_heal_btn.custom_minimum_size = Vector2(0, 38)
	DarkThemeFactory.style_tactical_button(_medic_heal_btn, false)
	_medic_heal_btn.pressed.connect(func() -> void: medic_heal_base_requested.emit())
	actions_row.add_child(_medic_heal_btn)

	_craft_ammo_btn = Button.new()
	_craft_ammo_btn.text = "Mecánico: Munición (5 chatarra)"
	_craft_ammo_btn.icon = DarkThemeFactory.get_item_icon(&"wrench")
	_craft_ammo_btn.expand_icon = true
	_craft_ammo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_ammo_btn.custom_minimum_size = Vector2(0, 38)
	DarkThemeFactory.style_tactical_button(_craft_ammo_btn, true)
	_craft_ammo_btn.pressed.connect(func() -> void: mechanic_craft_ammo_requested.emit(_selected_char_id))
	actions_row.add_child(_craft_ammo_btn)


func _build_community_tab(parent: Control) -> void:
	_community_tab = VBoxContainer.new()
	_community_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	_community_tab.add_theme_constant_override("separation", 10)
	parent.add_child(_community_tab)

	_roster_header = Label.new()
	_roster_header.add_theme_font_size_override("font_size", 13)
	_roster_header.modulate = Color(0.90, 0.78, 0.48, 1.0)
	_community_tab.add_child(_roster_header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_community_tab.add_child(scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_roster_box)

	_dead_row = HBoxContainer.new()
	_dead_row.add_theme_constant_override("separation", 8)
	_dead_row.visible = false
	_community_tab.add_child(_dead_row)

	var skull_icon := TextureRect.new()
	skull_icon.texture = DarkThemeFactory.get_item_icon(&"skull")
	skull_icon.custom_minimum_size = Vector2(20, 20)
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dead_row.add_child(skull_icon)

	_dead_label = Label.new()
	_dead_label.modulate = Color(0.88, 0.44, 0.40, 1.0)
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dead_label.add_theme_font_size_override("font_size", 12)
	_dead_row.add_child(_dead_label)


func _build_progression_tab(parent: Control) -> void:
	_progression_tab = VBoxContainer.new()
	_progression_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_progression_tab)

	_right_slot = VBoxContainer.new()
	_right_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progression_tab.add_child(_right_slot)


func _select_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	if _inventory_tab != null:
		_inventory_tab.visible = (_active_tab == TabIndex.INVENTORY)
	if _community_tab != null:
		_community_tab.visible = (_active_tab == TabIndex.COMMUNITY)
	if _progression_tab != null:
		_progression_tab.visible = (_active_tab == TabIndex.SKILLS or _active_tab == TabIndex.ATTRIBUTES)
	for i: int in _tab_buttons.size():
		DarkThemeFactory.style_tactical_button(_tab_buttons[i], i == _active_tab)
	tab_changed.emit(_active_tab)


func get_right_slot() -> VBoxContainer:
	return _right_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func _make_portrait_avatar(class_id: StringName, px: float) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(px, px)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var inset: float = roundf(px * 0.10)
	var portrait := TextureRect.new()
	portrait.texture = DarkThemeFactory.get_portrait_texture(class_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = inset
	portrait.offset_top = inset
	portrait.offset_right = -inset
	portrait.offset_bottom = -inset
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(portrait)

	var ring := TextureRect.new()
	ring.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_PORTRAIT_RING)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ring)
	return root


func _make_slot_card(icon_tex: Texture2D, title_txt: String, sub_txt: String, accent_col: Color = Color(0.90, 0.88, 0.80, 1.0)) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", DarkThemeFactory.make_slot_style(10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.texture = icon_tex
	icon_rect.custom_minimum_size = Vector2(46, 46)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon_rect)

	var txt_v := VBoxContainer.new()
	txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	txt_v.add_theme_constant_override("separation", 2)
	row.add_child(txt_v)

	var t_lbl := Label.new()
	t_lbl.text = title_txt
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.modulate = accent_col
	txt_v.add_child(t_lbl)

	var s_lbl := Label.new()
	s_lbl.text = sub_txt
	s_lbl.add_theme_font_size_override("font_size", 13)
	s_lbl.modulate = Color(0.94, 0.94, 0.90, 1.0)
	txt_v.add_child(s_lbl)

	return card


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

	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {})
	if not sel_rec.is_empty():
		var sel_cls_name: String = str(class_names.get(sel_rec["class_id"], sel_rec["class_id"]))
		var sel_tag: String = "ACTIVO" if _selected_char_id == roster.active_char_id else ("ACOMPAÑANTE" if roster.companion_ids.has(_selected_char_id) else "EN BASE")
		_inspected_chip.text = "Inspeccionando: %s · %s [%s]" % [str(sel_rec["name"]), sel_cls_name, sel_tag]
		_inv_selected_header.text = "MOCHILA DE %s" % str(sel_rec["name"]).to_upper()

	# --- Actualizar Pestaña Inventario ---
	for c: Node in _inv_char_strip.get_children():
		c.queue_free()
	for cid: StringName in roster.get_alive_ids():
		var rec_chip: Dictionary = roster.members[cid]
		var target_id: StringName = cid
		var chip_btn := Button.new()
		chip_btn.text = str(rec_chip["name"])
		chip_btn.icon = DarkThemeFactory.get_portrait_texture(StringName(rec_chip.get("class_id", &"soldier")))
		chip_btn.expand_icon = true
		chip_btn.custom_minimum_size = Vector2(118, 36)
		DarkThemeFactory.style_tactical_button(chip_btn, cid == _selected_char_id)
		chip_btn.pressed.connect(func() -> void:
			_selected_char_id = target_id
			inspect_character_requested.emit(target_id)
		)
		_inv_char_strip.add_child(chip_btn)

	for c: Node in _inv_equip_grid.get_children():
		c.queue_free()
	for c: Node in _inv_ammo_grid.get_children():
		c.queue_free()

	var inv: CharacterInventoryLogic = inventories.get(_selected_char_id, null) as CharacterInventoryLogic
	if inv != null:
		var r_id: StringName = inv.equipped_ranged_id
		var m_id: StringName = inv.equipped_melee_id
		_inv_equip_grid.add_child(_make_slot_card(
			DarkThemeFactory.get_weapon_icon(r_id),
			"ARMA PRINCIPAL",
			"%s (%d/%d)" % [GameDataCatalog.get_weapon_display_name(r_id), inv.get_mag(r_id), inv.get_reserve(r_id)],
			Color(0.94, 0.80, 0.44, 1.0)
		))
		_inv_equip_grid.add_child(_make_slot_card(
			DarkThemeFactory.get_weapon_icon(m_id),
			"ARMA MELEE",
			GameDataCatalog.get_weapon_display_name(m_id),
			Color(0.84, 0.86, 0.88, 1.0)
		))
		_inv_equip_grid.add_child(_make_slot_card(
			DarkThemeFactory.get_item_icon(&"medkit"),
			"BOTIQUINES",
			"x%d disponibles [H]" % inv.medkits,
			Color(0.58, 0.88, 0.64, 1.0)
		))
		_inv_equip_grid.add_child(_make_slot_card(
			DarkThemeFactory.get_item_icon(&"scrap"),
			"CHATARRA",
			"x%d piezas" % inv.scrap,
			Color(0.88, 0.72, 0.42, 1.0)
		))

		for wid: StringName in inv.allowed_ranged_ids:
			var w_icon: Texture2D = DarkThemeFactory.get_weapon_icon(wid)
			if w_icon == null:
				w_icon = DarkThemeFactory.get_item_icon(&"ammo")
			var is_eq: bool = (wid == inv.equipped_ranged_id)
			_inv_ammo_grid.add_child(_make_slot_card(
				w_icon,
				GameDataCatalog.get_weapon_display_name(wid),
				"Cargador %d  ·  Reserva %d" % [inv.get_mag(wid), inv.get_reserve(wid)],
				Color(0.96, 0.82, 0.44, 1.0) if is_eq else Color(0.74, 0.76, 0.76, 1.0)
			))

	# --- Actualizar Pestaña Comunidad ---
	for c: Node in _roster_box.get_children():
		c.queue_free()

	_roster_header.text = "SUPERVIVIENTES VIVOS: %d/%d   ·   ACOMPAÑANTES EN EXPEDICIÓN: %d/%d" % [
		roster.get_alive_count(),
		CommunityRosterLogic.MAX_ALIVE_MEMBERS,
		roster.companion_ids.size(),
		CommunityRosterLogic.MAX_COMPANIONS,
	]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_id: StringName = StringName(rec.get("class_id", &"soldier"))
		var cls_name: String = str(class_names.get(cls_id, cls_id))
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

		var card := PanelContainer.new()
		var tint := Color(1.08, 1.02, 0.88, 1.0) if is_sel else Color(0.86, 0.87, 0.90, 0.94)
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, tint))
		_roster_box.add_child(card)

		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 12)
		card.add_child(card_row)

		card_row.add_child(_make_portrait_avatar(cls_id, 48.0))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 5)
		card_row.add_child(info_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		info_v.add_child(top_row)

		var target_id: StringName = cid
		var inspect_btn := Button.new()
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "▶ " if is_sel else ""
		inspect_btn.text = "%s%s  ·  %s" % [prefix, str(rec["name"]), cls_name]
		DarkThemeFactory.style_tactical_button(inspect_btn, is_sel)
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
		info_v.add_child(hp_row)

		var hp_bar := ProgressBar.new()
		hp_bar.min_value = 0.0
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.show_percentage = false
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.custom_minimum_size = Vector2(0, 9)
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
		hp_txt.custom_minimum_size = Vector2(74, 0)
		hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_row.add_child(hp_txt)

		# Columna derecha de acciones de personaje
		var btn_row := HBoxContainer.new()
		btn_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_row.add_theme_constant_override("separation", 6)
		card_row.add_child(btn_row)

		if cid != roster.active_char_id:
			var switch_btn := Button.new()
			var chk: Dictionary = switch_checks.get(cid, {"allowed": true, "reason": ""})
			var allowed: bool = bool(chk.get("allowed", true))
			switch_btn.text = "Controlar" if allowed else "Muy lejos"
			switch_btn.custom_minimum_size = Vector2(96, 34)
			switch_btn.disabled = not allowed
			switch_btn.tooltip_text = str(chk.get("reason", ""))
			DarkThemeFactory.style_tactical_button(switch_btn, allowed)
			switch_btn.pressed.connect(func() -> void: switch_character_requested.emit(target_id))
			btn_row.add_child(switch_btn)

			var comp_btn := Button.new()
			comp_btn.text = "Quitar" if roster.companion_ids.has(cid) else "+ Acomp."
			comp_btn.custom_minimum_size = Vector2(92, 34)
			comp_btn.disabled = (not roster.companion_ids.has(cid)) and roster.companion_ids.size() >= CommunityRosterLogic.MAX_COMPANIONS
			DarkThemeFactory.style_tactical_button(comp_btn, false)
			comp_btn.pressed.connect(func() -> void: toggle_companion_requested.emit(target_id))
			btn_row.add_child(comp_btn)
		else:
			var active_note := Label.new()
			active_note.text = "Control actual"
			active_note.custom_minimum_size = Vector2(194, 0)
			active_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			active_note.add_theme_font_size_override("font_size", 11)
			active_note.modulate = Color(0.84, 0.78, 0.56, 0.95)
			btn_row.add_child(active_note)

		var kill_btn := Button.new()
		kill_btn.text = "Baja"
		kill_btn.custom_minimum_size = Vector2(56, 34)
		kill_btn.tooltip_text = "Simular muerte permanente"
		kill_btn.disabled = roster.get_alive_count() <= 1
		DarkThemeFactory.style_tactical_button(kill_btn, false)
		kill_btn.pressed.connect(func() -> void: simulate_permadeath_requested.emit(target_id))
		btn_row.add_child(kill_btn)

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_row.visible = false
		_dead_label.text = ""
	else:
		_dead_row.visible = true
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas permanentes: " + ", ".join(names)
