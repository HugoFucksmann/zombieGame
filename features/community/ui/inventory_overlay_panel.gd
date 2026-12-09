class_name InventoryOverlayPanel
extends Control

## Ventana flotante transparente y ultracompacta de inventario en vivo (`[I]` o `[E]` frente al baúl):
## - Ajustada al tamaño mínimo del contenido, centrada sobre el mundo 3D vivo.
## - Layout unificado sin modelo 3D: Equipo + Armamento (izq) | Mochila (+ Baúl opcional) (der).
## - Texto mínimo: íconos vectoriales, keycaps, tooltips al hover y barra rápida icónica.

const CONTAINER_NONE: StringName = &""
const CONTAINER_STASH: StringName = &"stash"
const CONTAINER_WORLD_CRATE: StringName = &"world_crate"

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
signal crate_withdraw_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal crate_take_all_requested(char_id: StringName)
signal close_requested()

var _active_char_id: StringName = &""
var _container_mode: StringName = CONTAINER_NONE
var _selected_item_id: StringName = &""
var _selected_item_source: StringName = InventoryItemVisuals.SRC_BACKPACK

var _last_inv: CharacterInventoryLogic
var _last_stash: BaseStashLogic
var _last_crate_grid: GridInventoryLogic
var _last_in_base: bool = true

var _window_frame: PanelContainer
var _content_row: HBoxContainer
var _portrait_ring: UiPortraitRing
var _active_name_label: Label
var _active_lvl_label: Label
var _container_badge: HBoxContainer
var _paper_doll: PaperDollPreview
var _grid_size_badge: Label
var _backpack_grid_view: InventoryGridView
var _stash_grid_view: InventoryGridView
var _stash_side_box: VBoxContainer
var _container_header_row: HBoxContainer
var _container_size_badge: Label
var _crate_take_all_btn: Button
var _quick_bar: InventoryQuickBar


func _init() -> void:
	_build()


