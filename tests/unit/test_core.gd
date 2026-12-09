class_name TestCore
extends TestCaseBase


func run() -> void:
	_test_id_generator_and_persistence()
	_test_sim_lod_and_hysteresis()
	_test_player_input_frame_serialization()
	_test_math_utils()
	_test_companion_order_contract()
	_test_steering_nav_utils()
	_test_game_settings_and_clamping()
	_test_humanoid_motion_driver()
	_test_signal_binder()
	_test_input_actions_registration()


func _test_id_generator_and_persistence() -> void:
	var gen := IdGenerator.new()
	var id1: StringName = gen.next_id(&"mutant")
	var id2: StringName = gen.next_id(&"mutant")
	assert_eq(id1, &"mutant_000001", "first sequential mutant id")
	assert_eq(id2, &"mutant_000002", "second sequential mutant id")
	assert_true(IdGenerator.is_valid_id(id1), "valid id format")
	assert_eq(IdGenerator.get_prefix(id1), &"mutant", "extracts prefix")

	var snapshot: Dictionary = gen.export_counters()
	var restored := IdGenerator.new()
	restored.import_counters(snapshot)
	assert_eq(restored.next_id(&"mutant"), &"mutant_000003", "continues without collision after restore")


func _test_sim_lod_and_hysteresis() -> void:
	assert_eq(SimLod.compute_tier(100.0, 900.0, 8100.0), SimLod.Tier.NEAR, "near tier")
	assert_eq(SimLod.compute_tier(2500.0, 900.0, 8100.0), SimLod.Tier.MID, "mid tier")
	assert_eq(SimLod.compute_tier(10000.0, 900.0, 8100.0), SimLod.Tier.FAR, "far tier")

	# Histéresis evita cambio en el borde exacto
	assert_eq(
		SimLod.compute_tier_with_hysteresis(SimLod.Tier.NEAR, 31.5, 30.0, 90.0, 3.0),
		SimLod.Tier.NEAR,
		"hysteresis holds NEAR inside margin"
	)
	assert_eq(
		SimLod.compute_tier_with_hysteresis(SimLod.Tier.NEAR, 34.0, 30.0, 90.0, 3.0),
		SimLod.Tier.MID,
		"transitions to MID past margin"
	)
	assert_near(SimLod.flat_distance_sq(Vector3(1.0, 9.0, 2.0), Vector3(4.0, -3.0, 6.0)), 25.0, 0.001, "flat_distance_sq ignores Y")
	assert_near(SimLod.flat_distance(Vector3(1.0, 9.0, 2.0), Vector3(4.0, -3.0, 6.0)), 5.0, 0.001, "flat_distance computes 2D XZ distance")


func _test_player_input_frame_serialization() -> void:
	var frame := PlayerInputFrame.new()
	frame.move_axes = Vector2(3.0, 4.0)
	frame.aim = true
	frame.primary_pressed = true
	frame.dodge_pressed = true
	frame.weapon_slot_requested = 1
	frame.sanitize()
	assert_near(frame.move_axes.length(), 1.0, 0.001, "move axes clamped to unit vector")

	var restored: PlayerInputFrame = PlayerInputFrame.from_dict(frame.to_dict())
	assert_true(restored.aim, "preserves aim flag")
	assert_true(restored.primary_pressed, "preserves primary attack press")
	assert_true(restored.dodge_pressed, "preserves dodge press")
	assert_eq(restored.weapon_slot_requested, 1, "preserves weapon slot")


func _test_math_utils() -> void:
	var d: float = MathUtils.damp_float(0.0, 10.0, 10.0, 0.1)
	assert_true(d > 5.0 and d < 10.0, "framerate-independent damping approaches target")
	assert_eq(MathUtils.flat_direction(Vector3(0.0, 5.0, 0.0)), Vector3.ZERO, "vertical vector projects to zero")
	var v := Vector3(1.5, -2.0, 3.25)
	var v_arr: Array[float] = MathUtils.vec3_to_array(v)
	assert_eq(v_arr.size(), 3, "vec3_to_array produces 3 components")
	assert_true(MathUtils.array_to_vec3(v_arr, Vector3.ZERO).is_equal_approx(v), "array_to_vec3 roundtrips Vector3")
	var fb := Vector3(9.0, 8.0, 7.0)
	assert_true(MathUtils.array_to_vec3([1.0], fb).is_equal_approx(fb), "array_to_vec3 returns fallback for short array")
	assert_true(MathUtils.array_to_vec3(null, fb).is_equal_approx(fb), "array_to_vec3 returns fallback for non-array")


