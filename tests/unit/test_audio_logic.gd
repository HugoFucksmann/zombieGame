class_name TestAudioLogic
extends TestCaseBase


func run() -> void:
	_test_audio_cue_logic_mapping_and_throttling()
	_test_audio_mix_logic_states_and_ambient_gains()
	_test_audio_service_integration_and_cleanup()


func _test_audio_cue_logic_mapping_and_throttling() -> void:
	var logic := AudioCueLogic.new()
	logic.load_weapon_categories()

	# Mapeo por categoría de arma a distancia
	assert_eq(logic.resolve_shot_cue_id(&"pistol"), AudioCueLogic.CUE_SHOT_PISTOL, "pistol maps to pistol shot cue")
	assert_eq(logic.resolve_shot_cue_id(&"smg"), AudioCueLogic.CUE_SHOT_SMG, "smg maps to smg shot cue")
	assert_eq(logic.resolve_shot_cue_id(&"assault_rifle"), AudioCueLogic.CUE_SHOT_RIFLE, "rifle maps to rifle shot cue")
	assert_eq(logic.resolve_shot_cue_id(&"shotgun"), AudioCueLogic.CUE_SHOT_SHOTGUN, "shotgun maps to shotgun shot cue")
	assert_eq(logic.resolve_shot_cue_id(&"crossbow"), AudioCueLogic.CUE_SHOT_CROSSBOW, "crossbow maps to crossbow shot cue")
	assert_eq(logic.resolve_shot_cue_id(&"unknown_gun"), AudioCueLogic.CUE_SHOT_GENERIC, "unknown weapon falls back to generic shot cue")

	# Anti-spam en disparos, pasos y golpes a la base
	var shot1: Dictionary = logic.build_shot_cue(&"p1", Vector3(1.0, 1.0, 2.0), &"shotgun", 1000)
	assert_eq(shot1.get("cue_id", &""), AudioCueLogic.CUE_SHOT_SHOTGUN, "first shotgun cue dispatches")
	assert_true(bool(shot1.get("spatial", false)), "shot cue is 3D spatial")
	assert_eq(shot1.get("bus", &""), AudioCueLogic.BUS_SFX, "shot cue routes to SFX bus")
	assert_true(logic.build_shot_cue(&"p1", Vector3.ZERO, &"shotgun", 1010).is_empty(), "throttles same-frame/rapid multi-pellet shot spam")
	assert_false(logic.build_shot_cue(&"p1", Vector3.ZERO, &"shotgun", 1000 + AudioCueLogic.SHOT_COOLDOWN_MS).is_empty(), "allows shot cue after cooldown")

	# Pisadas filtran ruido de disparo para no duplicar sonido
	assert_true(logic.build_noise_cue(Vector3.ZERO, 20.0, &"p1", &"gunshot", 1000).is_empty(), "noise gunshot skips duplicate SFX")
	assert_eq(logic.build_noise_cue(Vector3.ZERO, EntityTags.FOOTSTEP_NOISE_SPRINT, &"p1", &"footstep", 1000).get("cue_id", &""), &"sfx_footstep_sprint", "sprint footstep maps cleanly")
	assert_true(logic.build_noise_cue(Vector3.ZERO, EntityTags.FOOTSTEP_NOISE_SPRINT, &"p1", &"footstep", 1050).is_empty(), "throttles rapid footsteps per source")
	assert_eq(logic.build_noise_cue(Vector3.ZERO, EntityTags.FOOTSTEP_NOISE_CROUCH, &"p1", &"footstep", 1250).get("cue_id", &""), &"sfx_footstep_crouch", "crouch footstep maps after cooldown")

	# Filtrado de alertas de estructura
	assert_true(logic.build_base_damaged_cue(&"trap_wear", 2000).is_empty(), "ignores trap_wear base damage audio")
	assert_true(logic.build_base_damaged_cue(&"player_demolish", 2000).is_empty(), "ignores player_demolish base damage audio")
	assert_eq(logic.build_base_damaged_cue(&"z1", 2000).get("cue_id", &""), &"sfx_base_impact", "emits base impact on mutant strike")

	# Progresión, cambio de personaje y menús
	assert_true(logic.build_character_switch_cue(&"").is_empty(), "initial character recruit without previous_id skips switch cue")
	assert_eq(logic.build_character_switch_cue(&"c1").get("cue_id", &""), &"ui_character_switch", "real character switch emits UI cue")
	assert_eq(logic.build_skill_unlock_cue().get("bus", &""), AudioCueLogic.BUS_UI, "skill unlock routes to UI bus")
	assert_eq(logic.build_stat_upgrade_cue().get("cue_id", &""), &"ui_stat_upgrade", "stat upgrade maps to UI cue")
	assert_eq(logic.build_menu_window_cue(&"pause", true).get("cue_id", &""), &"ui_pause_open", "pause open uses distinct pause cue")
	assert_eq(logic.build_menu_window_cue(&"inventory", false).get("cue_id", &""), &"ui_menu_close", "non-pause close uses menu close cue")


