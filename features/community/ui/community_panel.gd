class_name CommunityPanel
extends PanelContainer

## Centro de Mando por pestañas (tecla C):
## - Pestaña 0: INVENTARIO (personaje visible 3D + paper doll por zonas + grilla D2 drag & drop + mods + baúl de base).
## - Pestaña 1: COMUNIDAD (roster con retratos circulares, barra de vida, relevo y acompañantes).
## - Pestaña 2 / 3: HABILIDADES y ATRIBUTOS (alojan el slot de progresión desacoplado).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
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

var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.INVENTORY
var _show_stash_mode: bool = false
var _selected_item_id: StringName = &""
var _selected_item_source: StringName = &"backpack"

var _last_inv: CharacterInventoryLogic
var _last_stash: BaseStashLogic
var _last_in_base: bool = true

var _tab_buttons: Array[Button] = []
var _inspected_chip: Label

var _inventory_tab: VBoxContainer
var _inv_char_strip: HBoxContainer
var _inv_selected_header: Label
var _paper_doll: PaperDollPreview
var _stash_toggle_btn: Button
var _grid_title_label: Label
var _backpack_grid_view: InventoryGridView
var _stash_grid_view: InventoryGridView
var _stash_side_box: VBoxContainer
var _stash_status_label: Label
var _inspector_box: PanelContainer
var _inspector_title: Label
var _inspector_body: Label
var _inspector_actions: VBoxContainer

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
	custom_minimum_size = Vector2(1160, 670)
	offset_left = -580
	offset_top = -335
	offset_right = 580
	offset_bottom = 335
	add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(18))

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	# 1. Cabecera limpia con emblema transparente + personaje inspeccionado + cerrar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root_v.add_child(top_bar)

	var crest := TextureRect.new()
	crest.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_UI_CREST_SANCTUARY)
	crest.custom_minimum_size = Vector2(38, 38)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_bar.add_child(crest)

	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 1)
	top_bar.add_child(title_stack)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY  //  CENTRO DE MANDO"
	title.add_theme_font_size_override("font_size", 16)
	title.modulate = Color(0.95, 0.82, 0.48, 1.0)
	title_stack.add_child(title)

	_inspected_chip = Label.new()
	_inspected_chip.text = "Superviviente seleccionado"
	_inspected_chip.add_theme_font_size_override("font_size", 12)
	_inspected_chip.modulate = Color(0.76, 0.80, 0.76, 1.0)
	title_stack.add_child(_inspected_chip)

	var close_btn := Button.new()
	close_btn.text = "Cerrar [C]"
	close_btn.custom_minimum_size = Vector2(104, 32)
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
		btn.custom_minimum_size = Vector2(0, 34)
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
	_inventory_tab.add_theme_constant_override("separation", 8)
	parent.add_child(_inventory_tab)

	# Tira superior de selector de superviviente + acceso al Baúl de Base
	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(6))
	_inventory_tab.add_child(strip_panel)

	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 8)
	strip_panel.add_child(strip_row)

	_inv_selected_header = Label.new()
	_inv_selected_header.text = "EQUIPO"
	_inv_selected_header.custom_minimum_size = Vector2(165, 0)
	_inv_selected_header.add_theme_font_size_override("font_size", 12)
	_inv_selected_header.modulate = Color(0.92, 0.80, 0.46, 1.0)
	strip_row.add_child(_inv_selected_header)

	var strip_scroll := ScrollContainer.new()
	strip_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.custom_minimum_size = Vector2(0, 40)
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_row.add_child(strip_scroll)

	_inv_char_strip = HBoxContainer.new()
	_inv_char_strip.add_theme_constant_override("separation", 6)
	strip_scroll.add_child(_inv_char_strip)

	_stash_toggle_btn = Button.new()
	_stash_toggle_btn.text = "BAÚL DE BASE (10x8)"
	_stash_toggle_btn.custom_minimum_size = Vector2(170, 34)
	DarkThemeFactory.style_tactical_button(_stash_toggle_btn, false)
	_stash_toggle_btn.pressed.connect(func() -> void:
		_show_stash_mode = not _show_stash_mode
		_apply_right_pane_mode()
	)
	strip_row.add_child(_stash_toggle_btn)

	# Workspace 2 columnas: Izq = Personaje 3D + Paper Doll + 8 Stats | Der = Grilla D2 + Inspector / Baúl
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 10)
	_inventory_tab.add_child(workspace)

	var doll_panel := PanelContainer.new()
	doll_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	doll_panel.size_flags_stretch_ratio = 0.96
	doll_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8))
	workspace.add_child(doll_panel)

	_paper_doll = PaperDollPreview.new()
	_paper_doll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper_doll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	doll_panel.add_child(_paper_doll)
	_connect_paper_doll_signals()

	# Columna derecha: Mochila D2 + Inspector / Baúl Compartido
	var grid_panel := PanelContainer.new()
	grid_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_panel.size_flags_stretch_ratio = 1.04
	grid_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8))
	workspace.add_child(grid_panel)

	var grid_v := VBoxContainer.new()
	grid_v.add_theme_constant_override("separation", 8)
	grid_panel.add_child(grid_v)

	var hdr_row := HBoxContainer.new()
	grid_v.add_child(hdr_row)

	_grid_title_label = Label.new()
	_grid_title_label.text = "MOCHILA DIABLO 2 (8x4) · ARRASTRÁ ÍTEMS SIN ROTACIÓN"
	_grid_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_title_label.add_theme_font_size_override("font_size", 11)
	_grid_title_label.modulate = Color(0.90, 0.78, 0.46, 1.0)
	hdr_row.add_child(_grid_title_label)

	var content_row := HBoxContainer.new()
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_theme_constant_override("separation", 10)
	grid_v.add_child(content_row)

	var backpack_scroll := ScrollContainer.new()
	backpack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backpack_scroll.custom_minimum_size = Vector2(312, 0)
	content_row.add_child(backpack_scroll)

	_backpack_grid_view = InventoryGridView.new()
	backpack_scroll.add_child(_backpack_grid_view)
	_connect_grid_signals(_backpack_grid_view)

	# Panel Inspector (visible cuando Baúl está cerrado)
	_inspector_box = PanelContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8))
	content_row.add_child(_inspector_box)

	var insp_v := VBoxContainer.new()
	insp_v.add_theme_constant_override("separation", 6)
	_inspector_box.add_child(insp_v)

	_inspector_title = Label.new()
	_inspector_title.text = "INSPECTOR DE ÍTEM"
	_inspector_title.add_theme_font_size_override("font_size", 12)
	_inspector_title.modulate = Color(0.94, 0.82, 0.48, 1.0)
	insp_v.add_child(_inspector_title)

	_inspector_body = Label.new()
	_inspector_body.text = "Hacé clic en un ítem de la mochila o del personaje para ver sus detalles.\n\nArrastrá ítems entre la grilla, las zonas de armadura, las armas y los sockets de mods.\nDoble clic o clic derecho para equipar/usar rápido."
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_body.add_theme_font_size_override("font_size", 11)
	_inspector_body.modulate = Color(0.84, 0.86, 0.82, 1.0)
	insp_v.add_child(_inspector_body)

	_inspector_actions = VBoxContainer.new()
	_inspector_actions.add_theme_constant_override("separation", 5)
	insp_v.add_child(_inspector_actions)

	# Panel Baúl Base (visible lado a lado con la Mochila al activar Baúl)
	_stash_side_box = VBoxContainer.new()
	_stash_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_theme_constant_override("separation", 4)
	_stash_side_box.visible = false
	content_row.add_child(_stash_side_box)

	_stash_status_label = Label.new()
	_stash_status_label.text = "BAÚL COMPARTIDO (10x8)"
	_stash_status_label.add_theme_font_size_override("font_size", 11)
	_stash_status_label.modulate = Color(0.68, 0.88, 0.72, 1.0)
	_stash_side_box.add_child(_stash_status_label)

	var stash_scroll := ScrollContainer.new()
	stash_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stash_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_child(stash_scroll)

	_stash_grid_view = InventoryGridView.new()
	stash_scroll.add_child(_stash_grid_view)
	_connect_grid_signals(_stash_grid_view)


