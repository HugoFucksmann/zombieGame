class_name SandboxUiCoordinator
extends Node

## Coordinador de composición de UI de GameSandbox (`scenes/`).
## Conecta MenuRouter (`features/menus/`), MainMenuPanel, OptionsMenuPanel, ConfirmDialogModal,
## InventoryOverlayPanel, CommunityPanel, ProgressionPanel, CharacterCreatorPanel,
## PauseMenuPanel y GameOverPanel sin acoplarlos entre sí.

signal main_character_confirmed(display_name: String, class_id: StringName, rolled_stats: Dictionary)

const SAFE_ZOMBIE_ALERT_RADIUS: float = 18.0
const CONFIRM_RESTART: StringName = &"restart_match"
const CONFIRM_MAIN_MENU: StringName = &"return_main_menu"
const CONFIRM_QUIT: StringName = &"quit_app"

var _community: CommunityService
var _progression: ProgressionService
var _save: SaveService
var _zombies: ZombieService
var _player: Node3D
var _reticle_hud: WeaponReticleHud
var _base_stash_chest: BaseStashChest3D
var _class_names: Dictionary = {}

var _hud_layer: CanvasLayer
var _modal_layer: CanvasLayer
var _overlay_modal_layer: CanvasLayer
var _menu_router: MenuRouter

var _status_bar: PanelContainer
var _zone_icon: TextureRect
var _status_label: Label
var _hud_hints_row: HBoxContainer
var _interact_prompt: PanelContainer
var _ui_alert_banner: PanelContainer
var _ui_alert_label: Label
var _ui_alert_timer: float = 0.0
var _stash_in_range: bool = false

var _main_menu_panel: MainMenuPanel
var _creator_panel: CharacterCreatorPanel
var _inventory_panel: InventoryOverlayPanel
var _community_panel: CommunityPanel
var _progression_panel: ProgressionPanel
var _pause_panel: PauseMenuPanel
var _options_panel: OptionsMenuPanel
var _confirm_modal: ConfirmDialogModal
var _game_over_panel: GameOverPanel

