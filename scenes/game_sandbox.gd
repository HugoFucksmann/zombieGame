extends Node3D

## Escena integradora de pruebas (composición raíz):
## Conecta combat/, progression/ y community/ sin acoplarlos entre sí.

var _player: PlayerCombatController
var _progression: ProgressionService
var _community: CommunityService
var _zombies: ZombieService

var _ui_layer: CanvasLayer
var _creator_panel: CharacterCreatorPanel
var _community_panel: CommunityPanel
var _progression_panel: ProgressionPanel
var _game_over_panel: PanelContainer
var _status_hint: Label

var _class_names: Dictionary = {}
var _game_started: bool = false


func _ready() -> void:
	InputActions.ensure_registered()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_setup_lighting_and_arena()

	_progression = ProgressionService.new()
	_progression.name = "ProgressionService"
	add_child(_progression)

	_community = CommunityService.new()
	_community.name = "CommunityService"
	add_child(_community)

	_player = PlayerCombatController.new()
	_player.name = "Player"
	_player.position = Vector3(0.0, 0.1, 0.0)
	add_child(_player)

	var reticle_hud := WeaponReticleHud.new()
	reticle_hud.name = "WeaponReticleHud"
	add_child(reticle_hud)

	_community.bind_player_node(_player)

	_zombies = ZombieService.new()
	_zombies.name = "ZombieService"
	add_child(_zombies)
	_zombies.set_hostility_enabled(false)
	_zombies.spawn_test_population(196, Vector3.ZERO, 22.0, 140.0, 0.07)
	# Zombis visibles al frente para probar rápido común, tanque, ruido y desmembramiento
	_zombies.spawn_zombie(&"common", Vector3(-2.5, 0.05, -20.0))
	_zombies.spawn_zombie(&"common", Vector3(2.8, 0.05, -22.0))
	_zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, -26.0))
	_zombies.spawn_zombie(&"tank", Vector3(4.5, 0.05, -30.0))

	for cls: CharacterClassData in _progression.catalog.get_all():
		_class_names[cls.class_id] = "%s (%s)" % [cls.display_name, cls.specialty_label]

	_build_ui_overlay()

	_community.roster_changed.connect(_refresh_community_ui)
	EventBus.character_progressed.connect(_on_character_progressed)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)


