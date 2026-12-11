class_name TestCombatLogic
extends TestCaseBase


func run() -> void:
	_test_health_and_stamina()
	_test_dodge_cooldown_and_zero_stamina()
	_test_melee_arc_and_special_outcomes()
	_test_ranged_auto_vs_semi_and_reload()
	_test_ranged_mod_stats_without_mutating_template()
	_test_camera_zoom_and_weapon_profile()
	_test_input_frame_crouch_and_flashlight_roundtrip()
	_test_camera_crouch_sprint_and_bob_attenuation()
	_test_player_combat_stats_defaults_and_apply()
	_test_player_arsenal_setup_switch_and_loadout()
	_test_arsenal_secondary_slot_mods_and_slot_indices()
	_test_arsenal_melee_slot_restriction()
	_test_arsenal_unarmed_ranged_clears_slots()
	_test_arsenal_empty_melee_and_invalid_ranged_stay_empty()
	_test_player_hud_emitter_throttling()
	_test_player_locomotion_roster_state_and_save()
	_test_combat_submodules_edge_cases()
	_test_shared_core_weapon_and_loadout_utils()
	_test_projectile_flag_and_entity_actor_contract()
	_test_hud_feedback_logic()
	_test_hud_radial_menu_logic()
	_test_action_rules_dodge_and_reload_locomotion()
	_test_optic_fov_bipod_and_spread_sampling()
	_test_combat_stats_snapshot_body_spread_and_post_dodge()
	_test_shared_ranged_shot_prep_and_dispatch()


func _test_health_and_stamina() -> void:
	var hp := HealthLogic.new(100.0)
	assert_near(hp.apply_damage(35.0, &"attacker"), 35.0, 0.01, "applies partial damage")
	assert_near(hp.current_hp, 65.0, 0.01, "remaining hp")
	assert_near(hp.heal(20.0), 20.0, 0.01, "heals partially")

	# Reducción de daño multiplicativa (general + situacional + melee, cap 70%) e invulnerabilidad temporal
	hp.set_damage_reduction(0.50)
	assert_near(hp.apply_damage(40.0, &"attacker"), 20.0, 0.01, "50% damage reduction mitigates damage in half")
	hp.set_situational_damage_reduction(0.20)
	assert_near(hp.apply_damage(100.0, &"attacker"), 40.0, 0.01, "combines 50% base DR and 20% situational DR multiplicatively to 60%")
	hp.reset_full()
	hp.set_melee_damage_reduction(0.25)
	assert_near(hp.apply_damage(100.0, &"attacker", true), 30.0, 0.01, "combines base + situational + 25% melee DR multiplicatively to 70% cap")
	hp.set_melee_damage_reduction(0.0)
	hp.set_situational_damage_reduction(0.0)
	hp.set_damage_reduction(0.95)
	assert_near(hp.damage_reduction, HealthLogic.MAX_DAMAGE_REDUCTION, 0.001, "clamps damage reduction at 70%")
	hp.invulnerable = true
	assert_near(hp.apply_damage(50.0, &"attacker"), 0.0, 0.01, "invulnerable blocks damage completely")
	hp.invulnerable = false

	hp.apply_damage(500.0, &"attacker")
	assert_true(hp.is_dead, "dies when hp reaches zero")

	var stam := StaminaLogic.new(50.0)
	assert_true(stam.try_spend(20.0), "spends stamina")
	assert_false(stam.try_spend(40.0), "rejects overspending stamina")

	# Agotada por sprint, no vuelve a esprintar hasta recuperar `sprint_recover_ratio` (sin tirones de un frame)
	var run := StaminaLogic.new(100.0)
	for _i: int in 400:
		if not run.step(0.05, true):
			break
	assert_near(run.current_stamina, 0.0, 0.01, "sprint drains stamina to zero")
	for _i: int in 22:
		run.step(0.05, true)
	assert_true(run.current_stamina > 0.0, "exhausted stamina regenerates while sprint is still held")
	assert_false(run.step(0.05, true), "exhausted player cannot sprint below recover threshold")
	for _i: int in 20:
		run.step(0.05, true)
	assert_true(run.step(0.05, true), "sprint resumes once stamina reaches recover threshold")


func _test_dodge_cooldown_and_zero_stamina() -> void:
	var dodge := DodgeLogic.new()
	assert_true(dodge.can_dodge(), "starts ready to dodge")
	assert_true(dodge.try_start_dodge(Vector3(1.0, 0.0, 0.0), Vector3.FORWARD, 1.8), "starts dodge with custom cooldown")
	assert_true(dodge.is_dodging(), "is_dodging active right after start")
	assert_true(dodge.is_evading_damage(), "grants evasion frames during dodge")
	assert_false(dodge.try_start_dodge(Vector3.LEFT, Vector3.FORWARD), "blocks dodge while active or on cooldown")

	dodge.step(0.30)
	assert_false(dodge.is_dodging(), "ends active dodge window after dodge_duration")
	assert_false(dodge.can_dodge(), "remains on cooldown until timer expires")

	dodge.step(1.60)
	assert_true(dodge.can_dodge(), "dodge ready again after cooldown expires")


func _test_melee_arc_and_special_outcomes() -> void:
	var mdata := MeleeWeaponData.new()
	mdata.attack_range = 2.2
	mdata.arc_degrees = 90.0
	mdata.stamina_cost = 15.0
	mdata.dismember_chance = 1.0
	mdata.knockdown_chance = 0.0
	mdata.instant_kill_chance = 0.0

	var melee := MeleeWeaponLogic.new(mdata)
	var stam := StaminaLogic.new(30.0)

	assert_true(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, -1.8)), "target straight ahead in arc")
	assert_false(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(1.5, 0.0, -0.4)), "side target outside 90deg arc")
	assert_true(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(1.5, 0.0, -0.4), 1.8), "melee_arc_mult widens hit arc")
	assert_false(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0.8, 0.0, -1.2), 0.5), "melee_arc_mult < 1 narrows hit arc")
	assert_false(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, 1.5)), "target behind excluded")
	assert_false(melee.is_target_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0.0, 0.0, -3.5)), "target out of range excluded")

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var outcomes: Dictionary = melee.roll_special_outcomes(0.0, 0.0, 0.0, rng)
	assert_true(outcomes["dismembered"], "rolls guaranteed dismember")
	assert_false(outcomes["instant_kill"], "zero instant kill chance does not trigger")

	assert_true(melee.try_swing(stam), "executes melee swing")
	assert_near(stam.current_stamina, 15.0, 0.01, "melee consumes stamina")
	assert_false(melee.try_swing(stam), "cooldown blocks immediate second swing")

	# Modificadores de velocidad y costo de stamina en melee
	melee.step(2.0)
	assert_true(melee.try_swing(stam, 1.5, 0.5), "swings with reduced stamina cost")
	assert_near(stam.current_stamina, 7.5, 0.01, "melee stamina_cost_mult applied")


func _test_ranged_auto_vs_semi_and_reload() -> void:
	var auto_data := RangedWeaponData.new()
	auto_data.is_automatic = true
	auto_data.magazine_size = 2
	auto_data.reload_time = 0.5
	var rifle := RangedWeaponLogic.new(auto_data)
	assert_true(rifle.try_fire(false, true), "auto fires when held")
	rifle.step(0.5)
	assert_true(rifle.try_fire(true, true), "fires second round")
	assert_false(rifle.try_fire(true, true), "empty magazine blocks fire")
	assert_true(rifle.start_reload(), "starts reload")
	assert_true(rifle.step(0.6), "completes reload")
	assert_eq(rifle.current_ammo, 2, "magazine refilled")

	# Recarga parcial con reserva limitada y bloqueo con reserva 0
	var res_data := RangedWeaponData.new()
	res_data.magazine_size = 6
	res_data.reload_time = 0.4
	var shotgun := RangedWeaponLogic.new(res_data)
	shotgun.current_ammo = 0
	assert_false(shotgun.start_reload(0), "rejects reload when reserve is 0")
	assert_true(shotgun.start_reload(3), "allows reload with partial reserve")
	var loaded: int = shotgun.step_with_reserve(0.5, 1.0, 3)
	assert_eq(loaded, 3, "loads exact available reserve rounds")
	assert_eq(shotgun.current_ammo, 3, "magazine reflects partial reload")

	var semi_data := RangedWeaponData.new()
	semi_data.is_automatic = false
	var pistol := RangedWeaponLogic.new(semi_data)
	assert_false(pistol.try_fire(false, true), "semi-auto ignores hold without fresh press")
	assert_true(pistol.try_fire(true, true), "semi-auto fires on press")


