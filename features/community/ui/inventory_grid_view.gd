class_name InventoryGridView
extends Control

## Grilla interactiva estilo Diablo 2 sin rotación de ítems.
## Soporta arrastre libre entre celdas, apilado automático, filas bloqueadas por Capacidad de Carga,
## y transferencia bidireccional con slots del personaje, mods y baúl de base.

signal item_selected(instance_id: StringName, source_kind: StringName)
signal item_quick_action(instance_id: StringName, source_kind: StringName)
signal item_transfer_requested(instance_id: StringName, source_kind: StringName)
signal item_move_requested(source_kind: StringName, instance_id: StringName, target_cell: Vector2i)
signal armor_unequip_to_cell_requested(slot_key: int, target_cell: Vector2i, dest_kind: StringName)
signal ranged_unequip_to_cell_requested(slot_idx: int, target_cell: Vector2i, dest_kind: StringName)
signal mod_detach_to_cell_requested(slot_idx: int, mod_slot_type: int, target_cell: Vector2i, dest_kind: StringName)
signal grid_transfer_requested(from_kind: StringName, to_kind: StringName, instance_id: StringName, target_cell: Vector2i)

const CELL_GAP: float = 4.0

var source_kind: StringName = InventoryItemVisuals.SRC_BACKPACK
var cell_size: float = 48.0
var grid_logic: GridInventoryLogic
var templates: Dictionary = {}
var char_id: StringName = &""
var selected_instance_id: StringName = &""
var locked_override: bool = false

var _hover_active: bool = false
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _hover_size: Vector2i = Vector2i.ONE
var _hover_valid: bool = false
var _cursor_cell: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_hover()


func configure(
	p_source_kind: StringName,
	p_grid: GridInventoryLogic,
	p_templates: Dictionary,
	p_char_id: StringName,
	p_cell_size: float = 36.0,
	p_locked_override: bool = false,
	p_selected_id: StringName = &""
) -> void:
	source_kind = p_source_kind
	grid_logic = p_grid
	templates = p_templates
	char_id = p_char_id
	cell_size = p_cell_size
	locked_override = p_locked_override
	selected_instance_id = p_selected_id
	if grid_logic != null:
		custom_minimum_size = Vector2(float(grid_logic.columns) * cell_size, float(grid_logic.max_rows) * cell_size)
	else:
		custom_minimum_size = Vector2(float(GridInventoryLogic.DEFAULT_COLUMNS) * cell_size, float(GridInventoryLogic.DEFAULT_MAX_ROWS) * cell_size)
	queue_redraw()


func _clear_hover() -> void:
	var dirty: bool = false
	if _hover_active:
		_hover_active = false
		_hover_cell = Vector2i(-1, -1)
		dirty = true
	if _cursor_cell.x >= 0 or _cursor_cell.y >= 0:
		_cursor_cell = Vector2i(-1, -1)
		dirty = true
	if dirty:
		queue_redraw()


func _pos_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / cell_size)), int(floor(pos.y / cell_size)))


func _get_tooltip(at_position: Vector2) -> String:
	if grid_logic == null:
		return ""
	var cell: Vector2i = _pos_to_cell(at_position)
	if cell.y >= grid_logic.unlocked_rows:
		return "Fila bloqueada: mejora Capacidad de Carga o equipa mochila/pantalón cargo"
	var inst: ItemInstanceLogic = grid_logic.get_item_at(cell)
	if inst == null:
		return ""
	return InventoryItemVisuals.build_item_tooltip(inst, templates)


func _gui_input(event: InputEvent) -> void:
	if grid_logic == null or locked_override:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var cell: Vector2i = _pos_to_cell(mm.position)
		if cell != _cursor_cell:
			_cursor_cell = cell
			queue_redraw()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var inst: ItemInstanceLogic = grid_logic.get_item_at(_pos_to_cell(mb.position))
			if inst != null:
				selected_instance_id = inst.instance_id
				item_selected.emit(inst.instance_id, source_kind)
				queue_redraw()
				if mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed:
					item_transfer_requested.emit(inst.instance_id, source_kind)
				elif mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click):
					item_quick_action.emit(inst.instance_id, source_kind)