func _connect_paper_doll_signals() -> void:
	_paper_doll.armor_equip_requested.connect(func(inst_id: StringName, _slot_key: int) -> void:
		armor_equip_requested.emit(_selected_char_id, inst_id)
	)
	_paper_doll.armor_unequip_requested.connect(func(slot_key: int) -> void:
		armor_unequip_requested.emit(_selected_char_id, slot_key, Vector2i(-1, -1))
	)
	_paper_doll.ranged_equip_requested.connect(func(inst_id: StringName, slot_idx: int) -> void:
		ranged_equip_requested.emit(_selected_char_id, inst_id, slot_idx)
	)
	_paper_doll.ranged_unequip_requested.connect(func(slot_idx: int) -> void:
		ranged_unequip_requested.emit(_selected_char_id, slot_idx, Vector2i(-1, -1))
	)
	_paper_doll.ranged_select_requested.connect(func(slot_idx: int) -> void:
		ranged_select_requested.emit(_selected_char_id, slot_idx)
	)
	_paper_doll.ranged_swap_requested.connect(func() -> void:
		ranged_swap_requested.emit(_selected_char_id)
	)
	_paper_doll.melee_equip_requested.connect(func(inst_id: StringName) -> void:
		melee_equip_requested.emit(_selected_char_id, inst_id)
	)
	_paper_doll.mod_attach_requested.connect(func(slot_idx: int, mod_inst_id: StringName) -> void:
		mod_attach_requested.emit(_selected_char_id, slot_idx, mod_inst_id)
	)
	_paper_doll.mod_detach_requested.connect(func(slot_idx: int, mod_slot_type: int) -> void:
		mod_detach_requested.emit(_selected_char_id, slot_idx, mod_slot_type, Vector2i(-1, -1))
	)
	_paper_doll.slot_item_inspected.connect(func(inst: ItemInstanceLogic) -> void:
		if inst != null and _last_inv != null:
			_selected_item_id = inst.instance_id
			_selected_item_source = &"equipped"
			_refresh_inspector(inst)
	)