func _build() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Velo periférico oscuro; clic fuera del marco flotante cierra el inventario
	var outer_veil := ColorRect.new()
	outer_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_veil.color = Color(0.006, 0.008, 0.012, 0.44)
	outer_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	outer_veil.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				close_requested.emit()
	)
	add_child(outer_veil)
	visibility_changed.connect(_on_visibility_changed)

	var center_wrap := CenterContainer.new()
	center_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	center_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_wrap)

	_window_frame = PanelContainer.new()
	_window_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_window_frame.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.32, 0.36, 0))
	center_wrap.add_child(_window_frame)

	var smoky_glass: ColorRect = UiChrome.make_smoky_panel_layer(Color(0.020, 0.024, 0.032, 0.78), 0.78, 1.0, 0.08)
	_window_frame.add_child(smoky_glass)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 0)
	_window_frame.add_child(outer_v)

	var top_accent := ColorRect.new()
	top_accent.custom_minimum_size = Vector2(0.0, 2.0)
	top_accent.color = Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.84)
	top_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(top_accent)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	outer_v.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	margin.add_child(root_v)

	# 1. Cabecera mínima: Retrato + Nombre + Nv | Indicador Baúl + [×]
	var top_bar := HBoxContainer.new()
	top_bar.custom_minimum_size = Vector2(0.0, 26.0)
	top_bar.add_theme_constant_override("separation", 8)
	root_v.add_child(top_bar)

	_portrait_ring = UiPortraitRing.new(26.0, false, true)
	_portrait_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(_portrait_ring)

	_active_name_label = Label.new()
	_active_name_label.text = "SUPERVIVIENTE"
	UiFonts.apply_display(_active_name_label, 15)
	_active_name_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_active_name_label)

	_active_lvl_label = Label.new()
	_active_lvl_label.text = "Nv.1"
	UiFonts.apply_numeric(_active_lvl_label, 11)
	_active_lvl_label.modulate = UiPalette.XP_BAR_FILL
	top_bar.add_child(_active_lvl_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_container_badge = HBoxContainer.new()
	_container_badge.add_theme_constant_override("separation", 6)
	_container_badge.tooltip_text = "Baúl de base [E]"
	_container_badge.visible = false
	_container_badge.add_child(UiChrome.make_keycap_badge("E", 10))
	var stash_top_ico := TextureRect.new()
	stash_top_ico.texture = UiIcons.get_icon(&"slot_stash", 24)
	stash_top_ico.custom_minimum_size = Vector2(16.0, 16.0)
	stash_top_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stash_top_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stash_top_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stash_top_ico.modulate = UiPalette.TEXT_SECONDARY
	_container_badge.add_child(stash_top_ico)
	top_bar.add_child(_container_badge)

	var close_btn: Button = UiChrome.make_close_button("Cerrar [I] / [ESC]", Vector2(28, 26))
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	root_v.add_child(UiChrome.make_divider_rule(0.32))

	# 2. Workspace compacto sin aire muerto: Equipo (izq) | Mochila (+ Baúl opcional) (der)
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 12)
	root_v.add_child(workspace)

	_paper_doll = PaperDollPreview.new()
	_paper_doll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	workspace.add_child(_paper_doll)
	_connect_paper_doll_signals()

	_content_row = HBoxContainer.new()
	_content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_row.add_theme_constant_override("separation", 10)
	workspace.add_child(_content_row)

	# Mochila + Barra contextual compacta
	var bp_col := VBoxContainer.new()
	bp_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_col.add_theme_constant_override("separation", 5)
	_content_row.add_child(bp_col)

	var bp_hdr_info: Dictionary = _make_compact_grid_header(&"tab_inventory", "Mochila", "8×4")
	_grid_size_badge = bp_hdr_info["badge"] as Label
	bp_col.add_child(bp_hdr_info["row"] as HBoxContainer)

	var backpack_scroll := ScrollContainer.new()
	backpack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backpack_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	backpack_scroll.custom_minimum_size = Vector2(316.0, 234.0)
	bp_col.add_child(backpack_scroll)

	_backpack_grid_view = InventoryGridView.new()
	backpack_scroll.add_child(_backpack_grid_view)
	_connect_grid_signals(_backpack_grid_view)

	_quick_bar = InventoryQuickBar.new()
	bp_col.add_child(_quick_bar)
	_connect_quick_bar_signals()

	# Contenedor lateral: Baúl 10x8 o Caja de botín del mundo con [E]
	_stash_side_box = VBoxContainer.new()
	_stash_side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_theme_constant_override("separation", 5)
	_stash_side_box.visible = false
	_content_row.add_child(_stash_side_box)

	var stash_hdr_info: Dictionary = _make_compact_grid_header(&"slot_stash", "Baúl de base", "10×8")
	_container_header_row = stash_hdr_info["row"] as HBoxContainer
	_container_size_badge = stash_hdr_info["badge"] as Label
	_stash_side_box.add_child(_container_header_row)

	var stash_scroll := ScrollContainer.new()
	stash_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stash_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stash_scroll.custom_minimum_size = Vector2(304.0, 244.0)
	_stash_side_box.add_child(stash_scroll)

	_stash_grid_view = InventoryGridView.new()
	stash_scroll.add_child(_stash_grid_view)
	_connect_grid_signals(_stash_grid_view)

	_crate_take_all_btn = UiChrome.make_icon_button(
		&"tab_inventory",
		"Tomar todo lo que entre en la mochila (el resto queda en la caja)",
		Vector2(128.0, 26.0),
		true
	)
	_crate_take_all_btn.text = "TOMAR TODO"
	_crate_take_all_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_crate_take_all_btn.add_theme_font_size_override("font_size", 10)
	_crate_take_all_btn.add_theme_constant_override("h_separation", 6)
	_crate_take_all_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_crate_take_all_btn.visible = false
	_crate_take_all_btn.pressed.connect(func() -> void:
		crate_take_all_requested.emit(_active_char_id)
	)
	_stash_side_box.add_child(_crate_take_all_btn)