func _get_drag_data(at_position: Vector2) -> Variant:
	if grid_logic == null or locked_override:
		return null
	var cell: Vector2i = _pos_to_cell(at_position)
	var inst: ItemInstanceLogic = grid_logic.get_item_at(cell)
	if inst == null:
		return null
	var item_sz: Vector2i = inst.get_grid_size(templates)
	var grab_offset: Vector2i = Vector2i(
		clampi(cell.x - inst.grid_pos.x, 0, maxi(0, item_sz.x - 1)),
		clampi(cell.y - inst.grid_pos.y, 0, maxi(0, item_sz.y - 1))
	)
	selected_instance_id = inst.instance_id
	item_selected.emit(inst.instance_id, source_kind)

	var preview := _make_drag_preview(inst, item_sz)
	set_drag_preview(preview)

	return {
		"source": source_kind,
		"char_id": char_id,
		"instance_id": inst.instance_id,
		"item_id": inst.item_id,
		"grid_size": item_sz,
		"grab_offset": grab_offset,
	}


func _make_drag_preview(inst: ItemInstanceLogic, item_sz: Vector2i) -> Control:
	return InventoryItemVisuals.create_drag_preview(
		inst,
		templates,
		Vector2(float(item_sz.x) * cell_size, float(item_sz.y) * cell_size)
	)


func _compute_target_cell(at_position: Vector2, data: Dictionary) -> Vector2i:
	var cursor_cell: Vector2i = _pos_to_cell(at_position)
	var grab_off: Vector2i = data.get("grab_offset", Vector2i.ZERO) as Vector2i
	return cursor_cell - grab_off


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if grid_logic == null or locked_override or not (data is Dictionary):
		_clear_hover()
		return false
	var d := data as Dictionary
	var src: StringName = StringName(str(d.get("source", "")))
	var item_sz: Vector2i = d.get("grid_size", Vector2i.ONE) as Vector2i
	var target_cell: Vector2i = _compute_target_cell(at_position, d)
	var valid: bool = false

	if source_kind == InventoryItemVisuals.SRC_WORLD_CRATE:
		valid = false
	elif src == source_kind:
		var inst_id: StringName = StringName(str(d.get("instance_id", "")))
		var inst: ItemInstanceLogic = grid_logic.items.get(inst_id, null) as ItemInstanceLogic
		if inst != null:
			var merge_target: ItemInstanceLogic = grid_logic.find_merge_target_at(inst, _pos_to_cell(at_position), templates)
			if merge_target != null:
				target_cell = merge_target.grid_pos
				item_sz = merge_target.get_grid_size(templates)
				valid = true
			else:
				valid = grid_logic.can_place_at(target_cell, item_sz, inst_id)
	elif src == InventoryItemVisuals.SRC_BACKPACK or src == InventoryItemVisuals.SRC_STASH or src == InventoryItemVisuals.SRC_WORLD_CRATE:
		var item_id: StringName = StringName(str(d.get("item_id", "")))
		var tmpl: Resource = templates.get(item_id, null) as Resource
		if source_kind == InventoryItemVisuals.SRC_STASH and (src == InventoryItemVisuals.SRC_WORLD_CRATE or not GameDataCatalog.can_store_item_in_stash(tmpl)):
			valid = false
		else:
			var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
			if max_stack > 1:
				var hover_inst: ItemInstanceLogic = grid_logic.get_item_at(_pos_to_cell(at_position))
				if hover_inst != null and hover_inst.item_id == item_id and hover_inst.stack_count < max_stack:
					valid = true
			if not valid:
				valid = grid_logic.can_place_at(target_cell, item_sz)
	elif (src == &"armor_slot" or src == &"ranged_slot" or src == &"mod_socket") and source_kind == InventoryItemVisuals.SRC_BACKPACK:
		valid = grid_logic.can_place_at(target_cell, item_sz)

	_hover_active = true
	_hover_cell = target_cell
	_hover_size = item_sz
	_hover_valid = valid
	queue_redraw()
	return valid


