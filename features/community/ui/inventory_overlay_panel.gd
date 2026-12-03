class_name InventoryOverlayPanel
extends Control

## Ventana flotante transparente y compacta de inventario en vivo (`[I]` o `[E]` frente al baúl):
## - No pausa el mundo; deja el escenario 3D visible a través de paneles glass translúcidos y márgenes.
## - Layout compacto de 2 columnas (`[I]`: equipo 3D + mochila) o 3 columnas (`[E]`: + baúl 10x8).
## - Texto mínimo: íconos vectoriales, keycaps, tooltips al hover y barra contextual compacta.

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
signal close_requested()

const SRC_BACKPACK: StringName = &"backpack"
const SRC_STASH: StringName = &"stash"
const SRC_EQUIPPED: StringName = &"equipped"
const NO_CELL: Vector2i = Vector2i(-1, -1)

var _active_char_id: StringName = &""
var _show_stash_mode: bool = false
var _selected_item_id: StringName = &""
var _selected_item_source: StringName = SRC_BACKPACK

var _last_inv: CharacterInventoryLogic
var _last_stash: BaseStashLogic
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
var _quick_action_bar: PanelContainer
var _quick_item_label: Label
var _quick_actions_row: HBoxContainer


func _init() -> void:
	_build()


func _build() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Velo periférico muy sutil para mantener el mundo 3D vivo legible alrededor y detrás
	var outer_veil := ColorRect.new()
	outer_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_veil.color = Color(0.008, 0.012, 0.016, 0.18)
	outer_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(outer_veil)

	_window_frame = PanelContainer.new()
	_window_frame.anchor_left = 0.14
	_window_frame.anchor_top = 0.11
	_window_frame.anchor_right = 0.86
	_window_frame.anchor_bottom = 0.89
	_window_frame.offset_left = 0.0
	_window_frame.offset_top = 0.0
	_window_frame.offset_right = 0.0
	_window_frame.offset_bottom = 0.0
	_window_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_window_frame.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.32, 0.36, 0))
	add_child(_window_frame)

	var smoky_glass: ColorRect = UiChrome.make_smoky_panel_layer(Color(0.028, 0.036, 0.046, 0.56), 0.78, 1.0, 0.08)
	_window_frame.add_child(smoky_glass)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	_window_frame.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	margin.add_child(root_v)

	# 1. Cabecera compacta: Retrato + Nombre + Nv | Indicador Baúl + [×]
	var top_bar := HBoxContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 30)
	top_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(top_bar)

	_portrait_ring = UiPortraitRing.new(26.0, false, true)
	_portrait_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(_portrait_ring)

	_active_name_label = Label.new()
	_active_name_label.text = "SUPERVIVIENTE"
	_active_name_label.add_theme_font_size_override("font_size", 14)
	_active_name_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_active_name_label)

	_active_lvl_label = Label.new()
	_active_lvl_label.text = "Nv.1"
	_active_lvl_label.add_theme_font_size_override("font_size", 11)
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

	# 2. Workspace compacto: PaperDoll 3D (izq) | Mochila (+ Baúl opcional) (der)
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 16)
	root_v.add_child(workspace)

	_paper_doll = PaperDollPreview.new()
	_paper_doll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_stretch_ratio = 1.0
	workspace.add_child(_paper_doll)
	_connect_paper_doll_signals()

	_content_row = HBoxContainer.new()
	_content_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_row.size_flags_stretch_ratio = 1.02
	_content_row.add_theme_constant_override("separation", 12)
	workspace.add_child(_content_row)

	# Mochila + Barra contextual compacta
	var bp_col := VBoxContainer.new()
	bp_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_col.add_theme_constant_override("separation", 6)
	_content_row.add_child(bp_col)

	var bp_hdr_info: Dictionary = _make_compact_grid_header(&"tab_inventory", "Mochila", "8×4")
	_grid_size_badge = bp_hdr_info["badge"] as Label
	bp_col.add_child(bp_hdr_info["row"] as HBoxContainer)

	var backpack_scroll := ScrollContainer.new()
	backpack_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	backpack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backpack_scroll.custom_minimum_size = Vector2(344, 0)
	bp_col.add_child(backpack_scroll)

	_backpack_grid_view = InventoryGridView.new()
	backpack_scroll.add_child(_backpack_grid_view)
	_connect_grid_signals(_backpack_grid_view)

	# Tira contextual compacta (reemplaza el antiguo bloque ancho de texto)
	_quick_action_bar = PanelContainer.new()
	_quick_action_bar.custom_minimum_size = Vector2(0.0, 34.0)
	_quick_action_bar.add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 6))
	bp_col.add_child(_quick_action_bar)

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 8)
	_quick_action_bar.add_child(q_row)

	_quick_item_label = Label.new()
	_quick_item_label.text = "—"
	_quick_item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_item_label.clip_text = true
	_quick_item_label.add_theme_font_size_override("font_size", 11)
	_quick_item_label.modulate = UiPalette.TEXT_MUTED
	q_row.add_child(_quick_item_label)

	_quick_actions_row = HBoxContainer.new()
	_quick_actions_row.add_theme_constant_override("separation", 6)
	q_row.add_child(_quick_actions_row)

	# Contenedor Baúl 10x8 (cuando se abre desde BaseStashChest3D con [E])
	_stash_side_box = VBoxContainer.new()
	_stash_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_theme_constant_override("separation", 6)
	_stash_side_box.visible = false
	_content_row.add_child(_stash_side_box)

	var stash_hdr_info: Dictionary = _make_compact_grid_header(&"slot_stash", "Baúl de base", "10×8")
	_stash_side_box.add_child(stash_hdr_info["row"] as HBoxContainer)

	var stash_scroll := ScrollContainer.new()
	stash_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stash_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_child(stash_scroll)

	_stash_grid_view = InventoryGridView.new()
	stash_scroll.add_child(_stash_grid_view)
	_connect_grid_signals(_stash_grid_view)

	_window_frame.add_child(UiChrome.CornerReticleFrame.new(10.0, Color(0.62, 0.68, 0.76, 0.36)))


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
	badge.add_theme_font_size_override("font_size", 10)
	badge.modulate = UiPalette.TEXT_MUTED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)

	return {"row": row, "badge": badge}


