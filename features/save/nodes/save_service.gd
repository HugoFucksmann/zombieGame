class_name SaveService
extends Node

## Servicio desacoplado de guardado y carga:
## - No importa ni conoce módulos externos (usa registro de secciones por Callable).
## - Emite `EventBus.world_state_reset` antes de restaurar secciones ordenadas por prioridad.

var repository: SaveRepositoryLogic = SaveRepositoryLogic.new()
var autosave: SaveAutosaveLogic = SaveAutosaveLogic.new()
var playtime_sec: float = 0.0
var tracking_playtime: bool = false
var summary_provider: Callable = Callable()
var can_autosave_provider: Callable = Callable()

var autosave_enabled: bool:
	get:
		return autosave.enabled
	set(value):
		autosave.enabled = value

var autosave_interval_sec: float:
	get:
		return autosave.interval_sec
	set(value):
		autosave.interval_sec = maxf(10.0, value)

var _sections: Dictionary = {} # section_id (StringName) -> {"exporter": Callable, "importer": Callable, "priority": int}
var _bound_events: Array[Array] = []
var _is_loading: bool = false


func _ready() -> void:
	_bound_events = SignalBinder.bind([
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _process(delta: float) -> void:
	if tracking_playtime:
		var dt: float = maxf(0.0, delta)
		playtime_sec += dt
		if autosave.step(dt, can_autosave()):
			perform_autosave(&"interval")


func register_section(
	section_id: StringName,
	exporter: Callable,
	importer: Callable,
	priority: int = 0
) -> void:
	if section_id == &"":
		return
	_sections[section_id] = {
		"exporter": exporter,
		"importer": importer,
		"priority": priority,
	}


func unregister_section(section_id: StringName) -> void:
	_sections.erase(section_id)


func can_autosave() -> bool:
	if _is_loading or not tracking_playtime or not autosave.enabled:
		return false
	if can_autosave_provider.is_valid():
		return bool(can_autosave_provider.call())
	return true


func perform_autosave(_reason: StringName = &"manual") -> bool:
	return save_game(SaveAutosaveLogic.SLOT_AUTOSAVE, true)


func has_save(slot_name: String = "quicksave") -> bool:
	return repository.has_slot(slot_name)


func inspect_save(slot_name: String = "quicksave") -> Dictionary:
	return repository.inspect_slot(slot_name)


func inspect_known_slots(slot_names: Array[String] = SaveAutosaveLogic.STANDARD_SLOTS) -> Array[Dictionary]:
	return repository.inspect_slots(slot_names)


func list_saves() -> Array[Dictionary]:
	return repository.list_slots()


func get_latest_save() -> Dictionary:
	return repository.get_latest_slot()


func delete_save(slot_name: String) -> bool:
	return repository.delete_slot(slot_name)


func save_game(slot_name: String = "quicksave", is_autosave: bool = false) -> bool:
	var sections_data: Dictionary = {}
	for sec_id: StringName in _sections.keys():
		var entry: Dictionary = _sections[sec_id] as Dictionary
		var exp_cb: Callable = entry.get("exporter", Callable()) as Callable
		if exp_cb.is_valid():
			var sec_payload: Variant = exp_cb.call()
			if sec_payload is Dictionary:
				sections_data[String(sec_id)] = (sec_payload as Dictionary).duplicate(true)

	var summary: Dictionary = {}
	if summary_provider.is_valid():
		var sum_var: Variant = summary_provider.call()
		if sum_var is Dictionary:
			summary = (sum_var as Dictionary).duplicate(true)

	var envelope: Dictionary = SaveEnvelopeLogic.create_envelope(sections_data, summary, playtime_sec)
	var res: Dictionary = repository.save_slot(slot_name, envelope)
	var ok: bool = bool(res.get("ok", false))
	var clean_slot: String = SaveRepositoryLogic.sanitize_slot_name(slot_name)
	if ok and (is_autosave or clean_slot == SaveAutosaveLogic.SLOT_AUTOSAVE):
		autosave.mark_autosaved()
	var msg: String = ""
	if ok:
		if is_autosave:
			msg = "Autoguardado completado"
		else:
			msg = "Partida guardada (%s)" % SaveAutosaveLogic.get_slot_display_name(clean_slot)
	else:
		msg = str(res.get("error", "Error al guardar"))
	EventBus.save_game_completed.emit(clean_slot, ok, msg)
	EventBus.system_notification.emit(msg)
	return ok


func load_game(slot_name: String = "quicksave") -> bool:
	var res: Dictionary = repository.load_slot(slot_name)
	if not bool(res.get("ok", false)):
		var err_msg: String = str(res.get("error", "Error al cargar la partida."))
		EventBus.load_game_completed.emit(slot_name, false, err_msg)
		EventBus.system_notification.emit(err_msg)
		return false

	var envelope: Dictionary = res["data"] as Dictionary
	var sections_data: Dictionary = envelope.get("sections", {}) as Dictionary

	_is_loading = true
	EventBus.world_state_reset.emit()

	var ordered: Array[Dictionary] = []
	for sec_id: StringName in _sections.keys():
		var entry: Dictionary = _sections[sec_id] as Dictionary
		ordered.append({
			"id": sec_id,
			"priority": int(entry.get("priority", 0)),
			"importer": entry.get("importer", Callable()),
		})
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(a["priority"])
		var pb: int = int(b["priority"])
		if pa != pb:
			return pa < pb
		return String(a["id"]) < String(b["id"])
	)

	for item: Dictionary in ordered:
		var sec_id: StringName = item["id"] as StringName
		var imp_cb: Callable = item["importer"] as Callable
		if not imp_cb.is_valid():
			continue
		var sec_key: String = String(sec_id)
		var payload_var: Variant = sections_data.get(sec_key, {})
		var payload: Dictionary = payload_var as Dictionary if payload_var is Dictionary else {}
		imp_cb.call(payload)

	_is_loading = false
	autosave.elapsed_since_autosave = 0.0
	playtime_sec = maxf(0.0, float(envelope.get("playtime_sec", 0.0)))
	var used_bak: bool = bool(res.get("from_backup", false))
	var label_str: String = SaveAutosaveLogic.get_slot_display_name(slot_name)
	var ok_msg: String = "Partida cargada desde respaldo (%s)" % label_str if used_bak else "Partida cargada (%s)" % label_str
	EventBus.load_game_completed.emit(slot_name, true, ok_msg)
	EventBus.system_notification.emit(ok_msg)
	return true


func _on_world_time_updated(_hours: float, _phase_id: StringName, day_count: int) -> void:
	if _is_loading:
		autosave.sync_day(day_count)
		return
	if autosave.on_day_changed(day_count, can_autosave()):
		perform_autosave(&"day_change")


func _on_world_state_reset() -> void:
	autosave.reset(1)