var _game_started: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(
	p_community: CommunityService,
	p_progression: ProgressionService,
	p_save: SaveService,
	p_zombies: ZombieService,
	p_player: Node3D,
	p_reticle_hud: WeaponReticleHud,
	p_base_stash_chest: BaseStashChest3D,
	p_class_names: Dictionary
) -> void:
	_community = p_community
	_progression = p_progression
	_save = p_save
	_zombies = p_zombies
	_player = p_player
	_reticle_hud = p_reticle_hud
	_base_stash_chest = p_base_stash_chest
	_class_names = p_class_names

	_build_layers_and_panels()
	_wire_signals()
	var loaded_cfg: Dictionary = GameSettings.load_and_apply(get_tree())
	if _options_panel != null:
		_options_panel.set_settings(loaded_cfg)
	_sync_hud_hints()
	_update_main_menu_continue_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		GameSettings.set_application_focused(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		GameSettings.set_application_focused(true)


func _process(delta: float) -> void:
	if _ui_alert_timer > 0.0:
		_ui_alert_timer -= delta
		if _ui_alert_banner != null:
			if _ui_alert_timer <= 0.0:
				_ui_alert_banner.visible = false
				_ui_alert_banner.modulate.a = 1.0
			elif _ui_alert_timer < 0.45:
				_ui_alert_banner.modulate.a = clampf(_ui_alert_timer / 0.45, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if (_confirm_modal != null and _confirm_modal.visible) or (_options_panel != null and _options_panel.visible):
		return

	if _save != null and event.is_action_pressed(InputActions.QUICK_LOAD):
		if _game_started or (_game_over_panel != null and _game_over_panel.visible):
			_save.load_game("quicksave")
			get_viewport().set_input_as_handled()
			return

	if not _game_started:
		if _creator_panel != null and _creator_panel.visible and event.is_action_pressed(InputActions.TOGGLE_MOUSE):
			_return_to_main_menu_from_creator()
			get_viewport().set_input_as_handled()
		return

	if _game_over_panel != null and _game_over_panel.visible:
		return

	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		if _menu_router.has_open_window():
			_menu_router.close_active()
		else:
			_menu_router.open_window(&"pause")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(InputActions.TOGGLE_INVENTORY):
		if _menu_router.is_open(&"inventory"):
			_menu_router.close_active()
		elif not _menu_router.is_open(&"pause"):
			_inventory_panel.set_container_mode(false)
			_menu_router.open_window(&"inventory")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(InputActions.INTERACT):
		if _menu_router.is_open(&"inventory") and _inventory_panel.is_container_mode():
			_menu_router.close_active()
			get_viewport().set_input_as_handled()
			return
		if not _menu_router.has_open_window() and _base_stash_chest != null and _base_stash_chest.is_player_in_range():
			_inventory_panel.set_container_mode(true)
			_menu_router.open_window(&"inventory")
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed(InputActions.TOGGLE_COMMUNITY_UI):
		if _menu_router.is_open(&"community"):
			_menu_router.close_active()
		elif not _menu_router.is_open(&"pause"):
			_menu_router.open_window(&"community")
		get_viewport().set_input_as_handled()
		return

	if _menu_router.has_open_window():
		return

	if _save != null and event.is_action_pressed(InputActions.QUICK_SAVE):
		_save.save_game("quicksave")
	elif event.is_action_pressed(InputActions.SWITCH_COMPANION):
		_community.quick_switch_companion()
	elif event.is_action_pressed(InputActions.COMPANION_ORDER_CYCLE):
		_community.cycle_squad_order()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_game_started() -> void:
	if _main_menu_panel != null:
		_main_menu_panel.visible = false
	if _creator_panel != null:
		_creator_panel.visible = false
	if _options_panel != null:
		_options_panel.visible = false
	if _confirm_modal != null:
		_confirm_modal.close_silent()
	_game_started = true
	_menu_router.gameplay_active = true
	_sync_hud_visibility()
	refresh_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func refresh_all() -> void:
	if not _game_started:
		return

	var active_rec: Dictionary = _community.roster.members.get(_community.roster.active_char_id, {})
	var active_name: String = str(active_rec.get("name", ""))
	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	var active_lvl: int = active_prog.level if active_prog != null else 1
	var in_base: bool = _community.is_player_in_base()

	if _zone_icon != null:
		_zone_icon.texture = UiIcons.get_icon(&"action_home" if in_base else &"zone_wild", 28)
		_zone_icon.modulate = UiPalette.STATUS_OK if in_base else UiPalette.HORROR_EMBER
		_zone_icon.tooltip_text = "En base" if in_base else "En zona"

	if _status_label != null:
		_status_label.text = "%s · Nv.%d" % [active_name.to_upper(), active_lvl]

	if _inventory_panel != null:
		_inventory_panel.refresh(
			_community.roster,
			_community.inventories,
			_community.base_stash,
			_community.get_stats_cache(),
			_community.is_player_in_base(),
			active_lvl
		)

	if _community_panel != null:
		var switch_checks: Dictionary = {}
		var char_meta: Dictionary = {}
		for cid: StringName in _community.roster.get_alive_ids():
			switch_checks[cid] = _community.can_switch_to(cid)
			var cid_prog: CharacterProgressionLogic = _progression.get_profile(cid)
			if cid_prog != null:
				char_meta[cid] = {
					"level": cid_prog.level,
					"skill_points": cid_prog.available_skill_points,
					"stat_points": cid_prog.available_stat_points,
				}
		_community_panel.set_diorama_context(_community.inventories, char_meta)
		_community_panel.refresh(
			_community.roster,
			_class_names,
			switch_checks,
			_community.companion_orders
		)
		var selected_id: StringName = _community_panel.get_selected_char_id()
		var rec: Dictionary = _community.roster.members.get(selected_id, {})
		if not rec.is_empty() and _progression_panel != null:
			var prog: CharacterProgressionLogic = _progression.get_profile(selected_id)
			var is_active: bool = (selected_id == _community.roster.active_char_id)
			_progression_panel.refresh(prog, str(rec["name"]), is_active)


func _build_layers_and_panels() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 16
	add_child(_hud_layer)

	_build_status_bar()
	_build_interact_prompt()
	_build_alert_banner()

	_menu_router = MenuRouter.new()
	_menu_router.layer = 24
	add_child(_menu_router)

	_inventory_panel = InventoryOverlayPanel.new()
	_community_panel = CommunityPanel.new()
	_pause_panel = PauseMenuPanel.new()

	_menu_router.register_window(
		&"inventory",
		_inventory_panel,
		MenuRouter.WindowKind.LIVE_OVERLAY,
		Callable(),
		Callable(self, "_on_menu_opened"),
		Callable(self, "_on_menu_closed")
	)
	_menu_router.register_window(
		&"community",
		_community_panel,
		MenuRouter.WindowKind.FULLSCREEN_SAFE,
		Callable(self, "_can_open_strategic_menu"),
		Callable(self, "_on_menu_opened"),
		Callable(self, "_on_menu_closed")
	)
	_menu_router.register_window(
		&"pause",
		_pause_panel,
		MenuRouter.WindowKind.PAUSE_MODAL,
		Callable(),
		Callable(self, "_on_pause_opened"),
		Callable(self, "_on_menu_closed")
	)

	_progression_panel = ProgressionPanel.new()
	_progression_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_community_panel.get_progression_slot().add_child(_progression_panel)
	_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)

	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 30
	_modal_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_modal_layer)

	_main_menu_panel = MainMenuPanel.new()
	_main_menu_panel.visible = true
	_modal_layer.add_child(_main_menu_panel)

	_creator_panel = CharacterCreatorPanel.new()
	_creator_panel.setup(_progression.catalog.get_all())
	_creator_panel.visible = false
	_modal_layer.add_child(_creator_panel)

	_game_over_panel = GameOverPanel.new()
	_modal_layer.add_child(_game_over_panel)

	_overlay_modal_layer = CanvasLayer.new()
	_overlay_modal_layer.layer = 34
	_overlay_modal_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay_modal_layer)

	_options_panel = OptionsMenuPanel.new()
	_overlay_modal_layer.add_child(_options_panel)

	_confirm_modal = ConfirmDialogModal.new()
	_overlay_modal_layer.add_child(_confirm_modal)


