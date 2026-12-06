class_name SandboxSystemMenus
extends Node

## Gestor de pantallas modales de sistema de `GameSandbox` (`scenes/`):
## Menú principal, creador de personaje, game over, opciones, modal de confirmación
## y acciones del menú de pausa (guardar/cargar/reiniciar/salir).

signal main_character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary)
signal load_succeeded()
signal settings_changed()

const CONFIRM_RESTART: StringName = &"restart_match"
const CONFIRM_MAIN_MENU: StringName = &"return_main_menu"
const CONFIRM_QUIT: StringName = &"quit_app"
const CONFIRM_DISCARD_OPTIONS: StringName = &"discard_options"

var _save: SaveService
var _menu_router: MenuRouter
var _pause_panel: PauseMenuPanel
var _hud_overlay: SandboxHudOverlay

var _modal_layer: CanvasLayer
var _overlay_modal_layer: CanvasLayer
var _main_menu_panel: MainMenuPanel
var _creator_panel: CharacterCreatorPanel
var _game_over_panel: GameOverPanel
var _options_panel: OptionsMenuPanel
var _confirm_modal: ConfirmDialogModal

var _current_day: int = 1
var _zombies_killed: int = 0
var _survivors_lost: int = 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.world_time_updated.is_connected(_on_world_time_updated):
		EventBus.world_time_updated.disconnect(_on_world_time_updated)
	if EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.disconnect(_on_entity_died)
	if EventBus.character_died_permanently.is_connected(_on_character_died_permanently):
		EventBus.character_died_permanently.disconnect(_on_character_died_permanently)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


func setup(
	p_save: SaveService,
	p_menu_router: MenuRouter,
	p_pause_panel: PauseMenuPanel,
	p_hud_overlay: SandboxHudOverlay
) -> void:
	_save = p_save
	_menu_router = p_menu_router
	_pause_panel = p_pause_panel
	_hud_overlay = p_hud_overlay
	_build_modal_layers()
	_wire_signals()


func set_initial_settings(cfg: Dictionary) -> void:
	if _options_panel != null:
		_options_panel.set_settings(cfg)


func is_blocking_input() -> bool:
	var confirm_open: bool = _confirm_modal != null and _confirm_modal.visible
	var options_open: bool = _options_panel != null and _options_panel.visible
	return confirm_open or options_open


func is_game_over_visible() -> bool:
	return _game_over_panel != null and _game_over_panel.visible


func handle_pre_game_input(event: InputEvent) -> bool:
	if _creator_panel != null and _creator_panel.visible and event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		_return_to_main_menu_from_creator()
		return true
	return false


func hide_all_modals() -> void:
	if _main_menu_panel != null:
		_main_menu_panel.clear_save_error()
		_main_menu_panel.visible = false
	if _creator_panel != null:
		_creator_panel.visible = false
	if _options_panel != null:
		_options_panel.close_immediately()
	if _confirm_modal != null:
		_confirm_modal.close_silent()
	if _game_over_panel != null:
		_game_over_panel.clear_load_error()
		_game_over_panel.visible = false


func _format_save_summary(info_res: Dictionary) -> String:
	var s: Dictionary = info_res.get("summary", {}) as Dictionary
	var aname: String = str(s.get("active_name", ""))
	if aname.is_empty():
		return ""
	var lvl: int = int(s.get("level", 1))
	var alive: int = int(s.get("alive_count", 0))
	return "%s Nv.%d · %d sup." % [aname, lvl, alive]


func update_main_menu_continue_state() -> void:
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
	_main_menu_panel.set_continue_available(true, _format_save_summary(info_res))


func refresh_pause_load_state(note_text: String = "") -> void:
	if _pause_panel == null or _save == null:
		return
	var info: Dictionary = _save.inspect_save("quicksave")
	var exists: bool = bool(info.get("exists", false))
	var ok: bool = exists and bool(info.get("ok", false))
	var summary_txt: String = "Sin guardado rápido"
	if ok:
		var formatted: String = _format_save_summary(info)
		summary_txt = "Guardado: %s" % formatted if not formatted.is_empty() else "Guardado disponible"
	elif exists:
		summary_txt = "Guardado incompatible"
	_pause_panel.set_load_available(ok, note_text, summary_txt)


func show_game_over() -> void:
	if _game_over_panel == null:
		return
	var playtime: float = _save.playtime_sec if _save != null else 0.0
	_game_over_panel.set_run_summary(_current_day, playtime, _zombies_killed, _survivors_lost)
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


func handle_load_game_completed(success: bool, message: String) -> void:
	if not success:
		if _main_menu_panel != null and _main_menu_panel.visible:
			_main_menu_panel.show_save_error(message)
		if _game_over_panel != null and _game_over_panel.visible:
			_game_over_panel.show_load_error(message)
		if _menu_router != null and _menu_router.is_open(&"pause") and _pause_panel != null:
			_pause_panel.show_load_error(message)
		elif _menu_router != null and _menu_router.has_open_window() and _hud_overlay != null:
			_hud_overlay.show_alert(message)
		return

	if _hud_overlay != null:
		_hud_overlay.hide_alert()
	hide_all_modals()
	load_succeeded.emit()