func _drop_data(at_position: Vector2, data: Variant) -> void:
	_clear_hover()
	if grid_logic == null or locked_override or source_kind == InventoryItemVisuals.SRC_WORLD_CRATE or not (data is Dictionary):
		return
	var d := data as Dictionary
	var src: StringName = StringName(str(d.get("source", "")))
	var target_cell: Vector2i = _compute_target_cell(at_position, d)

	if src == source_kind:
		var inst_id: StringName = StringName(str(d.get("instance_id", "")))
		var inst: ItemInstanceLogic = grid_logic.items.get(inst_id, null) as ItemInstanceLogic
		if inst != null and grid_logic.find_merge_target_at(inst, _pos_to_cell(at_position), templates) != null:
			target_cell = _pos_to_cell(at_position)
		item_move_requested.emit(source_kind, inst_id, target_cell)
	elif src == InventoryItemVisuals.SRC_BACKPACK or src == InventoryItemVisuals.SRC_STASH or src == InventoryItemVisuals.SRC_WORLD_CRATE:
		var inst_id: StringName = StringName(str(d.get("instance_id", "")))
		grid_transfer_requested.emit(src, source_kind, inst_id, target_cell)
	elif src == &"armor_slot":
		armor_unequip_to_cell_requested.emit(int(d.get("armor_slot", 0)), target_cell, source_kind)
	elif src == &"ranged_slot":
		ranged_unequip_to_cell_requested.emit(int(d.get("ranged_slot", 0)), target_cell, source_kind)
	elif src == &"mod_socket":
		mod_detach_to_cell_requested.emit(int(d.get("ranged_slot", 0)), int(d.get("mod_slot_type", 0)), target_cell, source_kind)


