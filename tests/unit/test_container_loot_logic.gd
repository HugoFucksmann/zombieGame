class_name TestContainerLootLogic
extends TestCaseBase

## `ContainerLootLogic`: grilla temporal de contenedores externos y transferencia a la mochila.


func run() -> void:
	_test_build_grid_resolves_generic_ammo_and_skips_invalid()
	_test_transfer_single_item_and_stack()
	_test_take_all_partial_when_backpack_is_full()
	_test_null_arguments_are_safe()


func _make_inv() -> CharacterInventoryLogic:
	var inv := CharacterInventoryLogic.new(&"looter", GameDataCatalog.load_all_item_templates(), IdGenerator.new())
	for iid: StringName in inv.backpack.items.keys().duplicate():
		inv.backpack.remove_item(iid, inv.templates)
	return inv


func _test_build_grid_resolves_generic_ammo_and_skips_invalid() -> void:
	var inv: CharacterInventoryLogic = _make_inv()
	var entries: Array[Dictionary] = [
		{"item_id": &"ammo", "amount": 12},
		{"item_id": &"mat_scrap", "amount": 7},
		{"item_id": &"unknown_item", "amount": 3},
		{"item_id": &"", "amount": 3},
		{"item_id": &"med_bandage", "amount": 0},
	]
	var built: Dictionary = ContainerLootLogic.build_grid(entries, inv, inv.templates)
	var grid: GridInventoryLogic = built["grid"] as GridInventoryLogic
	assert_true(bool(built["resolved_generic_ammo"]), "generic ammo entry is flagged as resolved")
	assert_eq(grid.get_total_count(&"mat_scrap"), 7, "valid stackable entry is placed")
	assert_eq(grid.get_total_count(&"ammo_pistol"), 12, "generic ammo resolves to the equipped weapon ammo (pistol)")
	assert_eq(grid.items.size(), 2, "unknown ids, empty ids and zero amounts are skipped")

	var equipped: StringName = inv.get_equipped_ranged_id()
	assert_eq(inv.get_ammo_item_id_for_weapon(equipped), &"ammo_pistol", "starter weapon uses ammo_pistol (basis of the generic ammo fallback)")

	var no_inv: Dictionary = ContainerLootLogic.build_grid(entries, null, GameDataCatalog.load_all_item_templates())
	assert_true((no_inv["grid"] as GridInventoryLogic).get_total_count(&"ammo_pistol") == 12, "build_grid works without an inventory")


func _test_transfer_single_item_and_stack() -> void:
	var inv: CharacterInventoryLogic = _make_inv()
	var id_gen := IdGenerator.new()
	var entries: Array[Dictionary] = [
		{"item_id": &"mat_scrap", "amount": 30},
		{"item_id": &"crowbar", "amount": 1},
	]
	var grid: GridInventoryLogic = ContainerLootLogic.build_grid(entries, inv, inv.templates)["grid"] as GridInventoryLogic
	var scrap_id: StringName = &""
	var tool_id: StringName = &""
	for iid: StringName in grid.items.keys():
		var inst := grid.items[iid] as ItemInstanceLogic
		if inst.item_id == &"mat_scrap":
			scrap_id = iid
		elif inst.item_id == &"crowbar":
			tool_id = iid

	var stack_res: Dictionary = ContainerLootLogic.transfer_item_to_backpack(grid, inv, scrap_id, Vector2i(-1, -1), id_gen)
	assert_true(bool(stack_res["ok"]), "stack transfers to the backpack")
	assert_eq(stack_res["item_id"], &"mat_scrap", "transfer reports the taken item id")
	assert_eq(inv.backpack.get_total_count(&"mat_scrap"), 30, "backpack receives the full stack")
	assert_false(grid.items.has(scrap_id), "fully moved stack leaves the container")

	var tool_res: Dictionary = ContainerLootLogic.transfer_item_to_backpack(grid, inv, tool_id, Vector2i(-1, -1), id_gen)
	assert_true(bool(tool_res["ok"]), "single item transfers to the backpack")
	assert_eq(grid.items.size(), 0, "container is empty after moving everything")

	var missing: Dictionary = ContainerLootLogic.transfer_item_to_backpack(grid, inv, &"ghost", Vector2i(-1, -1), id_gen)
	assert_false(bool(missing["ok"]), "unknown instance id fails")


func _test_take_all_partial_when_backpack_is_full() -> void:
	var inv: CharacterInventoryLogic = _make_inv()
	var id_gen := IdGenerator.new()
	# Bloquear toda la mochila con pilas llenas de chatarra 1x1.
	var stack_max: int = GameDataCatalog.get_item_max_stack(inv.templates[&"mat_scrap"] as Resource)
	var cells: int = inv.backpack.columns * inv.backpack.unlocked_rows
	for _i: int in cells:
		inv.backpack.add_item(ItemInstanceLogic.new(id_gen.next_id(&"blk"), &"mat_scrap", stack_max), inv.templates)
	assert_eq(inv.backpack.find_first_fit(Vector2i(1, 1)), Vector2i(-1, -1), "backpack is completely full")

	var entries: Array[Dictionary] = [{"item_id": &"mat_scrap", "amount": 2}, {"item_id": &"shotgun", "amount": 1}]
	var grid: GridInventoryLogic = ContainerLootLogic.build_grid(entries, inv, inv.templates)["grid"] as GridInventoryLogic
	var res: Dictionary = ContainerLootLogic.take_all_to_backpack(grid, inv, id_gen)
	assert_eq(int(res["moved_count"]), 0, "nothing moves into a full backpack")
	assert_true(bool(res["had_items"]), "result reports the container had items")
	assert_true(bool(res["has_remaining"]), "result reports leftovers")
	var remaining: Array[Dictionary] = ContainerLootLogic.export_remaining_entries(grid)
	var total: int = 0
	for entry: Dictionary in remaining:
		total += int(entry["amount"])
	assert_eq(total, 3, "export_remaining_entries preserves all 3 leftover units")

	# Liberar una celda 1x1: solo entra lo que cabe.
	var some_id: StringName = inv.backpack.items.keys()[0] as StringName
	inv.backpack.remove_item(some_id, inv.templates)
	var res2: Dictionary = ContainerLootLogic.take_all_to_backpack(grid, inv, id_gen)
	assert_eq(int(res2["moved_count"]), 1, "exactly one fitting item moves into the single free cell")
	assert_true(bool(res2["has_remaining"]), "the oversized item stays in the container")
	assert_true((res2["touched_ids"] as Array).size() == 1, "touched ids list the moved item type")


func _test_null_arguments_are_safe() -> void:
	var inv: CharacterInventoryLogic = _make_inv()
	var res: Dictionary = ContainerLootLogic.take_all_to_backpack(null, inv, IdGenerator.new())
	assert_eq(int(res["moved_count"]), 0, "null grid moves nothing")
	assert_false(bool(res["had_items"]), "null grid has no items")
	assert_true(ContainerLootLogic.export_remaining_entries(null).is_empty(), "null grid exports no entries")
	var t: Dictionary = ContainerLootLogic.transfer_item_to_backpack(null, inv, &"x", Vector2i(-1, -1), IdGenerator.new())
	assert_false(bool(t["ok"]), "null grid transfer fails")
