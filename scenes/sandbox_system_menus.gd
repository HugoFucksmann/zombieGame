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
const CONFIRM_OVERWRITE_SLOT: StringName = &"overwrite_save_slot"
const CONFIRM_LOAD_SLOT: StringName = &"load_save_slot"
const CONFIRM_DELETE_SLOT: StringName = &"delete_save_slot"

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
var _save_slots_modal: SaveSlotsModal
var _confirm_modal: ConfirmDialogModal

var _current_day: int = 1
var _zombies_killed: int = 0
var _survivors_lost: int = 0
var _pending_slot_name: String = ""
var _latest_valid_slot: String = SaveAutosaveLogic.SLOT_QUICKSAVE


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
	if EventBus.save_game_completed.is_connected(_on_save_game_completed):
		EventBus.save_game_completed.disconnect(_on_save_game_completed)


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
	var slots_open: bool = _save_slots_modal != null and _save_slots_modal.visible
	return confirm_open or options_open or slots_open


func is_game_over_visible() -> bool:
	return _game_over_panel != null and _game_over_panel.visible


func load_latest_save() -> void:
	if _save != null:
		_save.load_game(_latest_valid_slot)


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
	if _save_slots_modal != null:
		_save_slots_modal.close_silent()
	if _confirm_modal != null:
		_confirm_modal.close_silent()
	if _game_over_panel != null:
		_game_over_panel.clear_load_error()
		_game_over_panel.visible = false
	_pending_slot_name = ""


func _format_save_summary(info_res: Dictionary) -> String:
	var s: Dictionary = info_res.get("summary", {}) as Dictionary
	var aname: String = str(s.get("active_name", ""))
	if aname.is_empty():
		return ""
	var lvl: int = int(s.get("level", 1))
	var alive: int = int(s.get("alive_count", 0))
	var day_num: int = int(s.get("day", 1))
	return "%s Nv.%d · %d sup. · Día %d" % [aname, lvl, alive, day_num]


func _build_slots_view_data() -> Array[Dictionary]:
	if _save == null:
		return []
	var raw_slots: Array[Dictionary] = _save.inspect_known_slots(SaveAutosaveLogic.STANDARD_SLOTS)
	var out: Array[Dictionary] = []
	for info: Dictionary in raw_slots:
		var row: Dictionary = info.duplicate(true)
		var sname: String = str(row.get("slot_name", ""))
		row["display_name"] = SaveAutosaveLogic.get_slot_display_name(sname)
		row["is_autosave"] = SaveAutosaveLogic.is_autosave_slot(sname)
		out.append(row)
	return out


func _find_first_incompatible_error() -> String:
	if _save == null:
		return ""
	for info: Dictionary in _save.inspect_known_slots(SaveAutosaveLogic.STANDARD_SLOTS):
		if bool(info.get("exists", false)) and not bool(info.get("ok", false)):
			return str(info.get("error", "Partida guardada incompatible."))
	return ""


func _has_any_slot_on_disk() -> bool:
	if _save == null:
		return false
	if not _save.list_saves().is_empty():
		return true
	for info: Dictionary in _save.inspect_known_slots(SaveAutosaveLogic.STANDARD_SLOTS):
		if bool(info.get("exists", false)):
			return true
	return false


func update_main_menu_continue_state() -> void:
	if _main_menu_panel == null or _save == null:
		return
	var latest: Dictionary = _save.get_latest_save()
	var any_slot: bool = _has_any_slot_on_disk()
	if not latest.is_empty():
		_latest_valid_slot = str(latest.get("slot_name", SaveAutosaveLogic.SLOT_QUICKSAVE))
		var slot_lbl: String = SaveAutosaveLogic.get_slot_display_name(_latest_valid_slot)
		var sum_txt: String = _format_save_summary(latest)
		var chip_txt: String = "%s · %s" % [sum_txt, slot_lbl] if not sum_txt.is_empty() else slot_lbl
		_main_menu_panel.set_continue_available(true, chip_txt)
		_main_menu_panel.set_load_menu_available(true)
		return

	_latest_valid_slot = SaveAutosaveLogic.SLOT_QUICKSAVE
	var incomp_err: String = _find_first_incompatible_error()
	if not incomp_err.is_empty():
		_main_menu_panel.set_continue_incompatible(incomp_err)
		_main_menu_panel.set_load_menu_available(any_slot)
		return

	_main_menu_panel.clear_save_error()
	_main_menu_panel.set_continue_available(false)
	_main_menu_panel.set_load_menu_available(any_slot)