func _build_modal_layers() -> void:
	_modal_layer = CanvasLayer.new()
	_modal_layer.layer = 30
	_modal_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_modal_layer)

	_main_menu_panel = MainMenuPanel.new()
	_main_menu_panel.visible = true
	_modal_layer.add_child(_main_menu_panel)

	_creator_panel = CharacterCreatorPanel.new()
	_creator_panel.setup()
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


func _wire_signals() -> void:
	EventBus.world_time_updated.connect(_on_world_time_updated)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.world_state_reset.connect(_on_world_state_reset)

	_main_menu_panel.continue_requested.connect(func() -> void:
		if _save != null:
			_save.load_game("quicksave")
	)
	_main_menu_panel.new_game_requested.connect(func() -> void:
		_creator_panel.modulate.a = 1.0
		_creator_panel.visible = true
		_main_menu_panel.visible = false
		var content: Control = _creator_panel.get_content_panel()
		if content != null:
			UiChrome.animate_panel_enter(content, content, 0.16)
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

	_creator_panel.character_confirmed.connect(func(display_name: String, skin_id: StringName, rolled_stats: Dictionary) -> void:
		main_character_confirmed.emit(display_name, skin_id, rolled_stats)
	)
	_creator_panel.back_requested.connect(_return_to_main_menu_from_creator)

	if _pause_panel != null:
		_pause_panel.resume_requested.connect(func() -> void:
			if _menu_router != null:
				_menu_router.close_window(&"pause")
		)
		_pause_panel.quick_save_requested.connect(func() -> void:
			if _save != null:
				if _save.save_game("quicksave"):
					refresh_pause_load_state("Partida guardada")
				else:
					refresh_pause_load_state()
					_pause_panel.show_load_error("Error al guardar")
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
	_game_over_panel.main_menu_requested.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)

	_options_panel.settings_applied.connect(func(cfg: Dictionary) -> void:
		GameSettings.save_and_apply(cfg, get_tree())
		settings_changed.emit()
	)
	_options_panel.defaults_restored.connect(func() -> void:
		GameSettings.save_and_apply(GameSettings.DEFAULT_SETTINGS, get_tree())
		settings_changed.emit()
	)
	_options_panel.close_requested.connect(_on_options_close_requested)
	_confirm_modal.confirmed.connect(_on_confirm_modal_accepted)
	_confirm_modal.cancelled.connect(_on_confirm_modal_cancelled)


func _on_options_close_requested() -> void:
	if _options_panel == null:
		return
	if _options_panel.has_unsaved_changes():
		_confirm_modal.open_confirm(
			CONFIRM_DISCARD_OPTIONS,
			"CAMBIOS SIN APLICAR",
			"¿Cerrar opciones y descartar los cambios sin aplicar?",
			"DESCARTAR",
			"SEGUIR EDITANDO",
			false
		)
		return
	_options_panel.close_immediately()
	_restore_underlying_focus()


func _return_to_main_menu_from_creator() -> void:
	if _creator_panel != null:
		_creator_panel.visible = false
	if _main_menu_panel != null:
		_main_menu_panel.visible = true
	update_main_menu_continue_state()


func _on_confirm_modal_accepted(action_id: StringName) -> void:
	match action_id:
		CONFIRM_DISCARD_OPTIONS:
			if _options_panel != null:
				_options_panel.discard_and_close()
			_restore_underlying_focus()
		CONFIRM_RESTART, CONFIRM_MAIN_MENU:
			get_tree().paused = false
			get_tree().reload_current_scene()
		CONFIRM_QUIT:
			get_tree().paused = false
			get_tree().quit()


func _on_confirm_modal_cancelled(action_id: StringName) -> void:
	if action_id == CONFIRM_DISCARD_OPTIONS and _options_panel != null and _options_panel.visible:
		_options_panel.focus_default()
		return
	_restore_underlying_focus()


func _restore_underlying_focus() -> void:
	if _menu_router != null and _menu_router.is_open(&"pause") and _pause_panel != null:
		_pause_panel.focus_default()
	elif _main_menu_panel != null and _main_menu_panel.visible:
		_main_menu_panel.focus_default()


func _on_world_time_updated(_hours: float, _phase_id: StringName, day_count: int) -> void:
	_current_day = maxi(1, day_count)


func _on_entity_died(_entity_id: StringName, entity_type: StringName, _pos: Vector3) -> void:
	if not EntityTags.NON_XP_TYPES.has(entity_type):
		_zombies_killed += 1


func _on_character_died_permanently(_char_id: StringName, _community_id: StringName) -> void:
	_survivors_lost += 1


func _on_world_state_reset() -> void:
	_current_day = 1
	_zombies_killed = 0
	_survivors_lost = 0
