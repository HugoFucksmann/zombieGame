extends Node3D

## Escena integradora de pruebas (composición raíz):
## Conecta combat/, progression/ y community/ sin acoplarlos entre sí.

var _player: PlayerCombatController
var _progression: ProgressionService
var _community: CommunityService
var _zombies: ZombieService
var _save: SaveService

var _ui_layer: CanvasLayer
var _creator_panel: CharacterCreatorPanel
var _community_panel: CommunityPanel
var _progression_panel: ProgressionPanel
var _game_over_panel: PanelContainer
var _reticle_hud: WeaponReticleHud
var _status_bar: PanelContainer
var _status_hint: Label
var _load_last_btn: Button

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

	_reticle_hud = WeaponReticleHud.new()
	_reticle_hud.name = "WeaponReticleHud"
	_reticle_hud.visible = false
	add_child(_reticle_hud)

	_community.bind_player_node(_player)

	var vfx_service := CombatVfxService.new()
	vfx_service.name = "CombatVfxService"
	add_child(vfx_service)

	var loot_spawner := SupplyLootSpawner.new()
	loot_spawner.name = "SupplyLootSpawner"
	add_child(loot_spawner)

	_zombies = ZombieService.new()
	_zombies.name = "ZombieService"
	add_child(_zombies)
	_zombies.sim.safe_zone_center = _community.base_position
	_zombies.sim.safe_zone_radius = CommunityService.BASE_ZONE_RADIUS
	_zombies.set_hostility_enabled(false)
	_zombies.spawn_test_population(196, Vector3.ZERO, 22.0, 140.0, 0.07)
	# Zombis visibles al frente para probar rápido común, tanque, ruido y desmembramiento
	_zombies.spawn_zombie(&"common", Vector3(-2.5, 0.05, -23.5))
	_zombies.spawn_zombie(&"common", Vector3(2.8, 0.05, -22.0))
	_zombies.spawn_zombie(&"common", Vector3(0.0, 0.05, -26.0))
	_zombies.spawn_zombie(&"tank", Vector3(4.5, 0.05, -30.0))

	for cls: CharacterClassData in _progression.catalog.get_all():
		_class_names[cls.class_id] = "%s (%s)" % [cls.display_name, cls.specialty_label]

	_save = SaveService.new()
	_save.name = "SaveService"
	add_child(_save)
	_save.register_section(&"progression", Callable(_progression, "export_state"), Callable(_progression, "import_state"), 10)
	_save.register_section(&"community", Callable(_community, "export_state"), Callable(_community, "import_state"), 20)
	_save.register_section(&"player", Callable(_player, "export_state"), Callable(_player, "import_state"), 30)
	_save.register_section(&"zombies", Callable(_zombies, "export_state"), Callable(_zombies, "import_state"), 40)
	_save.summary_provider = Callable(self, "_build_save_summary")

	_build_ui_overlay()

	_community.roster_changed.connect(_refresh_community_ui)
	EventBus.character_progressed.connect(_on_character_progressed)
	EventBus.character_effective_stats_updated.connect(_on_character_data_live_updated)
	EventBus.character_loadout_updated.connect(_on_character_data_live_updated)
	EventBus.character_vitals_updated.connect(_on_character_vitals_live_updated)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.load_game_completed.connect(_on_load_game_completed)


