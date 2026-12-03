class_name InventoryTab
extends VBoxContainer

## Pestaña INVENTARIO del Centro de Mando: selector de superviviente, paper doll por zonas,
## grilla de mochila (drag & drop), inspector de ítem y baúl de base.
## No ejecuta cambios: emite señales `*_requested` que el servicio de comunidad atiende.

signal inspect_character_requested(char_id: StringName)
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

const SRC_BACKPACK: StringName = &"backpack"
const SRC_STASH: StringName = &"stash"
const SRC_EQUIPPED: StringName = &"equipped"
const NO_CELL: Vector2i = Vector2i(-1, -1)

var _selected_char_id: StringName = &""
var _show_stash_mode: bool = false
var _selected_item_id: StringName = &""
var _selected_item_source: StringName = SRC_BACKPACK

var _last_inv: CharacterInventoryLogic
var _last_stash: BaseStashLogic
var _last_in_base: bool = true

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


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 8)

	# Tira superior de selector de superviviente + acceso al Baúl de Base
	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(6))
	add_child(strip_panel)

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

	# Workspace 2 columnas: Izq = Personaje 3D + Paper Doll + 7 Stats | Der = Grilla D2 + Inspector / Baúl
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 10)
	add_child(workspace)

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
		armor_unequip_requested.emit(_selected_char_id, slot_key, NO_CELL)
	)
	_paper_doll.ranged_equip_requested.connect(func(inst_id: StringName, slot_idx: int) -> void:
		ranged_equip_requested.emit(_selected_char_id, inst_id, slot_idx)
	)
	_paper_doll.ranged_unequip_requested.connect(func(slot_idx: int) -> void:
		ranged_unequip_requested.emit(_selected_char_id, slot_idx, NO_CELL)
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
		mod_detach_requested.emit(_selected_char_id, slot_idx, mod_slot_type, NO_CELL)
	)
	_paper_doll.slot_item_inspected.connect(func(inst: ItemInstanceLogic) -> void:
		if inst != null and _last_inv != null:
			_selected_item_id = inst.instance_id
			_selected_item_source = SRC_EQUIPPED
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
		if src_kind == SRC_BACKPACK:
			backpack_move_requested.emit(_selected_char_id, inst_id, target_cell)
		elif src_kind == SRC_STASH:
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
		if from_kind == SRC_BACKPACK and to_kind == SRC_STASH:
			stash_deposit_requested.emit(_selected_char_id, inst_id, target_cell)
		elif from_kind == SRC_STASH and to_kind == SRC_BACKPACK:
			stash_withdraw_requested.emit(_selected_char_id, inst_id, target_cell)
	)


func _apply_right_pane_mode() -> void:
	if _inspector_box == null or _stash_side_box == null:
		return
	_inspector_box.visible = not _show_stash_mode
	_stash_side_box.visible = _show_stash_mode
	DarkThemeFactory.style_tactical_button(_stash_toggle_btn, _show_stash_mode)
	var bp_cell: float = 31.0 if _show_stash_mode else 38.0
	if _last_inv != null:
		_backpack_grid_view.configure(
			SRC_BACKPACK,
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
		bp_scroll.custom_minimum_size = Vector2(bp_cell * float(GridInventoryLogic.DEFAULT_COLUMNS) + 18.0, 0.0)


func _perform_quick_action(inst_id: StringName, src_kind: StringName) -> void:
	if _last_inv == null:
		return
	if src_kind == SRC_STASH:
		stash_withdraw_requested.emit(_selected_char_id, inst_id, NO_CELL)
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
	if src_kind == SRC_BACKPACK and _last_inv != null:
		inst = _last_inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == SRC_STASH and _last_stash != null:
		inst = _last_stash.grid.items.get(inst_id, null) as ItemInstanceLogic
	_refresh_inspector(inst, src_kind)


func _refresh_inspector(inst: ItemInstanceLogic, src_kind: StringName = SRC_BACKPACK) -> void:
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

	if src_kind != SRC_BACKPACK:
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
			stash_deposit_requested.emit(_selected_char_id, inst.instance_id, NO_CELL)
		)


func _add_action_button(label_txt: String, is_accent: bool, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(0, 30)
	DarkThemeFactory.style_tactical_button(btn, is_accent)
	btn.pressed.connect(cb)
	_inspector_actions.add_child(btn)


func refresh(
	roster: CommunityRosterLogic,
	selected_char_id: StringName,
	inventories: Dictionary,
	base_stash: BaseStashLogic,
	stats_cache: Dictionary,
	in_base: bool
) -> void:
	_selected_char_id = selected_char_id
	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {})
	if not sel_rec.is_empty():
		_inv_selected_header.text = "EQUIPO DE %s" % str(sel_rec["name"]).to_upper()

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
	if inv == null:
		return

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
		_stash_grid_view.configure(SRC_STASH, base_stash.grid, inv.templates, _selected_char_id, inv.class_data, 26.0, not in_base, _selected_item_id)
	if in_base:
		_stash_status_label.text = "BAÚL DE BASE (10x8) · ARRASTRÁ PARA GUARDAR/RETIRAR"
		_stash_status_label.modulate = Color(0.68, 0.88, 0.72, 1.0)
	else:
		_stash_status_label.text = "BAÚL BLOQUEADO · VOLVÉ AL CAMPAMENTO BASE"
		_stash_status_label.modulate = Color(0.88, 0.48, 0.42, 1.0)

	_apply_right_pane_mode()
	_refresh_inspector_by_id(_selected_item_id, _selected_item_source)
