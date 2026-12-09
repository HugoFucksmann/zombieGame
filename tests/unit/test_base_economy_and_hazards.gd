class_name TestBaseEconomyAndHazards
extends TestCaseBase

## Costos de reparación/demolición/escombros (`BaseGridEconomy`), estado de fosos y andamios
## (`BaseGridHazardState`) y roundtrip de serialización (`BaseGridSerializer`), vía `BaseGridLogic`.


func run() -> void:
	_test_repair_costs_scale_with_damage()
	_test_indestructible_and_unknown_have_no_costs()
	_test_demolish_refunds_follow_config_and_hp()
	_test_debris_refunds_follow_config()
	_test_pit_falls_exhaustion_and_repair()
	_test_scaffold_capacity_and_occupants()
	_test_serialization_preserves_hazard_state()


func _grid_with_refunds(demolish: float, debris: float) -> BaseGridLogic:
	var cfg := BaseConfigData.new()
	cfg.demolish_refund_ratio = demolish
	cfg.debris_refund_ratio = debris
	return BaseGridLogic.new(cfg)


func _place(grid: BaseGridLogic, piece_id: StringName, cell: Vector2i) -> StringName:
	var rec: Dictionary = grid.place_structure(piece_id, cell, 0, 0)
	return rec.get("id", &"") as StringName


func _test_repair_costs_scale_with_damage() -> void:
	var grid := BaseGridLogic.new()
	var wall: StringName = _place(grid, &"base_wall", Vector2i(1, -2))
	assert_true(wall != &"", "wall placed for repair-cost test")
	assert_eq(grid.compute_repair_costs(wall), {"scrap": 0, "alloy": 0}, "undamaged structure costs nothing to repair")

	grid.apply_damage(wall, 130.0) # 50% de 260
	var half: Dictionary = grid.compute_repair_costs(wall)
	assert_eq(int(half["scrap"]), 2, "50% damaged wall: ceil(6 * 0.35 * 0.5) = 2 scrap")
	assert_eq(int(half["alloy"]), 0, "wall has no alloy component")

	grid.apply_damage(wall, 100.0)
	var heavy: Dictionary = grid.compute_repair_costs(wall)
	assert_true(int(heavy["scrap"]) >= int(half["scrap"]), "more damage never costs less to repair")

	var high: StringName = _place(grid, &"base_high_wall", Vector2i(3, -2))
	grid.apply_damage(high, 260.0) # 50% de 520
	var high_cost: Dictionary = grid.compute_repair_costs(high)
	assert_eq(int(high_cost["scrap"]), 3, "high wall 50%: ceil(14 * 0.35 * 0.5) = 3 scrap")
	assert_eq(int(high_cost["alloy"]), 1, "high wall alloy cost is at least 1 when damaged")

	var res: Dictionary = grid.repair_structure(wall)
	assert_true(bool(res["repaired"]), "repair_structure restores a damaged wall")
	assert_near(float(grid.get_structure(wall)["hp"]), 260.0, 0.001, "repair restores max HP")
	assert_false(bool(grid.repair_structure(wall)["repaired"]), "repairing a healthy structure is a no-op")


func _test_indestructible_and_unknown_have_no_costs() -> void:
	var grid := BaseGridLogic.new()
	var chest: StringName = _place(grid, &"base_stash_chest", Vector2i(0, 0))
	assert_true(chest != &"", "stash chest placed")
	assert_eq(grid.compute_repair_costs(chest), {"scrap": 0, "alloy": 0}, "indestructible chest has no repair cost")
	var dmg: Dictionary = grid.apply_damage(chest, 500.0)
	assert_false(bool(dmg["valid"]), "indestructible chest rejects damage")
	assert_near(float(grid.get_structure(chest)["hp"]), 9999.0, 0.001, "chest HP untouched by damage")
	assert_eq(grid.compute_repair_costs(&"nope"), {"scrap": 0, "alloy": 0}, "unknown structure id has no repair cost")
	assert_eq(grid.compute_demolish_refunds(&"nope"), {"scrap": 0, "alloy": 0}, "unknown structure id has no refund")
	assert_false(bool(grid.remove_structure(&"nope")["valid"]), "removing an unknown structure is invalid")