func _test_audio_mix_logic_states_and_ambient_gains() -> void:
	var mix := AudioMixLogic.new()
	assert_eq(mix.resolve_target_music_track(), AudioMixLogic.MUSIC_MENU, "defaults to menu track before gameplay")

	mix.gameplay_active = true
	mix.in_base = true
	assert_eq(mix.resolve_target_music_track(), AudioMixLogic.MUSIC_CAMP, "switches to camp music inside base")

	mix.in_base = false
	mix.set_world_time(&"day")
	assert_eq(mix.resolve_target_music_track(), AudioMixLogic.MUSIC_EXPLORE_DAY, "plays day exploration music outside base")

	mix.set_world_time(&"night")
	assert_eq(mix.resolve_target_music_track(), AudioMixLogic.MUSIC_EXPLORE_NIGHT, "plays night exploration music at night")

	mix.set_horde_intensity(0.6)
	assert_eq(mix.resolve_target_music_track(), AudioMixLogic.MUSIC_COMBAT, "horde proximity overrides exploration/camp to combat music")

	mix.set_weather(&"heavy_fog", 0.3)
	mix.paused = true
	for _i: int in 25:
		mix.step(0.1)
	var snap: Dictionary = mix.get_snapshot()
	assert_true(float(snap["ambient_fog_gain"]) > 0.5, "heavy fog raises ambient_fog_gain")
	assert_true(float(snap["ambient_night_gain"]) > 0.6, "night phase raises ambient_night_gain")
	assert_true(float(snap["music_gain"]) < 0.65, "pausing ducks music_gain smoothly")


func _test_audio_service_integration_and_cleanup() -> void:
	var base_shot_conns: int = EventBus.get_signal_connection_list(&"shot_fired").size()
	var base_skill_conns: int = EventBus.get_signal_connection_list(&"skill_unlocked").size()
	var base_stat_conns: int = EventBus.get_signal_connection_list(&"stat_upgraded").size()
	var base_rst_conns: int = EventBus.get_signal_connection_list(&"world_state_reset").size()

	var root := Node3D.new()
	root.name = "TestAudioServiceRoot"
	root.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(root)

	var player := Node3D.new()
	player.add_user_signal("dodge_performed")
	var svc := AudioService.new()
	root.add_child(player)
	player.global_position = Vector3(2.0, 0.0, -3.0)
	root.add_child(svc)
	svc.bind_player(player)
	svc.set_gameplay_active(true)

	EventBus.shot_fired.emit(&"p1", Vector3.ZERO, Vector3.FORWARD, &"assault_rifle", 40.0, 35.0, 1)
	EventBus.shot_fired.emit(&"p2", Vector3.ZERO, Vector3.FORWARD, &"crossbow", 45.0, 78.0, 1)
	EventBus.mid_hitscan_requested.emit(&"p1", Vector3(0.0, 1.0, -5.0), Vector3.FORWARD, &"assault_rifle", 35.0, 35.0, 1)
	EventBus.skill_unlocked.emit(&"p1", &"start_raider", 1)
	EventBus.stat_upgraded.emit(&"p1", StatDefinitionData.STAT_MAX_HP, 2)
	player.emit_signal("dodge_performed", &"p1", Vector3.BACK)
	svc.notify_menu_opened(&"inventory", 0)
	svc.notify_menu_closed(&"inventory", 0)

	var cues: Array[Dictionary] = svc.get_recent_cues()
	assert_eq(cues.size(), 7, "AudioService records dispatched combat, progression, dodge and menu cues without duplicates from mid_hitscan_requested")
	assert_eq(cues[0]["cue_id"], AudioCueLogic.CUE_SHOT_RIFLE, "dispatches rifle cue on shot_fired")
	assert_eq(cues[1]["cue_id"], AudioCueLogic.CUE_SHOT_CROSSBOW, "dispatches crossbow cue on shot_fired")
	assert_eq(cues[2]["cue_id"], &"ui_skill_unlock", "dispatches skill_unlocked UI cue")
	assert_eq(cues[3]["cue_id"], &"ui_stat_upgrade", "dispatches stat_upgraded UI cue")
	assert_eq(cues[4]["cue_id"], &"sfx_dodge", "dispatches dodge cue via bound player signal")
	assert_eq(cues[5]["cue_id"], &"ui_menu_open", "dispatches menu open cue")
	assert_eq(cues[6]["cue_id"], &"ui_menu_close", "dispatches menu close cue")

	EventBus.horde_proximity_updated.emit(0.8)
	EventBus.world_time_updated.emit(23.0, &"night", 2)
	svc._process(0.1)
	assert_eq(svc.mix_logic.active_music_track, AudioMixLogic.MUSIC_COMBAT, "AudioService updates mix state from EventBus")

	EventBus.world_state_reset.emit()
	assert_true(svc.get_recent_cues().is_empty(), "world_state_reset clears AudioService recent cue buffer")

	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.free()

	assert_eq(EventBus.get_signal_connection_list(&"shot_fired").size(), base_shot_conns, "zero leaked shot_fired on AudioService exit")
	assert_eq(EventBus.get_signal_connection_list(&"skill_unlocked").size(), base_skill_conns, "zero leaked skill_unlocked on AudioService exit")
	assert_eq(EventBus.get_signal_connection_list(&"stat_upgraded").size(), base_stat_conns, "zero leaked stat_upgraded on AudioService exit")
	assert_eq(EventBus.get_signal_connection_list(&"world_state_reset").size(), base_rst_conns, "zero leaked world_state_reset on AudioService exit")