func refresh_pause_load_state(note_text: String = "") -> void:
	if _pause_panel == null or _save == null:
		return
	var info: Dictionary = _save.inspect_save(SaveAutosaveLogic.SLOT_QUICKSAVE)
	var exists: bool = bool(info.get("exists", false))
	var ok: bool = exists and bool(info.get("ok", false))
	var has_any: bool = not _save.list_saves().is_empty()
	var summary_txt: String = "Sin guardado rápido"
	if ok:
		var formatted: String = _format_save_summary(info)
		summary_txt = "Rápido: %s" % formatted if not formatted.is_empty() else "Guardado rápido disponible"
	elif exists:
		summary_txt = "Guardado rápido incompatible"
	_pause_panel.set_load_available(ok, note_text, summary_txt, has_any)


func show_game_over() -> void:
	if _game_over_panel == null:
		return
	var playtime: float = _save.playtime_sec if _save != null else 0.0
	_game_over_panel.set_run_summary(_current_day, playtime, _zombies_killed, _survivors_lost)
	var all_valid: Array[Dictionary] = _save.list_saves() if _save != null else []
	var latest: Dictionary = _save.get_latest_save() if _save != null else {}
	if not latest.is_empty():
		_latest_valid_slot = str(latest.get("slot_name", SaveAutosaveLogic.SLOT_QUICKSAVE))
		_game_over_panel.set_load_available(
			true,
			SaveAutosaveLogic.get_slot_display_name(_latest_valid_slot),
			all_valid.size() > 1
		)
	else:
		_latest_valid_slot = SaveAutosaveLogic.SLOT_QUICKSAVE
		var incomp_err: String = _find_first_incompatible_error()
		if not incomp_err.is_empty():
			_game_over_panel.set_load_incompatible(incomp_err)
		else:
			_game_over_panel.clear_load_error()
			_game_over_panel.set_load_available(false)
	_game_over_panel.visible = true


func handle_load_game_completed(success: bool, message: String) -> void:
	if not success:
		if _save_slots_modal != null and _save_slots_modal.visible:
			_save_slots_modal.show_error(message)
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

	_save_slots_modal = SaveSlotsModal.new()
	_overlay_modal_layer.add_child(_save_slots_modal)

	_confirm_modal = ConfirmDialogModal.new()
	_overlay_modal_layer.add_child(_confirm_modal)


func _wire_signals() -> void:
	EventBus.world_time_updated.connect(_on_world_time_updated)
	EventBus.entity_died.connect(_on_entity_died)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.world_state_reset.connect(_on_world_state_reset)
	EventBus.save_game_completed.connect(_on_save_game_completed)

	_main_menu_panel.continue_requested.connect(func() -> void:
		load_latest_save()
	)
	_main_menu_panel.load_game_requested.connect(func() -> void:
		_open_save_slots(SaveSlotsModal.Mode.LOAD)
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
				if _save.save_game(SaveAutosaveLogic.SLOT_QUICKSAVE):
					refresh_pause_load_state("Guardado rápido listo")
				else:
					refresh_pause_load_state()
					_pause_panel.show_load_error("Error al guardar")
		)
		_pause_panel.quick_load_requested.connect(func() -> void:
			if _save != null:
				_save.load_game(SaveAutosaveLogic.SLOT_QUICKSAVE)
		)
		_pause_panel.save_slots_requested.connect(func() -> void:
			_open_save_slots(SaveSlotsModal.Mode.SAVE)
		)
		_pause_panel.load_slots_requested.connect(func() -> void:
			_open_save_slots(SaveSlotsModal.Mode.LOAD)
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
		load_latest_save()
	)
	_game_over_panel.load_slots_requested.connect(func() -> void:
		_open_save_slots(SaveSlotsModal.Mode.LOAD)
	)
	_game_over_panel.main_menu_requested.connect(func() -> void:
		get_tree().paused = false
		get_tree().reload_current_scene()
	)

	_save_slots_modal.slot_save_requested.connect(_on_slot_save_requested)
	_save_slots_modal.slot_load_requested.connect(_on_slot_load_requested)
	_save_slots_modal.slot_delete_requested.connect(_on_slot_delete_requested)
	_save_slots_modal.close_requested.connect(_on_save_slots_closed)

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


func _open_save_slots(mode: int) -> void:
	if _save_slots_modal == null:
		return
	_save_slots_modal.open_slots(mode, _build_slots_view_data())


func _on_slot_save_requested(slot_name: String, slot_exists: bool) -> void:
	if slot_exists:
		_pending_slot_name = slot_name
		var disp: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
		_confirm_modal.open_confirm(
			CONFIRM_OVERWRITE_SLOT,
			"SOBRESCRIBIR RANURA",
			"¿Sobrescribir %s con el progreso actual?" % disp,
			"SOBRESCRIBIR",
			"CANCELAR [ESC]",
			false
		)
		return
	_execute_save_to_slot(slot_name)


