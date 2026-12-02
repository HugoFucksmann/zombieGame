class_name InventoryGridView
extends Control

## Grilla interactiva estilo Diablo 2 sin rotación de ítems.
## Soporta arrastre libre entre celdas, apilado automático, filas bloqueadas por Capacidad de Carga,
## y transferencia bidireccional con slots del personaje, mods y baúl de base.

signal item_selected(instance_id: StringName, source_kind: StringName)
signal item_quick_action(instance_id: StringName, source_kind: StringName)
signal item_move_requested(source_kind: StringName, instance_id: StringName, target_cell: Vector2i)
signal armor_unequip_to_cell_requested(slot_key: int, target_cell: Vector2i, dest_kind: StringName)
signal ranged_unequip_to_cell_requested(slot_idx: int, target_cell: Vector2i, dest_kind: StringName)
signal mod_detach_to_cell_requested(slot_idx: int, mod_slot_type: int, target_cell: Vector2i, dest_kind: StringName)
signal grid_transfer_requested(from_kind: StringName, to_kind: StringName, instance_id: StringName, target_cell: Vector2i)

var source_kind: StringName = &"backpack"
var cell_size: float = 36.0
var grid_logic: GridInventoryLogic
var templates: Dictionary = {}
var char_id: StringName = &""
var class_data: CharacterClassData
var selected_instance_id: StringName = &""
var locked_override: bool = false

var _hover_active: bool = false
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _hover_size: Vector2i = Vector2i.ONE
var _hover_valid: bool = false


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
	p_class_data: CharacterClassData,
	p_cell_size: float = 36.0,
	p_locked_override: bool = false,
	p_selected_id: StringName = &""
) -> void:
	source_kind = p_source_kind
	grid_logic = p_grid
	templates = p_templates
	char_id = p_char_id
	class_data = p_class_data
	cell_size = p_cell_size
	locked_override = p_locked_override
	selected_instance_id = p_selected_id
	if grid_logic != null:
		custom_minimum_size = Vector2(float(grid_logic.columns) * cell_size, float(grid_logic.max_rows) * cell_size)
	else:
		custom_minimum_size = Vector2(8.0 * cell_size, 8.0 * cell_size)
	queue_redraw()


func _clear_hover() -> void:
	if _hover_active:
		_hover_active = false
		_hover_cell = Vector2i(-1, -1)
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
	return InventoryItemVisuals.build_item_tooltip(inst, templates, class_data)


func _gui_input(event: InputEvent) -> void:
	if grid_logic == null or locked_override:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var inst: ItemInstanceLogic = grid_logic.get_item_at(_pos_to_cell(mb.position))
			if inst != null:
				selected_instance_id = inst.instance_id
				item_selected.emit(inst.instance_id, source_kind)
				queue_redraw()
				if mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click):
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
	var ctrl := _DragPreviewControl.new()
	ctrl.inst = inst
	ctrl.templates = templates
	ctrl.custom_minimum_size = Vector2(float(item_sz.x) * cell_size, float(item_sz.y) * cell_size)
	ctrl.size = ctrl.custom_minimum_size
	return ctrl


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

	if src == source_kind:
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
	elif src == &"backpack" or src == &"stash":
		var item_id: StringName = StringName(str(d.get("item_id", "")))
		var tmpl: Resource = templates.get(item_id, null) as Resource
		var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
		if max_stack > 1:
			var hover_inst: ItemInstanceLogic = grid_logic.get_item_at(_pos_to_cell(at_position))
			if hover_inst != null and hover_inst.item_id == item_id and hover_inst.stack_count < max_stack:
				valid = true
		if not valid:
			valid = grid_logic.can_place_at(target_cell, item_sz)
	elif (src == &"armor_slot" or src == &"ranged_slot" or src == &"mod_socket") and source_kind == &"backpack":
		valid = grid_logic.can_place_at(target_cell, item_sz)

	_hover_active = true
	_hover_cell = target_cell
	_hover_size = item_sz
	_hover_valid = valid
	queue_redraw()
	return valid


func _drop_data(at_position: Vector2, data: Variant) -> void:
	_clear_hover()
	if grid_logic == null or locked_override or not (data is Dictionary):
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
	elif src == &"backpack" or src == &"stash":
		var inst_id: StringName = StringName(str(d.get("instance_id", "")))
		grid_transfer_requested.emit(src, source_kind, inst_id, target_cell)
	elif src == &"armor_slot":
		armor_unequip_to_cell_requested.emit(int(d.get("armor_slot", 0)), target_cell, source_kind)
	elif src == &"ranged_slot":
		ranged_unequip_to_cell_requested.emit(int(d.get("ranged_slot", 0)), target_cell, source_kind)
	elif src == &"mod_socket":
		mod_detach_to_cell_requested.emit(int(d.get("ranged_slot", 0)), int(d.get("mod_slot_type", 0)), target_cell, source_kind)


