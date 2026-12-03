class_name CommunityPanel
extends PanelContainer

## Centro de Mando a pantalla completa (tecla C):
## - Barra superior iluminada estilo táctico con pestañas [Q/E] y título editorial.
## - Pestaña 0: INVENTARIO (`InventoryTab`: paper doll + grilla D2 drag & drop + mods + baúl de base).
## - Pestaña 1: COMUNIDAD (`CommunityRosterTab`: roster con retratos, barra de vida, relevo y acompañantes).
## - Pestaña 2 / 3: HABILIDADES y ATRIBUTOS (alojan el slot de progresión desacoplado).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal tab_changed(tab_index: int)
signal close_requested()

signal backpack_move_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal armor_equip_requested(char_id: StringName, instance_id: StringName)
signal armor_unequip_requested(char_id: StringName, slot_key: int, target_cell: Vector2i)
signal ranged_equip_requested(char_id: StringName, instance_id: StringName, slot_idx: int)
signal ranged_unequip_requested(char_id: StringName, slot_idx: int, target_cell: Vector2i)
signal ranged_select_requested(char_id: StringName, slot_idx: int)
signal ranged_swap_requested(char_id: StringName)
signal melee_equip_requested(char_id: StringName, instance_id: StringName)
signal mod_attach_requested(char_id: StringName, slot_idx: int, mod_instance_id: StringName)
signal mod_detach_requested(char_id: StringName, slot_idx: int, mod_slot_type: int, target_cell: Vector2i)
signal medicine_use_requested(char_id: StringName, instance_id: StringName)
signal stash_deposit_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal stash_withdraw_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal stash_move_requested(instance_id: StringName, target_cell: Vector2i)

enum TabIndex {
	INVENTORY = 0,
	COMMUNITY = 1,
	SKILLS = 2,
	ATTRIBUTES = 3,
}

const TAB_TITLES: Array[String] = [
	"INVENTARIO",
	"COMUNIDAD",
	"HABILIDADES",
	"ATRIBUTOS",
]

var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.INVENTORY

var _tab_buttons: Array[UiChrome.TacticalTabButton] = []
var _section_title_label: Label
var _inspected_chip: Label
var _inventory_backdrop_sb: StyleBox
var _default_backdrop_sb: StyleBox

var _inventory_tab: InventoryTab
var _roster_tab: CommunityRosterTab
var _progression_tab: VBoxContainer
var _right_slot: VBoxContainer


func _ready() -> void:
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
	_inventory_backdrop_sb = DarkThemeFactory.make_inventory_backdrop_style()
	_default_backdrop_sb = DarkThemeFactory.make_screen_backdrop_style()
	add_theme_stylebox_override("panel", _inventory_backdrop_sb)

	add_child(DarkThemeFactory.create_grain_overlay())

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 42)
	outer_margin.add_theme_constant_override("margin_top", 22)
	outer_margin.add_theme_constant_override("margin_right", 42)
	outer_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(outer_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	outer_margin.add_child(root_v)

	# 1. Cabecera editorial: pestañas tácticas iluminadas a la izq + título grande a la der
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 16)
	top_bar.custom_minimum_size = Vector2(0, 52)
	root_v.add_child(top_bar)

	var tab_cluster := HBoxContainer.new()
	tab_cluster.add_theme_constant_override("separation", 6)
	tab_cluster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(tab_cluster)

	tab_cluster.add_child(UiChrome.make_keycap_badge("Q", 10))

	var tab_specs: Array[Dictionary] = [
		{"idx": TabIndex.INVENTORY, "label": "INVENTARIO", "icon": DarkThemeFactory.get_item_icon(&"backpack")},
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
		btn.custom_minimum_size = Vector2(138, 40)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: _select_tab(t_idx))
		tab_cluster.add_child(btn)
		_tab_buttons.append(btn)

	tab_cluster.add_child(UiChrome.make_keycap_badge("E", 10))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	var title_stack := VBoxContainer.new()
	title_stack.add_theme_constant_override("separation", 1)
	title_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_child(title_stack)

	_section_title_label = Label.new()
	_section_title_label.text = "INVENTARIO"
	_section_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_section_title_label.add_theme_font_size_override("font_size", 32)
	_section_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_section_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_section_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_section_title_label.modulate = UiPalette.TEXT_TITLE
	title_stack.add_child(_section_title_label)

	_inspected_chip = Label.new()
	_inspected_chip.text = "DEADLINE SANCTUARY · Superviviente seleccionado"
	_inspected_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_inspected_chip.add_theme_font_size_override("font_size", 11)
	_inspected_chip.modulate = UiPalette.TEXT_SECONDARY
	title_stack.add_child(_inspected_chip)

	var close_btn := Button.new()
	close_btn.text = "VOLVER"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var header_rule := ColorRect.new()
	header_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.28)
	header_rule.custom_minimum_size = Vector2(0, 1)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(header_rule)

	# 2. Contenedor principal de pestañas
	var tab_stage := Control.new()
	tab_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(tab_stage)

	_inventory_tab = InventoryTab.new()
	_inventory_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	tab_stage.add_child(_inventory_tab)
	_roster_tab = CommunityRosterTab.new()
	_roster_tab.set_anchors_preset(Control.PRESET_FULL_RECT)
	tab_stage.add_child(_roster_tab)
	_build_progression_tab(tab_stage)
	_forward_tab_signals()

	# 3. Barra inferior de atajos keycap
	var footer_rule := ColorRect.new()
	footer_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	footer_rule.custom_minimum_size = Vector2(0, 1)
	footer_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(footer_rule)

	var footer := UiChrome.make_footer_bar([
		{"key": "Q / E", "label": "Cambiar pestaña"},
		{"key": "Arrastrar", "label": "Mover / Equipar"},
		{"key": "Clic Der.", "label": "Acción rápida"},
		{"key": "C / ESC", "label": "Volver al juego"},
	])
	root_v.add_child(footer)


