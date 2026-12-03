class_name InventoryOverlayPanel
extends Control

## Ventana táctica flotante de inventario en vivo (`[I]` o `[E]` frente al baúl):
## - No pausa el mundo ni congela enemigos; deja márgenes visibles alrededor.
## - Muestra solo el superviviente activo (equipo 3D + mochila + inspector o contenedor 10x8).
## - Texto mínimo: íconos, números y badges tácticos.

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


class _InspectorThumb extends Control:
	var item_id: StringName = &""
	var tmpl: Resource

	func _init() -> void:
		custom_minimum_size = Vector2(104.0, 92.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_item(p_item_id: StringName, p_tmpl: Resource) -> void:
		item_id = p_item_id
		tmpl = p_tmpl
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var occupied: bool = (item_id != &"" and tmpl != null)
		var bg: Color = UiPalette.SLOT_SMOKY_OCCUPIED_BG if occupied else UiPalette.SLOT_SMOKY_BG
		var brd: Color = Color(0.32, 0.35, 0.40, 0.72) if occupied else UiPalette.BORDER_RECESSED
		UiChrome.draw_tactical_slot(self, rect, bg, brd, 1.0, false)
		if not occupied:
			var c: Vector2 = rect.get_center()
			draw_line(c + Vector2(-7.0, 0.0), c + Vector2(7.0, 0.0), Color(0.55, 0.60, 0.66, 0.16), 1.0)
			draw_line(c + Vector2(0.0, -7.0), c + Vector2(0.0, 7.0), Color(0.55, 0.60, 0.66, 0.16), 1.0)
			return
		var center: Vector2 = rect.get_center()
		var r_max: float = minf(rect.size.x, rect.size.y) * 0.42
		draw_circle(center, r_max, Color(0.84, 0.88, 0.94, 0.045))
		InventoryItemVisuals.draw_item_graphic(self, Rect2(Vector2(12.0, 8.0), size - Vector2(24.0, 16.0)), item_id, tmpl)


var _active_char_id: StringName = &""
var _show_stash_mode: bool = false
var _selected_item_id: StringName = &""
var _selected_item_source: StringName = SRC_BACKPACK

var _last_inv: CharacterInventoryLogic
var _last_stash: BaseStashLogic
var _last_in_base: bool = true

var _portrait_ring: UiPortraitRing
var _active_name_label: Label
var _active_lvl_label: Label
var _container_badge: HBoxContainer
var _paper_doll: PaperDollPreview
var _grid_size_badge: Label
var _backpack_grid_view: InventoryGridView
var _stash_grid_view: InventoryGridView
var _stash_side_box: VBoxContainer
var _inspector_box: VBoxContainer
var _inspector_thumb: _InspectorThumb
var _inspector_title: Label
var _inspector_body: Label
var _inspector_actions: VBoxContainer


func _init() -> void:
	_build()


func _build() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var outer_veil := ColorRect.new()
	outer_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_veil.color = Color(0.012, 0.015, 0.020, 0.34)
	outer_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(outer_veil)

	var window_frame := PanelContainer.new()
	window_frame.anchor_left = 0.085
	window_frame.anchor_top = 0.085
	window_frame.anchor_right = 0.915
	window_frame.anchor_bottom = 0.915
	window_frame.offset_left = 0
	window_frame.offset_top = 0
	window_frame.offset_right = 0
	window_frame.offset_bottom = 0
	window_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	window_frame.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(0))
	add_child(window_frame)

	var backdrop_tex := DarkThemeFactory.load_texture(DarkThemeFactory.TEX_UI_INVENTORY_BACKDROP)
	if backdrop_tex != null:
		var bg_rect := TextureRect.new()
		bg_rect.texture = backdrop_tex
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_rect.modulate = Color(0.92, 0.94, 0.97, 0.92)
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		window_frame.add_child(bg_rect)

	var grain := DarkThemeFactory.create_grain_overlay()
	window_frame.add_child(grain)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	window_frame.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	margin.add_child(root_v)

	# 1. Cabecera minimalista: Retrato + Nombre + Nv | Badge Baúl + [×]
	var top_bar := HBoxContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 32)
	top_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(top_bar)

	_portrait_ring = UiPortraitRing.new(28.0, false, true)
	_portrait_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(_portrait_ring)

	_active_name_label = Label.new()
	_active_name_label.text = "SUPERVIVIENTE"
	_active_name_label.add_theme_font_size_override("font_size", 15)
	_active_name_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_active_name_label)

	_active_lvl_label = Label.new()
	_active_lvl_label.text = "Nv.1"
	_active_lvl_label.add_theme_font_size_override("font_size", 12)
	_active_lvl_label.modulate = UiPalette.XP_BAR_FILL
	top_bar.add_child(_active_lvl_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_container_badge = UiChrome.make_keycap_hint("E", "BAÚL")
	_container_badge.visible = false
	top_bar.add_child(_container_badge)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.tooltip_text = "[I] / [ESC]"
	close_btn.custom_minimum_size = Vector2(30, 26)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var top_rule := ColorRect.new()
	top_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.34)
	top_rule.custom_minimum_size = Vector2(0, 1)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_rule)

	# 2. Workspace: PaperDoll (izq) | Mochila + Inspector/Baúl (der)
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 18)
	root_v.add_child(workspace)

	_paper_doll = PaperDollPreview.new()
	_paper_doll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_stretch_ratio = 1.0
	workspace.add_child(_paper_doll)
	_connect_paper_doll_signals()

	var content_row := HBoxContainer.new()
	content_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.size_flags_stretch_ratio = 1.18
	content_row.add_theme_constant_override("separation", 14)
	workspace.add_child(content_row)

	# Mochila
	var bp_col := VBoxContainer.new()
	bp_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_col.add_theme_constant_override("separation", 6)
	content_row.add_child(bp_col)

	var bp_hdr := UiChrome.make_section_header("MOCHILA", "8x4", 11)
	_grid_size_badge = bp_hdr.get_child(2) as Label
	bp_col.add_child(bp_hdr)

	var backpack_scroll := ScrollContainer.new()
	backpack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backpack_scroll.custom_minimum_size = Vector2(344, 0)
	bp_col.add_child(backpack_scroll)

	_backpack_grid_view = InventoryGridView.new()
	backpack_scroll.add_child(_backpack_grid_view)
	_connect_grid_signals(_backpack_grid_view)

	# Inspector minimalista (cuando no está abierto un contenedor)
	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 6)
	content_row.add_child(_inspector_box)

	_inspector_box.add_child(UiChrome.make_section_header("ÍTEM", "", 11))

	var insp_card := PanelContainer.new()
	insp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.46, Color(0.26, 0.29, 0.33, 0.65), 14))
	_inspector_box.add_child(insp_card)

	var insp_v := VBoxContainer.new()
	insp_v.add_theme_constant_override("separation", 10)
	insp_card.add_child(insp_v)

	_inspector_thumb = _InspectorThumb.new()
	insp_v.add_child(_inspector_thumb)

	_inspector_title = Label.new()
	_inspector_title.text = "—"
	_inspector_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_title.add_theme_font_size_override("font_size", 14)
	_inspector_title.modulate = UiPalette.TEXT_TITLE
	insp_v.add_child(_inspector_title)

	var insp_rule := ColorRect.new()
	insp_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.40)
	insp_rule.custom_minimum_size = Vector2(0, 1)
	insp_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	insp_v.add_child(insp_rule)

	_inspector_body = Label.new()
	_inspector_body.text = ""
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_body.add_theme_font_size_override("font_size", 11)
	_inspector_body.modulate = UiPalette.TEXT_SECONDARY
	insp_v.add_child(_inspector_body)

	_inspector_actions = VBoxContainer.new()
	_inspector_actions.add_theme_constant_override("separation", 6)
	insp_v.add_child(_inspector_actions)

	# Contenedor Baúl 10x8 (cuando se abre desde BaseStashChest3D con [E])
	_stash_side_box = VBoxContainer.new()
	_stash_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_theme_constant_override("separation", 6)
	_stash_side_box.visible = false
	content_row.add_child(_stash_side_box)

	_stash_side_box.add_child(UiChrome.make_section_header("BAÚL", "10x8", 11))

	var stash_scroll := ScrollContainer.new()
	stash_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stash_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_child(stash_scroll)

	_stash_grid_view = InventoryGridView.new()
	stash_scroll.add_child(_stash_grid_view)
	_connect_grid_signals(_stash_grid_view)

	window_frame.add_child(UiChrome.CornerReticleFrame.new(12.0, UiPalette.BRACKET_ACCENT))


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
			_refresh_inspector(inst, SRC_EQUIPPED)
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
	if _inspector_box == null or _stash_side_box == null:
		return
	_inspector_box.visible = not _show_stash_mode
	_stash_side_box.visible = _show_stash_mode
	if _container_badge != null:
		_container_badge.visible = _show_stash_mode

	var bp_cell: float = 36.0 if _show_stash_mode else 42.0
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
		if _inspector_thumb != null:
			_inspector_thumb.set_item(&"", null)
		_inspector_title.text = "—"
		_inspector_body.text = ""
		return

	var tmpl: Resource = inst.get_template(_last_inv.templates)
	if _inspector_thumb != null:
		_inspector_thumb.set_item(inst.item_id, tmpl)
	_inspector_title.text = GameDataCatalog.get_item_display_name(inst.item_id, _last_inv.templates).to_upper()
	_inspector_body.text = InventoryItemVisuals.build_item_tooltip(inst, _last_inv.templates, _last_inv.class_data)

	if src_kind != SRC_BACKPACK:
		return

	if tmpl is EquipmentData:
		_add_action_button("Equipar", true, func() -> void:
			armor_equip_requested.emit(_active_char_id, inst.instance_id)
		)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		if _last_inv.can_equip_in_ranged_slot(0, rw):
			_add_action_button("Primaria [1]", true, func() -> void:
				ranged_equip_requested.emit(_active_char_id, inst.instance_id, 0)
			)
		if _last_inv.can_equip_in_ranged_slot(1, rw):
			_add_action_button("Secundaria [2]", false, func() -> void:
				ranged_equip_requested.emit(_active_char_id, inst.instance_id, 1)
			)
	elif tmpl is MeleeWeaponData:
		_add_action_button("Melee [V]", true, func() -> void:
			melee_equip_requested.emit(_active_char_id, inst.instance_id)
		)
	elif tmpl is WeaponModData:
		for r_idx: int in [0, 1]:
			var w_inst: ItemInstanceLogic = _last_inv.get_ranged_slot(r_idx)
			if w_inst != null and w_inst.can_attach_mod(inst, _last_inv.templates):
				var w_name: String = GameDataCatalog.get_weapon_display_name(w_inst.item_id)
				var s_idx: int = r_idx
				_add_action_button("Acoplar (%s)" % w_name, r_idx == _last_inv.active_ranged_slot, func() -> void:
					mod_attach_requested.emit(_active_char_id, s_idx, inst.instance_id)
				)
	elif tmpl is MedicineData:
		_add_action_button("Usar", true, func() -> void:
			medicine_use_requested.emit(_active_char_id, inst.instance_id)
		)

	if _last_in_base and _show_stash_mode:
		_add_action_button("Al Baúl", false, func() -> void:
			stash_deposit_requested.emit(_active_char_id, inst.instance_id, NO_CELL)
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
		_grid_size_badge.text = "%dx%d" % [inv.backpack.columns, inv.backpack.unlocked_rows]

	if base_stash != null:
		_stash_grid_view.configure(SRC_STASH, base_stash.grid, inv.templates, _active_char_id, inv.class_data, 30.0, not in_base, _selected_item_id)

	_apply_right_pane_mode()
	_refresh_inspector_by_id(_selected_item_id, _selected_item_source)
