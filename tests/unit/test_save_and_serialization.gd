class_name TestSaveAndSerialization
extends TestCaseBase

const TEST_SAVE_DIR: String = "user://test_saves_paso_a"


func run() -> void:
	_test_item_and_grid_json_roundtrip()
	_test_base_stash_dimensions_and_roundtrip()
	_test_character_inventory_json_roundtrip()
	_test_community_roster_json_roundtrip()
	_test_character_progression_json_roundtrip()
	_test_zombie_record_and_sim_json_roundtrip()
	_test_save_envelope_and_repository_backup_recovery()
	_test_save_service_priority_order_and_reset()
	_test_rejects_v1_save_without_modifying_file()


func _json_roundtrip(payload: Dictionary) -> Dictionary:
	var txt: String = JSON.stringify(payload)
	var parsed: Variant = JSON.parse_string(txt)
	assert_true(parsed is Dictionary, "JSON stringify/parse produces a Dictionary")
	return parsed as Dictionary if parsed is Dictionary else {}


func _test_item_and_grid_json_roundtrip() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	var rifle := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"assault_rifle", 1, 21)
	var mod := ItemInstanceLogic.new(id_gen.next_id(&"mod"), &"mod_suppressor", 1)
	assert_true(bool(rifle.attach_mod(mod, templates)["attached"]), "attaches suppressor before serialization")

	var raw_inst: Dictionary = _json_roundtrip(rifle.to_dict())
	var restored_inst: ItemInstanceLogic = ItemInstanceLogic.from_dict(raw_inst)
	assert_true(restored_inst != null, "restores ItemInstanceLogic from JSON")
	assert_eq(restored_inst.instance_id, rifle.instance_id, "preserves rifle instance_id")
	assert_eq(restored_inst.mag_ammo, 21, "preserves mag_ammo across JSON")
	assert_true(restored_inst.installed_mods.has(int(WeaponModData.ModSlotType.MUZZLE)), "preserves installed suppressor mod")
	assert_true(ItemInstanceLogic.from_dict({}) == null, "rejects empty ItemInstanceLogic dict")

	var grid := GridInventoryLogic.new(8, 5, 8)
	var ammo := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"ammo_rifle", 30)
	assert_true(grid.add_item(rifle, templates, Vector2i(0, 0)), "adds rifle to grid")
	assert_true(grid.add_item(ammo, templates, Vector2i(6, 0)), "adds ammo to grid")

	var raw_grid: Dictionary = _json_roundtrip(grid.to_dict())
	var restored_grid := GridInventoryLogic.new()
	restored_grid.from_dict(raw_grid, templates)
	assert_eq(restored_grid.unlocked_rows, 5, "preserves unlocked_rows")
	assert_eq(restored_grid.items.size(), 2, "restores both items in grid")
	assert_eq(restored_grid.get_total_count(&"ammo_rifle"), 30, "restores ammo stack count")


func _test_base_stash_dimensions_and_roundtrip() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()
	var stash := BaseStashLogic.new()
	var crate_med := ItemInstanceLogic.new(id_gen.next_id(&"itm"), &"med_medkit", 1)
	assert_true(stash.add_item(crate_med, templates, Vector2i(8, 6)), "places medkit in right-bottom area of 10x8 stash")

	var raw_stash: Dictionary = _json_roundtrip(stash.to_dict())
	# Simula guardado sin claves de dimensión explícitas: debe mantener 10x8
	raw_stash.erase("columns")
	raw_stash.erase("unlocked_rows")
	raw_stash.erase("max_rows")

	var restored := BaseStashLogic.new()
	restored.from_dict(raw_stash, templates)
	assert_eq(restored.columns, BaseStashLogic.STASH_COLUMNS, "defaults missing columns to STASH_COLUMNS (10)")
	assert_eq(restored.unlocked_rows, BaseStashLogic.STASH_ROWS, "defaults missing rows to STASH_ROWS (8)")
	assert_eq(restored.get_total_count(&"med_medkit"), 1, "preserves medkit placed in cols 8..9 rows 6..7")


