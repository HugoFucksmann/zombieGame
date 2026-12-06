class_name GridInventoryLogic
extends RefCounted

## Inventario en grilla estilo Diablo 2 sin rotación de ítems.
## Soporta filas dinámicas desbloqueadas por Capacidad de Carga y equipo (ej. 8x4 hasta 8x13).

const DEFAULT_COLUMNS: int = 8
const DEFAULT_BASE_ROWS: int = 4
const DEFAULT_MAX_ROWS: int = 13

var columns: int = DEFAULT_COLUMNS
var max_rows: int = DEFAULT_MAX_ROWS
var unlocked_rows: int = DEFAULT_BASE_ROWS

var items: Dictionary = {} # instance_id (StringName) -> ItemInstanceLogic
var _cells: Array[StringName] = [] # tamaño columns * max_rows


func _init(p_columns: int = DEFAULT_COLUMNS, p_unlocked_rows: int = DEFAULT_BASE_ROWS, p_max_rows: int = DEFAULT_MAX_ROWS) -> void:
	columns = maxi(1, p_columns)
	max_rows = maxi(1, p_max_rows)
	unlocked_rows = clampi(p_unlocked_rows, 1, max_rows)
	_cells.resize(columns * max_rows)
	_cells.fill(&"")


func set_unlocked_rows(new_rows: int) -> void:
	unlocked_rows = clampi(new_rows, 1, max_rows)


func can_place_at(pos: Vector2i, item_size: Vector2i, ignore_instance_id: StringName = &"") -> bool:
	if item_size.x <= 0 or item_size.y <= 0:
		return false
	if pos.x < 0 or pos.y < 0:
		return false
	if pos.x + item_size.x > columns or pos.y + item_size.y > unlocked_rows:
		return false

	for y: int in range(pos.y, pos.y + item_size.y):
		for x: int in range(pos.x, pos.x + item_size.x):
			var occ: StringName = _cells[y * columns + x]
			if occ != &"" and occ != ignore_instance_id:
				return false
	return true


func find_first_fit(item_size: Vector2i) -> Vector2i:
	if item_size.x <= 0 or item_size.y <= 0:
		return Vector2i(-1, -1)
	for y: int in range(0, unlocked_rows - item_size.y + 1):
		for x: int in range(0, columns - item_size.x + 1):
			var pos := Vector2i(x, y)
			if can_place_at(pos, item_size):
				return pos
	return Vector2i(-1, -1)