func _test_ranged_mod_stats_without_mutating_template() -> void:
	var tmpl := RangedWeaponData.new()
	tmpl.damage = 28.0
	tmpl.magazine_size = 30
	tmpl.noise_radius = 45.0
	var weapon := RangedWeaponLogic.new(tmpl)
	weapon.apply_mod_stats({
		"damage": 33.6,
		"magazine_size": 42,
		"noise_radius": 18.0,
	})
	assert_near(weapon.effective_damage, 33.6, 0.01, "applies modified instance damage")
	assert_eq(weapon.effective_magazine_size, 42, "applies modified instance magazine size")
	assert_near(weapon.effective_noise_radius, 18.0, 0.01, "applies modified instance noise radius")
	assert_near(tmpl.damage, 28.0, 0.01, "template damage remains untouched")
	assert_eq(tmpl.magazine_size, 30, "template magazine_size remains untouched")
	assert_near(tmpl.noise_radius, 45.0, 0.01, "template noise_radius remains untouched")


func _test_camera_zoom_and_weapon_profile() -> void:
	var cam := CombatCameraLogic.new()
	var shotgun := RangedWeaponData.new()
	shotgun.aim_fov = 52.0
	shotgun.aim_distance = 2.15
	shotgun.aim_lateral_offset = 0.90

	cam.apply_weapon_profile(shotgun)
	assert_near(cam.get_fov(), cam.explore_fov, 0.01, "starts in exploration fov")

	for _i: int in 40:
		cam.step(0.05, true)

	assert_near(cam.get_fov(), 52.0, 0.5, "zooms to weapon aim fov")
	assert_near(cam.get_distance(), 2.15, 0.05, "moves closer over shoulder")
	assert_near(cam.get_lateral_offset(), 0.90, 0.05, "shifts laterally to shoulder view")


func _test_input_frame_crouch_and_flashlight_roundtrip() -> void:
	var f := PlayerInputFrame.new()
	f.crouch_pressed = true
	f.flashlight_pressed = true
	f.move_axes = Vector2(0.0, -1.0)
	var restored := PlayerInputFrame.from_dict(f.to_dict())
	assert_true(restored.crouch_pressed, "preserves crouch_pressed across network serialization")
	assert_true(restored.flashlight_pressed, "preserves flashlight_pressed across network serialization")


func _test_camera_crouch_sprint_and_bob_attenuation() -> void:
	var cam := CombatCameraLogic.new()
	var base_h: float = cam.get_height_offset()
	for _i: int in 30:
		cam.step(0.05, false, true, 0.0, false)
	assert_near(cam.get_height_offset(), base_h - cam.crouch_height_drop, 0.05, "crouching drops camera height")

	var cam_sprint := CombatCameraLogic.new()
	for _i: int in 30:
		cam_sprint.step(0.05, false, false, 8.0, true)
	assert_true(cam_sprint.get_fov() > cam_sprint.explore_fov + 3.0, "sprinting widens camera FOV")
	var free_bob: float = cam_sprint.get_bob_offset().length()

	for _i: int in 30:
		cam_sprint.step(0.05, true, false, 3.2, false)
	var aim_bob: float = cam_sprint.get_bob_offset().length()
	assert_true(free_bob > aim_bob * 3.0, "aiming strongly attenuates camera bob")


func _test_player_combat_stats_defaults_and_apply() -> void:
	var mods := CombatStatsSnapshot.new()
	assert_near(mods.mobility_mult, 1.0, 0.001, "default mobility multiplier is 1")
	assert_near(mods.dodge_cooldown, 2.4, 0.001, "default dodge cooldown is 2.4")

	mods.apply({"mobility_mult": 1.2, "noise_mult": 0.5, "melee_damage_mult": 1.5})
	assert_near(mods.mobility_mult, 1.2, 0.001, "applies mobility_mult")
	assert_near(mods.noise_mult, 0.5, 0.001, "applies noise multiplier")
	assert_near(mods.melee_damage_mult, 1.5, 0.001, "applies melee damage multiplier")

	mods.apply({"dodge_cooldown": 1.9})
	assert_near(mods.dodge_cooldown, 1.9, 0.001, "applies dodge cooldown")
	assert_near(mods.mobility_mult, 1.0, 0.001, "missing keys reset to defaults")
	assert_near(mods.noise_mult, 1.0, 0.001, "missing noise_mult resets to default")


func _test_player_arsenal_setup_switch_and_loadout() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	var rifle: RangedWeaponData = ranged_map.get(&"assault_rifle", null) as RangedWeaponData
	assert_true(pistol != null and rifle != null, "catalog provides pistol and assault rifle")

	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([rifle, pistol], GameDataCatalog.load_melee_weapons())
	assert_eq(arsenal.ranged_slots.size(), 2, "sandbox setup loads all ranged weapons")
	assert_eq(arsenal.get_reserve(&"pistol"), PlayerArsenalLogic.DEFAULT_RESERVE_AMMO, "sandbox reserve is abundant")

	# Cambio de arma a distancia: slot directo, ciclo y slot inválido
	assert_eq(arsenal.resolve_ranged_switch(1, 0), 1, "direct slot request resolves to that slot")
	assert_eq(arsenal.resolve_ranged_switch(5, 0), 0, "invalid slot request keeps current slot")
	assert_eq(arsenal.resolve_ranged_switch(-1, -1), 1, "cycle backwards wraps to last slot")
	assert_eq(arsenal.resolve_ranged_switch(-1, 0), 0, "no request keeps current slot")

	# Loadout completo del personaje: reconstruye ranuras, munición de cargador y reserva
	var loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"mag_ammo": {&"pistol": 7},
		"reserve_ammo": {&"pistol": 33},
		"total_medicines": 3,
		"equipped_ranged_id": &"pistol",
		"equipped_mod_ids_by_slot": {0: {0: &"mod_red_dot"}},
		"equipped_armor_ids": {1: &"eq_body_jacket"},
	}
	var res: Dictionary = arsenal.apply_loadout(loadout, &"c_1")
	assert_eq(arsenal.ranged_slots.size(), 1, "full loadout rebuilds ranged slots from allowed ids")
	assert_eq(arsenal.active_ranged().current_ammo, 7, "restores magazine ammo from loadout")
	assert_eq(arsenal.get_reserve(&"pistol"), 33, "restores reserve ammo from loadout")
	assert_eq(arsenal.medkits, 3, "reads total medicines")
	assert_true(bool(res["armor_changed"]) and bool(res["refresh_weapons"]), "first loadout refreshes armor and weapons")
	assert_true(arsenal.active_slot_has_mod(&"mod_red_dot"), "detects equipped mod on active slot")

	# Mismo personaje y mismas ranuras: actualización incremental conserva el arma y su cargador
	arsenal.active_ranged().current_ammo = 4
	loadout["reserve_ammo"] = {&"pistol": 20}
	var inc: Dictionary = arsenal.apply_loadout(loadout, &"c_1")
	assert_eq(arsenal.active_ranged().current_ammo, 4, "incremental update keeps live magazine ammo")
	assert_eq(arsenal.get_reserve(&"pistol"), 20, "incremental update refreshes reserve ammo")
	assert_false(bool(inc["armor_changed"]) or bool(inc["refresh_weapons"]), "unchanged loadout requests no refresh")

	# Cambiar de personaje (invalidate) fuerza reconstrucción completa y conserva cargador ampliado por stats
	arsenal.invalidate_loadout()
	assert_true(bool(arsenal.apply_loadout(loadout, &"c_2")["refresh_weapons"]), "new character forces weapon refresh")
	assert_eq(arsenal.active_ranged().current_ammo, 7, "new character restores its own magazine")

	var boosted_stats := CombatStatsSnapshot.new()
	boosted_stats.apply({"magazine_size_mult": 1.5})
	arsenal.apply_combat_stats(boosted_stats)
	var boosted_mag: int = pistol.magazine_size + 3
	var boosted_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"mag_ammo": {&"pistol": boosted_mag},
		"reserve_ammo": {&"pistol": 20},
		"total_medicines": 2,
		"equipped_ranged_id": &"pistol",
	}
	arsenal.apply_loadout(boosted_loadout, &"c_3")
	assert_eq(arsenal.active_ranged().current_ammo, boosted_mag, "loadout rebuild preserves skill-boosted magazine ammo")