func _test_demolish_refunds_follow_config_and_hp() -> void:
	var default_grid := BaseGridLogic.new()
	var w0: StringName = _place(default_grid, &"base_wall", Vector2i(1, -2))
	assert_eq(default_grid.compute_demolish_refunds(w0), {"scrap": 0, "alloy": 0}, "default config refunds nothing on demolish")

	var grid: BaseGridLogic = _grid_with_refunds(0.5, 0.0)
	var wall: StringName = _place(grid, &"base_wall", Vector2i(1, -2))
	assert_eq(int(grid.compute_demolish_refunds(wall)["scrap"]), 3, "full-HP wall refunds floor(6 * 0.5) = 3 scrap")
	grid.apply_damage(wall, 130.0)
	assert_eq(int(grid.compute_demolish_refunds(wall)["scrap"]), 1, "half-HP wall refunds floor(6 * 0.5 * 0.5) = 1 scrap")
	var removed: Dictionary = grid.remove_structure(wall)
	assert_true(bool(removed["valid"]), "remove_structure succeeds")
	assert_eq(int(removed["refund"]), 1, "remove_structure reports the scrap refund")
	assert_false(grid.structures.has(wall), "removed structure leaves the grid")
	assert_true(bool(grid.can_place(&"base_wall", Vector2i(1, -2), 0)["ok"]), "slot is free again after demolish")


func _test_debris_refunds_follow_config() -> void:
	var grid: BaseGridLogic = _grid_with_refunds(0.0, 1.0)
	var wall: StringName = _place(grid, &"base_wall", Vector2i(1, -2))
	var res: Dictionary = grid.apply_damage(wall, 9999.0)
	assert_true(bool(res["destroyed"]), "overkill damage destroys the wall")
	var debris: Dictionary = res["debris_record"] as Dictionary
	assert_false(debris.is_empty(), "destroyed wall leaves debris")
	var debris_id: StringName = debris.get("id", &"") as StringName
	var refunds: Dictionary = grid.compute_debris_refunds(debris_id)
	assert_true(int(refunds["scrap"]) > 0, "debris refunds scrap when debris_refund_ratio > 0")
	var salvage: Dictionary = grid.salvage_debris(debris_id)
	assert_true(bool(salvage.get("valid", false)) or not salvage.is_empty(), "salvage_debris returns a result")
	assert_eq(grid.compute_debris_refunds(debris_id), {"scrap": 0, "alloy": 0}, "salvaged debris no longer refunds")

	var no_refund: BaseGridLogic = _grid_with_refunds(0.0, 0.0)
	var w2: StringName = _place(no_refund, &"base_wall", Vector2i(1, -2))
	var d2: Dictionary = no_refund.apply_damage(w2, 9999.0)["debris_record"] as Dictionary
	assert_eq(no_refund.compute_debris_refunds(d2.get("id", &"") as StringName), {"scrap": 0, "alloy": 0}, "default config gives no debris refund")


func _test_pit_falls_exhaustion_and_repair() -> void:
	var grid := BaseGridLogic.new()
	var pit: StringName = _place(grid, &"base_pit", Vector2i(4, 4))
	assert_true(pit != &"", "pit placed")
	assert_eq(grid.compute_repair_costs(pit), {"scrap": 0, "alloy": 0}, "fresh pit costs nothing")

	for i: int in 4:
		var fall: Dictionary = grid.record_pit_fall(pit)
		assert_true(bool(fall["valid"]), "fall %d is recorded" % (i + 1))
		assert_false(bool(fall["exhausted"]), "pit not exhausted after %d falls" % (i + 1))
	var mid_cost: Dictionary = grid.compute_repair_costs(pit)
	assert_true(int(mid_cost["scrap"]) >= 1, "fallen-in pit costs scrap to repair even at full HP")

	var last: Dictionary = {}
	for _i: int in 4:
		last = grid.record_pit_fall(pit)
	assert_true(bool(last["exhausted"]), "pit is exhausted after pit_max_falls (8) falls")
	assert_true(grid.is_pit_exhausted(grid.structures[pit] as Dictionary), "is_pit_exhausted agrees")
	var over: Dictionary = grid.record_pit_fall(pit)
	assert_eq(int(over["pit_falls"]), int(over["pit_max_falls"]), "falls are capped at pit_max_falls")

	var repaired: Dictionary = grid.repair_structure(pit)
	assert_true(bool(repaired["repaired"]), "repair resets a filled pit even at full HP")
	assert_false(grid.is_pit_exhausted(grid.structures[pit] as Dictionary), "repaired pit is no longer exhausted")

	var wall: StringName = _place(grid, &"base_wall", Vector2i(1, -2))
	var invalid: Dictionary = grid.record_pit_fall(wall)
	assert_false(bool(invalid["valid"]), "non-pit structures reject pit falls")
	assert_false(bool(grid.record_pit_fall(&"nope")["valid"]), "unknown structure rejects pit falls")