func add_item(inst: ItemInstanceLogic, templates: Dictionary, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	if inst == null or inst.item_id == &"" or items.has(inst.instance_id):
		return false

	var item_size: Vector2i = inst.get_grid_size(templates)
	var max_stack: int = inst.get_max_stack(templates)

	# Si es apilable y no pidió celda exacta, intentar fusionar primero con pilas existentes (atómico si luego no entra el resto)
	var merge_ops: Array[Dictionary] = []
	var orig_stack: int = inst.stack_count
	if max_stack > 1 and preferred_pos.x < 0:
		var remaining: int = inst.stack_count
		for existing: ItemInstanceLogic in items.values():
			if existing.item_id == inst.item_id and existing.stack_count < max_stack:
				var space: int = max_stack - existing.stack_count
				var add_now: int = mini(space, remaining)
				existing.stack_count += add_now
				merge_ops.append({"inst": existing, "added": add_now})
				remaining -= add_now
				if remaining <= 0:
					return true
		inst.stack_count = remaining

	var target_pos: Vector2i = preferred_pos
	if target_pos.x >= 0 and target_pos.y >= 0:
		if not can_place_at(target_pos, item_size):
			return false
	else:
		target_pos = find_first_fit(item_size)
		if target_pos.x < 0:
			for op: Dictionary in merge_ops:
				var ex := op["inst"] as ItemInstanceLogic
				ex.stack_count -= int(op["added"])
			inst.stack_count = orig_stack
			return false

	inst.grid_pos = target_pos
	items[inst.instance_id] = inst
	_occupy_cells(target_pos, item_size, inst.instance_id)
	return true


func add_stackable(item_id: StringName, amount: int, templates: Dictionary, id_gen: IdGenerator) -> int:
	## Agrega cantidad de un ítem apilable (medicina o munición) creando pilas necesarias. Devuelve cuánto entró.
	if amount <= 0 or not templates.has(item_id):
		return 0
	var tmpl: Resource = templates[item_id] as Resource
	var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
	var item_size: Vector2i = GameDataCatalog.get_item_grid_size(tmpl)
	var remaining: int = amount

	if max_stack > 1:
		for existing: ItemInstanceLogic in items.values():
			if existing.item_id == item_id and existing.stack_count < max_stack:
				var space: int = max_stack - existing.stack_count
				var add_now: int = mini(space, remaining)
				existing.stack_count += add_now
				remaining -= add_now
				if remaining <= 0:
					return amount

	while remaining > 0:
		var batch: int = mini(max_stack, remaining)
		var fit_pos: Vector2i = find_first_fit(item_size)
		if fit_pos.x < 0:
			break
		var new_inst := ItemInstanceLogic.new(id_gen.next_id(&"itm"), item_id, batch)
		if not add_item(new_inst, templates, fit_pos):
			break
		remaining -= batch

	return amount - remaining


func remove_item(instance_id: StringName, templates: Dictionary = {}) -> ItemInstanceLogic:
	if not items.has(instance_id):
		return null
	var inst: ItemInstanceLogic = items[instance_id] as ItemInstanceLogic
	items.erase(instance_id)
	if templates.is_empty():
		_clear_cells_for_id(instance_id)
	else:
		_clear_cells_rect(inst.grid_pos, inst.get_grid_size(templates), instance_id)
	inst.grid_pos = Vector2i(-1, -1)
	return inst


func move_item(instance_id: StringName, new_pos: Vector2i, templates: Dictionary) -> bool:
	if not items.has(instance_id):
		return false
	var inst: ItemInstanceLogic = items[instance_id] as ItemInstanceLogic
	var item_size: Vector2i = inst.get_grid_size(templates)
	if not can_place_at(new_pos, item_size, instance_id):
		return false
	_clear_cells_rect(inst.grid_pos, item_size, instance_id)
	inst.grid_pos = new_pos
	_occupy_cells(new_pos, item_size, instance_id)
	return true


func place_displaced_or_restore(
	removed: ItemInstanceLogic,
	displaced: ItemInstanceLogic,
	prev_pos: Vector2i,
	templates: Dictionary
) -> bool:
	if displaced == null:
		return true
	if add_item(displaced, templates, prev_pos) or add_item(displaced, templates):
		return true
	if removed != null:
		add_item(removed, templates, prev_pos)
	return false


func find_merge_target_at(source_inst: ItemInstanceLogic, target_cell: Vector2i, templates: Dictionary) -> ItemInstanceLogic:
	if source_inst == null:
		return null
	var max_stack: int = source_inst.get_max_stack(templates)
	if max_stack <= 1:
		return null
	var target: ItemInstanceLogic = get_item_at(target_cell)
	if target == null or target.instance_id == source_inst.instance_id:
		return null
	if target.item_id != source_inst.item_id or target.stack_count >= max_stack:
		return null
	return target


func merge_or_move_item(instance_id: StringName, target_cell: Vector2i, templates: Dictionary) -> bool:
	var source_inst: ItemInstanceLogic = items.get(instance_id, null) as ItemInstanceLogic
	if source_inst == null:
		return false
	var merge_target: ItemInstanceLogic = find_merge_target_at(source_inst, target_cell, templates)
	if merge_target != null:
		var max_stack: int = merge_target.get_max_stack(templates)
		var space: int = maxi(0, max_stack - merge_target.stack_count)
		var moved: int = mini(space, source_inst.stack_count)
		if moved > 0:
			merge_target.stack_count += moved
			source_inst.stack_count -= moved
			if source_inst.stack_count <= 0:
				remove_item(source_inst.instance_id, templates)
			return true
	return move_item(instance_id, target_cell, templates)


func get_highest_occupied_row(templates: Dictionary) -> int:
	var max_row: int = -1
	for inst: ItemInstanceLogic in items.values():
		if inst.grid_pos.y < 0:
			continue
		var sz: Vector2i = inst.get_grid_size(templates)
		max_row = maxi(max_row, inst.grid_pos.y + sz.y - 1)
	return max_row


func get_item_at(cell: Vector2i) -> ItemInstanceLogic:
	if cell.x < 0 or cell.y < 0 or cell.x >= columns or cell.y >= max_rows:
		return null
	var id: StringName = _cells[cell.y * columns + cell.x]
	if id == &"":
		return null
	return items.get(id, null) as ItemInstanceLogic


func get_total_count(item_id: StringName) -> int:
	var total: int = 0
	for inst: ItemInstanceLogic in items.values():
		if inst.item_id == item_id:
			total += inst.stack_count
	return total


func consume_item_quantity(item_id: StringName, amount: int, templates: Dictionary = {}) -> int:
	if amount <= 0:
		return 0
	var matching: Array[ItemInstanceLogic] = []
	for inst: ItemInstanceLogic in items.values():
		if inst.item_id == item_id:
			matching.append(inst)
	matching.sort_custom(func(a: ItemInstanceLogic, b: ItemInstanceLogic) -> bool:
		return a.stack_count < b.stack_count
	)
	var remaining: int = amount
	for inst: ItemInstanceLogic in matching:
		if remaining <= 0:
			break
		var take: int = mini(inst.stack_count, remaining)
		inst.stack_count -= take
		remaining -= take
		if inst.stack_count <= 0:
			remove_item(inst.instance_id, templates)
	return amount - remaining


func find_first_instance_by_id(item_id: StringName) -> ItemInstanceLogic:
	for inst: ItemInstanceLogic in items.values():
		if inst.item_id == item_id:
			return inst
	return null


func _occupy_cells(pos: Vector2i, item_size: Vector2i, id: StringName) -> void:
	for y: int in range(pos.y, pos.y + item_size.y):
		for x: int in range(pos.x, pos.x + item_size.x):
			if x >= 0 and x < columns and y >= 0 and y < max_rows:
				_cells[y * columns + x] = id


func _clear_cells_rect(pos: Vector2i, item_size: Vector2i, id: StringName) -> void:
	for y: int in range(pos.y, pos.y + item_size.y):
		for x: int in range(pos.x, pos.x + item_size.x):
			if x >= 0 and x < columns and y >= 0 and y < max_rows:
				var idx: int = y * columns + x
				if _cells[idx] == id:
					_cells[idx] = &""


func _clear_cells_for_id(id: StringName) -> void:
	for i: int in _cells.size():
		if _cells[i] == id:
			_cells[i] = &""


func to_dict() -> Dictionary:
	var serialized_items: Array[Dictionary] = []
	for inst: ItemInstanceLogic in items.values():
		serialized_items.append(inst.to_dict())
	return {
		"columns": columns,
		"max_rows": max_rows,
		"unlocked_rows": unlocked_rows,
		"items": serialized_items,
	}


func from_dict(data: Dictionary, templates: Dictionary) -> void:
	columns = maxi(1, int(data.get("columns", DEFAULT_COLUMNS)))
	max_rows = maxi(1, int(data.get("max_rows", DEFAULT_MAX_ROWS)))
	unlocked_rows = clampi(int(data.get("unlocked_rows", DEFAULT_BASE_ROWS)), 1, max_rows)
	items.clear()
	_cells.resize(columns * max_rows)
	_cells.fill(&"")
	var raw_items_var: Variant = data.get("items", [])
	if not (raw_items_var is Array):
		return
	var raw_items: Array = raw_items_var as Array
	for raw: Variant in raw_items:
		if raw is Dictionary:
			var inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(raw as Dictionary)
			if inst == null or items.has(inst.instance_id):
				continue
			if not templates.is_empty() and not templates.has(inst.item_id):
				continue
			var sz: Vector2i = inst.get_grid_size(templates)
			if inst.grid_pos.x >= 0 and inst.grid_pos.y >= 0:
				var needed_rows: int = inst.grid_pos.y + sz.y
				if needed_rows > unlocked_rows and needed_rows <= max_rows:
					unlocked_rows = needed_rows
				if can_place_at(inst.grid_pos, sz):
					items[inst.instance_id] = inst
					_occupy_cells(inst.grid_pos, sz, inst.instance_id)
					continue
			add_item(inst, templates)