func _test_arsenal_secondary_slot_mods_and_slot_indices() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	assert_true(pistol != null, "pistol loaded")

	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([pistol], GameDataCatalog.load_melee_weapons())

	# Caso 1: slot primario vacío, pistola en slot 1 con mod_red_dot en key 1
	var secondary_only_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [1],
		"slot_mag_ammo": [9],
		"active_ranged_slot": 1,
		"equipped_ranged_id": &"pistol",
		"equipped_mod_ids_by_slot": {1: {0: &"mod_red_dot"}},
		"reserve_ammo": {&"pistol": 15},
	}
	arsenal.apply_loadout(secondary_only_loadout, &"c_sec")
	assert_eq(arsenal.active_ranged_index, 0, "compressed ranged_slots maps secondary slot 1 to index 0")
	assert_eq(arsenal.active_ranged().current_ammo, 9, "restores slot_mag_ammo for secondary-only loadout")
	assert_true(arsenal.active_slot_has_mod(&"mod_red_dot"), "resolves mod on secondary inventory slot 1")

	# Caso 2: dos armas idénticas en slot 0 y slot 1 con distinto cargador y activo slot 1
	var dual_pistol_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol", &"pistol"],
		"ranged_slot_indices": [0, 1],
		"slot_mag_ammo": [12, 4],
		"active_ranged_slot": 1,
		"equipped_ranged_id": &"pistol",
		"equipped_mod_ids_by_slot": {0: {}, 1: {0: &"mod_red_dot"}},
		"reserve_ammo": {&"pistol": 20},
	}
	arsenal.apply_loadout(dual_pistol_loadout, &"c_dual")
	assert_eq(arsenal.active_ranged_index, 1, "selects active_ranged_slot 1 even with duplicate weapon_id")
	assert_eq(arsenal.get_active_inventory_slot(), 1, "exposes mapped inventory slot index 1")
	assert_eq(arsenal.active_ranged().current_ammo, 4, "restores per-slot mag ammo for slot 1")
	assert_true(arsenal.active_slot_has_mod(&"mod_red_dot"), "reads mods from active slot 1")


func _test_arsenal_melee_slot_restriction() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([pistol], GameDataCatalog.load_melee_weapons())

	# Con 1 sola arma melee propia en inventario, cycle_melee() queda bloqueado
	var single_melee_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"melee_slot_weapon_ids": [&"combat_knife"],
		"mag_ammo": {&"pistol": 8},
		"reserve_ammo": {&"pistol": 16},
	}
	arsenal.apply_loadout(single_melee_loadout, &"c_melee_1")
	assert_eq(arsenal.melee_slots.size(), 1, "restricts melee_slots to single owned weapon")
	assert_eq(arsenal.active_melee().data.weapon_id, &"combat_knife", "equips owned combat knife")
	assert_false(arsenal.cycle_melee(), "blocks melee cycling when only 1 melee weapon is owned")

	# Recoger una segunda arma melee actualiza melee_slots incrementalmente sin resetear el cargador vivo
	arsenal.active_ranged().current_ammo = 5
	single_melee_loadout["melee_slot_weapon_ids"] = [&"combat_knife", &"machete"]
	var inc_res: Dictionary = arsenal.apply_loadout(single_melee_loadout, &"c_melee_1")
	assert_eq(arsenal.melee_slots.size(), 2, "incremental update adds newly looted melee weapon")
	assert_eq(arsenal.active_ranged().current_ammo, 5, "incremental melee update preserves live ranged mag ammo")
	assert_false(bool(inc_res["refresh_weapons"]), "keeps active equipped weapons until player cycles")
	assert_true(arsenal.cycle_melee(), "allows melee cycling once 2 melee weapons are owned")
	assert_eq(arsenal.active_melee().data.weapon_id, &"machete", "cycles to owned machete")


func _test_player_hud_emitter_throttling() -> void:
	var emitter := PlayerHudEmitterLogic.new()
	var hud_a: Array = [100, 100, 30, 60]
	var stance_a: Array = [false, false, true]

	# Primer snapshot distinto a vacío emite ambos
	var first: Dictionary = emitter.evaluate_updates(hud_a, stance_a, 0.016)
	assert_true(bool(first["emit_hud"]) and bool(first["emit_stance"]), "first snapshot emits both hud and stance")

	# Misma clave dentro de ventana de heartbeat se suprime
	var same: Dictionary = emitter.evaluate_updates([100, 100, 30, 60], [false, false, true], 0.05)
	assert_false(bool(same["emit_hud"]) or bool(same["emit_stance"]), "identical keys are suppressed before heartbeat")

	# Cambio solo de HUD emite únicamente HUD
	var hud_diff: Dictionary = emitter.evaluate_updates([95, 100, 30, 60], [false, false, true], 0.05)
	assert_true(bool(hud_diff["emit_hud"]), "changed hud key triggers hud emit")
	assert_false(bool(hud_diff["emit_stance"]), "unchanged stance key stays suppressed")

	# Al cruzar HEARTBEAT_SEC se fuerza emisión de ambos
	var heartbeat: Dictionary = emitter.evaluate_updates([95, 100, 30, 60], [false, false, true], 0.20)
	assert_true(bool(heartbeat["emit_hud"]) and bool(heartbeat["emit_stance"]), "heartbeat triggers full refresh")

	# force_next_emit y reset obligan emisión inmediata en el siguiente tick
	emitter.evaluate_updates([95, 100, 30, 60], [false, false, true], 0.01)
	emitter.force_next_emit()
	var forced: Dictionary = emitter.evaluate_updates([95, 100, 30, 60], [false, false, true], 0.0)
	assert_true(bool(forced["emit_hud"]) and bool(forced["emit_stance"]), "force_next_emit triggers immediate refresh")

	emitter.reset()
	var after_reset: Dictionary = emitter.evaluate_updates([95, 100, 30, 60], [false, false, true], 0.0)
	assert_true(bool(after_reset["emit_hud"]) and bool(after_reset["emit_stance"]), "reset clears cached keys for fresh emit")

	# evaluate_player_snapshot construye claves y payload desde estado puro
	var h := HealthLogic.new(120.0)
	h.current_hp = 85.0
	var s := StaminaLogic.new(100.0)
	s.current_stamina = 64.0
	var d := DodgeLogic.new()
	var a := PlayerArsenalLogic.new()
	a.setup(GameDataCatalog.load_ranged_weapons(), GameDataCatalog.load_melee_weapons())
	var snap: Dictionary = emitter.evaluate_player_snapshot(&"c1", h, s, d, a, true, false, true, 0.0)
	assert_true(bool(snap["emit_hud"]) and bool(snap["emit_stance"]), "player snapshot emits on first evaluation")
	assert_near(float(snap["current_hp"]), 85.0, 0.001, "player snapshot preserves hp")
	assert_true(bool(snap["is_aiming"]), "player snapshot preserves aiming state when ranged weapon active")
	assert_near(float(snap["reload_progress"]), 0.0, 0.001, "reload_progress starts at 0 when idle")
	assert_eq(int(snap["active_ranged_slot"]), 0, "reports active_ranged_slot index")
	var rw: RangedWeaponLogic = a.active_ranged()
	if rw != null:
		rw.current_ammo = maxi(0, rw.effective_magazine_size - 1)
		rw.start_reload(10)
		rw.step_with_reserve(rw.effective_reload_time * 0.5, 1.0, 10)
		var snap_reloading: Dictionary = emitter.evaluate_player_snapshot(&"c1", h, s, d, a, false, false, true, 0.016)
		assert_true(bool(snap_reloading["emit_hud"]), "reload progress change triggers immediate hud emit")
		assert_near(float(snap_reloading["reload_progress"]), 0.5, 0.06, "reports normalized reload_progress")


func _test_arsenal_unarmed_ranged_clears_slots() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([pistol], GameDataCatalog.load_melee_weapons())

	# 1) Equipa pistola inicialmente
	var equipped_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [10],
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"melee_slot_weapon_ids": [&"combat_knife"],
		"reserve_ammo": {&"pistol": 25},
	}
	arsenal.apply_loadout(equipped_loadout, &"c_unarmed")
	assert_true(arsenal.has_ranged_equipped(), "starts with pistol equipped")

	# 2) Desequipar todas las armas a distancia limpia ranged_slots sin dejar arma fantasma
	var unarmed_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [],
		"ranged_slot_indices": [],
		"slot_mag_ammo": [],
		"equipped_ranged_id": &"",
		"equipped_melee_id": &"combat_knife",
		"melee_slot_weapon_ids": [&"combat_knife"],
		"reserve_ammo": {},
	}
	var clear_res: Dictionary = arsenal.apply_loadout(unarmed_loadout, &"c_unarmed")
	assert_true(bool(clear_res["refresh_weapons"]), "unequipping all ranged triggers weapon refresh")
	assert_false(arsenal.has_ranged_equipped(), "has_ranged_equipped is false when no ranged weapon equipped")
	assert_true(arsenal.ranged_slots.is_empty(), "ranged_slots empties cleanly without phantom fallback")
	assert_true(arsenal.active_ranged() == null, "active_ranged returns null when unarmed")
	assert_eq(arsenal.get_active_inventory_slot(), -1, "active inventory slot is -1 when unarmed")
	assert_true(arsenal.get_active_mods().is_empty(), "get_active_mods returns empty dict when unarmed")
	# Los mods se buscan por ranura de inventario, nunca por posición en la lista de armas
	var mods_arsenal := PlayerArsenalLogic.new()
	mods_arsenal.setup([pistol], GameDataCatalog.load_melee_weapons())
	mods_arsenal.apply_loadout({
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [2],
		"equipped_mod_ids_by_slot": {0: {&"optic": &"red_dot"}},
	}, &"c_mods")
	assert_eq(mods_arsenal.get_active_inventory_slot(), 2, "active weapon maps to inventory slot 2")
	assert_true(mods_arsenal.get_active_mods().is_empty(), "mods of inventory slot 0 do not leak onto weapon in slot 2")
	assert_eq(arsenal.resolve_ranged_switch(0, 1), 0, "resolve_ranged_switch handles empty slots safely")
	assert_true(arsenal.active_melee() != null and arsenal.active_melee().data.weapon_id == &"combat_knife", "melee weapon remains equipped when unarmed")

	# 3) Re-equipar pistola reconstruye correctamente
	var re_res: Dictionary = arsenal.apply_loadout(equipped_loadout, &"c_unarmed")
	assert_true(bool(re_res["refresh_weapons"]), "re-equipping ranged triggers weapon refresh")
	assert_true(arsenal.has_ranged_equipped(), "has_ranged_equipped turns true after re-equipping")
	assert_eq(arsenal.active_ranged().data.weapon_id, &"pistol", "restores pistol cleanly after unarmed state")