func _test_character_inventory_json_roundtrip() -> void:
	var templates: Dictionary = GameDataCatalog.load_all_item_templates()
	var id_gen := IdGenerator.new()

	var inv := CharacterInventoryLogic.new(&"char_000001", null, templates, id_gen)
	inv.update_grid_capacity(1)
	assert_eq(inv.add_item_to_backpack(&"eq_head_riot", 1), 1, "adds helmet")
	var helmet := inv.backpack.find_first_instance_by_id(&"eq_head_riot")
	assert_true(inv.equip_armor_from_backpack(helmet.instance_id), "equips helmet")

	var s_inst := ItemInstanceLogic.new(id_gen.next_id(&"wpn"), &"shotgun", 1, 6)
	assert_true(inv.backpack.add_item(s_inst, templates), "adds secondary shotgun")
	assert_true(inv.equip_ranged_from_backpack(s_inst.instance_id, 1), "equips secondary shotgun")
	assert_true(inv.select_ranged_slot(1), "selects secondary slot")
	inv.sync_ammo(&"shotgun", 4, 16)

	var raw_inv: Dictionary = _json_roundtrip(inv.to_dict())
	var restored: CharacterInventoryLogic = CharacterInventoryLogic.from_dict(raw_inv, null, templates, id_gen)
	assert_eq(restored.char_id, &"char_000001", "preserves char_id")
	assert_eq(restored.active_ranged_slot, 1, "preserves active_ranged_slot")
	assert_true(restored.secondary_weapon != null and restored.secondary_weapon.mag_ammo == 4, "preserves secondary shotgun mag ammo")
	assert_eq(restored.get_reserve(&"shotgun"), 16, "preserves shotgun reserve ammo in backpack")
	assert_true(restored.equipped_armor[EquipmentData.EquipSlot.HEAD] != null, "preserves equipped helmet")
	assert_eq(restored.backpack.unlocked_rows, inv.backpack.unlocked_rows, "preserves expanded backpack rows")


func _test_community_roster_json_roundtrip() -> void:
	var roster := CommunityRosterLogic.new(&"comm_alpha")
	var stats := StatUpgradeLogic.roll_all_stats()
	var c0 := Color(0.24, 0.36, 0.52, 1.0)
	roster.recruit_member(&"c1", "Rick", &"soldier", stats, c0)
	roster.recruit_member(&"c2", "Elena", &"breacher", stats, Color.GREEN)
	roster.recruit_member(&"c3", "Vera", &"sniper", stats, Color.PURPLE)
	roster.mark_vitals_initialized(&"c1")
	roster.set_member_vitals(&"c1", 82.5, 125.0)
	roster.toggle_companion(&"c2")
	roster.mark_dead_permanently(&"c3")

	var raw: Dictionary = _json_roundtrip(roster.to_dict())
	var restored := CommunityRosterLogic.from_dict(raw)
	assert_eq(restored.community_id, &"comm_alpha", "preserves community_id")
	assert_eq(restored.active_char_id, &"c1", "preserves active_char_id")
	assert_eq(restored.companion_ids.size(), 1, "preserves companion count")
	assert_eq(restored.companion_ids[0], &"c2", "preserves companion id")
	assert_eq(restored.members[&"c1"]["skin_id"], &"soldier", "preserves skin_id across JSON")
	assert_true(restored.is_vitals_initialized(&"c1"), "preserves vitals_initialized flag")
	assert_near(float(restored.members[&"c1"]["hp"]), 82.5, 0.01, "preserves member HP")
	assert_near(float(restored.members[&"c1"]["max_hp"]), 125.0, 0.01, "preserves member max_hp")
	assert_false(restored.is_alive(&"c3"), "preserves permadeath status")
	assert_near((restored.members[&"c1"]["tint_color"] as Color).r, c0.r, 0.01, "preserves tint_color")

	# Legacy save con class_id sin skin_id hace fallback limpio
	var legacy_roster_raw: Dictionary = raw.duplicate(true)
	var m_dict: Dictionary = legacy_roster_raw["members"] as Dictionary
	(m_dict["c1"] as Dictionary).erase("skin_id")
	(m_dict["c1"] as Dictionary)["class_id"] = "raider"
	var legacy_restored := CommunityRosterLogic.from_dict(legacy_roster_raw)
	assert_eq(legacy_restored.members[&"c1"]["skin_id"], &"raider", "falls back to legacy class_id for skin_id")