func _setup_lighting_and_arena() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	sun.light_color = Color(0.68, 0.72, 0.80, 1.0)
	sun.light_energy = 0.65
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.055, 0.072, 0.098, 1.0)
	sky_mat.sky_horizon_color = Color(0.14, 0.16, 0.19, 1.0)
	sky_mat.ground_bottom_color = Color(0.04, 0.04, 0.045, 1.0)
	sky_mat.ground_horizon_color = Color(0.10, 0.11, 0.13, 1.0)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.11, 0.13, 0.155, 1.0)
	env.fog_density = 0.015
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.ssao_enabled = true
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
	floor_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	floor_mat.albedo_color = Color(0.56, 0.57, 0.55, 1.0)
	floor_mat.uv1_scale = Vector3(36.0, 36.0, 1.0)
	floor_mat.roughness = 0.94
	floor_mesh.material_override = floor_mat
	ground.add_child(floor_mesh)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	concrete_mat.albedo_color = Color(0.56, 0.56, 0.54, 1.0)
	concrete_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	concrete_mat.roughness = 0.92

	var rust_mat := StandardMaterial3D.new()
	rust_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_PLATE_BG)
	rust_mat.albedo_color = Color(0.58, 0.36, 0.28, 1.0)
	rust_mat.roughness = 0.82
	rust_mat.metallic = 0.42

	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_COMMUNITY_BG)
	crate_mat.albedo_color = Color(0.52, 0.45, 0.34, 1.0)
	crate_mat.roughness = 0.88

	# Coberturas urbanas/industriales variadas
	var cover_specs: Array[Dictionary] = [
		{"pos": Vector3(-5.0, 0.9, -6.5), "size": Vector3(3.4, 1.8, 0.7), "mat": concrete_mat, "rot": 0.12},
		{"pos": Vector3(5.4, 0.9, -10.5), "size": Vector3(3.8, 1.8, 0.7), "mat": concrete_mat, "rot": -0.25},
		{"pos": Vector3(-8.5, 1.35, -18.5), "size": Vector3(6.0, 2.7, 2.4), "mat": rust_mat, "rot": 0.35}, # Contenedor
		{"pos": Vector3(0.5, 0.75, -24.0), "size": Vector3(4.2, 1.5, 1.9), "mat": rust_mat, "rot": 0.08}, # Vehículo abandonado
		{"pos": Vector3(17.5, 1.35, -15.0), "size": Vector3(5.6, 2.7, 2.4), "mat": concrete_mat, "rot": -0.45},
		{"pos": Vector3(-20.0, 0.9, 13.0), "size": Vector3(4.0, 1.8, 0.8), "mat": concrete_mat, "rot": 0.4},
		{"pos": Vector3(15.5, 0.75, 19.0), "size": Vector3(4.2, 1.5, 1.9), "mat": rust_mat, "rot": -0.6},
		{"pos": Vector3(-28.0, 1.35, -35.0), "size": Vector3(6.0, 2.7, 2.4), "mat": rust_mat, "rot": 0.2},
	]
	for spec: Dictionary in cover_specs:
		_spawn_static_box(spec["pos"], spec["size"], spec["mat"], float(spec["rot"]))

	var dummy_positions: Array[Vector3] = [
		Vector3(-6.0, 0.0, -3.5),
		Vector3(6.2, 0.0, -3.5),
	]
	for i: int in dummy_positions.size():
		var dummy := CombatTargetDummy.new()
		dummy.dummy_id = StringName("dummy_%02d" % (i + 1))
		dummy.position = dummy_positions[i]
		add_child(dummy)

	# Perímetro fortificado de la base (radio 22m): barricadas bajas, postes y reflectores cálidos
	_build_base_perimeter(concrete_mat, crate_mat, rust_mat)


func _build_base_perimeter(concrete_mat: Material, wood_mat: Material, rust_mat: Material) -> void:
	var r: float = CommunityService.BASE_ZONE_RADIUS
	var segments: int = 16
	for i: int in segments:
		var ang: float = float(i) * (TAU / float(segments))
		var pos := Vector3(cos(ang) * r, 0.0, sin(ang) * r)
		# Dejar 4 accesos abiertos (0, 4, 8, 12) con postes iluminados
		if i % 4 == 0:
			_spawn_static_box(pos + Vector3(0.0, 1.3, 0.0), Vector3(0.24, 2.6, 0.24), rust_mat, 0.0)

			var camp_light := OmniLight3D.new()
			camp_light.position = pos + Vector3(0.0, 2.45, 0.0)
			camp_light.light_color = Color(0.98, 0.72, 0.36, 1.0)
			camp_light.light_energy = 1.35
			camp_light.omni_range = 12.0
			add_child(camp_light)
		else:
			_spawn_static_box(
				pos + Vector3(0.0, 0.24, 0.0),
				Vector3(3.2, 0.48, 0.45),
				concrete_mat if (i % 2 == 0) else wood_mat,
				-ang + PI * 0.5
			)

	# Fogata/barril en campamento central y mesa de suministros
	var barrel_body := StaticBody3D.new()
	barrel_body.collision_layer = 1
	barrel_body.position = Vector3(3.0, 0.46, 3.2)
	add_child(barrel_body)
	var barrel_col := CollisionShape3D.new()
	var barrel_shape := CylinderShape3D.new()
	barrel_shape.radius = 0.38
	barrel_shape.height = 0.92
	barrel_col.shape = barrel_shape
	barrel_body.add_child(barrel_col)
	var barrel := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.36
	cyl.bottom_radius = 0.38
	cyl.height = 0.92
	barrel.mesh = cyl
	barrel.material_override = rust_mat
	barrel_body.add_child(barrel)

	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(3.0, 1.25, 3.2)
	fire_light.light_color = Color(1.0, 0.52, 0.18, 1.0)
	fire_light.light_energy = 2.4
	fire_light.omni_range = 14.0
	add_child(fire_light)

	var base_sign := Label3D.new()
	base_sign.text = "CAMPAMENTO BASE"
	base_sign.position = Vector3(3.0, 2.1, 3.2)
	base_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	base_sign.font_size = 30
	base_sign.modulate = Color(0.88, 0.78, 0.56, 1.0)
	add_child(base_sign)