func _build_status_bar() -> void:
	_status_bar = PanelContainer.new()
	_status_bar.theme = DarkThemeFactory.get_survival_theme()
	_status_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_bar.offset_left = 18
	_status_bar.offset_top = 12
	_status_bar.offset_right = 18
	_status_bar.offset_bottom = 38
	_status_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_status_bar.visible = false
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.38, 0.28, 8)
	)
	_hud_layer.add_child(_status_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(row)

	_zone_icon = TextureRect.new()
	_zone_icon.texture = UiIcons.get_icon(&"action_home", 28)
	_zone_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_zone_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_zone_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_zone_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zone_icon.modulate = UiPalette.STATUS_OK
	_zone_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_zone_icon)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.modulate = UiPalette.TEXT_PRIMARY
	_status_label.text = "—"
	row.add_child(_status_label)

	_hud_hints_row = HBoxContainer.new()
	_hud_hints_row.add_theme_constant_override("separation", 10)
	_hud_hints_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_hud_hints_row)

	var div := ColorRect.new()
	div.color = UiPalette.TAB_DIVIDER
	div.custom_minimum_size = Vector2(1.0, 14.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_hints_row.add_child(div)

	var hint_specs: Array[Dictionary] = [
		{"icon": &"tab_inventory", "key": "I"},
		{"icon": &"tab_community", "key": "C"},
		{"icon": &"switch_char", "key": "F"},
		{"icon": &"order_follow", "key": "G"},
	]
	for spec: Dictionary in hint_specs:
		var chip: Dictionary = UiChrome.make_icon_key_chip(
			spec["icon"] as StringName,
			str(spec["key"]),
			"",
			13.0
		)
		_hud_hints_row.add_child(chip["row"] as Control)


func _build_interact_prompt() -> void:
	_interact_prompt = PanelContainer.new()
	_interact_prompt.theme = DarkThemeFactory.get_survival_theme()
	_interact_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_prompt.offset_left = -36
	_interact_prompt.offset_top = -132
	_interact_prompt.offset_right = 36
	_interact_prompt.offset_bottom = -98
	_interact_prompt.visible = false
	_interact_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_prompt.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.52, 0.48, 8)
	)
	_hud_layer.add_child(_interact_prompt)

	var chip: Dictionary = UiChrome.make_icon_key_chip(&"slot_stash", "E", "", 18.0)
	var row := chip["row"] as HBoxContainer
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var ico := chip["icon"] as TextureRect
	ico.modulate = Color(0.98, 0.86, 0.45, 1.0)
	_interact_prompt.add_child(row)
	_interact_prompt.add_child(UiChrome.CornerReticleFrame.new(5.0, UiPalette.HORROR_EMBER))