func _test_arsenal_empty_melee_and_invalid_ranged_stay_empty() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([pistol], GameDataCatalog.load_melee_weapons())

	# 1) Loadout completo con arma a distancia inexistente y sin armas melee deja ambos vacíos
	var empty_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"nonexistent_rifle"],
		"ranged_slot_indices": [0],
		"equipped_ranged_id": &"",
		"equipped_melee_id": &"",
		"melee_slot_weapon_ids": [],
		"reserve_ammo": {},
	}
	arsenal.apply_loadout(empty_loadout, &"c_empty_1")
	assert_true(arsenal.ranged_slots.is_empty(), "invalid ranged ids leave ranged_slots empty without phantom fallback")
	assert_true(arsenal.active_ranged() == null, "active_ranged is null when ranged_slots only had invalid ids")
	assert_true(arsenal.melee_slots.is_empty(), "empty owned_melee_ids leaves melee_slots empty on full rebuild")
	assert_true(arsenal.active_melee() == null, "active_melee is null when melee_slots is empty")

	# 2) Equipa pistola + cuchillo, luego suelta el cuchillo en actualización incremental
	var armed_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol"],
		"ranged_slot_indices": [0],
		"slot_mag_ammo": [8],
		"equipped_ranged_id": &"pistol",
		"equipped_melee_id": &"combat_knife",
		"melee_slot_weapon_ids": [&"combat_knife"],
		"reserve_ammo": {&"pistol": 12},
	}
	arsenal.apply_loadout(armed_loadout, &"c_empty_melee")
	assert_eq(arsenal.melee_slots.size(), 1, "equips combat_knife before dropping melee")

	var drop_melee_loadout: Dictionary = armed_loadout.duplicate(true)
	drop_melee_loadout["equipped_melee_id"] = &""
	drop_melee_loadout["melee_slot_weapon_ids"] = []
	var drop_res: Dictionary = arsenal.apply_loadout(drop_melee_loadout, &"c_empty_melee")
	assert_true(bool(drop_res["refresh_weapons"]), "dropping last melee weapon requests weapon visual refresh")
	assert_true(arsenal.melee_slots.is_empty(), "incremental update clears melee_slots when owned_melee_ids becomes empty")
	assert_true(arsenal.active_melee() == null, "active_melee returns null after dropping all melee weapons")
	assert_eq(arsenal.active_melee_index, 0, "active_melee_index resets cleanly to 0 when empty")
	assert_false(arsenal.cycle_melee(), "cycle_melee returns false when melee_slots is empty")

	# 3) Volver a equipar un machete restaura melee_slots y solicita refresh
	var reequip_melee_loadout: Dictionary = armed_loadout.duplicate(true)
	reequip_melee_loadout["equipped_melee_id"] = &"machete"
	reequip_melee_loadout["melee_slot_weapon_ids"] = [&"machete"]
	var reequip_res: Dictionary = arsenal.apply_loadout(reequip_melee_loadout, &"c_empty_melee")
	assert_true(bool(reequip_res["refresh_weapons"]), "equipping melee from unarmed requests weapon refresh")
	assert_eq(arsenal.melee_slots.size(), 1, "restores single melee weapon after empty state")
	assert_eq(arsenal.active_melee().data.weapon_id, &"machete", "equips machete after empty melee state")

	# 4) ID melee inexistente tampoco crea fallback fantasma
	var invalid_melee_loadout: Dictionary = armed_loadout.duplicate(true)
	invalid_melee_loadout["equipped_melee_id"] = &"unknown_blade"
	invalid_melee_loadout["melee_slot_weapon_ids"] = [&"unknown_blade"]
	arsenal.apply_loadout(invalid_melee_loadout, &"c_empty_melee")
	assert_true(arsenal.melee_slots.is_empty(), "unknown melee id leaves melee_slots empty without combat_knife fallback")
	assert_true(arsenal.active_melee() == null, "active_melee is null when owned melee id is unknown")


func _test_player_locomotion_roster_state_and_save() -> void:
	# 1) PlayerLocomotionLogic: velocidad, sigilo y ruido de pasos
	var loco := PlayerLocomotionLogic.new()
	var walk_vel: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
		Vector3.FORWARD, false, false, false, 5.0, 2.8, 3.2, 8.0, 1.2
	)
	assert_near(walk_vel.length(), 6.0, 0.01, "applies mobility multiplier to walk")
	var sprint_vel: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
		Vector3.FORWARD, false, false, true, 5.0, 2.8, 3.2, 8.0, 1.25
	)
	assert_near(sprint_vel.length(), 10.0, 0.01, "applies mobility multiplier to sprint")

	assert_near(PlayerLocomotionLogic.compute_stealth_visibility(true, false, false), 0.55, 0.001, "crouch without light lowers visibility")
	assert_near(PlayerLocomotionLogic.compute_stealth_visibility(true, false, true), 0.78, 0.001, "flashlight raises crouch visibility")
	assert_near(PlayerLocomotionLogic.compute_stealth_visibility(false, true, false), 1.12, 0.001, "sprinting raises visibility")

	var first_step: float = loco.step_footstep_noise(0.1, true, 9.0, false, false, 0.5)
	assert_near(first_step, PlayerLocomotionLogic.SPRINT_NOISE_RADIUS * 0.5, 0.01, "sprint footstep noise scales with noise_mult")
	assert_near(loco.step_footstep_noise(0.1, true, 9.0, false, false, 0.5), -1.0, 0.001, "suppresses sprint footstep until interval expires")

	# 2) PlayerRosterStateLogic: relevo, stats y delta de max_hp
	var roster_state := PlayerRosterStateLogic.new()
	var health := HealthLogic.new(100.0)
	var stamina := StaminaLogic.new(100.0)
	var mods := CombatStatsSnapshot.new()
	var dodge := DodgeLogic.new()

	roster_state.apply_effective_stats_for_active(
		&"c_1", {"max_hp": 120.0, "max_stamina": 110.0, "dodge_cooldown": 1.8}, health, stamina, mods, dodge
	)
	assert_near(health.current_hp, 120.0, 0.01, "initializes active char to new max_hp")
	assert_near(dodge.cooldown_duration, 1.8, 0.01, "syncs dodge cooldown from mods")

	health.apply_damage(30.0, &"z")
	stamina.try_spend(25.0)
	roster_state.save_before_switch(&"c_1", health, stamina)
	assert_eq(roster_state.active_initialized_char_id, &"", "clears initialized marker on switch")

	roster_state.apply_effective_stats_for_active(
		&"c_2", {"max_hp": 90.0, "max_stamina": 80.0}, health, stamina, mods, dodge
	)
	assert_near(health.current_hp, 90.0, 0.01, "second char initializes full HP")

	roster_state.save_before_switch(&"c_2", health, stamina)
	roster_state.apply_effective_stats_for_active(
		&"c_1", {"max_hp": 130.0, "max_stamina": 110.0}, health, stamina, mods, dodge
	)
	assert_near(health.current_hp, 90.0, 0.01, "restores saved HP for c_1 on switch back")

	# 3) PlayerCombatSaveLogic: export / import roundtrip
	dodge.cooldown_remaining = 1.25
	var exported: Dictionary = PlayerCombatSaveLogic.export_state(
		&"c_1", Vector3(4.0, 0.1, -6.0), 0.5, 1.2, -0.3, true, false, stamina, dodge, health, roster_state
	)
	var restored_rs := PlayerRosterStateLogic.new()
	var restored_hp := HealthLogic.new(130.0)
	var restored_stam := StaminaLogic.new(110.0)
	var restored_dodge := DodgeLogic.new()
	var imp: Dictionary = PlayerCombatSaveLogic.apply_import_state(
		exported, &"c_1", -58.0, 54.0, restored_stam, restored_dodge, restored_hp, restored_rs
	)
	assert_true(bool(imp["has_position"]) and bool(imp["emit_vitals"]), "imports position and active vitals")
	assert_eq(imp["position"], Vector3(4.0, 0.1, -6.0), "restores exact player position")
	assert_true(bool(imp["is_crouching"]) and not bool(imp["flashlight_on"]), "restores crouch and flashlight flags")
	assert_near(restored_dodge.cooldown_remaining, 1.25, 0.01, "restores dodge cooldown remaining")
	assert_near(restored_hp.current_hp, 90.0, 0.01, "restores active member HP from char_vitals")
	assert_near(restored_stam.current_stamina, 85.0, 0.01, "restores active member stamina from char_vitals")
	assert_true(restored_rs.char_vitals.has(&"c_2"), "preserves inactive member vitals across save roundtrip")