func _test_character_progression_json_roundtrip() -> void:
	var rolled := {
		StatDefinitionData.STAT_MAX_HP: 15,
		StatDefinitionData.STAT_MAX_STAMINA: 13,
		StatDefinitionData.STAT_STAMINA_REGEN: 11,
		StatDefinitionData.STAT_MOBILITY: 13,
		StatDefinitionData.STAT_CARRY_CAPACITY: 16,
		StatDefinitionData.STAT_DODGE_COOLDOWN: 10,
	}
	var prog := CharacterProgressionLogic.new(&"c1", null, rolled, &"raider")
	prog.add_xp(140)
	assert_true(prog.invest_skill(&"start_breacher"), "opens start_breacher origin node")
	assert_true(prog.invest_skill(&"breacher_l1"), "invests connected breacher_l1 skill")
	prog.invest_stat(StatDefinitionData.STAT_MAX_HP)
	prog.invest_stat(StatDefinitionData.STAT_DAMAGE_REDUCTION)

	var raw: Dictionary = _json_roundtrip(prog.to_dict())
	# Incluye un skill inválido y otro START alcanzable para comprobar saneado sin bloqueo de clase
	(raw["skill_ranks"] as Dictionary)["nonexistent_skill"] = 3
	(raw["skill_ranks"] as Dictionary)["start_soldier"] = 1

	var restored := CharacterProgressionLogic.from_dict(raw, null)
	assert_eq(restored.char_id, &"c1", "preserves progression char_id")
	assert_eq(restored.skin_id, &"raider", "preserves progression skin_id")
	assert_eq(restored.level, prog.level, "preserves level")
	assert_eq(restored.xp, prog.xp, "preserves remainder XP")
	assert_eq(int(restored.skill_ranks.get(&"start_breacher", 0)), 1, "preserves chosen breacher starting node")
	assert_eq(int(restored.skill_ranks.get(&"breacher_l1", 0)), 1, "preserves valid skill rank")
	assert_false(restored.skill_ranks.has(&"nonexistent_skill"), "ignores unknown skill IDs")
	assert_eq(int(restored.skill_ranks.get(&"start_soldier", 0)), 1, "preserves second START node across classless save")
	assert_eq(int(restored.stat_upgrade_levels.get(StatDefinitionData.STAT_MAX_HP, 0)), 1, "preserves stat upgrade level")
	assert_eq(int(restored.rolled_base_stats.get(StatDefinitionData.STAT_CARRY_CAPACITY, 0)), 16, "preserves rolled base stat")

	# Guardado de nivel 1 sin ningún nodo comprado no debe autoinyectar nodos START
	var empty_prog := CharacterProgressionLogic.new(&"c_empty", null, rolled, &"hunter")
	var empty_restored := CharacterProgressionLogic.from_dict(_json_roundtrip(empty_prog.to_dict()), null)
	assert_true(empty_restored.skill_ranks.is_empty(), "empty level-1 save stays with 0 owned skill nodes")
	assert_eq(empty_restored.available_skill_points, 1, "empty level-1 save keeps 1 skill point")

	# Legacy save sin skin_id usa class_id como respaldo cosmético
	var legacy_prog := CharacterProgressionLogic.from_dict({
		"char_id": "c_leg",
		"class_id": "gunslinger",
		"level": 1,
		"available_skill_points": 1,
		"available_stat_points": 2,
		"skill_ranks": {},
	}, null)
	assert_eq(legacy_prog.skin_id, &"gunslinger", "falls back to legacy class_id for progression skin_id")


func _test_zombie_record_and_sim_json_roundtrip() -> void:
	var sim := ZombieSimLogic.new(42)
	var arch := ZombieArchetypeData.new()
	arch.archetype_id = &"common"
	arch.max_hp = 110.0
	sim.register_archetype(arch)
	sim.safe_zone_center = Vector3(1.0, 0.0, 2.0)
	sim.safe_zone_radius = 22.0

	var z1 := sim.spawn_zombie(&"zombie_000001", &"common", Vector3(12.5, 0.05, -18.0), 3)
	z1.hp = 55.0
	z1.is_dismembered = true
	z1.ai_state = ZombieStateMachine.AiState.CHASE
	z1.target_id = &"c1"
	z1.target_pos = Vector3(2.0, 0.0, -4.0)

	var z_dead := sim.spawn_zombie(&"zombie_000002", &"common", Vector3(20.0, 0.0, -20.0), 0)
	sim.apply_damage(z_dead.zombie_id, 500.0, &"c1")

	var raw_sim: Dictionary = _json_roundtrip(sim.to_dict(false))
	var restored_sim := ZombieSimLogic.new(42)
	restored_sim.register_archetype(arch)
	restored_sim.from_dict(raw_sim)

	assert_near(restored_sim.safe_zone_radius, 22.0, 0.01, "preserves safe_zone_radius")
	assert_near(restored_sim.safe_zone_center.z, 2.0, 0.01, "preserves safe_zone_center")
	assert_eq(restored_sim.records.size(), 1, "skips dead zombies by default on save")
	var rz1: ZombieRecord = restored_sim.records.get(&"zombie_000001", null) as ZombieRecord
	assert_true(rz1 != null, "restores living zombie record")
	assert_near(rz1.hp, 55.0, 0.01, "preserves zombie HP")
	assert_true(rz1.is_dismembered, "preserves dismembered flag")
	assert_eq(rz1.ai_state, ZombieStateMachine.AiState.CHASE, "preserves AI chase state")
	assert_eq(rz1.target_id, &"c1", "preserves chase target_id")
	assert_near(rz1.position.x, 12.5, 0.01, "preserves zombie position")


