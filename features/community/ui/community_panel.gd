class_name CommunityPanel
extends PanelContainer

## Centro de Mando Estratégico a pantalla completa (`[C]`, solo en zona segura):
## - Pestaña 0: COMUNIDAD (`CommunityRosterTab`: roster, relevo, acompañantes).
## - Pestaña 1 / 2: HABILIDADES y ATRIBUTOS (slot de progresión desacoplado + barra de supervivientes).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal tab_changed(tab_index: int)
signal close_requested()

enum TabIndex {
	COMMUNITY = 0,
	SKILLS = 1,
	ATTRIBUTES = 2,
}

const TAB_TITLES: Array[String] = [
	"COMUNIDAD",
	"HABILIDADES",
	"ATRIBUTOS",
]


class _SurvivorTabChip extends Button:
	var is_active_chip: bool = false

	func _init(p_name: String, portrait_tex: Texture2D, p_active: bool) -> void:
		is_active_chip = p_active
		flat = true
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(clampf(float(p_name.length()) * 7.5 + 54.0, 108.0, 176.0), 34.0)

		var empty_sb := StyleBoxEmpty.new()
		add_theme_stylebox_override("normal", empty_sb)
		add_theme_stylebox_override("hover", empty_sb)
		add_theme_stylebox_override("pressed", empty_sb)
		add_theme_stylebox_override("focus", empty_sb)

		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8.0
		row.offset_right = -8.0
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)

		var ring := UiPortraitRing.new(24.0, false, p_active)
		ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ring.set_portrait(portrait_tex)
		row.add_child(ring)

		var lbl := Label.new()
		lbl.text = p_name.to_upper()
		lbl.clip_text = true
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = UiPalette.TEXT_TITLE if p_active else UiPalette.TEXT_SECONDARY
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)

	func _draw() -> void:
		if is_active_chip:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.84, 0.88, 0.94, 0.08), true)
			draw_line(Vector2(4.0, size.y - 1.5), Vector2(size.x - 4.0, size.y - 1.5), UiPalette.TAB_ACTIVE_TOP, 2.0)
		elif is_hovered():
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.035), true)
			draw_line(Vector2(6.0, size.y - 1.0), Vector2(size.x - 6.0, size.y - 1.0), Color(0.75, 0.80, 0.86, 0.30), 1.0)


var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.COMMUNITY

var _tab_buttons: Array[UiChrome.TacticalTabButton] = []
var _section_title_label: Label
var _char_strip: HBoxContainer
var _roster_tab: CommunityRosterTab
var _progression_tab: VBoxContainer
var _progression_slot: VBoxContainer


