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


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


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
		_options_panel.visible = false
	if _confirm_modal != null:
		_confirm_modal.close_silent()
	if _game_over_panel != null:
		_game_over_panel.clear_load_error()
		_game_over_panel.visible = false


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
	var s: Dictionary = info_res.get("summary", {}) as Dictionary
	var aname: String = str(s.get("active_name", ""))
	var lvl: int = int(s.get("level", 1))
	var alive: int = int(s.get("alive_count", 0))
	var info: String = ""
	if not aname.is_empty():
		info = "%s Nv.%d · %d sup." % [aname, lvl, alive]
	_main_menu_panel.set_continue_available(true, info)


func refresh_pause_load_state() -> void:
	if _pause_panel != null and _save != null:
		var info: Dictionary = _save.inspect_save("quicksave")
		var ok: bool = bool(info.get("exists", false)) and bool(info.get("ok", false))
		_pause_panel.set_load_available(ok, "")


func show_game_over() -> void:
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
					_pause_panel.set_load_available(true, "Guardado")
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
		settings_changed.emit()
	)
	_options_panel.defaults_restored.connect(func() -> void:
		GameSettings.save_and_apply(GameSettings.DEFAULT_SETTINGS, get_tree())
		settings_changed.emit()
	)
	_options_panel.close_requested.connect(func() -> void:
		_options_panel.visible = false
	)
	_confirm_modal.confirmed.connect(_on_confirm_modal_accepted)


func _return_to_main_menu_from_creator() -> void:
	if _creator_panel != null:
		_creator_panel.visible = false
	if _main_menu_panel != null:
		_main_menu_panel.visible = true
	update_main_menu_continue_state()


func _on_confirm_modal_accepted(action_id: StringName) -> void:
	match action_id:
		CONFIRM_RESTART, CONFIRM_MAIN_MENU:
			get_tree().paused = false
			get_tree().reload_current_scene()
		CONFIRM_QUIT:
			get_tree().paused = false
			get_tree().quit()