func _draw() -> void:
	var cols: int = grid_logic.columns if grid_logic != null else GridInventoryLogic.DEFAULT_COLUMNS
	var max_r: int = grid_logic.max_rows if grid_logic != null else GridInventoryLogic.DEFAULT_MAX_ROWS
	var unlocked_r: int = grid_logic.unlocked_rows if grid_logic != null else GridInventoryLogic.DEFAULT_BASE_ROWS
	var font: Font = ThemeDB.fallback_font
	var half_gap: float = CELL_GAP * 0.5

	var hovered_inst: ItemInstanceLogic = null
	if (
		not _hover_active
		and not locked_override
		and _cursor_cell.x >= 0
		and _cursor_cell.x < cols
		and _cursor_cell.y >= 0
		and _cursor_cell.y < unlocked_r
	):
		if grid_logic != null:
			hovered_inst = grid_logic.get_item_at(_cursor_cell)

	# 1. Celdas base espaciadas y transparentes (desbloqueadas vs bloqueadas por Capacidad de Carga)
	for y: int in max_r:
		var is_unlocked: bool = (y < unlocked_r) and not locked_override
		for x: int in cols:
			var cell_rect := Rect2(
				Vector2(float(x) * cell_size + half_gap, float(y) * cell_size + half_gap),
				Vector2(cell_size - CELL_GAP, cell_size - CELL_GAP)
			)
			if is_unlocked:
				var is_cell_hover: bool = (hovered_inst == null and not _hover_active and _cursor_cell.x == x and _cursor_cell.y == y)
				var cell_bg: Color = UiPalette.SLOT_GLASS_HOVER if is_cell_hover else UiPalette.SLOT_GLASS_BG
				var cell_brd: Color = Color(UiPalette.SLOT_GLASS_BORDER.r, UiPalette.SLOT_GLASS_BORDER.g, UiPalette.SLOT_GLASS_BORDER.b, 0.72) if is_cell_hover else UiPalette.SLOT_GLASS_BORDER
				UiChrome.draw_tactical_slot(self, cell_rect, cell_bg, cell_brd, 1.0, false)
			else:
				draw_rect(cell_rect, Color(0.032, 0.038, 0.046, 0.22), true)
				draw_rect(cell_rect, Color(0.20, 0.22, 0.26, 0.24), false, 1.0)
				var cc: Vector2 = cell_rect.get_center()
				var tick_c := Color(0.38, 0.42, 0.48, 0.16)
				draw_line(cc + Vector2(-3.0, -3.0), cc + Vector2(3.0, 3.0), tick_c, 1.0)
				draw_line(cc + Vector2(3.0, -3.0), cc + Vector2(-3.0, 3.0), tick_c, 1.0)

	if grid_logic == null:
		return

	# 2. Instancias de ítems en su rectángulo unificado con aire entre casillas
	for inst: ItemInstanceLogic in grid_logic.items.values():
		if inst.grid_pos.x < 0 or inst.grid_pos.y < 0:
			continue
		var sz: Vector2i = inst.get_grid_size(templates)
		var tmpl: Resource = inst.get_template(templates)
		var tile_rect := Rect2(
			Vector2(float(inst.grid_pos.x) * cell_size + half_gap, float(inst.grid_pos.y) * cell_size + half_gap),
			Vector2(float(sz.x) * cell_size - CELL_GAP, float(sz.y) * cell_size - CELL_GAP)
		)
		var is_sel: bool = (inst.instance_id == selected_instance_id)
		var is_item_hover: bool = (hovered_inst != null and hovered_inst.instance_id == inst.instance_id)
		var fill_col: Color = UiPalette.SLOT_SMOKY_SELECTED_BG if is_sel else (Color(0.125, 0.148, 0.174, 0.72) if is_item_hover else Color(0.095, 0.112, 0.132, 0.64))
		var border_col: Color = UiPalette.SLOT_SMOKY_BORDER_ACTIVE if is_sel else (Color(0.62, 0.68, 0.76, 0.88) if is_item_hover else Color(0.42, 0.47, 0.54, 0.80))

		UiChrome.draw_tactical_slot(self, tile_rect, fill_col, border_col, 1.5 if is_sel else (1.2 if is_item_hover else 1.0), is_sel)

		var pad: float = 4.0 if cell_size >= 40.0 else 3.0
		var icon_rect := Rect2(tile_rect.position + Vector2(pad, pad), tile_rect.size - Vector2(pad * 2.0, pad * 2.0))
		InventoryItemVisuals.draw_item_graphic(self, icon_rect, inst.item_id, tmpl)

		# Contador limpio en esquina superior izquierda (pila, medicina o cargador)
		if inst.stack_count > 1 or tmpl is MedicineData or tmpl is AmmoTypeData or tmpl is MaterialItemData:
			draw_string(font, tile_rect.position + Vector2(5.0, 12.0), "%d" % inst.stack_count, HORIZONTAL_ALIGNMENT_LEFT, tile_rect.size.x - 10.0, 10, UiPalette.TEXT_TITLE)
		elif tmpl is RangedWeaponData:
			draw_string(font, tile_rect.position + Vector2(5.0, 12.0), "%d" % inst.mag_ammo, HORIZONTAL_ALIGNMENT_LEFT, tile_rect.size.x - 10.0, 10, UiPalette.TEXT_SECONDARY)

		# Código corto discreto en munición, mods o desplegables
		if tmpl is AmmoTypeData or tmpl is WeaponModData or tmpl is DeployableItemData:
			var code: String = InventoryItemVisuals.get_short_code(inst.item_id, tmpl)
			draw_string(font, Vector2(tile_rect.position.x + 5.0, tile_rect.end.y - 4.0), code, HORIZONTAL_ALIGNMENT_LEFT, tile_rect.size.x - 10.0, 8, UiPalette.TEXT_MUTED)

		# Pips de mods instalados en esquina inferior derecha de armas
		if tmpl is RangedWeaponData and not inst.installed_mods.is_empty():
			var pip_i: int = 0
			for m_slot: Variant in inst.installed_mods.keys():
				var px: float = tile_rect.end.x - 7.0 - float(pip_i) * 7.0
				var py: float = tile_rect.end.y - 7.0
				draw_circle(Vector2(px, py), 2.2, Color(0.45, 0.88, 0.94, 0.95))
				pip_i += 1

	# 3. Preview verde/rojo al arrastrar encima
	if _hover_active and _hover_cell.x >= 0 and _hover_cell.y >= 0:
		var preview_rect := Rect2(
			Vector2(float(_hover_cell.x) * cell_size + half_gap, float(_hover_cell.y) * cell_size + half_gap),
			Vector2(float(_hover_size.x) * cell_size - CELL_GAP, float(_hover_size.y) * cell_size - CELL_GAP)
		)
		var h_fill := Color(0.18, 0.62, 0.30, 0.28) if _hover_valid else Color(0.78, 0.20, 0.20, 0.30)
		var h_brd := UiPalette.STATUS_OK if _hover_valid else UiPalette.STATUS_DANGER
		draw_rect(preview_rect, h_fill, true)
		draw_rect(preview_rect, h_brd, false, 1.5)