func _test_scaffold_capacity_and_occupants() -> void:
	var grid := BaseGridLogic.new()
	var high: StringName = _place(grid, &"base_high_wall", Vector2i(3, -2))
	var plain: StringName = _place(grid, &"base_wall", Vector2i(1, -2))
	assert_true(grid.has_scaffold(high), "high wall has a scaffold")
	assert_false(grid.has_scaffold(plain), "plain wall has no scaffold")
	assert_false(grid.add_scaffold_occupant(plain, &"p1"), "cannot occupy a structure without scaffold")
	assert_false(grid.can_enter_scaffold(high, &""), "empty actor id cannot enter")

	assert_true(grid.add_scaffold_occupant(high, &"a"), "first occupant enters")
	assert_true(grid.add_scaffold_occupant(high, &"b"), "second occupant enters (capacity 2)")
	assert_false(grid.add_scaffold_occupant(high, &"c"), "third occupant is rejected at capacity")
	assert_true(grid.add_scaffold_occupant(high, &"a"), "re-adding an existing occupant is allowed")
	assert_eq(grid.get_scaffold_occupants(high).size(), 2, "no duplicate occupants")

	assert_true(grid.remove_scaffold_occupant(high, &"a"), "occupant leaves")
	assert_false(grid.remove_scaffold_occupant(high, &"a"), "removing an absent occupant is false")
	assert_true(grid.add_scaffold_occupant(high, &"c"), "freed slot admits a new occupant")


func _test_serialization_preserves_hazard_state() -> void:
	var grid := BaseGridLogic.new()
	var pit: StringName = _place(grid, &"base_pit", Vector2i(4, 4))
	var high: StringName = _place(grid, &"base_high_wall", Vector2i(3, -2))
	var door: StringName = _place(grid, &"base_door", Vector2i(0, -6))
	grid.record_pit_fall(pit)
	grid.record_pit_fall(pit)
	grid.add_scaffold_occupant(high, &"ally_1")
	grid.apply_damage(high, 100.0)
	grid.toggle_door(door)

	var restored := BaseGridLogic.new()
	restored.from_dict(grid.to_dict())
	assert_eq(restored.structures.size(), 3, "roundtrip keeps every structure")
	assert_eq(int(restored.get_structure(pit)["pit_falls"]), 2, "roundtrip keeps pit falls")
	# Los ocupantes de andamio son estado transitorio: BaseService los resincroniza en vivo cada 0.2 s.
	assert_true(restored.get_scaffold_occupants(high).is_empty(), "scaffold occupants are transient and reset on load")
	assert_near(float(restored.get_structure(high)["hp"]), 420.0, 0.001, "roundtrip keeps structure HP")
	assert_true(bool(restored.get_structure(door)["is_open"]), "roundtrip keeps open doors")
	assert_false(bool(restored.can_place(&"base_pit", Vector2i(4, 4), 0)["ok"]), "roundtrip rebuilds cell occupancy")
	assert_false(bool(restored.can_place(&"base_high_wall", Vector2i(3, -2), 0)["ok"]), "roundtrip rebuilds edge occupancy")