func _build_alert_banner() -> void:
	_ui_alert_banner = PanelContainer.new()
	_ui_alert_banner.theme = DarkThemeFactory.get_survival_theme()
	_ui_alert_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ui_alert_banner.offset_left = -210
	_ui_alert_banner.offset_top = 42
	_ui_alert_banner.offset_right = 210
	_ui_alert_banner.offset_bottom = 76
	_ui_alert_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.visible = false
	_ui_alert_banner.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_alert_panel_style(8, true)
	)
	_hud_layer.add_child(_ui_alert_banner)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.add_child(row)

	var warn_ico := TextureRect.new()
	warn_ico.texture = UiIcons.get_icon(&"zone_wild", 28)
	warn_ico.custom_minimum_size = Vector2(15.0, 15.0)
	warn_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	warn_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	warn_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	warn_ico.modulate = UiPalette.HORROR_EMBER
	warn_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(warn_ico)

	_ui_alert_label = Label.new()
	_ui_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui_alert_label.add_theme_font_size_override("font_size", 12)
	_ui_alert_label.modulate = Color(0.98, 0.86, 0.82, 1.0)
	row.add_child(_ui_alert_label)


func _wire_signals() -> void:
	_menu_router.access_denied.connect(func(wid: StringName) -> void:
		if wid == &"community":
			_show_ui_alert("Zona insegura")
	)

	if _base_stash_chest != null:
		_base_stash_chest.player_proximity_changed.connect(func(in_range: bool) -> void:
			_stash_in_range = in_range
			_sync_hud_visibility()
			if not in_range and _menu_router.is_open(&"inventory") and _inventory_panel.is_container_mode():
				_inventory_panel.set_container_mode(false)
		)

	_main_menu_panel.continue_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_main_menu_panel.new_game_requested.connect(func() -> void:
		_main_menu_panel.visible = false
		_creator_panel.visible = true
	)
	_main_menu_panel.options_requested.connect(func() -> void:
		_options_panel.open_options()
	)
	_main_menu_panel.quit_requested.connect(func() -> void:
		_confirm_modal.open_confirm(
			CONFIRM_QUIT,
			"SALIR DEL JUEGO",
			"¿Deseas cerrar DEADLINE SANCTUARY?",
			"SALIR",
			"CANCELAR [ESC]",
			true
		)
	)

	_creator_panel.character_confirmed.connect(func(display_name: String, class_id: StringName, rolled_stats: Dictionary) -> void:
		main_character_confirmed.emit(display_name, class_id, rolled_stats)
	)
	_creator_panel.back_requested.connect(_return_to_main_menu_from_creator)

	_inventory_panel.backpack_move_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.move_backpack_item(cid, iid, cell)
	)
	_inventory_panel.armor_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.equip_armor_item(cid, iid)
	)
	_inventory_panel.armor_unequip_requested.connect(func(cid: StringName, skey: int, cell: Vector2i) -> void:
		_community.unequip_armor_item(cid, skey, cell)
	)
	_inventory_panel.ranged_equip_requested.connect(func(cid: StringName, iid: StringName, sidx: int) -> void:
		_community.equip_ranged_item(cid, iid, sidx)
	)
	_inventory_panel.ranged_unequip_requested.connect(func(cid: StringName, sidx: int, cell: Vector2i) -> void:
		_community.unequip_ranged_item(cid, sidx, cell)
	)
	_inventory_panel.ranged_select_requested.connect(func(cid: StringName, sidx: int) -> void:
		_community.select_ranged_slot(cid, sidx)
	)
	_inventory_panel.ranged_swap_requested.connect(func(cid: StringName) -> void:
		_community.swap_ranged_slots(cid)
	)
	_inventory_panel.melee_equip_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.equip_melee_item(cid, iid)
	)
	_inventory_panel.mod_attach_requested.connect(func(cid: StringName, sidx: int, mid: StringName) -> void:
		_community.attach_weapon_mod(cid, sidx, mid)
	)
	_inventory_panel.mod_detach_requested.connect(func(cid: StringName, sidx: int, mslot: int, cell: Vector2i) -> void:
		_community.detach_weapon_mod(cid, sidx, mslot, cell)
	)
	_inventory_panel.medicine_use_requested.connect(func(cid: StringName, iid: StringName) -> void:
		_community.use_medicine_item(cid, iid)
	)
	_inventory_panel.stash_deposit_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.deposit_item_to_stash(cid, iid, cell)
	)
	_inventory_panel.stash_withdraw_requested.connect(func(cid: StringName, iid: StringName, cell: Vector2i) -> void:
		_community.withdraw_item_from_stash(cid, iid, cell)
	)
	_inventory_panel.stash_move_requested.connect(func(iid: StringName, cell: Vector2i) -> void:
		_community.move_stash_item(iid, cell)
	)
	_inventory_panel.close_requested.connect(func() -> void:
		_menu_router.close_window(&"inventory")
	)

	_community_panel.tab_changed.connect(func(tab_idx: int) -> void:
		if tab_idx == CommunityPanel.TabIndex.ATTRIBUTES:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.ATTRIBUTES)
		elif tab_idx == CommunityPanel.TabIndex.SKILLS:
			_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)
	)
	_community_panel.inspect_character_requested.connect(func(_id: StringName) -> void: refresh_all())
	_community_panel.switch_character_requested.connect(func(id: StringName) -> void:
		_community.switch_to_character(id)
		refresh_all()
	)
	_community_panel.toggle_companion_requested.connect(func(id: StringName) -> void:
		_community.toggle_companion(id)
		refresh_all()
	)
	_community_panel.companion_order_requested.connect(func(id: StringName, oid: StringName) -> void:
		_community.set_companion_order(id, oid)
	)
	_community_panel.simulate_permadeath_requested.connect(func(id: StringName) -> void:
		_community.kill_member_permanently(id)
		refresh_all()
	)
	_community_panel.close_requested.connect(func() -> void:
		_menu_router.close_window(&"community")
	)

	_progression_panel.skill_invest_requested.connect(func(cid: StringName, sid: StringName) -> void:
		_progression.invest_skill(cid, sid)
		refresh_all()
	)
	_progression_panel.stat_invest_requested.connect(func(cid: StringName, stid: StringName) -> void:
		_progression.invest_stat(cid, stid)
		refresh_all()
	)
	if OS.is_debug_build():
		_progression_panel.test_xp_requested.connect(func() -> void:
			_progression.grant_xp_to_active(50)
			refresh_all()
		)

	_pause_panel.resume_requested.connect(func() -> void:
		_menu_router.close_window(&"pause")
	)
	_pause_panel.quick_save_requested.connect(func() -> void:
		if _save != null:
			_save.save_game("quicksave")
			_pause_panel.set_load_available(true, "Guardado")
	)
	_pause_panel.quick_load_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_pause_panel.options_requested.connect(func() -> void:
		_options_panel.open_options()
	)
	_pause_panel.restart_requested.connect(func() -> void:
		_confirm_modal.open_confirm(
			CONFIRM_RESTART,
			"REINICIAR PARTIDA",
			"Se perderá el progreso no guardado de la sesión actual.",
			"REINICIAR",
			"CANCELAR [ESC]",
			true
		)
	)
	_pause_panel.main_menu_requested.connect(func() -> void:
		_confirm_modal.open_confirm(
			CONFIRM_MAIN_MENU,
			"MENÚ PRINCIPAL",
			"¿Volver al menú principal? Se perderá el progreso no guardado.",
			"MENÚ PRINCIPAL",
			"CANCELAR [ESC]",
			true
		)
	)
	_pause_panel.quit_requested.connect(func() -> void:
		_confirm_modal.open_confirm(
			CONFIRM_QUIT,
			"SALIR DEL JUEGO",
			"¿Cerrar el juego? Se perderá el progreso no guardado.",
			"SALIR",
			"CANCELAR [ESC]",
			true
		)
	)

	_game_over_panel.load_save_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_game_over_panel.retry_requested.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	_game_over_panel.main_menu_requested.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)

	_options_panel.settings_applied.connect(func(cfg: Dictionary) -> void:
		GameSettings.save_and_apply(cfg, get_tree())
		_sync_hud_hints()
	)
	_options_panel.defaults_restored.connect(func() -> void:
		GameSettings.save_and_apply(GameSettings.DEFAULT_SETTINGS, get_tree())
		_sync_hud_hints()
	)
	_options_panel.close_requested.connect(func() -> void:
		_options_panel.visible = false
	)
	_confirm_modal.confirmed.connect(_on_confirm_modal_accepted)

	_community.roster_changed.connect(refresh_all)
	EventBus.character_progressed.connect(_on_live_data_event_3)
	EventBus.character_effective_stats_updated.connect(_on_live_data_event_2)
	EventBus.character_loadout_updated.connect(_on_live_data_event_2)
	EventBus.character_vitals_updated.connect(_on_live_vitals_event)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.load_game_completed.connect(_on_load_game_completed)