func _test_companion_order_contract() -> void:
	assert_eq(EntityTags.ORDER_CYCLE.size(), 3, "ORDER_CYCLE defines 3 tactical orders")
	assert_eq(EntityTags.ORDER_CYCLE[0], EntityTags.ORDER_FOLLOW, "ORDER_CYCLE starts with follow")
	assert_eq(EntityTags.ORDER_CYCLE[1], EntityTags.ORDER_HOLD, "ORDER_CYCLE second is hold")
	assert_eq(EntityTags.ORDER_CYCLE[2], EntityTags.ORDER_STEALTH, "ORDER_CYCLE third is stealth")
	assert_true(EntityTags.is_valid_companion_order(EntityTags.ORDER_FOLLOW), "validates ORDER_FOLLOW")
	assert_true(EntityTags.is_valid_companion_order(EntityTags.ORDER_HOLD), "validates ORDER_HOLD")
	assert_true(EntityTags.is_valid_companion_order(EntityTags.ORDER_STEALTH), "validates ORDER_STEALTH")
	assert_false(EntityTags.is_valid_companion_order(&"attack_all"), "rejects unknown companion order")
	assert_false(EntityTags.is_valid_companion_order(&""), "rejects empty companion order")
	assert_eq(EntityTags.get_companion_order_label(EntityTags.ORDER_FOLLOW), "Seguir", "order label follow")
	assert_eq(EntityTags.get_companion_order_label(EntityTags.ORDER_HOLD), "Mantener", "order label hold")
	assert_eq(EntityTags.get_companion_order_label(EntityTags.ORDER_STEALTH), "Sigilo", "order label stealth")
	assert_eq(InputActions.COMPANION_ORDER_CYCLE, &"companion_order_cycle", "defines canonical companion cycle action")

	for rw: RangedWeaponData in GameDataCatalog.load_ranged_weapons():
		assert_eq(GameDataCatalog.get_weapon_display_name(rw.weapon_id), rw.display_name, "ranged catalog display_name matches resource %s" % String(rw.weapon_id))
	for mw: MeleeWeaponData in GameDataCatalog.load_melee_weapons():
		assert_eq(GameDataCatalog.get_weapon_display_name(mw.weapon_id), mw.display_name, "melee catalog display_name matches resource %s" % String(mw.weapon_id))
	assert_eq(GameDataCatalog.resolve_skin_id(&""), GameDataCatalog.DEFAULT_SKIN_ID, "resolve_skin_id falls back on empty StringName")
	assert_eq(GameDataCatalog.resolve_skin_id(""), GameDataCatalog.DEFAULT_SKIN_ID, "resolve_skin_id falls back on empty String")
	assert_eq(GameDataCatalog.resolve_skin_id("survivor_03"), &"survivor_03", "resolve_skin_id converts non-empty value")


func _test_steering_nav_utils() -> void:
	# 1) Desvío de muros y memoria de giro
	assert_near(SteeringNavUtils.pick_clear_turn_dir(true, false, 0.0, 0.0, -1.0), 1.0, 0.001, "turns right when only left ray blocked")
	assert_near(SteeringNavUtils.pick_clear_turn_dir(false, true, 0.0, 0.0, 1.0), -1.0, 0.001, "turns left when only right ray blocked")
	assert_near(SteeringNavUtils.pick_clear_turn_dir(false, false, -1.0, 0.5, 1.0), -1.0, 0.001, "preserves committed turn direction while commit_timer active")
	assert_near(SteeringNavUtils.flip_or_pick_turn_dir(1.0, 1.0), -1.0, 0.001, "flips committed turn direction")
	assert_near(SteeringNavUtils.flip_or_pick_turn_dir(0.0, -1.0), -1.0, 0.001, "falls back when not committed")

	# 2) Fuerza lateral por bloqueo y escape tras atasco
	var fwd := Vector3.FORWARD
	var center_steer: Vector3 = SteeringNavUtils.compute_wall_avoid_steer(fwd, true, false, false, 1.0, 2.0, 0.0)
	assert_true(center_steer.is_equal_approx(Vector3(2.0, 0.0, 0.0)), "center block applies full steer_weight")
	var side_steer: Vector3 = SteeringNavUtils.compute_wall_avoid_steer(fwd, false, true, false, 1.0, 2.0, 0.0)
	assert_true(side_steer.is_equal_approx(Vector3(1.3, 0.0, 0.0)), "side-only block scales steer_weight by 0.65")
	var escape_steer: Vector3 = SteeringNavUtils.compute_wall_avoid_steer(fwd, false, false, false, -1.0, 2.0, 0.5)
	assert_true(escape_steer.is_equal_approx(Vector3(-1.7, 0.0, 0.0)), "stuck escape timer applies 0.85 lateral steer when rays clear")
	var zero_steer: Vector3 = SteeringNavUtils.compute_wall_avoid_steer(fwd, false, false, false, 1.0, 2.0, 0.0)
	assert_true(zero_steer.is_equal_approx(Vector3.ZERO), "returns zero steer when clear and not escaping")

	# 3) Trayectorias de paso por encima (pesados) y arco de salto
	var step_start: Vector3 = SteeringNavUtils.compute_step_over_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.2, 0.0)
	var step_mid: Vector3 = SteeringNavUtils.compute_step_over_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.2, 0.5)
	var step_end: Vector3 = SteeringNavUtils.compute_step_over_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.2, 1.0)
	assert_true(step_start.is_equal_approx(Vector3.ZERO), "step_over starts at start_pos")
	assert_true(step_mid.is_equal_approx(Vector3(0.0, 1.25, -1.0)), "step_over clears barrier_top_y smoothly at midpoint")
	assert_true(step_end.is_equal_approx(Vector3(0.0, 0.0, -2.0)), "step_over lands at end_pos")

	var arc_mid: Vector3 = SteeringNavUtils.compute_vault_arc_position(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 1.5, 0.5)
	assert_true(arc_mid.is_equal_approx(Vector3(0.0, 1.5, -1.0)), "vault_arc reaches peak_y at midpoint")

	# 4) Dirección de desempate determinista por ID
	var dir_a: float = SteeringNavUtils.hash_turn_dir(&"comp_01")
	assert_true(is_equal_approx(dir_a, 1.0) or is_equal_approx(dir_a, -1.0), "hash_turn_dir returns unit sign")
	assert_near(dir_a, SteeringNavUtils.hash_turn_dir(&"comp_01"), 0.0001, "hash_turn_dir is deterministic per id")