func set_container_mode(show_stash: bool) -> void:
	_show_stash_mode = show_stash
	_apply_right_pane_mode()


func is_container_mode() -> bool:
	return _show_stash_mode


func _connect_paper_doll_signals() -> void:
	_paper_doll.armor_equip_requested.connect(func(inst_id: StringName, _slot_key: int) -> void:
		armor_equip_requested.emit(_active_char_id, inst_id)
	)
	_paper_doll.armor_unequip_requested.connect(func(slot_key: int) -> void:
		armor_unequip_requested.emit(_active_char_id, slot_key, NO_CELL)
	)
	_paper_doll.ranged_equip_requested.connect(func(inst_id: StringName, slot_idx: int) -> void:
		ranged_equip_requested.emit(_active_char_id, inst_id, slot_idx)
	)
	_paper_doll.ranged_unequip_requested.connect(func(slot_idx: int) -> void:
		ranged_unequip_requested.emit(_active_char_id, slot_idx, NO_CELL)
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
		mod_detach_requested.emit(_active_char_id, slot_idx, mod_slot_type, NO_CELL)
	)
	_paper_doll.slot_item_inspected.connect(func(inst: ItemInstanceLogic) -> void:
		if inst != null and _last_inv != null:
			_selected_item_id = inst.instance_id
			_selected_item_source = SRC_EQUIPPED
			_refresh_quick_bar(inst, SRC_EQUIPPED)
	)


func _connect_grid_signals(grid_view: InventoryGridView) -> void:
	grid_view.item_selected.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		_selected_item_id = inst_id
		_selected_item_source = src_kind
		_refresh_quick_bar_by_id(inst_id, src_kind)
	)
	grid_view.item_quick_action.connect(func(inst_id: StringName, src_kind: StringName) -> void:
		_perform_quick_action(inst_id, src_kind)
	)
	grid_view.item_move_requested.connect(func(src_kind: StringName, inst_id: StringName, target_cell: Vector2i) -> void:
		if src_kind == SRC_BACKPACK:
			backpack_move_requested.emit(_active_char_id, inst_id, target_cell)
		elif src_kind == SRC_STASH:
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
		if from_kind == SRC_BACKPACK and to_kind == SRC_STASH:
			stash_deposit_requested.emit(_active_char_id, inst_id, target_cell)
		elif from_kind == SRC_STASH and to_kind == SRC_BACKPACK:
			stash_withdraw_requested.emit(_active_char_id, inst_id, target_cell)
	)


