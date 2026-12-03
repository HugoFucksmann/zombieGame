class_name InventoryTab
extends VBoxContainer

## Pestaña INVENTARIO del Centro de Mando: selector de superviviente, paper doll por zonas,
## grilla de mochila (drag & drop), inspector visual de ítem y baúl de base.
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


class _InspectorThumb extends Control:
	var item_id: StringName = &""
	var tmpl: Resource

	func _init() -> void:
		custom_minimum_size = Vector2(120.0, 108.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_item(p_item_id: StringName, p_tmpl: Resource) -> void:
		item_id = p_item_id
		tmpl = p_tmpl
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var bg: Color = UiPalette.SLOT_SMOKY_OCCUPIED_BG if (item_id != &"" and tmpl != null) else UiPalette.SLOT_SMOKY_BG
		var brd: Color = Color(0.32, 0.35, 0.40, 0.72) if (item_id != &"" and tmpl != null) else UiPalette.BORDER_RECESSED
		UiChrome.draw_tactical_slot(self, rect, bg, brd, 1.0, false)
		if item_id == &"" or tmpl == null:
			var c: Vector2 = rect.get_center()
			draw_line(c + Vector2(-8.0, 0.0), c + Vector2(8.0, 0.0), Color(0.55, 0.60, 0.66, 0.16), 1.0)
			draw_line(c + Vector2(0.0, -8.0), c + Vector2(0.0, 8.0), Color(0.55, 0.60, 0.66, 0.16), 1.0)
			return
		var center: Vector2 = rect.get_center()
		var r_max: float = minf(rect.size.x, rect.size.y) * 0.44
		draw_circle(center, r_max, Color(0.84, 0.88, 0.94, 0.045))
		draw_circle(center, r_max * 0.62, Color(0.88, 0.92, 0.98, 0.04))
		InventoryItemVisuals.draw_item_graphic(self, Rect2(Vector2(14.0, 10.0), size - Vector2(28.0, 20.0)), item_id, tmpl)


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
var _grid_size_badge: Label
var _backpack_grid_view: InventoryGridView
var _stash_grid_view: InventoryGridView
var _stash_side_box: VBoxContainer
var _stash_status_label: Label
var _inspector_box: VBoxContainer
var _inspector_thumb: _InspectorThumb
var _inspector_title: Label
var _inspector_body: Label
var _inspector_actions: VBoxContainer


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 10)

	# Tira superior sin caja pesada: selector de superviviente + Baúl de Base
	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 12)
	strip_row.custom_minimum_size = Vector2(0, 38)
	add_child(strip_row)

	_inv_selected_header = Label.new()
	_inv_selected_header.text = "EQUIPO · RICK"
	_inv_selected_header.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_inv_selected_header.custom_minimum_size = Vector2(138, 0)
	_inv_selected_header.add_theme_font_size_override("font_size", 11)
	_inv_selected_header.modulate = UiPalette.TEXT_MUTED
	strip_row.add_child(_inv_selected_header)

	var strip_scroll := ScrollContainer.new()
	strip_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.custom_minimum_size = Vector2(0, 36)
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_row.add_child(strip_scroll)

	_inv_char_strip = HBoxContainer.new()
	_inv_char_strip.add_theme_constant_override("separation", 6)
	strip_scroll.add_child(_inv_char_strip)

	_stash_toggle_btn = Button.new()
	_stash_toggle_btn.text = "BAÚL DE BASE (10x8)"
	_stash_toggle_btn.custom_minimum_size = Vector2(178, 32)
	_stash_toggle_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stash_toggle_btn.add_theme_font_size_override("font_size", 11)
	DarkThemeFactory.style_tactical_button(_stash_toggle_btn, false)
	_stash_toggle_btn.pressed.connect(func() -> void:
		_show_stash_mode = not _show_stash_mode
		_apply_right_pane_mode()
	)
	strip_row.add_child(_stash_toggle_btn)

	# Workspace 2 columnas abiertas sobre el fondo oscuro: Paper Doll (izq) | Mochila + Inspector / Baúl (der)
	var workspace := HBoxContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 28)
	add_child(workspace)

	_paper_doll = PaperDollPreview.new()
	_paper_doll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper_doll.size_flags_stretch_ratio = 1.0
	workspace.add_child(_paper_doll)
	_connect_paper_doll_signals()

	# Columna derecha: Mochila D2 + Inspector / Baúl Compartido
	var grid_col := VBoxContainer.new()
	grid_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_col.size_flags_stretch_ratio = 1.24
	grid_col.add_theme_constant_override("separation", 10)
	workspace.add_child(grid_col)

	var content_row := HBoxContainer.new()
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_theme_constant_override("separation", 22)
	grid_col.add_child(content_row)

	# Subcolumna Mochila
	var bp_col := VBoxContainer.new()
	bp_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bp_col.add_theme_constant_override("separation", 8)
	content_row.add_child(bp_col)

	var bp_hdr := UiChrome.make_section_header("MOCHILA", "8x4 · MÁX 8x6", 11)
	_grid_size_badge = bp_hdr.get_child(2) as Label
	bp_col.add_child(bp_hdr)

	var backpack_scroll := ScrollContainer.new()
	backpack_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	backpack_scroll.custom_minimum_size = Vector2(396, 0)
	bp_col.add_child(backpack_scroll)

	_backpack_grid_view = InventoryGridView.new()
	backpack_scroll.add_child(_backpack_grid_view)
	_connect_grid_signals(_backpack_grid_view)

	# Panel Inspector (visible cuando Baúl está cerrado)
	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 8)
	content_row.add_child(_inspector_box)

	_inspector_box.add_child(UiChrome.make_section_header("INSPECTOR", "", 11))

	var insp_card := PanelContainer.new()
	insp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.46, Color(0.26, 0.29, 0.33, 0.65), 16))
	_inspector_box.add_child(insp_card)

	var insp_v := VBoxContainer.new()
	insp_v.add_theme_constant_override("separation", 12)
	insp_card.add_child(insp_v)

	_inspector_thumb = _InspectorThumb.new()
	insp_v.add_child(_inspector_thumb)

	_inspector_title = Label.new()
	_inspector_title.text = "SELECCIONÁ UN ÍTEM"
	_inspector_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_title.add_theme_font_size_override("font_size", 15)
	_inspector_title.modulate = UiPalette.TEXT_TITLE
	insp_v.add_child(_inspector_title)

	var insp_rule := ColorRect.new()
	insp_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.45)
	insp_rule.custom_minimum_size = Vector2(0, 1)
	insp_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	insp_v.add_child(insp_rule)

	_inspector_body = Label.new()
	_inspector_body.text = "Hacé clic en un ítem de la mochila o del personaje para inspeccionar sus atributos.\n\nArrastrá ítems entre la grilla, las zonas de armadura, armas y sockets de mods."
	_inspector_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspector_body.add_theme_font_size_override("font_size", 12)
	_inspector_body.modulate = UiPalette.TEXT_SECONDARY
	insp_v.add_child(_inspector_body)

	_inspector_actions = VBoxContainer.new()
	_inspector_actions.add_theme_constant_override("separation", 6)
	insp_v.add_child(_inspector_actions)

	# Panel Baúl Base (visible lado a lado con la Mochila al activar Baúl)
	_stash_side_box = VBoxContainer.new()
	_stash_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_side_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stash_side_box.add_theme_constant_override("separation", 6)
	_stash_side_box.visible = false
	content_row.add_child(_stash_side_box)

	_stash_side_box.add_child(UiChrome.make_section_header("BAÚL DE BASE", "10x8", 11))

	_stash_status_label = Label.new()
	_stash_status_label.text = "BAÚL COMPARTIDO (10x8)"
	_stash_status_label.add_theme_font_size_override("font_size", 11)
	_stash_status_label.modulate = UiPalette.STATUS_OK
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
	var bp_cell: float = 38.0 if _show_stash_mode else 48.0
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
		bp_scroll.custom_minimum_size = Vector2(bp_cell * float(GridInventoryLogic.DEFAULT_COLUMNS) + 12.0, 0.0)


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
		if _inspector_thumb != null:
			_inspector_thumb.set_item(&"", null)
		_inspector_title.text = "SELECCIONÁ UN ÍTEM"
		_inspector_body.text = "Seleccioná un ítem para ver sus estadísticas o arrastralo a las ranuras del personaje."
		return

	var tmpl: Resource = inst.get_template(_last_inv.templates)
	if _inspector_thumb != null:
		_inspector_thumb.set_item(inst.item_id, tmpl)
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
		_add_action_button("Equipar en Melee [V]", true, func() -> void:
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
	btn.custom_minimum_size = Vector2(0, 32)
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
		_inv_selected_header.text = "EQUIPO · %s" % str(sel_rec["name"]).to_upper()

	for c: Node in _inv_char_strip.get_children():
		c.queue_free()
	for cid: StringName in roster.get_alive_ids():
		var rec_chip: Dictionary = roster.members[cid]
		var target_id: StringName = cid
		var p_tex: Texture2D = DarkThemeFactory.get_portrait_texture(StringName(rec_chip.get("class_id", &"soldier")))
		var chip_btn := _SurvivorTabChip.new(str(rec_chip["name"]), p_tex, cid == _selected_char_id)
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
	if _grid_size_badge != null:
		_grid_size_badge.text = "%dx%d · MÁX %dx%d" % [
			inv.backpack.columns,
			inv.backpack.unlocked_rows,
			inv.backpack.columns,
			inv.backpack.max_rows,
		]
	if base_stash != null:
		_stash_grid_view.configure(SRC_STASH, base_stash.grid, inv.templates, _selected_char_id, inv.class_data, 36.0, not in_base, _selected_item_id)
	if in_base:
		_stash_status_label.text = "EN CAMPAMENTO · ARRASTRÁ PARA GUARDAR O RETIRAR"
		_stash_status_label.modulate = UiPalette.STATUS_OK
	else:
		_stash_status_label.text = "BAÚL BLOQUEADO · VOLVÉ AL CAMPAMENTO BASE"
		_stash_status_label.modulate = UiPalette.STATUS_DANGER

	_apply_right_pane_mode()
	_refresh_inspector_by_id(_selected_item_id, _selected_item_source)
