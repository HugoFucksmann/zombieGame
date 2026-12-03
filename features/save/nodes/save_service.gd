class_name SaveService
extends Node

## Servicio desacoplado de guardado y carga:
## - No importa ni conoce módulos externos (usa registro de secciones por Callable).
## - Emite `EventBus.world_state_reset` antes de restaurar secciones ordenadas por prioridad.

var repository: SaveRepositoryLogic = SaveRepositoryLogic.new()
var playtime_sec: float = 0.0
var tracking_playtime: bool = false
var summary_provider: Callable = Callable()

var _sections: Dictionary = {} # section_id (StringName) -> {"exporter": Callable, "importer": Callable, "priority": int}


func _ready() -> void:
	EventBus.save_game_requested.connect(save_game)
	EventBus.load_game_requested.connect(load_game)


func _process(delta: float) -> void:
	if tracking_playtime:
		playtime_sec += maxf(0.0, delta)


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


func has_save(slot_name: String = "quicksave") -> bool:
	return repository.has_slot(slot_name)


func inspect_save(slot_name: String = "quicksave") -> Dictionary:
	return repository.inspect_slot(slot_name)


func list_saves() -> Array[Dictionary]:
	return repository.list_slots()


func save_game(slot_name: String = "quicksave") -> bool:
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
	var msg: String = "Partida guardada (%s)" % SaveRepositoryLogic.sanitize_slot_name(slot_name) if ok else str(res.get("error", "Error al guardar"))
	EventBus.save_game_completed.emit(slot_name, ok, msg)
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

	playtime_sec = maxf(0.0, float(envelope.get("playtime_sec", 0.0)))
	var used_bak: bool = bool(res.get("from_backup", false))
	var ok_msg: String = "Partida cargada desde respaldo (%s)" % SaveRepositoryLogic.sanitize_slot_name(slot_name) if used_bak else "Partida cargada (%s)" % SaveRepositoryLogic.sanitize_slot_name(slot_name)
	EventBus.load_game_completed.emit(slot_name, true, ok_msg)
	EventBus.system_notification.emit(ok_msg)
	return true