func _test_game_settings_and_clamping() -> void:
	var prev_exists: bool = FileAccess.file_exists(GameSettings.USER_SETTINGS_PATH)
	var prev_text: String = ""
	if prev_exists:
		var rf: FileAccess = FileAccess.open(GameSettings.USER_SETTINGS_PATH, FileAccess.READ)
		if rf != null:
			prev_text = rf.get_as_text()
			rf.close()

	var saved: Dictionary = GameSettings.save_settings({
		"fps_limit": 99,
		"gamma": 2.0,
		"mouse_sensitivity": 10.0,
		"aim_sensitivity": 0.01,
		"invert_y": true,
		"camera_shake": false,
		"show_hud_hints": false,
		"unknown_extra_key": 123,
	})
	assert_false(saved.has("unknown_extra_key"), "save_settings filters out unknown keys")
	assert_true(saved.has("master_volume"), "save_settings keeps default keys when omitted")

	GameSettings.apply_to_runtime(saved, null)
	assert_eq(Engine.max_fps, GameSettings.FPS_CAPS[GameSettings.FPS_CAPS.size() - 1], "clamps fps_limit index to max cap")
	assert_near(GameSettings.get_gamma(), 1.20, 0.001, "clamps gamma at 1.20")
	assert_near(GameSettings.get_mouse_sensitivity(), 2.5, 0.001, "clamps mouse_sensitivity at 2.5")
	assert_near(GameSettings.get_aim_sensitivity(), 0.2, 0.001, "clamps aim_sensitivity at 0.2")
	assert_true(GameSettings.is_invert_y(), "applies invert_y flag")
	assert_false(GameSettings.is_camera_shake_enabled(), "applies camera_shake flag")
	assert_false(GameSettings.should_show_hud_hints(), "applies show_hud_hints flag")
	for bus_name: StringName in [&"Master", &"SFX", &"Ambient", &"Music", &"UI"]:
		assert_true(AudioServer.get_bus_index(bus_name) >= 0, "ensure_audio_buses registers bus %s" % String(bus_name))
	GameSettings.apply_to_runtime({"mute_unfocused": true, "master_volume": 80.0}, null)
	GameSettings.set_application_focused(false)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "mute_unfocused mutes Master when unfocused")
	GameSettings.set_application_focused(true)
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master")), "focus regain unmutes Master when volume > 0")

	var reloaded: Dictionary = GameSettings.load_settings()
	assert_true(bool(reloaded["invert_y"]), "load_settings reads saved settings from ConfigFile")
	assert_false(bool(reloaded["camera_shake"]), "load_settings reads camera_shake=false")

	# Restaurar estado previo del usuario
	if prev_exists:
		var wf: FileAccess = FileAccess.open(GameSettings.USER_SETTINGS_PATH, FileAccess.WRITE)
		if wf != null:
			wf.store_string(prev_text)
			wf.close()
	elif FileAccess.file_exists(GameSettings.USER_SETTINGS_PATH):
		DirAccess.remove_absolute(GameSettings.USER_SETTINGS_PATH)
	GameSettings.load_and_apply(null)