func _test_save_envelope_and_repository_backup_recovery() -> void:
	var bad_val: Dictionary = SaveEnvelopeLogic.validate({"format": "wrong", "schema_version": 1, "sections": {}})
	assert_false(bool(bad_val["ok"]), "rejects envelope with unknown format")
	var bad_ver: Dictionary = SaveEnvelopeLogic.validate({"format": SaveEnvelopeLogic.FORMAT_ID, "schema_version": 999, "sections": {}})
	assert_false(bool(bad_ver["ok"]), "rejects unsupported future schema version")

	var repo := SaveRepositoryLogic.new(TEST_SAVE_DIR)
	repo.delete_slot("slot test/..")

	var env1 := SaveEnvelopeLogic.create_envelope({"test": {"step": 1}}, {"active_name": "Rick"}, 12.5)
	var save1: Dictionary = repo.save_slot("slot test/..", env1)
	assert_true(bool(save1["ok"]), "writes first save envelope cleanly")
	assert_true(repo.has_slot("slot test/.."), "detects saved slot")

	var env2 := SaveEnvelopeLogic.create_envelope({"test": {"step": 2}}, {"active_name": "Elena"}, 24.0)
	var save2: Dictionary = repo.save_slot("slot test/..", env2)
	assert_true(bool(save2["ok"]), "overwrites slot creating .bak of previous save")

	var slots: Array[Dictionary] = repo.list_slots()
	assert_eq(slots.size(), 1, "lists sanitized save slot")
	assert_eq(str(slots[0]["summary"]["active_name"]), "Elena", "lists latest slot summary")

	# Corrompe el primario para verificar recuperación automática desde .bak
	var primary_path: String = repo.get_slot_path("slot test/..")
	var corrupt_file: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
	assert_true(corrupt_file != null, "opens primary save for corruption test")
	corrupt_file.store_string("{invalid json")
	corrupt_file.close()

	var loaded: Dictionary = repo.load_slot("slot test/..")
	assert_true(bool(loaded["ok"]), "recovers from .bak when primary save is corrupt")
	assert_true(bool(loaded["from_backup"]), "flags backup recovery")
	assert_eq(int(loaded["data"]["sections"]["test"]["step"]), 1, "restored data comes from v1 backup")

	repo.delete_slot("slot test/..")
	DirAccess.remove_absolute(TEST_SAVE_DIR)


func _test_save_service_priority_order_and_reset() -> void:
	var svc := SaveService.new()
	svc.repository = SaveRepositoryLogic.new(TEST_SAVE_DIR)
	svc.repository.delete_slot("svc_slot")
	svc.playtime_sec = 95.5

	var call_order: Array[String] = []
	svc.register_section(
		&"zombies",
		func() -> Dictionary: return {"count": 4},
		func(d: Dictionary) -> void: call_order.append("zombies:" + str(int(d.get("count", 0)))),
		40
	)
	svc.register_section(
		&"progression",
		func() -> Dictionary: return {"lvl": 3},
		func(d: Dictionary) -> void: call_order.append("prog:" + str(int(d.get("lvl", 0)))),
		10
	)
	svc.register_section(
		&"community",
		func() -> Dictionary: return {"alive": 7},
		func(d: Dictionary) -> void: call_order.append("comm:" + str(int(d.get("alive", 0)))),
		20
	)

	assert_true(svc.save_game("svc_slot"), "SaveService saves registered sections")
	svc.playtime_sec = 0.0
	assert_true(svc.load_game("svc_slot"), "SaveService loads registered sections")
	assert_eq(call_order.size(), 3, "invokes all 3 section importers")
	assert_eq(call_order[0], "prog:3", "priority 10 (progression) runs first")
	assert_eq(call_order[1], "comm:7", "priority 20 (community) runs second")
	assert_eq(call_order[2], "zombies:4", "priority 40 (zombies) runs third")
	assert_near(svc.playtime_sec, 95.5, 0.01, "restores playtime_sec from envelope")

	svc.repository.delete_slot("svc_slot")
	DirAccess.remove_absolute(TEST_SAVE_DIR)
	svc.free()


