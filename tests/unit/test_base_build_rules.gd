class_name TestBaseBuildRules
extends TestCaseBase

## Reglas de construcción añadidas tras la auditoría: obstrucción por el mundo, base anclada al cofre
## y economía de aleación (toda pieza debe poder pagarse con materiales que existen en el mundo).


func run() -> void:
	_test_obstruction_footprint_shapes()
	_test_obstruction_ignores_base_structures()
	_test_stash_anchor_detection()
	_test_aim_requires_anchor_for_non_chest_pieces()
	_test_alloy_has_a_world_source()
	_test_every_piece_cost_has_a_source()
	_test_debris_refund_returns_alloy()


func _piece(piece_id: StringName) -> BasePieceData:
	return BaseGridLogic.new().get_piece(piece_id)


func _test_obstruction_footprint_shapes() -> void:
	var wall: BasePieceData = _piece(&"base_wall")
	var cell_piece: BasePieceData = _piece(&"base_pit")
	assert_true(wall != null and cell_piece != null, "pieces for footprint test exist")
	var origin := Vector3(10.0, 0.0, 4.0)

	var north: Dictionary = BaseObstructionInspector.compute_footprint(origin, 0, wall, 2.0)
	var north_size: Vector3 = north["size"] as Vector3
	assert_true(north_size.x > north_size.z, "edge piece rot 0 runs along X")
	var west: Dictionary = BaseObstructionInspector.compute_footprint(origin, 1, wall, 2.0)
	var west_size: Vector3 = west["size"] as Vector3
	assert_true(west_size.z > west_size.x, "edge piece rot 1 runs along Z")
	assert_true(north_size.x < 2.0, "edge footprint is shorter than the cell so neighbours do not collide")

	var cell: Dictionary = BaseObstructionInspector.compute_footprint(origin, 0, cell_piece, 2.0)
	var cell_size: Vector3 = cell["size"] as Vector3
	assert_near(cell_size.x, cell_size.z, 0.001, "cell piece footprint is square")
	assert_true(cell_size.x < 2.0, "cell footprint is inset from the cell borders")

	var center: Vector3 = north["center"] as Vector3
	assert_true(center.y > origin.y + BaseObstructionInspector.GROUND_CLEARANCE_M, "volume is lifted off the ground to ignore terrain")
	assert_near(center.x, origin.x, 0.001, "volume stays centred on the slot (x)")
	assert_near(center.z, origin.z, 0.001, "volume stays centred on the slot (z)")


func _test_obstruction_ignores_base_structures() -> void:
	assert_false(BaseObstructionInspector.is_obstructed([]), "no colliders means no obstruction")
	var rock := StaticBody3D.new()
	var own_wall := StaticBody3D.new()
	own_wall.add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	assert_true(BaseObstructionInspector.is_obstructed([rock]), "a world solid obstructs placement")
	assert_false(BaseObstructionInspector.is_obstructed([own_wall]), "base structures are validated by the grid, not by physics")
	assert_true(BaseObstructionInspector.is_obstructed([own_wall, rock]), "one world solid is enough to obstruct")
	assert_false(BaseObstructionInspector.is_obstructed([null]), "null colliders are ignored")
	rock.free()
	own_wall.free()
	var chest: BasePieceData = _piece(&"base_stash_chest")
	var res: Dictionary = BaseObstructionInspector.inspect_placement_area(null, Vector3.ZERO, 0, _piece(&"base_wall"), BaseGridLogic.new())
	assert_true(bool(res["ok"]), "no physics space means the inspection passes (nothing to query)")
	var chest_res: Dictionary = BaseObstructionInspector.inspect_placement_area(null, Vector3.ZERO, 0, chest, BaseGridLogic.new())
	assert_true(bool(chest_res["ok"]), "chest is delegated to its own inspector")


func _test_stash_anchor_detection() -> void:
	var grid := BaseGridLogic.new()
	assert_false(grid.has_stash_anchor(), "empty grid has no anchor")
	grid.place_structure(&"base_wall", Vector2i(1, -2), 0, 0)
	assert_false(grid.has_stash_anchor(), "a wall is not an anchor")
	var chest: Dictionary = grid.place_structure(&"base_stash_chest", Vector2i.ZERO, 0, 0)
	assert_false(chest.is_empty(), "chest placed on the grid")
	assert_true(grid.has_stash_anchor(), "placing the stash chest anchors the base")
	grid.remove_structure(chest.get("id", &"") as StringName)
	assert_false(grid.has_stash_anchor(), "removing the chest un-anchors the base")