func _spawn_static_box(pos: Vector3, size_vec: Vector3, mat: Material, yaw_rad: float) -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.position = pos
	wall.rotation.y = yaw_rad
	add_child(wall)
	var w_col := CollisionShape3D.new()
	var w_box := BoxShape3D.new()
	w_box.size = size_vec
	w_col.shape = w_box
	wall.add_child(w_col)
	var w_mesh := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = size_vec
	w_mesh.mesh = wm
	w_mesh.material_override = mat
	wall.add_child(w_mesh)


func _build_ui_overlay() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 20
	add_child(_ui_layer)

	_status_bar = PanelContainer.new()
	_status_bar.theme = DarkThemeFactory.get_survival_theme()
	_status_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_bar.offset_left = 18
	_status_bar.offset_top = 12
	_status_bar.offset_right = 18
	_status_bar.offset_bottom = 40
	_status_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_status_bar.visible = false
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(8, Color(0.75, 0.78, 0.82, 0.78))
	)
	_ui_layer.add_child(_status_bar)

	_status_hint = Label.new()
	_status_hint.add_theme_font_size_override("font_size", 11)
	_status_hint.modulate = Color(0.90, 0.89, 0.82, 0.94)
	_status_hint.text = "[C] Menú  ·  [F] Relevo"
	_status_bar.add_child(_status_hint)

	_creator_panel = CharacterCreatorPanel.new()
	_ui_layer.add_child(_creator_panel)
	_creator_panel.setup(_progression.catalog.get_all())
	_creator_panel.character_confirmed.connect(_on_main_character_confirmed)
	_creator_panel.continue_save_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_update_creator_continue_state()

	_community_panel = CommunityPanel.new()
	_community_panel.visible = false
	_ui_layer.add_child(_community_panel)

	_progression_panel = ProgressionPanel.new()
	_progression_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)
	_community_panel.get_right_slot().add_child(_progression_panel)

	_community_panel.tab_changed.connect(func(tab_idx: int) -> void:
		if tab_idx == CommunityPanel.TabIndex.ATTRIBUTES:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.ATTRIBUTES)
		elif tab_idx == CommunityPanel.TabIndex.SKILLS:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)
	)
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
	_community_panel.backpack_move_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.move_backpack_item(cid, iid, cell)
	)
	_community_panel.armor_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.equip_armor_item(cid, iid)
	)
	_community_panel.armor_unequip_requested.connect(func(cid: StringName, skey: int, cell: Vector2i) -> void:
		_community.unequip_armor_item(cid, skey, cell)
	)
	_community_panel.ranged_equip_requested.connect(func(cid: StringName, iid: StringName, sidx: int) -> void:
		_community.equip_ranged_item(cid, iid, sidx)
	)
	_community_panel.ranged_unequip_requested.connect(func(cid: StringName, sidx: int, cell: Vector2i) -> void:
		_community.unequip_ranged_item(cid, sidx, cell)
	)
	_community_panel.ranged_select_requested.connect(func(cid: StringName, sidx: int) -> void:
		_community.select_ranged_slot(cid, sidx)
	)
	_community_panel.ranged_swap_requested.connect(func(cid: StringName) -> void:
		_community.swap_ranged_slots(cid)
	)
	_community_panel.melee_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.equip_melee_item(cid, iid)
	)
	_community_panel.mod_attach_requested.connect(func(cid: StringName, sidx: int, mid: StringName) -> void:
		_community.attach_weapon_mod(cid, sidx, mid)
	)
	_community_panel.mod_detach_requested.connect(func(cid: StringName, sidx: int, mslot: int, cell: Vector2i) -> void:
		_community.detach_weapon_mod(cid, sidx, mslot, cell)
	)
	_community_panel.medicine_use_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.use_medicine_item(cid, iid)
	)
	_community_panel.stash_deposit_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.deposit_item_to_stash(cid, iid, cell)
	)
	_community_panel.stash_withdraw_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.withdraw_item_from_stash(cid, iid, cell)
	)
	_community_panel.stash_move_requested.connect(func(iid: StringName, cell: Vector2i) -> void:
		_community.move_stash_item(iid, cell)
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
	_game_over_panel.theme = DarkThemeFactory.get_survival_theme()
	_game_over_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_panel.visible = false
	_game_over_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_textured_style(DarkThemeFactory.TEX_CREATOR_BG, Color(0.45, 0.22, 0.22, 0.96), 0)
	)
	_ui_layer.add_child(_game_over_panel)

	var go_center := CenterContainer.new()
	go_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_panel.add_child(go_center)

	var go_card := PanelContainer.new()
	go_card.custom_minimum_size = Vector2(460, 260)
	go_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(24))
	go_center.add_child(go_card)

	var go_vbox := VBoxContainer.new()
	go_vbox.add_theme_constant_override("separation", 12)
	go_card.add_child(go_vbox)

	var go_skull := TextureRect.new()
	go_skull.texture = DarkThemeFactory.get_item_icon(&"skull")
	go_skull.custom_minimum_size = Vector2(44, 44)
	go_skull.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	go_skull.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	go_skull.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go_vbox.add_child(go_skull)

	var go_title := Label.new()
	go_title.text = "COMUNIDAD EXTINTA"
	go_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_title.add_theme_font_size_override("font_size", 22)
	go_title.modulate = Color(0.92, 0.34, 0.30, 1.0)
	go_vbox.add_child(go_title)

	var go_lbl := Label.new()
	go_lbl.text = "Todos los supervivientes han caído.\nLa muerte permanente ha cerrado esta expedición."
	go_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_lbl.modulate = Color(0.84, 0.84, 0.82, 1.0)
	go_vbox.add_child(go_lbl)

	_load_last_btn = Button.new()
	_load_last_btn.text = "CARGAR ÚLTIMO GUARDADO [F9]"
	_load_last_btn.custom_minimum_size = Vector2(0, 42)
	_load_last_btn.visible = false
	DarkThemeFactory.style_tactical_button(_load_last_btn, false)
	_load_last_btn.pressed.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	go_vbox.add_child(_load_last_btn)

	var retry_btn := Button.new()
	retry_btn.text = "REINICIAR PARTIDA"
	retry_btn.custom_minimum_size = Vector2(0, 42)
	DarkThemeFactory.style_tactical_button(retry_btn, true)
	retry_btn.pressed.connect(func() -> void: get_tree().reload_current_scene())
	go_vbox.add_child(retry_btn)