func _can_open_strategic_menu() -> bool:
	if _community != null and _community.is_player_in_base():
		return true
	if _player == null:
		return true
	var tree: SceneTree = get_tree()
	if tree == null:
		return true
	var p_pos: Vector3 = _player.global_position
	var r_sq: float = SAFE_ZOMBIE_ALERT_RADIUS * SAFE_ZOMBIE_ALERT_RADIUS
	for node: Node in tree.get_nodes_in_group(EntityTags.GROUP_ZOMBIE):
		var z3 := node as Node3D
		if z3 == null or not z3.visible:
			continue
		if not bool(z3.get_meta(EntityTags.META_ALERTED, false)):
			continue
		if SimLod.flat_distance_sq(z3.global_position, p_pos) <= r_sq:
			return false
	return true


func _on_menu_opened() -> void:
	_sync_hud_visibility()
	refresh_all()


func _on_pause_opened() -> void:
	_sync_hud_visibility()
	if _pause_panel != null and _save != null:
		var info: Dictionary = _save.inspect_save("quicksave")
		var ok: bool = bool(info.get("exists", false)) and bool(info.get("ok", false))
		_pause_panel.set_load_available(ok, "")


func _on_menu_closed() -> void:
	_sync_hud_visibility()
	refresh_all()


func _sync_hud_visibility() -> void:
	var in_live_play: bool = _game_started and (_game_over_panel == null or not _game_over_panel.visible)
	var menu_open: bool = _menu_router.has_open_window()
	if _status_bar != null:
		_status_bar.visible = in_live_play and not menu_open
	if _interact_prompt != null:
		_interact_prompt.visible = in_live_play and not menu_open and _stash_in_range
	if _reticle_hud != null:
		_reticle_hud.visible = in_live_play and not menu_open
	_sync_hud_hints()