func _test_humanoid_motion_driver() -> void:
	var rig_root := Node3D.new()
	var rig: Dictionary = HumanoidRigBuilder.build_survivor_rig(rig_root, Color(0.3, 0.4, 0.5, 1.0))
	var driver := HumanoidMotionDriver.new()
	driver.set_base_tint(Color(0.3, 0.4, 0.5, 1.0))

	# Agachado baja torso y piernas respecto a postura erguida
	for _i: int in 15:
		driver.step(rig, 0.05, {"is_crouching": true, "flat_speed": 0.0})
	var torso := rig["torso"] as Node3D
	var left_leg := rig["left_leg"] as Node3D
	assert_true(torso.position.y < HumanoidMotionDriver.BASE_TORSO_Y - 0.15, "crouching lowers torso.position.y")
	assert_true(left_leg.position.y < HumanoidMotionDriver.BASE_LEG_Y - 0.15, "crouching lowers leg.position.y")

	# Caminata continua dispara evento visual de pisada al cruzar cero de fase
	var footsteps: int = 0
	for _i: int in 25:
		driver.step(rig, 0.05, {"flat_speed": 5.2, "is_crouching": false})
		if driver.footstep_triggered:
			footsteps += 1
	assert_true(footsteps >= 1, "walking stride triggers footstep_triggered")

	# Esquive suprime pisadas incluso a alta velocidad
	var dodge_footsteps: int = 0
	for _i: int in 10:
		driver.step(rig, 0.05, {"flat_speed": 8.0, "is_dodging": true, "local_vel_x": 4.0})
		if driver.footstep_triggered:
			dodge_footsteps += 1
	assert_eq(dodge_footsteps, 0, "dodging suppresses footstep_triggered")

	# Retroceso de disparo y stagger decaen con el tiempo y apuntado eleva brazos
	driver.trigger_shot_recoil(1.0)
	driver.trigger_stagger(1.0)
	assert_true(driver.shot_recoil > 0.3 and driver.hurt_stagger > 0.5 and driver.hurt_flash_timer > 0.0, "triggers recoil, stagger and hurt flash")
	for _i: int in 10:
		driver.step(rig, 0.05, {"is_aiming": true, "flat_speed": 0.0})
	assert_near(driver.shot_recoil, 0.0, 0.01, "shot_recoil decays to zero")
	assert_near(driver.hurt_stagger, 0.0, 0.01, "hurt_stagger decays to zero")
	assert_near(driver.hurt_flash_timer, 0.0, 0.01, "hurt_flash_timer decays cleanly")
	var right_arm := rig["right_arm"] as Node3D
	assert_true(right_arm.rotation.x > 0.8, "aiming raises right_arm pitch toward weapon sight")

	rig_root.free()


func _test_signal_binder() -> void:
	var emitter := Node.new()
	emitter.add_user_signal("ping")
	var sig := Signal(emitter, &"ping")
	var hits: Array[int] = [0]
	var cb := func() -> void:
		hits[0] += 1

	var bound: Array[Array] = SignalBinder.bind([[], [sig, cb], [sig, cb]])
	assert_eq(bound.size(), 2, "bind ignores malformed pairs and returns tracked pairs")
	emitter.emit_signal("ping")
	assert_eq(hits[0], 1, "bind avoids duplicate connection for identical signal and callable")

	SignalBinder.unbind(bound)
	emitter.emit_signal("ping")
	assert_eq(hits[0], 1, "unbind disconnects tracked signals cleanly")

	# Desconectar tras liberar el emisor no debe provocar error ni fallo
	var bound_freed: Array[Array] = SignalBinder.bind([[sig, cb]])
	emitter.free()
	SignalBinder.unbind(bound_freed)
	assert_true(true, "unbind safely ignores freed emitter")


func _test_input_actions_registration() -> void:
	InputActions.ensure_registered()
	var expected_keys: Dictionary = {
		InputActions.WEAPON_SLOT_9: KEY_9,
		InputActions.TOGGLE_BUILD_MODE: KEY_B,
		InputActions.BUILD_ROTATE: KEY_R,
		InputActions.BUILD_DEMOLISH: KEY_X,
	}
	for action_var: Variant in expected_keys.keys():
		var action_name := action_var as StringName
		var target_key: int = int(expected_keys[action_var])
		assert_true(InputMap.has_action(action_name), "InputMap registers action %s" % String(action_name))
		var matched: bool = false
		for ev: InputEvent in InputMap.action_get_events(action_name):
			if ev is InputEventKey and int((ev as InputEventKey).physical_keycode) == target_key:
				matched = true
				break
		assert_true(matched, "action %s binds expected physical key %d" % [String(action_name), target_key])