func _test_combat_submodules_edge_cases() -> void:
	# 1) PlayerRosterStateLogic: filtro del activo en record_vitals_for_load_or_inactive, erase_member y delta max_hp en activo
	var rs := PlayerRosterStateLogic.new()
	rs.stats_cache[&"c_1"] = {"max_hp": 100.0}
	rs.loadout_cache[&"c_1"] = {"equipped_ranged_id": &"pistol"}
	rs.record_vitals_for_load_or_inactive(&"c_1", &"c_1", 44.0)
	assert_near(float((rs.char_vitals[&"c_1"] as Dictionary)["hp"]), 44.0, 0.01, "record_vitals_for_load_or_inactive caches HP before active char initialization")
	rs.active_initialized_char_id = &"c_1"
	rs.record_vitals_for_load_or_inactive(&"c_1", &"c_1", 12.0)
	assert_near(float((rs.char_vitals[&"c_1"] as Dictionary)["hp"]), 44.0, 0.01, "record_vitals_for_load_or_inactive ignores live active emissions after initialization")
	rs.active_initialized_char_id = &""
	rs.char_vitals.erase(&"c_1")
	rs.record_vitals_for_load_or_inactive(&"c_1", &"c_2", 62.0)
	assert_near(float((rs.char_vitals[&"c_2"] as Dictionary)["hp"]), 62.0, 0.01, "records inactive member HP")

	rs.stats_cache[&"c_2"] = {"max_hp": 90.0}
	rs.loadout_cache[&"c_2"] = {"equipped_ranged_id": &"shotgun"}
	rs.erase_member(&"c_2")
	assert_false(rs.char_vitals.has(&"c_2") or rs.stats_cache.has(&"c_2") or rs.loadout_cache.has(&"c_2"), "erase_member clears all member caches")

	var hp := HealthLogic.new(100.0)
	var stam := StaminaLogic.new(100.0)
	var mods := CombatStatsSnapshot.new()
	var dodge := DodgeLogic.new()
	rs.apply_effective_stats_for_active(&"c_1", {"max_hp": 100.0, "max_stamina": 100.0}, hp, stam, mods, dodge)
	hp.apply_damage(40.0, &"z") # hp.current_hp = 60
	rs.apply_effective_stats_for_active(&"c_1", {"max_hp": 130.0, "max_stamina": 80.0}, hp, stam, mods, dodge)
	assert_near(hp.current_hp, 90.0, 0.01, "live max_hp buff increases current_hp by delta")
	assert_near(stam.current_stamina, 80.0, 0.01, "clamps stamina when new max_stamina shrinks")

	# Fallback de stamina para inactivos sin entrada previa usa su stats_cache y no la del activo
	rs.stats_cache[&"c_inactive"] = {"max_hp": 100.0, "max_stamina": 145.0}
	rs.record_vitals_for_load_or_inactive(&"c_1", &"c_inactive", 70.0)
	var exp_vitals: Dictionary = rs.export_char_vitals(&"c_1", hp, stam)
	assert_near(float((exp_vitals["c_inactive"] as Dictionary)["stamina"]), 145.0, 0.01, "export_char_vitals uses inactive member stats_cache max_stamina fallback")
	var imp_rs := PlayerRosterStateLogic.new()
	imp_rs.stats_cache[&"c_inactive"] = {"max_hp": 100.0, "max_stamina": 135.0}
	imp_rs.import_char_vitals({"c_inactive": {"hp": 80.0}}, &"c_1", hp, stam)
	assert_near(float((imp_rs.char_vitals[&"c_inactive"] as Dictionary)["stamina"]), 135.0, 0.01, "import_char_vitals uses inactive member stats_cache max_stamina fallback")

	# 2) PlayerCombatSaveLogic: clamping de pitch, cooldown negativo y fallback de stamina
	var save_rs := PlayerRosterStateLogic.new()
	var save_hp := HealthLogic.new(100.0)
	var save_stam := StaminaLogic.new(100.0)
	var save_dodge := DodgeLogic.new()
	var edge_save: Dictionary = {
		"camera_pitch": 5.0,
		"dodge_cooldown_remaining": -3.0,
		"stamina": 33.5,
		"char_vitals": {},
	}
	var edge_imp: Dictionary = PlayerCombatSaveLogic.apply_import_state(
		edge_save, &"c_missing", -58.0, 54.0, save_stam, save_dodge, save_hp, save_rs
	)
	assert_false(bool(edge_imp["emit_vitals"]), "missing active char_vitals returns emit_vitals=false")
	assert_near(float(edge_imp["camera_pitch"]), deg_to_rad(54.0), 0.001, "clamps camera_pitch to max_pitch_deg")
	assert_near(save_dodge.cooldown_remaining, 0.0, 0.001, "clamps negative dodge cooldown to zero")
	assert_near(save_stam.current_stamina, 33.5, 0.01, "falls back to top-level stamina when char_vitals lacks entity")

	# 3) PlayerLocomotionLogic: normalización diagonal, precedencia de velocidad y reset al frenar
	var wish_diag: Vector3 = PlayerLocomotionLogic.compute_wish_dir(Vector3.FORWARD, Vector3.RIGHT, Vector2(1.0, 1.0))
	assert_near(wish_diag.length(), 1.0, 0.001, "diagonal wish_dir normalizes to unit length")

	var crouch_prio: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
		Vector3.FORWARD, true, true, true, 5.0, 2.8, 3.2, 8.0, 1.0
	)
	assert_near(crouch_prio.length(), 2.8, 0.01, "crouch speed takes precedence over aiming and sprinting")
	var aim_prio: Vector3 = PlayerLocomotionLogic.compute_target_velocity(
		Vector3.FORWARD, false, true, true, 5.0, 2.8, 3.2, 8.0, 1.0
	)
	assert_near(aim_prio.length(), 3.2, 0.01, "aiming speed takes precedence over sprinting")

	var loco := PlayerLocomotionLogic.new()
	assert_true(loco.step_footstep_noise(0.1, false, 4.0, false, false, 1.0) > 0.0, "first walk step emits footstep noise")
	assert_near(loco.step_footstep_noise(0.05, false, 0.0, false, false, 1.0), -1.0, 0.001, "idle suppresses noise and resets timers")
	assert_true(loco.step_footstep_noise(0.05, false, 4.0, false, false, 1.0) > 0.0, "post-idle movement emits immediately due to reset")

	# 4) PlayerArsenalLogic: clamp negativo en reserva y wrap-around hacia adelante
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	var rifle: RangedWeaponData = ranged_map.get(&"assault_rifle", null) as RangedWeaponData
	var arsenal := PlayerArsenalLogic.new()
	arsenal.setup([pistol, rifle], GameDataCatalog.load_melee_weapons())
	arsenal.set_reserve(&"pistol", -10)
	assert_eq(arsenal.get_reserve(&"pistol"), 0, "set_reserve clamps negative values to 0")
	arsenal.active_ranged_index = 1
	assert_eq(arsenal.resolve_ranged_switch(-1, 1), 0, "cycle_delta +1 wraps from last slot to 0")