func _on_main_character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary) -> void:
	_creator_panel.visible = false
	_status_bar.visible = true
	if _reticle_hud != null:
		_reticle_hud.visible = true
	_game_started = true
	if _save != null:
		_save.playtime_sec = 0.0
		_save.tracking_playtime = true

	var main_id: StringName = _community.recruit_survivor(display_name, class_id, rolled_stats, Color(0.24, 0.36, 0.52, 1.0))
	_progression.register_character(main_id, class_id, rolled_stats)

	# Comunidad inicial de 7 miembros (clases repetibles incluidas) con tiradas propias
	var initial_recruits: Array[Dictionary] = [
		{"name": "Elena", "class": &"soldier", "color": Color(0.25, 0.50, 0.36, 1.0), "comp": true},
		{"name": "Marcus", "class": &"breacher", "color": Color(0.55, 0.32, 0.24, 1.0), "comp": true},
		{"name": "Vera", "class": &"sniper", "color": Color(0.38, 0.34, 0.52, 1.0), "comp": false},
		{"name": "Tomás", "class": &"raider", "color": Color(0.52, 0.44, 0.22, 1.0), "comp": false},
		{"name": "Lucía", "class": &"hunter", "color": Color(0.28, 0.45, 0.28, 1.0), "comp": false},
		{"name": "Dante", "class": &"gunslinger", "color": Color(0.24, 0.44, 0.48, 1.0), "comp": false},
	]
	for rec: Dictionary in initial_recruits:
		var r_stats: Dictionary = StatRollerLogic.roll_all_stats()
		var cid: StringName = _community.recruit_survivor(rec["name"], rec["class"], r_stats, rec["color"])
		_progression.register_character(cid, rec["class"], r_stats)
		if bool(rec["comp"]):
			_community.toggle_companion(cid)

	_seed_starter_base_stash()
	_zombies.set_hostility_enabled(true)
	_refresh_community_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _seed_starter_base_stash() -> void:
	var tmpls: Dictionary = _community.get_item_templates()
	var starter_items: Array[StringName] = [
		&"eq_head_riot",
		&"eq_body_heavy",
		&"eq_legs_cargo",
		&"eq_feet_boots",
		&"mod_suppressor",
		&"mod_red_dot",
		&"mod_mag_extended",
		&"mod_bipod",
		&"med_painkiller",
	]
	for item_id: StringName in starter_items:
		if tmpls.has(item_id):
			var inst := ItemInstanceLogic.new(_community.id_gen.next_id(&"itm"), item_id, 1)
			_community.base_stash.add_item(inst, tmpls)