func _sync_hud_hints() -> void:
	if _hud_hints_row != null:
		_hud_hints_row.visible = GameSettings.should_show_hud_hints()
	if _reticle_hud != null:
		_reticle_hud.sync_settings()


func _on_live_data_event_3(_a: StringName, _b: int, _c: int, _d: int) -> void:
	if _menu_router.has_open_window():
		refresh_all()


func _on_live_data_event_2(_a: StringName, _b: Dictionary) -> void:
	if _menu_router.has_open_window():
		refresh_all()


func _on_live_vitals_event(_a: StringName, _b: float, _c: float) -> void:
	if _menu_router.has_open_window():
		refresh_all()


func _on_character_died_permanently(_dead_id: StringName, _community_id: StringName) -> void:
	if _community.roster.get_alive_count() <= 0:
		if _zombies != null:
			_zombies.set_hostility_enabled(false)
		if _save != null:
			_save.tracking_playtime = false
		_menu_router.gameplay_active = false
		_menu_router.close_all()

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
		_sync_hud_visibility()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		refresh_all()


func _return_to_main_menu_from_creator() -> void:
	if _creator_panel != null:
		_creator_panel.visible = false
	if _main_menu_panel != null:
		_main_menu_panel.visible = true
	_update_main_menu_continue_state()