func _test_shared_core_weapon_and_loadout_utils() -> void:
	# 1) RangedWeaponData.compute_effective_stats coincide con los mods aplicados
	var pistol: RangedWeaponData = GameDataCatalog.load_ranged_weapon_map().get(&"pistol", null) as RangedWeaponData
	var mod_ext: WeaponModData = GameDataCatalog.load_weapon_mod_map().get(&"mod_mag_extended", null) as WeaponModData
	assert_true(pistol != null and mod_ext != null, "pistol and extended mag mod load from catalog")
	if pistol != null and mod_ext != null:
		var eff: Dictionary = pistol.compute_effective_stats([mod_ext], false)
		assert_eq(int(eff["magazine_size"]), pistol.magazine_size + mod_ext.magazine_size_bonus, "RangedWeaponData applies magazine mod bonus")

	# 2) CombatStatsSnapshot, RangedWeaponRuntime y CombatBallisticsUtils
	var snap := CombatStatsSnapshot.new()
	snap.apply({
		"ranged_damage_mult": 1.25,
		"ranged_category_damage_mult": {2: 1.4},
		"ranged_category_fire_rate_mult": {5: 1.25},
		"ranged_category_magazine_mult": {4: 1.25},
		"ranged_category_range_mult": {0: 1.22},
		"ranged_category_pellets_bonus": {0: 3},
		"ranged_category_headshot_mult": {1: 1.30},
		"ranged_category_pierce_count": {4: 2, 1: 3},
		"noise_mult": 0.01,
	})
	assert_near(snap.get_ranged_damage_mult(2), 1.4, 0.001, "category damage mult overrides generic ranged mult")
	assert_near(snap.get_ranged_damage_mult(4), 1.25, 0.001, "falls back to generic ranged damage mult")
	assert_near(snap.get_fire_rate_mult(5), 1.25, 0.001, "resolves category fire_rate_mult")
	assert_near(snap.get_magazine_size_mult(4), 1.25, 0.001, "resolves category magazine_size_mult")
	assert_near(snap.get_max_range_mult(0), 1.22, 0.001, "resolves category max_range_mult")
	assert_eq(snap.get_pellets_bonus(0), 3, "resolves shotgun pellets_bonus")
	assert_near(snap.get_headshot_damage_mult(1), 1.30, 0.001, "resolves sniper headshot_damage_mult")
	assert_eq(snap.get_pierce_count(4), 2, "resolves rifle pierce count")
	assert_eq(snap.get_pierce_count(2), 0, "pistol has 0 pierce by default")
	assert_near(snap.get_effective_noise_mult(), 0.05, 0.001, "clamps minimum noise mult cleanly")

	var rt := RangedWeaponRuntime.new()
	rt.apply_effective_stats({"damage": 30.0, "fire_rate": 10.0, "magazine_size": 20, "max_range": 100.0})
	rt.apply_character_multipliers(1.20, 1.25, 1.15)
	assert_near(rt.effective_fire_rate, 12.0, 0.01, "applies character fire_rate_mult")
	assert_eq(rt.effective_magazine_size, 25, "applies character magazine_size_mult")
	assert_near(rt.effective_max_range, 115.0, 0.01, "applies character max_range_mult")
	rt.apply_effective_stats({"damage": 35.0, "fire_rate": 10.0, "magazine_size": 20, "max_range": 100.0})
	assert_eq(rt.effective_magazine_size, 25, "preserves character multipliers after mod recalculation")

	var hp_adj: Dictionary = CombatStatsSnapshot.apply_max_hp_delta(130.0, 70.0, 100.0)
	assert_near(float(hp_adj["current_hp"]), 100.0, 0.01, "max_hp increase adds delta to current_hp")
	assert_near(float(hp_adj["max_hp"]), 130.0, 0.01, "updates max_hp cleanly")

	var flat_dir: Vector3 = CombatBallisticsUtils.compute_gravity_compensated_direction(Vector3.ZERO, Vector3(0.0, 0.0, -68.0))
	assert_true(flat_dir.y > 0.02 and flat_dir.z < -0.9, "crossbow compensation aims slightly upward over long distance")
	assert_true(
		CombatBallisticsUtils.add_spread_jitter(Vector3(0.0, 0.0, -2.0), 0.0, 1.0, 0.0).is_equal_approx(Vector3.FORWARD),
		"zero spread jitter normalizes direction without deviation"
	)
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 4242
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 4242
	var jit_a: Vector3 = CombatBallisticsUtils.add_spread_jitter(Vector3.FORWARD, 0.08, 1.0, 0.0, 0.5, rng_a)
	var jit_b: Vector3 = CombatBallisticsUtils.add_spread_jitter(Vector3.FORWARD, 0.08, 1.0, 0.0, 0.5, rng_b)
	assert_true(jit_a.is_equal_approx(jit_b), "seeded add_spread_jitter is deterministic")
	assert_near(jit_a.length(), 1.0, 0.001, "add_spread_jitter returns normalized direction")
	assert_true(jit_a.dot(Vector3.FORWARD) > 0.95, "add_spread_jitter stays near forward cone")

	# 3) LoadoutSnapshotUtils
	var sample_loadout: Dictionary = {
		"ranged_slot_weapon_ids": [&"pistol", &"shotgun"],
		"ranged_slot_indices": [0, 1],
		"active_ranged_slot": 1,
		"equipped_mod_ids_by_slot": {0: {}, 1: {1: &"mod_choke"}},
		"slot_mag_ammo": [10, 4],
		"slot_effective_stats": [{}, {"damage": 95.0}],
		"reserve_ammo": {&"shotgun": 18},
		"total_medicines": 4,
	}
	var sel: Dictionary = LoadoutSnapshotUtils.resolve_active_ranged_selection(sample_loadout, &"shotgun")
	assert_eq(int(sel["list_idx"]), 1, "resolves active shotgun slot index")
	assert_eq((sel["mods"] as Dictionary).get(1, &""), &"mod_choke", "resolves mods for active slot")
	assert_eq(LoadoutSnapshotUtils.resolve_slot_mag_ammo(sample_loadout, int(sel["list_idx"]), &"shotgun", 0), 4, "resolves slot mag ammo")
	assert_eq(LoadoutSnapshotUtils.resolve_total_medicines(sample_loadout, 0), 4, "resolves total medicines")


func _test_projectile_flag_and_entity_actor_contract() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var crossbow: RangedWeaponData = ranged_map.get(&"crossbow", null) as RangedWeaponData
	var pistol: RangedWeaponData = ranged_map.get(&"pistol", null) as RangedWeaponData
	assert_true(crossbow != null and crossbow.uses_projectile, "crossbow declares uses_projectile=true")
	assert_true(pistol != null and not pistol.uses_projectile, "hitscan pistol declares uses_projectile=false")
	if crossbow != null:
		assert_true(bool(crossbow.to_runtime_base_stats().get("uses_projectile", false)), "base stats dictionary propagates uses_projectile")

	var bare_node := Node3D.new()
	assert_false(EntityTags.is_actor_dead(bare_node), "bare Node3D defaults to alive in actor contract")
	assert_near(EntityTags.get_actor_stealth_visibility(bare_node), 1.0, 0.001, "bare Node3D defaults to 1.0 stealth visibility")
	assert_true(EntityTags.get_actor_aim_forward(bare_node).is_equal_approx(Vector3.FORWARD), "bare Node3D falls back to -global_basis.z aim forward")

	var player_stub := PlayerCombatController.new()
	player_stub.stealth_visibility_mult = 0.55
	player_stub.aim_forward_dir = Vector3.RIGHT
	assert_false(EntityTags.is_actor_dead(player_stub), "unmounted player controller reports alive via contract")
	assert_near(EntityTags.get_actor_stealth_visibility(player_stub), 0.55, 0.001, "reads stealth_visibility_mult via EntityTags contract")
	assert_true(EntityTags.get_actor_aim_forward(player_stub).is_equal_approx(Vector3.RIGHT), "reads aim_forward_dir via EntityTags contract")
	bare_node.free()
	player_stub.free()


func _test_hud_feedback_logic() -> void:
	var fb := HudFeedbackLogic.new()

	# Cambio de personaje inicializa la referencia sin disparar falsa viñeta de daño
	fb.record_vitals(&"p1", 100.0, 100.0)
	assert_near(fb.hit_vignette_alpha, 0.0, 0.001, "initial vitals do not spike hit vignette")
	fb.record_vitals(&"p2", 40.0, 100.0)
	assert_near(fb.hit_vignette_alpha, 0.0, 0.001, "switching character resets baseline without damage vignette")

	# Caída de vida en el mismo personaje activa viñeta y rampa de baja salud (<35%)
	fb.record_vitals(&"p2", 17.5, 100.0)
	assert_near(fb.hit_vignette_alpha, 1.0, 0.001, "HP drop on active character triggers full damage vignette")
	assert_near(fb.low_hp_intensity, 0.5, 0.01, "low_hp_intensity scales linearly below 35% HP")

	# Daño propio o de compañero no genera hitmarker; impacto y baja dentro de ventana sí
	assert_false(fb.record_damage(&"p2", 15.0, &"p2", 1000), "ignores self-damage for hitmarker")
	assert_false(fb.record_damage(&"z1", 20.0, &"companion_1", 1000), "ignores non-active shooter damage")
	assert_true(fb.record_damage(&"z1", 25.0, &"p2", 1000), "records active player hit")
	assert_true(fb.record_kill_confirmed(&"z1", 25.0, true, 1050), "confirms kill within target window")
	assert_true(fb.hit_killed, "marks hit_killed on confirmed kill")
	assert_false(fb.record_kill_confirmed(&"z_other", 25.0, true, 1500), "rejects expired kill outside windows")

	# El paso por frame decae flash/bloom, limpia hit_killed al apagarse y gira recarga solo al recargar
	assert_true(fb.step(0.5, true), "step reports reticle dirty while feedback or reload active")
	assert_false(fb.hit_killed, "clears hit_killed once hit_flash decays to 0")
	assert_true(fb.reload_spin > 0.0, "advances reload_spin while reloading")
	assert_true(fb.hit_vignette_alpha < 1.0, "decays hit_vignette_alpha over time")