func _connect_grid_signals(grid_view: InventoryGridView) -> void:
	grid_view.item_selected.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		_selected_item_id = inst_id
		_selected_item_source = src_kind
		_refresh_inspector_by_id(inst_id, src_kind)
	)
	grid_view.item_quick_action.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		_perform_quick_action(inst_id, src_kind)
	)
	grid_view.item_move_requested.connect(func(src_kind: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		if src_kind == &"backpack":
			backpack_move_requested.emit(_selected_char_id, inst_id, target_cell)
		elif src_kind == &"stash":
			stash_move_requested.emit(inst_id, target_cell)
	)
	grid_view.armor_unequip_to_cell_requested.connect(func(slot_key: int, target_cell: Vector2i, _dest: StringName) -> void:
		armor_unequip_requested.emit(_selected_char_id, slot_key, target_cell)
	)
	grid_view.ranged_unequip_to_cell_requested.connect(func(slot_idx: int, target_cell: Vector2i, _dest: StringName) -> void:
		ranged_unequip_requested.emit(_selected_char_id, slot_idx, target_cell)
	)
	grid_view.mod_detach_to_cell_requested.connect(func(slot_idx: int, mod_slot_type: int, target_cell: Vector2i, _dest: StringName) -> void:
		mod_detach_requested.emit(_selected_char_id, slot_idx, mod_slot_type, target_cell)
	)
	grid_view.grid_transfer_requested.connect(func(from_kind: StringName, to_kind: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		if from_kind == &"backpack" and to_kind == &"stash":
			stash_deposit_requested.emit(_selected_char_id, inst_id, target_cell)
		elif from_kind == &"stash" and to_kind == &"backpack":
			stash_withdraw_requested.emit(_selected_char_id, inst_id, target_cell)
	)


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


func _apply_right_pane_mode() -> void:
	if _inspector_box == null or _stash_side_box == null:
		return
	_inspector_box.visible = not _show_stash_mode
	_stash_side_box.visible = _show_stash_mode
	DarkThemeFactory.style_tactical_button(_stash_toggle_btn, _show_stash_mode)
	var bp_cell: float = 31.0 if _show_stash_mode else 38.0
	if _last_inv != null:
		_backpack_grid_view.configure(
			&"backpack",
			_last_inv.backpack,
			_last_inv.templates,
			_selected_char_id,
			_last_inv.class_data,
			bp_cell,
			false,
			_selected_item_id
		)
	var bp_scroll: Control = _backpack_grid_view.get_parent() as Control
	if bp_scroll != null:
		bp_scroll.custom_minimum_size = Vector2(bp_cell * 8.0 + 6.0, 0.0)


func _perform_quick_action(inst_id: StringName, src_kind: StringName) -> void:
	if _last_inv == null:
		return
	if src_kind == &"stash":
		stash_withdraw_requested.emit(_selected_char_id, inst_id, Vector2i(-1, -1))
		return
	var inst: ItemInstanceLogic = _last_inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	if inst == null:
		return
	var tmpl: Resource = inst.get_template(_last_inv.templates)
	if tmpl is EquipmentData:
		armor_equip_requested.emit(_selected_char_id, inst_id)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		var slot_idx: int = 0 if _last_inv.can_equip_in_ranged_slot(0, rw) else 1
		ranged_equip_requested.emit(_selected_char_id, inst_id, slot_idx)
	elif tmpl is MeleeWeaponData:
		melee_equip_requested.emit(_selected_char_id, inst_id)
	elif tmpl is WeaponModData:
		var target_slot: int = _last_inv.active_ranged_slot
		var target_w: ItemInstanceLogic = _last_inv.get_ranged_slot(target_slot)
		if target_w == null or not target_w.can_attach_mod(inst, _last_inv.templates):
			target_slot = 1 - target_slot
		mod_attach_requested.emit(_selected_char_id, target_slot, inst_id)
	elif tmpl is MedicineData:
		medicine_use_requested.emit(_selected_char_id, inst_id)


func _refresh_inspector_by_id(inst_id: StringName, src_kind: StringName) -> void:
	var inst: ItemInstanceLogic = null
	if src_kind == &"backpack" and _last_inv != null:
		inst = _last_inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == &"stash" and _last_stash != null:
		inst = _last_stash.grid.items.get(inst_id, null) as ItemInstanceLogic
	_refresh_inspector(inst, src_kind)


func _refresh_inspector(inst: ItemInstanceLogic, src_kind: StringName = &"backpack") -> void:
	if _inspector_actions == null:
		return
	for c: Node in _inspector_actions.get_children():
		c.queue_free()

	if inst == null or _last_inv == null:
		_inspector_title.text = "INSPECTOR DE ÍTEM"
		_inspector_body.text = "Seleccioná un ítem para ver sus estadísticas o arrastralo a las ranuras del personaje."
		return

	var tmpl: Resource = inst.get_template(_last_inv.templates)
	_inspector_title.text = GameDataCatalog.get_item_display_name(inst.item_id, _last_inv.templates).to_upper()
	_inspector_body.text = InventoryItemVisuals.build_item_tooltip(inst, _last_inv.templates, _last_inv.class_data)

	if src_kind != &"backpack":
		return

	if tmpl is EquipmentData:
		_add_action_button("Equipar en personaje", true, func() -> void:
			armor_equip_requested.emit(_selected_char_id, inst.instance_id)
		)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		if _last_inv.can_equip_in_ranged_slot(0, rw):
			_add_action_button("Equipar en Primaria [1]", true, func() -> void:
				ranged_equip_requested.emit(_selected_char_id, inst.instance_id, 0)
			)
		if _last_inv.can_equip_in_ranged_slot(1, rw):
			_add_action_button("Equipar en Secundaria [2]", false, func() -> void:
				ranged_equip_requested.emit(_selected_char_id, inst.instance_id, 1)
			)
	elif tmpl is MeleeWeaponData:
		_add_action_button("Equipar en Melee", true, func() -> void:
			melee_equip_requested.emit(_selected_char_id, inst.instance_id)
		)
	elif tmpl is WeaponModData:
		for r_idx: int in [0, 1]:
			var w_inst: ItemInstanceLogic = _last_inv.get_ranged_slot(r_idx)
			if w_inst != null and w_inst.can_attach_mod(inst, _last_inv.templates):
				var w_name: String = GameDataCatalog.get_weapon_display_name(w_inst.item_id)
				var s_idx: int = r_idx
				_add_action_button("Acoplar en %s" % w_name, r_idx == _last_inv.active_ranged_slot, func() -> void:
					mod_attach_requested.emit(_selected_char_id, s_idx, inst.instance_id)
				)
	elif tmpl is MedicineData:
		_add_action_button("Usar medicina ahora", true, func() -> void:
			medicine_use_requested.emit(_selected_char_id, inst.instance_id)
		)

	if _last_in_base:
		_add_action_button("Guardar en Baúl de Base", false, func() -> void:
			stash_deposit_requested.emit(_selected_char_id, inst.instance_id, Vector2i(-1, -1))
		)


func _add_action_button(label_txt: String, is_accent: bool, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0, 30)
	DarkThemeFactory.style_tactical_button(btn, is_accent)
	btn.pressed.connect(cb)
	_inspector_actions.add_child(btn)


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


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	inventories: Dictionary = {},
	switch_checks: Dictionary = {},
	stats_cache: Dictionary = {},
	base_stash: BaseStashLogic = null,
	in_base: bool = true
) -> void:
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {})
	if not sel_rec.is_empty():
		var sel_cls_name: String = str(class_names.get(sel_rec["class_id"], sel_rec["class_id"]))
		var sel_tag: String = "ACTIVO" if _selected_char_id == roster.active_char_id else ("ACOMPAÑANTE" if roster.companion_ids.has(_selected_char_id) else "EN BASE")
		_inspected_chip.text = "Inspeccionando: %s · %s [%s]" % [str(sel_rec["name"]), sel_cls_name, sel_tag]
		_inv_selected_header.text = "EQUIPO DE %s" % str(sel_rec["name"]).to_upper()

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
		chip_btn.custom_minimum_size = Vector2(108, 34)
		DarkThemeFactory.style_tactical_button(chip_btn, cid == _selected_char_id)
		chip_btn.pressed.connect(func() -> void:
			_selected_char_id = target_id
			_selected_item_id = &""
			inspect_character_requested.emit(target_id)
		)
		_inv_char_strip.add_child(chip_btn)

	var inv: CharacterInventoryLogic = inventories.get(_selected_char_id, null) as CharacterInventoryLogic
	_last_inv = inv
	_last_stash = base_stash
	_last_in_base = in_base

	if inv != null:
		var tint_col: Color = sel_rec.get("tint_color", Color(0.24, 0.36, 0.52, 1.0)) as Color
		var char_name_str: String = str(sel_rec.get("name", String(_selected_char_id)))
		var char_stats: Dictionary = stats_cache.get(_selected_char_id, {}) as Dictionary
		_paper_doll.refresh(_selected_char_id, char_name_str, tint_col, inv, char_stats, inv.templates)
		_grid_title_label.text = "MOCHILA %dx%d (MÁX %dx%d) · ARRASTRÁ SIN ROTACIÓN" % [
			inv.backpack.columns,
			inv.backpack.unlocked_rows,
			inv.backpack.columns,
			inv.backpack.max_rows,
		]
		if base_stash != null:
			_stash_grid_view.configure(
				&"stash",
				base_stash.grid,
				inv.templates,
				_selected_char_id,
				inv.class_data,
				26.0,
				not in_base,
				_selected_item_id
			)
		if in_base:
			_stash_status_label.text = "BAÚL DE BASE (10x8) · ARRASTRÁ PARA GUARDAR/RETIRAR"
			_stash_status_label.modulate = Color(0.68, 0.88, 0.72, 1.0)
		else:
			_stash_status_label.text = "BAÚL BLOQUEADO · VOLVÉ AL CAMPAMENTO BASE"
			_stash_status_label.modulate = Color(0.88, 0.48, 0.42, 1.0)

		_apply_right_pane_mode()
		_refresh_inspector_by_id(_selected_item_id, _selected_item_source)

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