func _aim(grid: BaseGridLogic, piece_id: StringName, anchored: bool) -> Dictionary:
	return BaseBuildAimLogic.evaluate_aim_hit(
		true, Vector3(2.0, 0.0, -4.0), Vector3.UP, null,
		Vector3(2.0, 2.0, 0.0), Vector3(0.0, -0.5, -1.0).normalized(),
		grid, piece_id, [], 100, [], 12.0, -1, 100, false, true, anchored
	)


func _test_aim_requires_anchor_for_non_chest_pieces() -> void:
	var grid := BaseGridLogic.new()
	for pid: StringName in [&"base_wall", &"base_door", &"base_pit", &"base_spikes"]:
		var blocked: Dictionary = _aim(grid, pid, false)
		assert_false(bool(blocked["can_build"]), "%s cannot be built before the chest founds the base" % pid)
		assert_eq(str(blocked["reason"]), BaseBuildAimLogic.ANCHOR_REQUIRED_REASON, "%s explains the chest requirement" % pid)
		var ok: Dictionary = _aim(grid, pid, true)
		assert_true(bool(ok["can_build"]), "%s can be built once the base is anchored" % pid)
	var chest_aim: Dictionary = _aim(grid, &"base_stash_chest", false)
	assert_true(bool(chest_aim["can_build"]), "the chest itself is always placeable (it founds the base)")


func _alloy_stats(tier: int, samples: int) -> Dictionary:
	var crates_with_alloy: int = 0
	var min_amount: int = 1 << 30
	var max_amount: int = 0
	for i: int in samples:
		for item: Dictionary in WorldChunkLayoutLogic.roll_loot_bundle(1234 + i, StringName("crate_%d" % i), tier):
			if item["item_id"] == &"mat_alloy":
				crates_with_alloy += 1
				min_amount = mini(min_amount, int(item["amount"]))
				max_amount = maxi(max_amount, int(item["amount"]))
	return {"count": crates_with_alloy, "min": min_amount, "max": max_amount}


func _test_alloy_has_a_world_source() -> void:
	var samples: int = 600
	var t1: Dictionary = _alloy_stats(1, samples)
	var t3: Dictionary = _alloy_stats(3, samples)
	assert_true(int(t1["count"]) > 0, "tier 1 crates sometimes contain alloy")
	assert_true(int(t3["count"]) > int(t1["count"]), "alloy is more common at higher danger tiers")
	assert_true(int(t1["count"]) < samples / 2, "alloy stays scarce at tier 1")
	assert_true(int(t1["min"]) >= 1, "alloy amount is at least 1")
	assert_true(int(t3["max"]) <= 1 + 3 / 2, "alloy amount stays within the tier cap")
	var again: Dictionary = _alloy_stats(2, 200)
	assert_eq(again, _alloy_stats(2, 200), "alloy rolls are deterministic for the same seed and key")
	assert_true(WorldChunkLayoutLogic.ALLOY_BASE_CHANCE > 0.0 and WorldChunkLayoutLogic.ALLOY_MAX_CHANCE <= 1.0, "alloy chance constants are valid probabilities")


func _test_every_piece_cost_has_a_source() -> void:
	## Regresión: muro alto y trampa de fuego pedían aleación, pero nada la generaba.
	var needs_alloy: Array[StringName] = []
	for piece: BasePieceData in GameDataCatalog.load_base_pieces():
		if piece.advanced_cost > 0:
			needs_alloy.append(piece.piece_id)
	assert_true(needs_alloy.size() > 0, "some pieces need alloy")
	var found: int = _alloy_stats(2, 400)["count"]
	assert_true(found > 0, "alloy required by %s is obtainable from world crates" % str(needs_alloy))
	var scrap_found: int = 0
	for i: int in 200:
		for item: Dictionary in WorldChunkLayoutLogic.roll_loot_bundle(99 + i, StringName("c_%d" % i), 1):
			if item["item_id"] == &"mat_scrap":
				scrap_found += 1
	assert_true(scrap_found > 0, "scrap is obtainable from world crates")


func _test_debris_refund_returns_alloy() -> void:
	var cfg: BaseConfigData = GameDataCatalog.load_base_config()
	var grid := BaseGridLogic.new(cfg)
	var wall: Dictionary = grid.place_structure(&"base_high_wall", Vector2i(1, -2), 0, 0)
	var res: Dictionary = grid.apply_damage(wall.get("id", &"") as StringName, 99999.0)
	var debris: Dictionary = res["debris_record"] as Dictionary
	var refunds: Dictionary = grid.compute_debris_refunds(debris.get("id", &"") as StringName)
	assert_true(int(refunds["scrap"]) > 0, "salvaging high wall debris returns scrap with the shipped config")
	assert_true(int(refunds["alloy"]) > 0, "salvaging high wall debris returns alloy with the shipped config")