func _test_hud_radial_menu_logic() -> void:
	assert_eq(HudRadialMenuLogic.map_player_command(&"reload"), &"reload", "routes player combat command")
	assert_eq(HudRadialMenuLogic.map_player_command(&"open_inventory"), &"", "leaves system command for UI router")

	var empty_cats: Array[Dictionary] = HudRadialMenuLogic.build_categories(
		{"ranged": [], "melee_count": 1},
		[],
		EntityTags.ORDER_FOLLOW,
		false,
		0,
		false,
		false
	)
	assert_eq(empty_cats.size(), 4, "builds all 4 radial categories")
	var empty_weapons: Array = empty_cats[0]["items"] as Array
	assert_eq(empty_weapons.size(), 1, "hides melee_cycle when melee_count <= 1")
	assert_false(bool((empty_weapons[0] as Dictionary)["enabled"]), "disables reload when no ranged weapon equipped")
	var empty_tactical: Array = empty_cats[1]["items"] as Array
	assert_false(bool((empty_tactical[0] as Dictionary)["enabled"]), "disables medkit item when count is 0")
	var empty_system: Array = empty_cats[3]["items"] as Array
	assert_false(bool((empty_system[2] as Dictionary)["enabled"]), "disables stash item when out of range")

	var full_cats: Array[Dictionary] = HudRadialMenuLogic.build_categories(
		{
			"ranged": [{"slot_idx": 0, "weapon_id": &"pistol", "name": "Pistola", "ammo": 9, "reserve": 18, "active": true}],
			"melee_count": 2,
			"melee_id": &"machete",
			"melee_name": "Machete",
			"medkits": 2,
			"flashlight_on": true,
			"is_crouching": true,
		},
		[{"id": &"comp_2", "name": "Elena"}],
		EntityTags.ORDER_STEALTH,
		true,
		0,
		false,
		false
	)
	var full_weapons: Array = full_cats[0]["items"] as Array
	assert_eq(full_weapons.size(), 3, "includes ranged slot, reload, and melee_cycle when melee_count > 1")
	var full_squad: Array = full_cats[2]["items"] as Array
	assert_eq(StringName((full_squad[3] as Dictionary)["payload"]), &"comp_2", "adds switch_companion target from companions list")
	var full_system: Array = full_cats[3]["items"] as Array
	assert_true(bool((full_system[2] as Dictionary)["enabled"]), "enables stash item when in range")


func _test_action_rules_dodge_and_reload_locomotion() -> void:
	# 1) Sprint bloqueado al recargar, apuntar, agachado, esquivando o quieto
	assert_true(PlayerLocomotionLogic.can_sprint(true, false, false, false, false, Vector3.FORWARD), "allows sprint when moving freely")
	assert_false(PlayerLocomotionLogic.can_sprint(true, false, false, false, true, Vector3.FORWARD), "blocks sprint while reloading")
	assert_false(PlayerLocomotionLogic.can_sprint(true, true, false, false, false, Vector3.FORWARD), "blocks sprint while aiming")
	assert_false(PlayerLocomotionLogic.can_sprint(true, false, true, false, false, Vector3.FORWARD), "blocks sprint while crouching")
	assert_false(PlayerLocomotionLogic.can_sprint(true, false, false, true, false, Vector3.FORWARD), "blocks sprint while dodging")
	assert_false(PlayerLocomotionLogic.can_sprint(true, false, false, false, false, Vector3.ZERO), "blocks sprint without movement input")

	# 2) Dodge sin dirección retrocede hacia atrás respecto a la cámara
	var cam_back: Vector3 = PlayerLocomotionLogic.resolve_dodge_fallback_dir(Vector3.FORWARD, Vector3.LEFT)
	assert_true(cam_back.is_equal_approx(Vector3.BACK), "dodge fallback retreats opposite to camera forward")
	var vis_back: Vector3 = PlayerLocomotionLogic.resolve_dodge_fallback_dir(Vector3.ZERO, Vector3.LEFT)
	assert_true(vis_back.is_equal_approx(Vector3.RIGHT), "dodge fallback falls back to opposite visual forward when camera dir zero")

	# 3) Intención primaria: bloqueo por dodge, espera al recargar con aim, cancelación por melee sin aim
	var dodge_block: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(true, true, false, true, true, true, true)
	assert_eq(int(dodge_block["intent"]), PlayerActionRulesLogic.PrimaryIntent.NONE, "blocks ranged/melee during dodge")
	assert_false(bool(dodge_block["cancel_reload"]), "dodge check does not cancel reload")

	var wait_reload: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(false, false, true, true, true, true, true)
	assert_eq(int(wait_reload["intent"]), PlayerActionRulesLogic.PrimaryIntent.NONE, "holding aim while reloading ignores click without accidental melee")
	assert_false(bool(wait_reload["cancel_reload"]), "holding aim while reloading does not cancel reload")

	var melee_cancel: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(false, false, true, false, true, true, true)
	assert_eq(int(melee_cancel["intent"]), PlayerActionRulesLogic.PrimaryIntent.MELEE, "melee attack executes while reloading without aim")
	assert_true(bool(melee_cancel["cancel_reload"]), "melee attack cancels active reload")

	var no_melee_wait: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(false, false, true, false, true, false, true)
	assert_eq(int(no_melee_wait["intent"]), PlayerActionRulesLogic.PrimaryIntent.NONE, "without melee equipped does not strike while reloading")
	assert_false(bool(no_melee_wait["cancel_reload"]), "without melee equipped does not cancel reload")

	var normal_fire: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(false, true, false, true, true, true, true)
	assert_eq(int(normal_fire["intent"]), PlayerActionRulesLogic.PrimaryIntent.RANGED, "aiming without reload fires ranged")
	assert_false(bool(normal_fire["cancel_reload"]), "normal ranged fire sets cancel_reload=false")

	var unarmed_melee: Dictionary = PlayerActionRulesLogic.resolve_primary_intent(false, false, false, true, false, true, true)
	assert_eq(int(unarmed_melee["intent"]), PlayerActionRulesLogic.PrimaryIntent.MELEE, "allows melee even if aim held when no ranged weapon equipped")


