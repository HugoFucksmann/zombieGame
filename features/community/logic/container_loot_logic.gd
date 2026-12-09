class_name ContainerLootLogic
extends RefCounted

## Lógica pura de grilla temporal y transferencia de botín desde contenedores externos
## hacia la mochila de un personaje (`features/community/logic/`).
## Opera sobre `GridInventoryLogic`, `CharacterInventoryLogic` y listas planas de entradas
## (`[{"item_id": StringName, "amount": int}]`) sin acoplarse a nodos de `features/world/`.

const DEFAULT_COLUMNS: int = 6
const DEFAULT_ROWS: int = 6


static func build_grid(
	entries: Array[Dictionary],
	inv: CharacterInventoryLogic,
	templates: Dictionary,
	columns: int = DEFAULT_COLUMNS,
	rows: int = DEFAULT_ROWS
) -> Dictionary:
	var grid := GridInventoryLogic.new(columns, rows, rows)
	var resolved_ammo_id: StringName = &"ammo_pistol"
	if inv != null:
		var ranged_id: StringName = inv.get_equipped_ranged_id()
		if ranged_id != &"":
			var mapped_ammo: StringName = inv.get_ammo_item_id_for_weapon(ranged_id)
			if mapped_ammo != &"":
				resolved_ammo_id = mapped_ammo

	var crate_id_gen := IdGenerator.new()
	var had_generic_ammo: bool = false
	for entry: Dictionary in entries:
		var raw_id: StringName = entry.get("item_id", &"") as StringName
		var amt: int = int(entry.get("amount", 0))
		if raw_id == &"" or amt <= 0:
			continue
		var concrete_id: StringName = raw_id
		if raw_id == &"ammo":
			concrete_id = resolved_ammo_id
			had_generic_ammo = true
		if not templates.has(concrete_id):
			continue
		var tmpl: Resource = templates[concrete_id] as Resource
		var max_stack: int = GameDataCatalog.get_item_max_stack(tmpl)
		if max_stack > 1:
			grid.add_stackable(concrete_id, amt, templates, crate_id_gen)
		else:
			for _i: int in amt:
				var mag: int = (tmpl as RangedWeaponData).magazine_size if tmpl is RangedWeaponData else 0
				var inst := ItemInstanceLogic.new(crate_id_gen.next_id(&"crt"), concrete_id, 1, mag)
				grid.add_item(inst, templates)

	return {
		"grid": grid,
		"resolved_generic_ammo": had_generic_ammo,
	}


static func transfer_item_to_backpack(
	crate_grid: GridInventoryLogic,
	inv: CharacterInventoryLogic,
	instance_id: StringName,
	target_cell: Vector2i,
	id_gen: IdGenerator
) -> Dictionary:
	if crate_grid == null or inv == null or id_gen == null:
		return {"ok": false, "item_id": &""}
	var crate_inst: ItemInstanceLogic = crate_grid.items.get(instance_id, null) as ItemInstanceLogic
	if crate_inst == null:
		return {"ok": false, "item_id": &""}
	var templates: Dictionary = inv.templates
	var max_stack: int = crate_inst.get_max_stack(templates)
	var taken_id: StringName = crate_inst.item_id

	if max_stack > 1:
		var moved: int = 0
		if target_cell.x >= 0 and target_cell.y >= 0:
			var merge_target: ItemInstanceLogic = inv.backpack.get_item_at(target_cell)
			if merge_target != null:
				if merge_target.item_id == crate_inst.item_id and merge_target.stack_count < max_stack:
					moved = mini(max_stack - merge_target.stack_count, crate_inst.stack_count)
					merge_target.stack_count += moved
			else:
				var batch: int = mini(max_stack, crate_inst.stack_count)
				var new_stack := ItemInstanceLogic.new(id_gen.next_id(&"itm"), crate_inst.item_id, batch)
				if inv.backpack.add_item(new_stack, templates, target_cell):
					moved = batch
		else:
			moved = inv.backpack.add_stackable(crate_inst.item_id, crate_inst.stack_count, templates, id_gen)

		if moved <= 0:
			return {"ok": false, "item_id": &""}
		crate_inst.stack_count -= moved
		if crate_inst.stack_count <= 0:
			crate_grid.remove_item(instance_id, templates)
		return {"ok": true, "item_id": taken_id}

	var copy_inst := ItemInstanceLogic.new(id_gen.next_id(&"itm"), crate_inst.item_id, 1, crate_inst.mag_ammo)
	if not inv.backpack.add_item(copy_inst, templates, target_cell):
		return {"ok": false, "item_id": &""}
	crate_grid.remove_item(instance_id, templates)
	return {"ok": true, "item_id": taken_id}


static func take_all_to_backpack(
	crate_grid: GridInventoryLogic,
	inv: CharacterInventoryLogic,
	id_gen: IdGenerator
) -> Dictionary:
	var empty_touched: Array[StringName] = []
	if crate_grid == null or inv == null or id_gen == null:
		return {
			"moved_count": 0,
			"touched_ids": empty_touched,
			"had_items": false,
			"has_remaining": false,
		}
	var had_items_initially: bool = not crate_grid.items.is_empty()
	var moved_count: int = 0
	var touched_map: Dictionary = {}
	for inst_id: StringName in crate_grid.items.keys().duplicate():
		var res: Dictionary = transfer_item_to_backpack(crate_grid, inv, inst_id, Vector2i(-1, -1), id_gen)
		if bool(res.get("ok", false)):
			moved_count += 1
			var iid: StringName = res["item_id"] as StringName
			if iid != &"":
				touched_map[iid] = true

	var touched_ids: Array[StringName] = []
	for sup_id: StringName in touched_map.keys():
		touched_ids.append(sup_id)

	return {
		"moved_count": moved_count,
		"touched_ids": touched_ids,
		"had_items": had_items_initially,
		"has_remaining": not crate_grid.items.is_empty(),
	}


static func export_remaining_entries(crate_grid: GridInventoryLogic) -> Array[Dictionary]:
	var remaining: Array[Dictionary] = []
	if crate_grid == null:
		return remaining
	var totals_order: Array[StringName] = []
	var totals_by_id: Dictionary = {}
	for inst: ItemInstanceLogic in crate_grid.items.values():
		if inst == null or inst.item_id == &"" or inst.stack_count <= 0:
			continue
		if not totals_by_id.has(inst.item_id):
			totals_order.append(inst.item_id)
			totals_by_id[inst.item_id] = 0
		totals_by_id[inst.item_id] = int(totals_by_id[inst.item_id]) + inst.stack_count
	for iid: StringName in totals_order:
		remaining.append({"item_id": iid, "amount": int(totals_by_id[iid])})
	return remaining