func _unhandled_input(event: InputEvent) -> void:
	if _save != null and event.is_action_pressed(InputActions.QUICK_LOAD):
		if _game_started or _game_over_panel.visible:
			_save.load_game("quicksave")
			return

	if not _game_started or _game_over_panel.visible:
		return

	if _save != null and event.is_action_pressed(InputActions.QUICK_SAVE):
		_save.save_game("quicksave")
	elif event.is_action_pressed(InputActions.TOGGLE_COMMUNITY_UI):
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
		if _save != null:
			_save.tracking_playtime = false
		if _load_last_btn != null and _save != null:
			_load_last_btn.visible = _save.has_save("quicksave")
		_game_over_panel.visible = true
		_status_bar.visible = false
		if _reticle_hud != null:
			_reticle_hud.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_refresh_community_ui()


func _on_character_progressed(_char_id: StringName, _level: int, _sp: int, _stp: int) -> void:
	if _community_panel.visible:
		_refresh_community_ui()


func _on_character_data_live_updated(_char_id: StringName, _payload: Dictionary) -> void:
	if _community_panel.visible:
		_refresh_community_ui()


func _on_character_vitals_live_updated(_char_id: StringName, _hp: float, _max_hp: float) -> void:
	if _community_panel.visible:
		_refresh_community_ui()


func _refresh_community_ui() -> void:
	if not _game_started:
		return
	var switch_checks: Dictionary = {}
	for cid: StringName in _community.roster.get_alive_ids():
		switch_checks[cid] = _community.can_switch_to(cid)

	_community_panel.refresh(
		_community.roster,
		_class_names,
		_community.inventories,
		switch_checks,
		_community.get_stats_cache(),
		_community.base_stash,
		_community.is_player_in_base()
	)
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
	var zone_txt: String = "BASE" if _community.is_player_in_base() else "EXPEDICIÓN"
	_status_hint.text = "%s (%s) · %s · %d/2  |  [C] Menú  [F] Relevo  [F5/F9] Guardar/Cargar" % [
		active_name.to_upper(),
		lvl_txt,
		zone_txt,
		_community.roster.companion_ids.size(),
	]


func _build_save_summary() -> Dictionary:
	var active_rec: Dictionary = _community.roster.members.get(_community.roster.active_char_id, {})
	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	return {
		"active_name": str(active_rec.get("name", "Superviviente")),
		"alive_count": _community.roster.get_alive_count(),
		"level": active_prog.level if active_prog != null else 1,
	}


func _update_creator_continue_state() -> void:
	if _creator_panel == null or _save == null:
		return
	if not _save.has_save("quicksave"):
		_creator_panel.set_continue_available(false)
		return
	var slots: Array[Dictionary] = _save.list_saves()
	var info: String = ""
	for slot_info: Dictionary in slots:
		if str(slot_info.get("slot_name", "")) == "quicksave":
			var s: Dictionary = slot_info.get("summary", {}) as Dictionary
			var aname: String = str(s.get("active_name", ""))
			var lvl: int = int(s.get("level", 1))
			var alive: int = int(s.get("alive_count", 0))
			if not aname.is_empty():
				info = "%s Nv.%d · %d sup." % [aname, lvl, alive]
			break
	_creator_panel.set_continue_available(true, info)


func _on_load_game_completed(_slot_name: String, success: bool, _message: String) -> void:
	if not success:
		return
	_creator_panel.visible = false
	_game_over_panel.visible = false
	_community_panel.visible = false
	_status_bar.visible = true
	if _reticle_hud != null:
		_reticle_hud.visible = true
	_game_started = true
	if _save != null:
		_save.tracking_playtime = true
	_zombies.set_hostility_enabled(true)
	_refresh_community_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