func _setup_lighting_and_arena() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.34, 0.44, 1.0)
	sky_mat.sky_horizon_color = Color(0.55, 0.59, 0.62, 1.0)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_node.environment = env
	add_child(env_node)

	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	add_child(ground)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(320.0, 1.0, 320.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(320.0, 320.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.25, 0.22, 1.0)
	floor_mat.roughness = 0.95
	floor_mesh.material_override = floor_mat
	ground.add_child(floor_mesh)

	var cover_mat := StandardMaterial3D.new()
	cover_mat.albedo_color = Color(0.38, 0.37, 0.35, 1.0)
	var cover_positions: Array[Vector3] = [
		Vector3(-4.5, 1.25, -6.0),
		Vector3(5.0, 1.25, -10.0),
		Vector3(-7.0, 1.25, -18.0),
		Vector3(0.0, 1.25, -24.0),
		Vector3(16.0, 1.25, -14.0),
		Vector3(-18.0, 1.25, 12.0),
		Vector3(14.0, 1.25, 18.0),
		Vector3(-28.0, 1.25, -35.0),
	]
	for pos: Vector3 in cover_positions:
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		wall.position = pos
		add_child(wall)
		var w_col := CollisionShape3D.new()
		var w_box := BoxShape3D.new()
		w_box.size = Vector3(3.4, 2.5, 0.7)
		w_col.shape = w_box
		wall.add_child(w_col)
		var w_mesh := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(3.4, 2.5, 0.7)
		w_mesh.mesh = wm
		w_mesh.material_override = cover_mat
		wall.add_child(w_mesh)

	var dummy_positions: Array[Vector3] = [
		Vector3(-6.0, 0.0, -3.5),
		Vector3(6.2, 0.0, -3.5),
	]
	for i: int in dummy_positions.size():
		var dummy := CombatTargetDummy.new()
		dummy.dummy_id = StringName("dummy_%02d" % (i + 1))
		dummy.position = dummy_positions[i]
		add_child(dummy)


func _build_ui_overlay() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 20
	add_child(_ui_layer)

	_status_hint = Label.new()
	_status_hint.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_hint.offset_left = 16
	_status_hint.offset_top = 14
	_status_hint.offset_right = 680
	_status_hint.offset_bottom = 90
	_status_hint.text = "C: Comunidad y Árbol de Habilidades | F: Cambiar a acompañante | V: Arma melee | 1-6/Tab: Arma distancia"
	_status_hint.visible = false
	_ui_layer.add_child(_status_hint)

	_creator_panel = CharacterCreatorPanel.new()
	_ui_layer.add_child(_creator_panel)
	_creator_panel.setup(_progression.catalog.get_all())
	_creator_panel.character_confirmed.connect(_on_main_character_confirmed)

	_community_panel = CommunityPanel.new()
	_community_panel.visible = false
	_ui_layer.add_child(_community_panel)

	_progression_panel = ProgressionPanel.new()
	_progression_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_community_panel.get_right_slot().add_child(_progression_panel)

	_community_panel.inspect_character_requested.connect(func(_id: StringName) -> void: _refresh_community_ui())
	_community_panel.switch_character_requested.connect(func(id: StringName) -> void:
		_community.switch_to_character(id)
		_refresh_community_ui()
	)
	_community_panel.toggle_companion_requested.connect(func(id: StringName) -> void:
		_community.toggle_companion(id)
		_refresh_community_ui()
	)
	_community_panel.simulate_permadeath_requested.connect(func(id: StringName) -> void:
		_community.kill_member_permanently(id)
		_refresh_community_ui()
	)
	_community_panel.close_requested.connect(_toggle_community_panel)

	_progression_panel.skill_invest_requested.connect(func(cid: StringName, sid: StringName) -> void:
		_progression.invest_skill(cid, sid)
		_refresh_community_ui()
	)
	_progression_panel.stat_invest_requested.connect(func(cid: StringName, stid: StringName) -> void:
		_progression.invest_stat(cid, stid)
		_refresh_community_ui()
	)
	_progression_panel.test_xp_requested.connect(func() -> void:
		_progression.grant_xp_to_active(50)
		_refresh_community_ui()
	)

	_game_over_panel = PanelContainer.new()
	_game_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	_game_over_panel.offset_left = -220
	_game_over_panel.offset_top = -80
	_game_over_panel.offset_right = 220
	_game_over_panel.offset_bottom = 80
	_game_over_panel.visible = false
	_ui_layer.add_child(_game_over_panel)

	var go_vbox := VBoxContainer.new()
	_game_over_panel.add_child(go_vbox)
	var go_lbl := Label.new()
	go_lbl.text = "Toda la comunidad ha caído.\nMuerte permanente completada."
	go_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_vbox.add_child(go_lbl)
	var retry_btn := Button.new()
	retry_btn.text = "Reiniciar partida"
	retry_btn.pressed.connect(func() -> void: get_tree().reload_current_scene())
	go_vbox.add_child(retry_btn)


func _on_main_character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary) -> void:
	_creator_panel.visible = false
	_status_hint.visible = true
	_game_started = true

	var main_id: StringName = _community.recruit_survivor(display_name, class_id, rolled_stats, Color(0.24, 0.36, 0.52, 1.0))
	_progression.register_character(main_id, class_id, rolled_stats)

	# Comunidad inicial de 7 miembros (clases repetibles incluidas) con tiradas propias
	var initial_recruits: Array[Dictionary] = [
		{"name": "Elena", "class": &"medic", "color": Color(0.25, 0.50, 0.36, 1.0), "comp": true},
		{"name": "Marcus", "class": &"breacher", "color": Color(0.55, 0.32, 0.24, 1.0), "comp": true},
		{"name": "Vera", "class": &"sniper", "color": Color(0.38, 0.34, 0.52, 1.0), "comp": false},
		{"name": "Tomás", "class": &"mechanic", "color": Color(0.52, 0.44, 0.22, 1.0), "comp": false},
		{"name": "Lucía", "class": &"hunter", "color": Color(0.28, 0.45, 0.28, 1.0), "comp": false},
		{"name": "Dante", "class": &"medic", "color": Color(0.24, 0.44, 0.48, 1.0), "comp": false},
	]
	for rec: Dictionary in initial_recruits:
		var r_stats: Dictionary = StatRollerLogic.roll_all_stats()
		var cid: StringName = _community.recruit_survivor(rec["name"], rec["class"], r_stats, rec["color"])
		_progression.register_character(cid, rec["class"], r_stats)
		if bool(rec["comp"]):
			_community.toggle_companion(cid)

	EventBus.character_switched.emit(main_id, &"")
	_zombies.set_hostility_enabled(true)
	_refresh_community_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not _game_started or _game_over_panel.visible:
		return

	if event.is_action_pressed(InputActions.TOGGLE_COMMUNITY_UI):
		_toggle_community_panel()
	elif event.is_action_pressed(InputActions.SWITCH_COMPANION) and not _community_panel.visible:
		_community.quick_switch_companion()
	elif event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		if _community_panel.visible:
			_toggle_community_panel()
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _community_panel.visible:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_community_panel() -> void:
	_community_panel.visible = not _community_panel.visible
	_zombies.set_hostility_enabled(not _community_panel.visible)
	if _community_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_community_ui()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_character_died_permanently(_dead_id: StringName, _community_id: StringName) -> void:
	if _community.roster.get_alive_count() <= 0:
		_zombies.set_hostility_enabled(false)
		_game_over_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_refresh_community_ui()


func _on_character_progressed(_char_id: StringName, _level: int, _sp: int, _stp: int) -> void:
	if _community_panel.visible:
		_refresh_community_ui()


func _refresh_community_ui() -> void:
	if not _game_started:
		return
	_community_panel.refresh(_community.roster, _class_names)
	var selected_id: StringName = _community_panel.get_selected_char_id()
	var rec: Dictionary = _community.roster.members.get(selected_id, {})
	if not rec.is_empty():
		var prog: CharacterProgressionLogic = _progression.get_profile(selected_id)
		var is_active: bool = (selected_id == _community.roster.active_char_id)
		_progression_panel.refresh(prog, str(rec["name"]), is_active)

	var active_rec: Dictionary = _community.roster.members.get(_community.roster.active_char_id, {})
	var active_name: String = str(active_rec.get("name", ""))
	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	var lvl_txt: String = "Nv.%d" % active_prog.level if active_prog != null else ""
	_status_hint.text = "Controlando: %s (%s) | Acompañantes: %d/2 | [C] Comunidad/Árbol | [F] Cambiar | [V] Melee | [1-6] Arma" % [
		active_name,
		lvl_txt,
		_community.roster.companion_ids.size(),
	]