func _on_confirm_modal_accepted(action_id: StringName) -> void:
	match action_id:
		CONFIRM_RESTART, CONFIRM_MAIN_MENU:
			get_tree().paused = false
			get_tree().reload_current_scene()
		CONFIRM_QUIT:
			get_tree().paused = false
			get_tree().quit()


func _update_main_menu_continue_state() -> void:
	if _main_menu_panel == null or _save == null:
		return
	var info_res: Dictionary = _save.inspect_save("quicksave")
	if not bool(info_res.get("exists", false)):
		_main_menu_panel.clear_save_error()
		_main_menu_panel.set_continue_available(false)
		return
	if not bool(info_res.get("ok", false)):
		_main_menu_panel.set_continue_incompatible(str(info_res.get("error", "Partida guardada incompatible.")))
		return
	var s: Dictionary = info_res.get("summary", {}) as Dictionary
	var aname: String = str(s.get("active_name", ""))
	var lvl: int = int(s.get("level", 1))
	var alive: int = int(s.get("alive_count", 0))
	var info: String = ""
	if not aname.is_empty():
		info = "%s Nv.%d · %d sup." % [aname, lvl, alive]
	_main_menu_panel.set_continue_available(true, info)


func _show_ui_alert(message: String) -> void:
	if _ui_alert_banner == null or _ui_alert_label == null:
		return
	var clean: String = message.strip_edges()
	if clean.is_empty():
		return
	_ui_alert_label.text = clean
	_ui_alert_banner.modulate.a = 1.0
	_ui_alert_banner.visible = true
	_ui_alert_timer = 3.0


func _on_load_game_completed(_slot_name: String, success: bool, message: String) -> void:
	if not success:
		if _main_menu_panel != null and _main_menu_panel.visible:
			_main_menu_panel.show_save_error(message)
		if _game_over_panel != null and _game_over_panel.visible:
			_game_over_panel.show_load_error(message)
		if _menu_router.has_open_window():
			_show_ui_alert(message)
		return

	_ui_alert_timer = 0.0
	if _ui_alert_banner != null:
		_ui_alert_banner.visible = false
	if _main_menu_panel != null:
		_main_menu_panel.clear_save_error()
		_main_menu_panel.visible = false
	if _creator_panel != null:
		_creator_panel.visible = false
	if _options_panel != null:
		_options_panel.visible = false
	if _confirm_modal != null:
		_confirm_modal.close_silent()
	if _game_over_panel != null:
		_game_over_panel.clear_load_error()
		_game_over_panel.visible = false

	_game_started = true
	_menu_router.gameplay_active = true
	_menu_router.close_all()
	_sync_hud_visibility()
	if _save != null:
		_save.tracking_playtime = true
	if _zombies != null:
		_zombies.set_hostility_enabled(true)
	refresh_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