func _draw() -> void:
	var cols: int = grid_logic.columns if grid_logic != null else 8
	var max_r: int = grid_logic.max_rows if grid_logic != null else 8
	var unlocked_r: int = grid_logic.unlocked_rows if grid_logic != null else 4
	var font: Font = ThemeDB.fallback_font

	# 1. Celdas base (desbloqueadas vs bloqueadas por Capacidad de Carga)
	for y: int in max_r:
		var is_unlocked: bool = (y < unlocked_r) and not locked_override
		for x: int in cols:
			var cell_rect := Rect2(Vector2(float(x) * cell_size, float(y) * cell_size), Vector2(cell_size, cell_size))
			var bg_col := Color(0.065, 0.075, 0.088, 0.96) if is_unlocked else Color(0.030, 0.032, 0.038, 0.92)
			var brd_col := Color(0.20, 0.23, 0.27, 0.90) if is_unlocked else Color(0.11, 0.11, 0.13, 0.60)
			draw_rect(cell_rect, bg_col, true)
			draw_rect(cell_rect, brd_col, false, 1.0)
			if not is_unlocked:
				draw_line(cell_rect.position + Vector2(3, 3), cell_rect.end - Vector2(3, 3), Color(0.18, 0.14, 0.14, 0.45), 1.0)

	if grid_logic == null:
		return

	# 2. Instancias de ítems en su rectángulo fijo sin rotación
	for inst: ItemInstanceLogic in grid_logic.items.values():
		if inst.grid_pos.x < 0 or inst.grid_pos.y < 0:
			continue
		var sz: Vector2i = inst.get_grid_size(templates)
		var tmpl: Resource = inst.get_template(templates)
		var accent: Color = InventoryItemVisuals.get_category_color(tmpl)
		var tile_rect := Rect2(
			Vector2(float(inst.grid_pos.x) * cell_size + 2.0, float(inst.grid_pos.y) * cell_size + 2.0),
			Vector2(float(sz.x) * cell_size - 4.0, float(sz.y) * cell_size - 4.0)
		)
		var is_sel: bool = (inst.instance_id == selected_instance_id)
		var fill_col := Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.24, 0.94)
		if is_sel:
			fill_col = Color(accent.r * 0.36, accent.g * 0.34, accent.b * 0.26, 0.98)
		var border_col := Color(0.98, 0.84, 0.42, 1.0) if is_sel else Color(accent.r, accent.g, accent.b, 0.88)

		draw_rect(tile_rect, fill_col, true)
		draw_rect(tile_rect, border_col, false, 2.0 if is_sel else 1.2)

		InventoryItemVisuals.draw_item_graphic(self, tile_rect, inst.item_id, tmpl)

		# Etiqueta corta en esquina superior izquierda
		var code: String = InventoryItemVisuals.get_short_code(inst.item_id, tmpl)
		draw_string(font, tile_rect.position + Vector2(4.0, 11.0), code, HORIZONTAL_ALIGNMENT_LEFT, tile_rect.size.x - 6.0, 9, Color(0.92, 0.92, 0.88, 0.92))

		# Pila / cargador en esquina inferior derecha
		if inst.stack_count > 1:
			draw_string(font, Vector2(tile_rect.position.x + 2.0, tile_rect.end.y - 3.0), "x%d" % inst.stack_count, HORIZONTAL_ALIGNMENT_RIGHT, tile_rect.size.x - 5.0, 10, Color(0.98, 0.90, 0.56, 1.0))
		elif tmpl is RangedWeaponData:
			draw_string(font, Vector2(tile_rect.position.x + 2.0, tile_rect.end.y - 3.0), "%d" % inst.mag_ammo, HORIZONTAL_ALIGNMENT_RIGHT, tile_rect.size.x - 5.0, 10, Color(0.86, 0.92, 0.86, 0.95))
			# Pips de mods instalados
			var pip_i: int = 0
			for m_slot: Variant in inst.installed_mods.keys():
				var px: float = tile_rect.position.x + 5.0 + float(pip_i) * 7.0
				var py: float = tile_rect.end.y - 6.0
				draw_circle(Vector2(px, py), 2.5, Color(0.38, 0.88, 0.92, 1.0))
				pip_i += 1

	# 3. Preview verde/rojo al arrastrar encima
	if _hover_active and _hover_cell.x >= 0 and _hover_cell.y >= 0:
		var preview_rect := Rect2(
			Vector2(float(_hover_cell.x) * cell_size + 1.0, float(_hover_cell.y) * cell_size + 1.0),
			Vector2(float(_hover_size.x) * cell_size - 2.0, float(_hover_size.y) * cell_size - 2.0)
		)
		var h_fill := Color(0.22, 0.72, 0.34, 0.30) if _hover_valid else Color(0.82, 0.22, 0.22, 0.32)
		var h_brd := Color(0.36, 0.92, 0.48, 0.95) if _hover_valid else Color(0.96, 0.32, 0.30, 0.95)
		draw_rect(preview_rect, h_fill, true)
		draw_rect(preview_rect, h_brd, false, 2.0)


class _DragPreviewControl extends Control:
	var inst: ItemInstanceLogic
	var templates: Dictionary = {}

	func _draw() -> void:
		if inst == null:
			return
		var tmpl: Resource = inst.get_template(templates)
		var accent: Color = InventoryItemVisuals.get_category_color(tmpl)
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.86), true)
		draw_rect(r, Color(0.98, 0.86, 0.48, 0.95), false, 1.6)
		InventoryItemVisuals.draw_item_graphic(self, r, inst.item_id, tmpl)