func _on_visibility_changed() -> void:
	if visible and _window_frame != null:
		UiChrome.animate_panel_enter(self, _window_frame, 0.16)


func _make_compact_grid_header(icon_id: StringName, tip_text: String, badge_text: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = tip_text

	var ico := TextureRect.new()
	ico.texture = UiIcons.get_icon(icon_id, 24)
	ico.custom_minimum_size = Vector2(14.0, 14.0)
	ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ico.modulate = UiPalette.TEXT_SECTION
	ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ico)

	var line := ColorRect.new()
	line.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.45)
	line.custom_minimum_size = Vector2(18.0, 1.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)

	var badge := Label.new()
	badge.text = badge_text
	UiFonts.apply_numeric(badge, 10)
	badge.modulate = UiPalette.TEXT_MUTED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)

	return {"row": row, "badge": badge}


func set_container_mode(show_stash: bool) -> void:
	_container_mode = CONTAINER_STASH if show_stash else CONTAINER_NONE
	if _container_mode != CONTAINER_WORLD_CRATE:
		_last_crate_grid = null
	_apply_right_pane_mode()


func set_world_crate_mode(crate_grid: GridInventoryLogic) -> void:
	_last_crate_grid = crate_grid
	_container_mode = CONTAINER_WORLD_CRATE if crate_grid != null else CONTAINER_NONE
	_apply_right_pane_mode()


func is_container_mode() -> bool:
	return _container_mode != CONTAINER_NONE


func get_container_mode() -> StringName:
	return _container_mode


func _connect_paper_doll_signals() -> void:
	_paper_doll.armor_equip_requested.connect(func(inst_id: StringName, _slot_key: int) -> void:
		armor_equip_requested.emit(_active_char_id, inst_id)
	)
	_paper_doll.armor_unequip_requested.connect(func(slot_key: int) -> void:
		armor_unequip_requested.emit(_active_char_id, slot_key, InventoryItemVisuals.NO_CELL)
	)
	_paper_doll.ranged_equip_requested.connect(func(inst_id: StringName, slot_idx: int) -> void:
		ranged_equip_requested.emit(_active_char_id, inst_id, slot_idx)
	)
	_paper_doll.ranged_unequip_requested.connect(func(slot_idx: int) -> void:
		ranged_unequip_requested.emit(_active_char_id, slot_idx, InventoryItemVisuals.NO_CELL)
	)
	_paper_doll.ranged_select_requested.connect(func(slot_idx: int) -> void:
		ranged_select_requested.emit(_active_char_id, slot_idx)
	)
	_paper_doll.ranged_swap_requested.connect(func() -> void:
		ranged_swap_requested.emit(_active_char_id)
	)
	_paper_doll.melee_equip_requested.connect(func(inst_id: StringName) -> void:
		melee_equip_requested.emit(_active_char_id, inst_id)
	)
	_paper_doll.mod_attach_requested.connect(func(slot_idx: int, mod_inst_id: StringName) -> void:
		mod_attach_requested.emit(_active_char_id, slot_idx, mod_inst_id)
	)
	_paper_doll.mod_detach_requested.connect(func(slot_idx: int, mod_slot_type: int) -> void:
		mod_detach_requested.emit(_active_char_id, slot_idx, mod_slot_type, InventoryItemVisuals.NO_CELL)
	)
	_paper_doll.slot_item_inspected.connect(func(inst: ItemInstanceLogic) -> void:
		if inst != null and _last_inv != null and _quick_bar != null:
			_selected_item_id = inst.instance_id
			_selected_item_source = InventoryItemVisuals.SRC_EQUIPPED
			_quick_bar.refresh_instance(_active_char_id, _last_inv, _last_in_base, _container_mode == CONTAINER_STASH, inst, InventoryItemVisuals.SRC_EQUIPPED)
	)