func _apply_right_pane_mode() -> void:
	if _stash_side_box == null or _window_frame == null:
		return
	_stash_side_box.visible = _show_stash_mode
	if _container_badge != null:
		_container_badge.visible = _show_stash_mode

	if _show_stash_mode:
		_window_frame.anchor_left = 0.045
		_window_frame.anchor_top = 0.09
		_window_frame.anchor_right = 0.955
		_window_frame.anchor_bottom = 0.91
		if _content_row != null:
			_content_row.size_flags_stretch_ratio = 1.55
	else:
		_window_frame.anchor_left = 0.14
		_window_frame.anchor_top = 0.11
		_window_frame.anchor_right = 0.86
		_window_frame.anchor_bottom = 0.89
		if _content_row != null:
			_content_row.size_flags_stretch_ratio = 1.02

	var bp_cell: float = 34.0 if _show_stash_mode else 42.0
	if _last_inv != null:
		_backpack_grid_view.configure(
			SRC_BACKPACK,
			_last_inv.backpack,
			_last_inv.templates,
			_active_char_id,
			_last_inv.class_data,
			bp_cell,
			false,
			_selected_item_id
		)
	var bp_scroll: Control = _backpack_grid_view.get_parent() as Control
	if bp_scroll != null:
		bp_scroll.custom_minimum_size = Vector2(bp_cell * float(GridInventoryLogic.DEFAULT_COLUMNS) + 10.0, 0.0)


func _perform_quick_action(inst_id: StringName, src_kind: StringName) -> void:
	if _last_inv == null:
		return
	if src_kind == SRC_STASH:
		stash_withdraw_requested.emit(_active_char_id, inst_id, NO_CELL)
		return
	var inst: ItemInstanceLogic = _last_inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	if inst == null:
		return
	var tmpl: Resource = inst.get_template(_last_inv.templates)
	if tmpl is EquipmentData:
		armor_equip_requested.emit(_active_char_id, inst_id)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		var slot_idx: int = 0 if _last_inv.can_equip_in_ranged_slot(0, rw) else 1
		ranged_equip_requested.emit(_active_char_id, inst_id, slot_idx)
	elif tmpl is MeleeWeaponData:
		melee_equip_requested.emit(_active_char_id, inst_id)
	elif tmpl is WeaponModData:
		var target_slot: int = _last_inv.active_ranged_slot
		var target_w: ItemInstanceLogic = _last_inv.get_ranged_slot(target_slot)
		if target_w == null or not target_w.can_attach_mod(inst, _last_inv.templates):
			target_slot = 1 - target_slot
		mod_attach_requested.emit(_active_char_id, target_slot, inst_id)
	elif tmpl is MedicineData:
		medicine_use_requested.emit(_active_char_id, inst_id)


func _refresh_quick_bar_by_id(inst_id: StringName, src_kind: StringName) -> void:
	var inst: ItemInstanceLogic = null
	if src_kind == SRC_BACKPACK and _last_inv != null:
		inst = _last_inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == SRC_STASH and _last_stash != null:
		inst = _last_stash.grid.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == SRC_EQUIPPED and _last_inv != null:
		inst = _find_equipped_instance(inst_id)
	_refresh_quick_bar(inst, src_kind)


func _find_equipped_instance(inst_id: StringName) -> ItemInstanceLogic:
	if _last_inv == null or inst_id == &"":
		return null
	for eq_inst: Variant in _last_inv.equipped_armor.values():
		var item := eq_inst as ItemInstanceLogic
		if item != null and item.instance_id == inst_id:
			return item
	for w_inst: ItemInstanceLogic in [_last_inv.primary_weapon, _last_inv.secondary_weapon, _last_inv.melee_weapon]:
		if w_inst != null:
			if w_inst.instance_id == inst_id:
				return w_inst
			for m_inst: Variant in w_inst.installed_mods.values():
				var mod_item := m_inst as ItemInstanceLogic
				if mod_item != null and mod_item.instance_id == inst_id:
					return mod_item
	return null


