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
var _game_over_panel: SandboxGameOverPanel
var _reticle_hud: WeaponReticleHud
var _status_bar: PanelContainer
var _status_hint: Label
var _ui_alert_banner: PanelContainer
var _ui_alert_label: Label
var _ui_alert_timer: float = 0.0

var _class_names: Dictionary = {}
var _game_started: bool = false


func _ready() -> void:
	InputActions.ensure_registered()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	SandboxArenaBuilder.build(self, CommunityService.BASE_ZONE_RADIUS)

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


func _process(delta: float) -> void:
	if _ui_alert_timer > 0.0:
		_ui_alert_timer -= delta
		if _ui_alert_timer <= 0.0 and _ui_alert_banner != null:
			_ui_alert_banner.visible = false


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
	_status_hint.text = "[C] Menú  ·  [F] Relevo  ·  [G] Orden esc."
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
	_community_panel.companion_order_requested.connect(func(id: StringName, oid: StringName) -> void:
		_community.set_companion_order(id, oid)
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
	if OS.is_debug_build():
		_progression_panel.test_xp_requested.connect(func() -> void:
			_progression.grant_xp_to_active(50)
			_refresh_community_ui()
		)

	_game_over_panel = SandboxGameOverPanel.new()
	_game_over_panel.load_save_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_game_over_panel.retry_requested.connect(func() -> void: get_tree().reload_current_scene())
	_ui_layer.add_child(_game_over_panel)

	_ui_alert_banner = PanelContainer.new()
	_ui_alert_banner.theme = DarkThemeFactory.get_survival_theme()
	_ui_alert_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ui_alert_banner.offset_left = -320
	_ui_alert_banner.offset_top = 18
	_ui_alert_banner.offset_right = 320
	_ui_alert_banner.offset_bottom = 66
	_ui_alert_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.visible = false
	_ui_alert_banner.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(10, Color(0.55, 0.18, 0.16, 0.94))
	)
	_ui_layer.add_child(_ui_alert_banner)

	_ui_alert_label = Label.new()
	_ui_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui_alert_label.add_theme_font_size_override("font_size", 13)
	_ui_alert_label.modulate = Color(0.98, 0.86, 0.82, 1.0)
	_ui_alert_banner.add_child(_ui_alert_label)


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
		var r_stats: Dictionary = StatUpgradeLogic.roll_all_stats()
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
	elif event.is_action_pressed(InputActions.COMPANION_ORDER_CYCLE) and not _community_panel.visible:
		_community.cycle_squad_order()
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
		var save_info: Dictionary = _save.inspect_save("quicksave") if _save != null else {"exists": false, "ok": false, "error": ""}
		if bool(save_info.get("exists", false)):
			if bool(save_info.get("ok", false)):
				_game_over_panel.set_load_available(true)
			else:
				_game_over_panel.set_load_incompatible(str(save_info.get("error", "Partida guardada incompatible.")))
		else:
			_game_over_panel.clear_load_error()
			_game_over_panel.set_load_available(false)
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
		_community.is_player_in_base(),
		_community.companion_orders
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
	_status_hint.text = "%s (%s) · %s · %d/2  |  [C] Menú  [F] Relevo  [G] Orden  [F5/F9] Guardar/Cargar" % [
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
	var info_res: Dictionary = _save.inspect_save("quicksave")
	if not bool(info_res.get("exists", false)):
		_creator_panel.clear_save_error()
		_creator_panel.set_continue_available(false)
		return
	if not bool(info_res.get("ok", false)):
		_creator_panel.set_continue_incompatible(str(info_res.get("error", "Partida guardada incompatible.")))
		return
	var s: Dictionary = info_res.get("summary", {}) as Dictionary
	var aname: String = str(s.get("active_name", ""))
	var lvl: int = int(s.get("level", 1))
	var alive: int = int(s.get("alive_count", 0))
	var info: String = ""
	if not aname.is_empty():
		info = "%s Nv.%d · %d sup." % [aname, lvl, alive]
	_creator_panel.set_continue_available(true, info)


func _show_ui_alert(message: String) -> void:
	if _ui_alert_banner == null or _ui_alert_label == null:
		return
	var clean: String = message.strip_edges()
	if clean.is_empty():
		return
	_ui_alert_label.text = clean
	_ui_alert_banner.visible = true
	_ui_alert_timer = 5.0


func _on_load_game_completed(_slot_name: String, success: bool, message: String) -> void:
	if not success:
		if _creator_panel != null and _creator_panel.visible:
			_creator_panel.show_save_error(message)
		if _game_over_panel != null and _game_over_panel.visible:
			_game_over_panel.show_load_error(message)
		if _community_panel != null and _community_panel.visible:
			_show_ui_alert(message)
		return
	_ui_alert_timer = 0.0
	if _ui_alert_banner != null:
		_ui_alert_banner.visible = false
	if _creator_panel != null:
		_creator_panel.clear_save_error()
		_creator_panel.visible = false
	if _game_over_panel != null:
		_game_over_panel.clear_load_error()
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
