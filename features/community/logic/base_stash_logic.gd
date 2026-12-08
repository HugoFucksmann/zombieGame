class_name BaseStashLogic
extends RefCounted

## Baúl compartido de la comunidad en la base (grilla fija amplia).
## Permite depositar y retirar instancias entre mochilas sin perder mods ni munición en cargador.

const STASH_COLUMNS: int = 10
const STASH_ROWS: int = 8

var grid: GridInventoryLogic


func _init(p_columns: int = STASH_COLUMNS, p_rows: int = STASH_ROWS) -> void:
	grid = GridInventoryLogic.new(p_columns, p_rows, p_rows)


func is_empty() -> bool:
	return grid == null or grid.items.is_empty()


func add_item(inst: ItemInstanceLogic, templates: Dictionary, preferred_pos: Vector2i = Vector2i(-1, -1)) -> bool:
	if inst != null and not GameDataCatalog.can_store_item_in_stash(inst.get_template(templates)):
		return false
	return grid.add_item(inst, templates, preferred_pos)


func deposit_from_character(
	char_inv: CharacterInventoryLogic,
	instance_id: StringName,
	preferred_pos: Vector2i = Vector2i(-1, -1)
) -> bool:
	if char_inv == null:
		return false
	var inst: ItemInstanceLogic = char_inv.backpack.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	if not GameDataCatalog.can_store_item_in_stash(inst.get_template(char_inv.templates)):
		return false
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = char_inv.backpack.remove_item(instance_id, char_inv.templates)
	if removed == null:
		return false
	if grid.add_item(removed, char_inv.templates, preferred_pos):
		return true
	# Revertir si no entra en el baúl
	char_inv.backpack.add_item(removed, char_inv.templates, prev_pos)
	return false


func withdraw_to_character(
	char_inv: CharacterInventoryLogic,
	instance_id: StringName,
	preferred_pos: Vector2i = Vector2i(-1, -1)
) -> bool:
	if char_inv == null:
		return false
	var inst: ItemInstanceLogic = grid.items.get(instance_id, null) as ItemInstanceLogic
	if inst == null:
		return false
	var prev_pos: Vector2i = inst.grid_pos
	var removed: ItemInstanceLogic = grid.remove_item(instance_id, char_inv.templates)
	if removed == null:
		return false
	if char_inv.backpack.add_item(removed, char_inv.templates, preferred_pos):
		return true
	# Revertir si la mochila no tiene espacio
	grid.add_item(removed, char_inv.templates, prev_pos)
	return false


func to_dict() -> Dictionary:
	return grid.to_dict()


func from_dict(data: Dictionary, templates: Dictionary) -> void:
	var normalized: Dictionary = {
		"columns": int(data.get("columns", STASH_COLUMNS)),
		"max_rows": int(data.get("max_rows", STASH_ROWS)),
		"unlocked_rows": int(data.get("unlocked_rows", STASH_ROWS)),
		"items": data.get("items", []),
	}
	grid.from_dict(normalized, templates)