func _connect_quick_bar_signals() -> void:
	_quick_bar.armor_equip_requested.connect(func(char_id: StringName, inst_id: StringName) -> void:
		armor_equip_requested.emit(char_id, inst_id)
	)
	_quick_bar.armor_unequip_requested.connect(func(char_id: StringName, slot_key: int) -> void:
		armor_unequip_requested.emit(char_id, slot_key, InventoryItemVisuals.NO_CELL)
	)
	_quick_bar.ranged_equip_requested.connect(func(char_id: StringName, inst_id: StringName, slot_idx: int) -> void:
		ranged_equip_requested.emit(char_id, inst_id, slot_idx)
	)
	_quick_bar.ranged_unequip_requested.connect(func(char_id: StringName, slot_idx: int) -> void:
		ranged_unequip_requested.emit(char_id, slot_idx, InventoryItemVisuals.NO_CELL)
	)
	_quick_bar.melee_equip_requested.connect(func(char_id: StringName, inst_id: StringName) -> void:
		melee_equip_requested.emit(char_id, inst_id)
	)
	_quick_bar.mod_attach_requested.connect(func(char_id: StringName, slot_idx: int, mod_inst_id: StringName) -> void:
		mod_attach_requested.emit(char_id, slot_idx, mod_inst_id)
	)
	_quick_bar.mod_detach_requested.connect(func(char_id: StringName, slot_idx: int, mod_slot_type: int) -> void:
		mod_detach_requested.emit(char_id, slot_idx, mod_slot_type, InventoryItemVisuals.NO_CELL)
	)
	_quick_bar.medicine_use_requested.connect(func(char_id: StringName, inst_id: StringName) -> void:
		medicine_use_requested.emit(char_id, inst_id)
	)
	_quick_bar.stash_deposit_requested.connect(func(char_id: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		stash_deposit_requested.emit(char_id, inst_id, target_cell)
	)
	_quick_bar.stash_withdraw_requested.connect(func(char_id: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		stash_withdraw_requested.emit(char_id, inst_id, target_cell)
	)
	_quick_bar.crate_withdraw_requested.connect(func(char_id: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		crate_withdraw_requested.emit(char_id, inst_id, target_cell)
	)


func _connect_grid_signals(grid_view: InventoryGridView) -> void:
	grid_view.item_selected.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		_selected_item_id = inst_id
		_selected_item_source = src_kind
		if _quick_bar != null:
			_quick_bar.refresh_by_id(_active_char_id, _last_inv, _last_stash, _last_in_base, _container_mode == CONTAINER_STASH, inst_id, src_kind, _last_crate_grid)
	)
	grid_view.item_quick_action.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		if _quick_bar != null:
			_quick_bar.perform_quick_action(_active_char_id, _last_inv, inst_id, src_kind)
	)
	grid_view.item_transfer_requested.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		if src_kind == InventoryItemVisuals.SRC_WORLD_CRATE and _container_mode == CONTAINER_WORLD_CRATE:
			crate_withdraw_requested.emit(_active_char_id, inst_id, InventoryItemVisuals.NO_CELL)
			return
		if not _last_in_base or _container_mode != CONTAINER_STASH:
			return
		if src_kind == InventoryItemVisuals.SRC_BACKPACK:
			stash_deposit_requested.emit(_active_char_id, inst_id, InventoryItemVisuals.NO_CELL)
		elif src_kind == InventoryItemVisuals.SRC_STASH:
			stash_withdraw_requested.emit(_active_char_id, inst_id, InventoryItemVisuals.NO_CELL)
	)
	grid_view.item_move_requested.connect(func(src_kind: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		if src_kind == InventoryItemVisuals.SRC_BACKPACK:
			backpack_move_requested.emit(_active_char_id, inst_id, target_cell)
		elif src_kind == InventoryItemVisuals.SRC_STASH:
			stash_move_requested.emit(inst_id, target_cell)
	)
	grid_view.armor_unequip_to_cell_requested.connect(func(slot_key: int, target_cell: Vector2i, _dest: StringName) -> void:
		armor_unequip_requested.emit(_active_char_id, slot_key, target_cell)
	)
	grid_view.ranged_unequip_to_cell_requested.connect(func(slot_idx: int, target_cell: Vector2i, _dest: StringName) -> void:
		ranged_unequip_requested.emit(_active_char_id, slot_idx, target_cell)
	)
	grid_view.mod_detach_to_cell_requested.connect(func(slot_idx: int, mod_slot_type: int, target_cell: Vector2i, _dest: StringName) -> void:
		mod_detach_requested.emit(_active_char_id, slot_idx, mod_slot_type, target_cell)
	)
	grid_view.grid_transfer_requested.connect(func(from_kind: StringName, to_kind: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		if from_kind == InventoryItemVisuals.SRC_BACKPACK and to_kind == InventoryItemVisuals.SRC_STASH:
			stash_deposit_requested.emit(_active_char_id, inst_id, target_cell)
		elif from_kind == InventoryItemVisuals.SRC_STASH and to_kind == InventoryItemVisuals.SRC_BACKPACK:
			stash_withdraw_requested.emit(_active_char_id, inst_id, target_cell)
		elif from_kind == InventoryItemVisuals.SRC_WORLD_CRATE and to_kind == InventoryItemVisuals.SRC_BACKPACK:
			crate_withdraw_requested.emit(_active_char_id, inst_id, target_cell)
	)


func _apply_right_pane_mode() -> void:
	if _stash_side_box == null or _window_frame == null:
		return
	var has_container: bool = (_container_mode != CONTAINER_NONE)
	_stash_side_box.visible = has_container
	if _container_badge != null:
		_container_badge.visible = has_container
		_container_badge.tooltip_text = "Caja de botín [E]" if _container_mode == CONTAINER_WORLD_CRATE else "Baúl de base [E]"
	if _crate_take_all_btn != null:
		_crate_take_all_btn.visible = (_container_mode == CONTAINER_WORLD_CRATE)
		_crate_take_all_btn.disabled = (_last_crate_grid == null or _last_crate_grid.items.is_empty())

	var bp_cell: float = 32.0 if has_container else 38.0
	if _last_inv != null:
		_backpack_grid_view.configure(
			InventoryItemVisuals.SRC_BACKPACK,
			_last_inv.backpack,
			_last_inv.templates,
			_active_char_id,
			bp_cell,
			false,
			_selected_item_id
		)
	var bp_scroll: Control = _backpack_grid_view.get_parent() as Control
	if bp_scroll != null:
		var bp_h: float = 244.0 if has_container else 266.0
		bp_scroll.custom_minimum_size = Vector2(bp_cell * float(GridInventoryLogic.DEFAULT_COLUMNS) + 14.0, bp_h)

	var stash_scroll: Control = _stash_grid_view.get_parent() as Control if _stash_grid_view != null else null
	if _container_mode == CONTAINER_WORLD_CRATE and _last_crate_grid != null and _last_inv != null:
		var crate_cell: float = 34.0
		_stash_grid_view.configure(
			InventoryItemVisuals.SRC_WORLD_CRATE,
			_last_crate_grid,
			_last_inv.templates,
			_active_char_id,
			crate_cell,
			false,
			_selected_item_id
		)
		if _container_header_row != null:
			_container_header_row.tooltip_text = "Caja de botín"
		if _container_size_badge != null:
			_container_size_badge.text = "%d×%d" % [_last_crate_grid.columns, _last_crate_grid.unlocked_rows]
		if stash_scroll != null:
			stash_scroll.custom_minimum_size = Vector2(
				crate_cell * float(_last_crate_grid.columns) + 14.0,
				crate_cell * float(_last_crate_grid.max_rows) + 14.0
			)
	elif _last_stash != null and _last_inv != null:
		_stash_grid_view.configure(
			InventoryItemVisuals.SRC_STASH,
			_last_stash.grid,
			_last_inv.templates,
			_active_char_id,
			30.0,
			not _last_in_base,
			_selected_item_id
		)
		if _container_header_row != null:
			_container_header_row.tooltip_text = "Baúl de base"
		if _container_size_badge != null:
			_container_size_badge.text = "10×8"
		if stash_scroll != null:
			stash_scroll.custom_minimum_size = Vector2(304.0, 244.0)


func refresh(
	roster: CommunityRosterLogic,
	inventories: Dictionary,
	base_stash: BaseStashLogic,
	stats_cache: Dictionary,
	in_base: bool,
	active_level: int = 1
) -> void:
	if roster == null:
		return
	if _active_char_id != roster.active_char_id:
		_active_char_id = roster.active_char_id
		_selected_item_id = &""
		_selected_item_source = InventoryItemVisuals.SRC_BACKPACK

	var rec: Dictionary = roster.members.get(_active_char_id, {})
	if not rec.is_empty():
		var skin_id: StringName = GameDataCatalog.resolve_skin_id(rec.get("skin_id", ""))
		if _portrait_ring != null:
			_portrait_ring.set_portrait(DarkThemeFactory.get_portrait_texture(skin_id))
		_active_name_label.text = str(rec.get("name", "SUPERVIVIENTE")).to_upper()
		_active_lvl_label.text = "Nv.%d" % active_level

	var inv: CharacterInventoryLogic = inventories.get(_active_char_id, null) as CharacterInventoryLogic
	_last_inv = inv
	_last_stash = base_stash
	_last_in_base = in_base
	if inv == null:
		return

	_sync_selected_item_source()

	var char_stats: Dictionary = stats_cache.get(_active_char_id, {}) as Dictionary
	_paper_doll.refresh(_active_char_id, inv, char_stats, inv.templates)
	if _grid_size_badge != null:
		_grid_size_badge.text = "%d×%d" % [inv.backpack.columns, inv.backpack.unlocked_rows]

	_apply_right_pane_mode()
	if _quick_bar != null:
		_quick_bar.refresh_by_id(_active_char_id, _last_inv, _last_stash, _last_in_base, _container_mode == CONTAINER_STASH, _selected_item_id, _selected_item_source, _last_crate_grid)


func _sync_selected_item_source() -> void:
	if _selected_item_id == &"" or _last_inv == null:
		return
	var stash_visible: bool = (_container_mode == CONTAINER_STASH) and _last_stash != null
	var crate_visible: bool = (_container_mode == CONTAINER_WORLD_CRATE) and _last_crate_grid != null
	if _selected_item_source == InventoryItemVisuals.SRC_BACKPACK and _last_inv.backpack.items.has(_selected_item_id):
		return
	if _selected_item_source == InventoryItemVisuals.SRC_STASH and stash_visible and _last_stash.grid.items.has(_selected_item_id):
		return
	if _selected_item_source == InventoryItemVisuals.SRC_WORLD_CRATE and crate_visible and _last_crate_grid.items.has(_selected_item_id):
		return
	if _selected_item_source == InventoryItemVisuals.SRC_EQUIPPED and InventoryQuickBar.find_equipped_instance(_last_inv, _selected_item_id) != null:
		return

	if _last_inv.backpack.items.has(_selected_item_id):
		_selected_item_source = InventoryItemVisuals.SRC_BACKPACK
	elif stash_visible and _last_stash.grid.items.has(_selected_item_id):
		_selected_item_source = InventoryItemVisuals.SRC_STASH
	elif crate_visible and _last_crate_grid.items.has(_selected_item_id):
		_selected_item_source = InventoryItemVisuals.SRC_WORLD_CRATE
	elif InventoryQuickBar.find_equipped_instance(_last_inv, _selected_item_id) != null:
		_selected_item_source = InventoryItemVisuals.SRC_EQUIPPED
	else:
		_selected_item_id = &""
		_selected_item_source = InventoryItemVisuals.SRC_BACKPACK