func _init() -> void:
	_build_ui()
	_select_tab(_active_tab)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and not (get_viewport().gui_get_focus_owner() is LineEdit):
			if ek.keycode == KEY_Q:
				_select_tab(posmod(_active_tab - 1, _tab_buttons.size()))
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_E:
				_select_tab(posmod(_active_tab + 1, _tab_buttons.size()))
				get_viewport().set_input_as_handled()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	add_theme_stylebox_override("panel", DarkThemeFactory.make_inventory_backdrop_style())

	add_child(DarkThemeFactory.create_grain_overlay())

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 42)
	outer_margin.add_theme_constant_override("margin_top", 22)
	outer_margin.add_theme_constant_override("margin_right", 42)
	outer_margin.add_theme_constant_override("margin_bottom", 22)
	add_child(outer_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	outer_margin.add_child(root_v)

	# 1. Cabecera: pestañas tácticas [Q/E] + título + [×]
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	top_bar.custom_minimum_size = Vector2(0, 48)
	root_v.add_child(top_bar)

	var tab_cluster := HBoxContainer.new()
	tab_cluster.add_theme_constant_override("separation", 6)
	tab_cluster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(tab_cluster)

	tab_cluster.add_child(UiChrome.make_keycap_badge("Q", 10))

	var tab_specs: Array[Dictionary] = [
		{"idx": TabIndex.COMMUNITY, "label": "COMUNIDAD", "icon": DarkThemeFactory.get_item_icon(&"shield")},
		{"idx": TabIndex.SKILLS, "label": "HABILIDADES", "icon": DarkThemeFactory.get_item_icon(&"scrap")},
		{"idx": TabIndex.ATTRIBUTES, "label": "ATRIBUTOS", "icon": DarkThemeFactory.get_item_icon(&"wrench")},
	]
	for spec: Dictionary in tab_specs:
		var t_idx: int = int(spec["idx"])
		var btn := UiChrome.TacticalTabButton.new()
		btn.text = str(spec["label"])
		btn.icon = spec["icon"] as Texture2D
		btn.expand_icon = true
		btn.has_left_divider = (t_idx > 0)
		btn.custom_minimum_size = Vector2(146, 40)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_tab(t_idx))
		tab_cluster.add_child(btn)
		_tab_buttons.append(btn)

	tab_cluster.add_child(UiChrome.make_keycap_badge("E", 10))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_section_title_label = Label.new()
	_section_title_label.text = "COMUNIDAD"
	_section_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_section_title_label.add_theme_font_size_override("font_size", 30)
	_section_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_section_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_section_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_section_title_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_section_title_label)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.tooltip_text = "[C] / [ESC]"
	close_btn.custom_minimum_size = Vector2(34, 30)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var header_rule := ColorRect.new()
	header_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.28)
	header_rule.custom_minimum_size = Vector2(0, 1)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(header_rule)

	# 2. Tira de selección rápida de supervivientes (para consultar árboles/atributos de cualquiera)
	var strip_scroll := ScrollContainer.new()
	strip_scroll.custom_minimum_size = Vector2(0, 36)
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(strip_scroll)

	_char_strip = HBoxContainer.new()
	_char_strip.add_theme_constant_override("separation", 6)
	strip_scroll.add_child(_char_strip)

	# 3. Contenedor de pestañas
	var tab_stage := Control.new()
	tab_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(tab_stage)

	_roster_tab = CommunityRosterTab.new()
	_roster_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	tab_stage.add_child(_roster_tab)
	_build_progression_tab(tab_stage)

	_roster_tab.inspect_character_requested.connect(_on_inspect_requested)
	_roster_tab.switch_character_requested.connect(switch_character_requested.emit)
	_roster_tab.toggle_companion_requested.connect(toggle_companion_requested.emit)
	_roster_tab.companion_order_requested.connect(companion_order_requested.emit)
	_roster_tab.simulate_permadeath_requested.connect(simulate_permadeath_requested.emit)


func _on_inspect_requested(char_id: StringName) -> void:
	_selected_char_id = char_id
	inspect_character_requested.emit(char_id)


func _build_progression_tab(parent: Control) -> void:
	_progression_tab = VBoxContainer.new()
	_progression_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_progression_tab)

	_progression_slot = VBoxContainer.new()
	_progression_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progression_tab.add_child(_progression_slot)


func _select_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	if _roster_tab != null:
		_roster_tab.visible = (_active_tab == TabIndex.COMMUNITY)
	if _progression_tab != null:
		_progression_tab.visible = (_active_tab == TabIndex.SKILLS or _active_tab == TabIndex.ATTRIBUTES)
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_active_tab(i == _active_tab)
	if _section_title_label != null and _active_tab >= 0 and _active_tab < TAB_TITLES.size():
		_section_title_label.text = TAB_TITLES[_active_tab]
	tab_changed.emit(_active_tab)


func get_progression_slot() -> VBoxContainer:
	return _progression_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	switch_checks: Dictionary = {},
	companion_orders: Dictionary = {}
) -> void:
	if roster == null:
		return
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	for c: Node in _char_strip.get_children():
		c.queue_free()
	for cid: StringName in roster.get_alive_ids():
		var rec_chip: Dictionary = roster.members[cid]
		var target_id: StringName = cid
		var p_tex: Texture2D = DarkThemeFactory.get_portrait_texture(StringName(rec_chip.get("class_id", &"soldier")))
		var chip_btn := _SurvivorTabChip.new(str(rec_chip["name"]), p_tex, cid == _selected_char_id)
		chip_btn.pressed.connect(func() -> void:
			_on_inspect_requested(target_id)
		)
		_char_strip.add_child(chip_btn)

	_roster_tab.refresh(roster, class_names, switch_checks, _selected_char_id, companion_orders)