func _forward_tab_signals() -> void:
	## Reexpone las señales de las pestañas como API pública del panel.
	_inventory_tab.inspect_character_requested.connect(_on_inspect_requested)
	_roster_tab.inspect_character_requested.connect(_on_inspect_requested)
	_roster_tab.switch_character_requested.connect(switch_character_requested.emit)
	_roster_tab.toggle_companion_requested.connect(toggle_companion_requested.emit)
	_roster_tab.companion_order_requested.connect(companion_order_requested.emit)
	_roster_tab.simulate_permadeath_requested.connect(simulate_permadeath_requested.emit)

	_inventory_tab.backpack_move_requested.connect(backpack_move_requested.emit)
	_inventory_tab.armor_equip_requested.connect(armor_equip_requested.emit)
	_inventory_tab.armor_unequip_requested.connect(armor_unequip_requested.emit)
	_inventory_tab.ranged_equip_requested.connect(ranged_equip_requested.emit)
	_inventory_tab.ranged_unequip_requested.connect(ranged_unequip_requested.emit)
	_inventory_tab.ranged_select_requested.connect(ranged_select_requested.emit)
	_inventory_tab.ranged_swap_requested.connect(ranged_swap_requested.emit)
	_inventory_tab.melee_equip_requested.connect(melee_equip_requested.emit)
	_inventory_tab.mod_attach_requested.connect(mod_attach_requested.emit)
	_inventory_tab.mod_detach_requested.connect(mod_detach_requested.emit)
	_inventory_tab.medicine_use_requested.connect(medicine_use_requested.emit)
	_inventory_tab.stash_deposit_requested.connect(stash_deposit_requested.emit)
	_inventory_tab.stash_withdraw_requested.connect(stash_withdraw_requested.emit)
	_inventory_tab.stash_move_requested.connect(stash_move_requested.emit)


func _on_inspect_requested(char_id: StringName) -> void:
	_selected_char_id = char_id
	inspect_character_requested.emit(char_id)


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
	if _inventory_backdrop_sb != null and _default_backdrop_sb != null:
		add_theme_stylebox_override("panel", _inventory_backdrop_sb if _active_tab == TabIndex.INVENTORY else _default_backdrop_sb)
	if _inventory_tab != null:
		_inventory_tab.visible = (_active_tab == TabIndex.INVENTORY)
	if _roster_tab != null:
		_roster_tab.visible = (_active_tab == TabIndex.COMMUNITY)
	if _progression_tab != null:
		_progression_tab.visible = (_active_tab == TabIndex.SKILLS or _active_tab == TabIndex.ATTRIBUTES)
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_active_tab(i == _active_tab)
	if _section_title_label != null and _active_tab >= 0 and _active_tab < TAB_TITLES.size():
		_section_title_label.text = TAB_TITLES[_active_tab]
	tab_changed.emit(_active_tab)


func get_right_slot() -> VBoxContainer:
	return _right_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	inventories: Dictionary = {},
	switch_checks: Dictionary = {},
	stats_cache: Dictionary = {},
	base_stash: BaseStashLogic = null,
	in_base: bool = true,
	companion_orders: Dictionary = {}
) -> void:
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {})
	if not sel_rec.is_empty():
		var sel_cls_name: String = str(class_names.get(sel_rec["class_id"], sel_rec["class_id"]))
		var sel_tag: String = "ACTIVO" if _selected_char_id == roster.active_char_id else ("ACOMPAÑANTE" if roster.companion_ids.has(_selected_char_id) else "EN BASE")
		_inspected_chip.text = "%s · %s [%s]" % [str(sel_rec["name"]), sel_cls_name, sel_tag]

	_inventory_tab.refresh(roster, _selected_char_id, inventories, base_stash, stats_cache, in_base)
	_roster_tab.refresh(roster, class_names, switch_checks, _selected_char_id, companion_orders)