func _on_slot_load_requested(slot_name: String) -> void:
	if _menu_router != null and _menu_router.is_open(&"pause"):
		_pending_slot_name = slot_name
		var disp: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
		_confirm_modal.open_confirm(
			CONFIRM_LOAD_SLOT,
			"CARGAR PARTIDA",
			"¿Cargar %s? Se perderá el progreso no guardado de la sesión actual." % disp,
			"CARGAR",
			"CANCELAR [ESC]",
			false
		)
		return
	if _save != null:
		_save.load_game(slot_name)


func _on_slot_delete_requested(slot_name: String) -> void:
	_pending_slot_name = slot_name
	var disp: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
	_confirm_modal.open_confirm(
		CONFIRM_DELETE_SLOT,
		"BORRAR PARTIDA",
		"¿Eliminar permanentemente %s? Esta acción no se puede deshacer." % disp,
		"BORRAR",
		"CANCELAR [ESC]",
		true
	)


func _on_save_slots_closed() -> void:
	_pending_slot_name = ""
	if _main_menu_panel != null and _main_menu_panel.visible:
		update_main_menu_continue_state()
	elif _menu_router != null and _menu_router.is_open(&"pause"):
		refresh_pause_load_state()
	elif _game_over_panel != null and _game_over_panel.visible:
		show_game_over()
	_restore_underlying_focus()


func _execute_save_to_slot(slot_name: String) -> void:
	if _save == null:
		return
	var ok: bool = _save.save_game(slot_name)
	if ok:
		var disp: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
		if _save_slots_modal != null:
			_save_slots_modal.close_silent()
		refresh_pause_load_state("Partida guardada (%s)" % disp)
		_restore_underlying_focus()
	elif _save_slots_modal != null and _save_slots_modal.visible:
		_save_slots_modal.show_error("No se pudo guardar en '%s'." % slot_name)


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
	var target_slot: String = _pending_slot_name
	_pending_slot_name = ""
	match action_id:
		CONFIRM_DISCARD_OPTIONS:
			if _options_panel != null:
				_options_panel.discard_and_close()
			_restore_underlying_focus()
		CONFIRM_OVERWRITE_SLOT:
			if not target_slot.is_empty():
				_execute_save_to_slot(target_slot)
		CONFIRM_LOAD_SLOT:
			if _save != null and not target_slot.is_empty():
				_save.load_game(target_slot)
		CONFIRM_DELETE_SLOT:
			if _save != null and not target_slot.is_empty():
				_save.delete_save(target_slot)
			if _save_slots_modal != null and _save_slots_modal.visible:
				_save_slots_modal.refresh_slots(_build_slots_view_data())
			if _main_menu_panel != null and _main_menu_panel.visible:
				update_main_menu_continue_state()
			elif _menu_router != null and _menu_router.is_open(&"pause"):
				refresh_pause_load_state()
			elif _game_over_panel != null and _game_over_panel.visible:
				show_game_over()
			_restore_underlying_focus()
		CONFIRM_RESTART, CONFIRM_MAIN_MENU:
			get_tree().paused = false
			get_tree().reload_current_scene()
		CONFIRM_QUIT:
			get_tree().paused = false
			get_tree().quit()


func _on_confirm_modal_cancelled(action_id: StringName) -> void:
	_pending_slot_name = ""
	if action_id == CONFIRM_DISCARD_OPTIONS and _options_panel != null and _options_panel.visible:
		_options_panel.focus_default()
		return
	_restore_underlying_focus()


func _restore_underlying_focus() -> void:
	if _save_slots_modal != null and _save_slots_modal.visible:
		_save_slots_modal.focus_default()
	elif _menu_router != null and _menu_router.is_open(&"pause") and _pause_panel != null:
		_pause_panel.focus_default()
	elif _main_menu_panel != null and _main_menu_panel.visible:
		_main_menu_panel.focus_default()
	elif _game_over_panel != null and _game_over_panel.visible:
		_game_over_panel.focus_default()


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


func _on_save_game_completed(slot_name: String, success: bool, message: String) -> void:
	if _menu_router != null and _menu_router.is_open(&"pause") and _pause_panel != null:
		if success:
			var disp: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
			refresh_pause_load_state("Guardado (%s)" % disp)
		else:
			refresh_pause_load_state()
			_pause_panel.show_load_error(message if not message.is_empty() else "Error al guardar")