func _refresh_quick_bar(inst: ItemInstanceLogic, src_kind: StringName = SRC_BACKPACK) -> void:
	if _quick_actions_row == null or _quick_item_label == null:
		return
	for c: Node in _quick_actions_row.get_children():
		c.queue_free()

	if inst == null or _last_inv == null:
		_quick_item_label.text = "—"
		_quick_item_label.modulate = UiPalette.TEXT_MUTED
		_quick_item_label.tooltip_text = ""
		return

	var tmpl: Resource = inst.get_template(_last_inv.templates)
	_quick_item_label.text = GameDataCatalog.get_item_display_name(inst.item_id, _last_inv.templates).to_upper()
	_quick_item_label.modulate = UiPalette.TEXT_TITLE
	_quick_item_label.tooltip_text = InventoryItemVisuals.build_item_tooltip(inst, _last_inv.templates, _last_inv.class_data)

	if src_kind == SRC_STASH and _last_in_base:
		_add_quick_icon_btn(&"tab_inventory", "Mover a mochila", true, func() -> void:
			stash_withdraw_requested.emit(_active_char_id, inst.instance_id, NO_CELL)
		)
		return

	if src_kind != SRC_BACKPACK:
		return

	if tmpl is EquipmentData:
		_add_quick_icon_btn(&"action_equip", "Equipar armadura", true, func() -> void:
			armor_equip_requested.emit(_active_char_id, inst.instance_id)
		)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		if _last_inv.can_equip_in_ranged_slot(0, rw):
			_add_quick_icon_btn(&"slot_ranged", "Equipar en ranura primaria [1]", true, func() -> void:
				ranged_equip_requested.emit(_active_char_id, inst.instance_id, 0)
			, "1")
		if _last_inv.can_equip_in_ranged_slot(1, rw):
			_add_quick_icon_btn(&"slot_ranged", "Equipar en ranura secundaria [2]", false, func() -> void:
				ranged_equip_requested.emit(_active_char_id, inst.instance_id, 1)
			, "2")
	elif tmpl is MeleeWeaponData:
		_add_quick_icon_btn(&"slot_melee", "Equipar cuerpo a cuerpo [V]", true, func() -> void:
			melee_equip_requested.emit(_active_char_id, inst.instance_id)
		, "V")
	elif tmpl is WeaponModData:
		var mod_data := tmpl as WeaponModData
		var mod_icon: StringName = _get_mod_slot_icon(mod_data.slot_type)
		for r_idx: int in [0, 1]:
			var w_inst: ItemInstanceLogic = _last_inv.get_ranged_slot(r_idx)
			if w_inst != null and w_inst.can_attach_mod(inst, _last_inv.templates):
				var s_idx: int = r_idx
				_add_quick_icon_btn(mod_icon, "Acoplar en ranura %d" % (r_idx + 1), r_idx == _last_inv.active_ranged_slot, func() -> void:
					mod_attach_requested.emit(_active_char_id, s_idx, inst.instance_id)
				, str(r_idx + 1))
	elif tmpl is MedicineData:
		_add_quick_icon_btn(&"action_heal", "Usar medicina", true, func() -> void:
			medicine_use_requested.emit(_active_char_id, inst.instance_id)
		)

	if _last_in_base and _show_stash_mode:
		_add_quick_icon_btn(&"slot_stash", "Depositar en baúl", false, func() -> void:
			stash_deposit_requested.emit(_active_char_id, inst.instance_id, NO_CELL)
		)


func _get_mod_slot_icon(slot_type: WeaponModData.ModSlotType) -> StringName:
	match slot_type:
		WeaponModData.ModSlotType.MUZZLE:
			return &"slot_muzzle"
		WeaponModData.ModSlotType.MAGAZINE:
			return &"slot_magazine"
		WeaponModData.ModSlotType.UNDERBARREL:
			return &"slot_underbarrel"
		_:
			return &"slot_optic"


func _add_quick_icon_btn(
	icon_id: StringName,
	tooltip_txt: String,
	is_accent: bool,
	cb: Callable,
	key_badge: String = ""
) -> void:
	var has_badge: bool = not key_badge.is_empty()
	var btn: Button = UiChrome.make_icon_button(
		icon_id,
		tooltip_txt,
		Vector2(42.0 if has_badge else 28.0, 26.0),
		is_accent
	)
	if has_badge:
		btn.text = key_badge
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_constant_override("h_separation", 4)
	btn.pressed.connect(cb)
	_quick_actions_row.add_child(btn)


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

	var rec: Dictionary = roster.members.get(_active_char_id, {})
	if not rec.is_empty():
		var cls_id: StringName = StringName(rec.get("class_id", &"soldier"))
		if _portrait_ring != null:
			_portrait_ring.set_portrait(DarkThemeFactory.get_portrait_texture(cls_id))
		_active_name_label.text = str(rec.get("name", "SUPERVIVIENTE")).to_upper()
		_active_lvl_label.text = "Nv.%d" % active_level

	var inv: CharacterInventoryLogic = inventories.get(_active_char_id, null) as CharacterInventoryLogic
	_last_inv = inv
	_last_stash = base_stash
	_last_in_base = in_base
	if inv == null:
		return

	var tint_col: Color = rec.get("tint_color", Color(0.24, 0.36, 0.52, 1.0)) as Color
	var char_name_str: String = str(rec.get("name", String(_active_char_id)))
	var char_stats: Dictionary = stats_cache.get(_active_char_id, {}) as Dictionary
	_paper_doll.refresh(_active_char_id, char_name_str, tint_col, inv, char_stats, inv.templates)
	if _grid_size_badge != null:
		_grid_size_badge.text = "%d×%d" % [inv.backpack.columns, inv.backpack.unlocked_rows]

	if base_stash != null:
		_stash_grid_view.configure(SRC_STASH, base_stash.grid, inv.templates, _active_char_id, inv.class_data, 29.0, not in_base, _selected_item_id)

	_apply_right_pane_mode()
	_refresh_quick_bar_by_id(_selected_item_id, _selected_item_source)