func _test_rejects_v1_save_without_modifying_file() -> void:
	var v1_envelope: Dictionary = {
		"format": SaveEnvelopeLogic.FORMAT_ID,
		"schema_version": 1,
		"playtime_sec": 320.0,
		"summary": {"active_name": "Rick"},
		"sections": {
			"progression": {"active_char_id": "c_1", "profiles": {}},
			"community": {"roster": {}, "inventories": {}},
		},
	}

	var val_v1: Dictionary = SaveEnvelopeLogic.validate(v1_envelope)
	assert_false(bool(val_v1["ok"]), "rejects v1 save envelope")
	assert_true(str(val_v1["error"]).contains("incompatible"), "v1 rejection explains incompatibility")

	var v0_envelope: Dictionary = v1_envelope.duplicate(true)
	v0_envelope["schema_version"] = 0
	assert_false(bool(SaveEnvelopeLogic.validate(v0_envelope)["ok"]), "rejects legacy v0 save envelope")

	var repo := SaveRepositoryLogic.new(TEST_SAVE_DIR)
	repo.delete_slot("legacy_v1")
	assert_eq(repo.ensure_directory(), OK, "creates temp save directory for v1 rejection test")

	var primary_path: String = repo.get_slot_path("legacy_v1")
	var bak_path: String = repo.get_backup_path("legacy_v1")
	var v1_json: String = JSON.stringify(v1_envelope, "\t")
	var f_prim: FileAccess = FileAccess.open(primary_path, FileAccess.WRITE)
	assert_true(f_prim != null, "writes mock v1 primary save to disk")
	f_prim.store_string(v1_json)
	f_prim.close()

	var f_bak: FileAccess = FileAccess.open(bak_path, FileAccess.WRITE)
	assert_true(f_bak != null, "writes mock v1 backup save to disk")
	f_bak.store_string(v1_json)
	f_bak.close()

	var inspect_res: Dictionary = repo.inspect_slot("legacy_v1")
	assert_true(bool(inspect_res["exists"]), "inspect_slot detects existing v1 save")
	assert_false(bool(inspect_res["ok"]), "inspect_slot marks v1 save incompatible")
	assert_true(str(inspect_res["error"]).contains("incompatible"), "inspect_slot surfaces clear error")

	var svc := SaveService.new()
	svc.repository = repo
	var emitted_signals: Array[Dictionary] = []
	var signal_cb := func(slot_name: String, success: bool, msg: String) -> void:
		emitted_signals.append({"slot": slot_name, "ok": success, "msg": msg})
	EventBus.load_game_completed.connect(signal_cb)

	var load_ok: bool = svc.load_game("legacy_v1")
	EventBus.load_game_completed.disconnect(signal_cb)

	assert_false(load_ok, "SaveService.load_game refuses to load v1 save")
	assert_eq(emitted_signals.size(), 1, "emits load_game_completed on rejection")
	assert_false(bool(emitted_signals[0]["ok"]), "emitted load_game_completed reports failure")
	assert_true(str(emitted_signals[0]["msg"]).contains("incompatible"), "emitted error explains incompatibility")

	# Verifica que no se borró ni sobrescribió ningún archivo v1 en disco
	assert_true(FileAccess.file_exists(primary_path), "does not delete rejected primary v1 save")
	assert_true(FileAccess.file_exists(bak_path), "does not delete rejected backup v1 save")
	var check_prim: FileAccess = FileAccess.open(primary_path, FileAccess.READ)
	assert_eq(check_prim.get_as_text(), v1_json, "does not overwrite or alter primary v1 save file")
	check_prim.close()
	var check_bak: FileAccess = FileAccess.open(bak_path, FileAccess.READ)
	assert_eq(check_bak.get_as_text(), v1_json, "does not overwrite or alter backup v1 save file")
	check_bak.close()

	# Verifica también respaldo v1 huérfano sin archivo primario
	DirAccess.remove_absolute(primary_path)
	var bak_only_load: Dictionary = repo.load_slot("legacy_v1")
	assert_false(bool(bak_only_load["ok"]), "rejects standalone v1 backup")
	assert_true(str(bak_only_load["error"]).contains("incompatible"), "standalone v1 backup returns incompatibility reason")

	svc.free()
	repo.delete_slot("legacy_v1")
	DirAccess.remove_absolute(TEST_SAVE_DIR)