func _test_optic_fov_bipod_and_spread_sampling() -> void:
	var ranged_map: Dictionary = GameDataCatalog.load_ranged_weapon_map()
	var mod_map: Dictionary = GameDataCatalog.load_weapon_mod_map()
	var rifle: RangedWeaponData = ranged_map.get(&"assault_rifle", null) as RangedWeaponData
	var scope_4x: WeaponModData = mod_map.get(&"mod_scope_4x", null) as WeaponModData
	var bipod: WeaponModData = mod_map.get(&"mod_bipod", null) as WeaponModData
	assert_true(rifle != null and scope_4x != null and bipod != null, "rifle, 4x scope, and bipod load from catalog")

	if rifle != null and scope_4x != null:
		var eff_scope: Dictionary = rifle.compute_effective_stats([scope_4x], false)
		var weapon := RangedWeaponLogic.new(rifle)
		weapon.apply_mod_stats(eff_scope)
		assert_near(weapon.effective_aim_fov, float(eff_scope["aim_fov"]), 0.01, "RangedWeaponLogic stores optic aim_fov")
		assert_true(weapon.effective_aim_fov < rifle.aim_fov - 5.0, "4x scope tightens effective aim_fov")

		var cam := CombatCameraLogic.new()
		cam.apply_weapon_profile(weapon.data, weapon.effective_aim_fov)
		for _i: int in 40:
			cam.step(0.05, true)
		assert_near(cam.get_fov(), weapon.effective_aim_fov, 0.5, "CombatCameraLogic zooms to effective optic aim_fov")

	if rifle != null and bipod != null:
		var eff_mov: Dictionary = rifle.compute_effective_stats([bipod], false)
		var eff_stat: Dictionary = rifle.compute_effective_stats([bipod], true)
		var bipod_weapon := RangedWeaponLogic.new(rifle)
		bipod_weapon.apply_mod_stats(eff_mov)

		var mov_spread: float = bipod_weapon.get_spread_rad(1.0, false)
		var stat_spread: float = bipod_weapon.get_spread_rad(1.0, true)
		assert_true(stat_spread < mov_spread, "bipod reduces spread when stationary")
		assert_near(
			rad_to_deg(stat_spread),
			float(eff_stat["spread_deg"]),
			0.01,
			"stationary bipod spread matches compute_effective_stats(is_stationary=true)"
		)

		var mov_recoil: float = bipod_weapon.get_effective_recoil_kick(1.0, false)
		var stat_recoil: float = bipod_weapon.get_effective_recoil_kick(1.0, true)
		assert_true(stat_recoil < mov_recoil, "bipod reduces recoil when stationary")
		assert_near(
			stat_recoil,
			float(eff_stat["recoil_kick"]),
			0.01,
			"stationary bipod recoil matches compute_effective_stats(is_stationary=true)"
		)

	assert_true(PlayerLocomotionLogic.is_stationary(0.0, false, Vector2.ZERO), "zero speed without dodge/input counts as stationary")
	assert_false(PlayerLocomotionLogic.is_stationary(1.5, false, Vector2.ZERO), "moving above threshold is not stationary")
	assert_false(PlayerLocomotionLogic.is_stationary(0.0, true, Vector2.ZERO), "dodging is not stationary")
	assert_false(PlayerLocomotionLogic.is_stationary(0.0, false, Vector2.RIGHT), "active move input is not stationary")

	assert_true(
		CombatBallisticsUtils.sample_spread_offsets(0.0).is_equal_approx(Vector2.ZERO),
		"zero spread returns zero offset"
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var sum_r: float = 0.0
	var max_r: float = 0.0
	for _i: int in 250:
		var off: Vector2 = CombatBallisticsUtils.sample_spread_offsets(0.2, rng)
		var r: float = off.length()
		sum_r += r
		max_r = maxf(max_r, r)
	var mean_r: float = sum_r / 250.0
	assert_true(max_r <= 0.2001, "spread sample offsets stay within spread_rad cone")
	assert_true(mean_r > 0.115, "sqrt disk sampling avoids center clustering (expected ~2/3 of 0.2)")


func _test_combat_stats_snapshot_body_spread_and_post_dodge() -> void:
	var snap := CombatStatsSnapshot.new()
	snap.apply({
		"body_damage_mult": 1.0,
		"ranged_category_body_mult": {RangedWeaponData.WeaponCategory.SMG: 1.98},
		"spread_mult": 1.0,
		"ranged_category_spread_mult": {RangedWeaponData.WeaponCategory.SHOTGUN: 1.85},
		"post_dodge_damage_mult": 1.10,
		"post_dodge_empower_shots": 0,
	})
	assert_near(snap.get_body_damage_mult(RangedWeaponData.WeaponCategory.SMG), 1.98, 0.001, "returns SMG category body_damage_mult")
	assert_near(snap.get_body_damage_mult(RangedWeaponData.WeaponCategory.PISTOL), 1.0, 0.001, "falls back to base body_damage_mult for other categories")
	assert_near(snap.get_spread_mult(RangedWeaponData.WeaponCategory.SHOTGUN), 1.85, 0.001, "returns Shotgun spread_mult")
	assert_near(snap.get_spread_mult(RangedWeaponData.WeaponCategory.ASSAULT_RIFLE), 1.0, 0.001, "falls back to base spread_mult for other categories")
	assert_eq(snap.get_resolved_post_dodge_shots(), 1, "post_dodge_damage_mult without explicit empower shots defaults to 1 retaliation shot")

	snap.apply({"post_dodge_damage_mult": 0.40, "post_dodge_empower_shots": 2})
	assert_eq(snap.get_resolved_post_dodge_shots(), 2, "explicit post_dodge_empower_shots overrides default 1")
	snap.apply({"post_dodge_damage_mult": 0.0, "post_dodge_empower_shots": 0})
	assert_eq(snap.get_resolved_post_dodge_shots(), 0, "zero post_dodge_damage_mult resolves to 0 empowered shots")

	snap.apply({
		"damage_reduction": 0.20,
		"not_sprinting_dr_pct": 0.15,
		"sprint_dodge_dr_pct": 0.30,
		"melee_incoming_dr_pct": 0.25,
		"interruption_resistance": 0.40,
	})
	# Idle ranged hit: 1 - (0.80 * 0.85) = 0.32 -> 100 * 0.68 = 68
	assert_near(snap.compute_effective_damage_reduction(false, false), 0.32, 0.001, "idle ranged hit combines base + not_sprinting_dr_pct multiplicatively")
	assert_near(snap.compute_mitigated_damage(100.0, false, false), 68.0, 0.01, "mitigates idle ranged hit cleanly")
	# Sprinting melee hit: 1 - (0.80 * 0.70 * 0.75) = 0.58 -> 100 * 0.42 = 42
	assert_near(snap.compute_effective_damage_reduction(true, true), 0.58, 0.001, "sprinting melee hit combines base + sprint_dodge_dr_pct + melee_incoming_dr_pct")
	assert_near(snap.compute_mitigated_damage(100.0, true, true), 42.0, 0.01, "mitigates sprinting melee hit cleanly")
	assert_near(snap.get_stagger_scale(), 0.60, 0.001, "stagger scale reflects interruption_resistance")

	snap.apply({"damage_reduction": 0.60, "sprint_dodge_dr_pct": 0.50, "melee_incoming_dr_pct": 0.50})
	assert_near(snap.compute_effective_damage_reduction(true, true), 0.70, 0.001, "combined DR respects 70% cap")


func _test_shared_ranged_shot_prep_and_dispatch() -> void:
	var rt := RangedWeaponRuntime.new()
	rt.configure({
		"damage": 40.0,
		"fire_rate": 4.0,
		"spread_deg": 0.01,
		"magazine_size": 10,
		"max_range": 90.0,
	}, {}, true)
	rt.current_ammo = 2 # <= 35% tras disparar simulando baja carga
	rt.post_reload_shots_remaining = 1

	var snap := CombatStatsSnapshot.new()
	snap.apply({
		"ranged_damage_mult": 1.25,
		"ranged_category_pellets_bonus": {RangedWeaponData.WeaponCategory.SHOTGUN: 2},
		"ranged_category_pierce_count": {RangedWeaponData.WeaponCategory.SHOTGUN: 1},
		"post_reload_damage_mult": 0.20,
		"low_mag_damage_mult": 0.15,
	})

	var params: Dictionary = CombatBallisticsUtils.prepare_ranged_shot_params(
		rt,
		snap,
		RangedWeaponData.WeaponCategory.SHOTGUN,
		6,
		false,
		0.85,
		0.10,
		0.03
	)
	# 40 * 1.25 * (1.0 + 0.10 + 0.20 + 0.15) * 0.85 = 50 * 1.45 * 0.85 = 61.625
	assert_near(float(params["damage"]), 61.625, 0.01, "prepare_ranged_shot_params combines empower, low-mag, bonus and scale")
	assert_eq(rt.post_reload_shots_remaining, 0, "prepare_ranged_shot_params consumes one post-reload empower charge")
	assert_eq(int(params["pellet_count"]), 8, "prepare_ranged_shot_params includes category pellet bonus")
	assert_eq(int(params["pierce_count"]), 1, "prepare_ranged_shot_params resolves category pierce count")
	assert_near(float(params["spread_rad"]), deg_to_rad(0.03), 0.0001, "prepare_ranged_shot_params enforces min_spread_deg")

	var shot_events: Array[Dictionary] = []
	var proj_events: Array[Dictionary] = []
	var shot_cb := func(sid: StringName, origin: Vector3, dir: Vector3, wid: StringName, max_r: float, dmg: float, rem: int) -> void:
		shot_events.append({"sid": sid, "origin": origin, "dir": dir, "wid": wid, "max_r": max_r, "dmg": dmg, "rem": rem})
	var proj_cb := func(sid: StringName, origin: Vector3, dir: Vector3, wid: StringName, dmg: float, max_r: float, _ex: Array[RID]) -> void:
		proj_events.append({"sid": sid, "origin": origin, "dir": dir, "wid": wid, "dmg": dmg, "max_r": max_r})
	EventBus.shot_fired.connect(shot_cb)
	EventBus.projectile_spawn_requested.connect(proj_cb)

	var empty_rids: Array[RID] = []
	CombatBallisticsUtils.dispatch_projectile_shot(
		&"p_shared", Vector3(1.0, 1.5, 0.0), Vector3.FORWARD, &"crossbow", 75.0, 60.0, 2, empty_rids
	)
	assert_eq(shot_events.size(), 1, "dispatch_projectile_shot emits shot_fired once")
	assert_eq(proj_events.size(), 1, "dispatch_projectile_shot emits projectile_spawn_requested once")
	if shot_events.size() == 1:
		assert_eq(int(shot_events[0]["rem"]), 3, "dispatch_projectile_shot passes 1 + pierce_count to shot_fired")

	shot_events.clear()
	CombatBallisticsUtils.fire_hitscan_pellet(
		null, Vector3.ZERO, Vector3.FORWARD, params, empty_rids, &"p_shared", &"shotgun", snap, true
	)
	CombatBallisticsUtils.fire_hitscan_pellet(
		null, Vector3.ZERO, Vector3.FORWARD, params, empty_rids, &"p_shared", &"shotgun", snap, false
	)
	assert_eq(shot_events.size(), 1, "multi-pellet fire_hitscan_pellet emits shot_fired strictly once when gated on first pellet")

	EventBus.shot_fired.disconnect(shot_cb)
	EventBus.projectile_spawn_requested.disconnect(proj_cb)




