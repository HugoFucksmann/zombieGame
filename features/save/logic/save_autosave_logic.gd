class_name SaveAutosaveLogic
extends RefCounted

## Lógica pura de política de ranuras estándar y disparadores de autoguardado.
## Sin nodos ni acceso a disco: evaluada por SaveService y pruebas unitarias.

const SLOT_AUTOSAVE: String = "autosave"
const SLOT_QUICKSAVE: String = "quicksave"
const STANDARD_SLOTS: Array[String] = ["autosave", "quicksave", "slot_1", "slot_2", "slot_3"]

const DEFAULT_INTERVAL_SEC: float = 180.0
const MIN_COOLDOWN_SEC: float = 15.0

var enabled: bool = true
var interval_sec: float = DEFAULT_INTERVAL_SEC
var min_cooldown_sec: float = MIN_COOLDOWN_SEC
var elapsed_since_autosave: float = 0.0
var last_recorded_day: int = 1


func reset(initial_day: int = 1) -> void:
	elapsed_since_autosave = 0.0
	last_recorded_day = maxi(1, initial_day)


func sync_day(day_count: int) -> void:
	if day_count > 0:
		last_recorded_day = day_count


func step(delta: float, can_autosave: bool) -> bool:
	if not enabled or delta <= 0.0 or interval_sec <= 0.0:
		return false
	elapsed_since_autosave = minf(elapsed_since_autosave + delta, interval_sec)
	return can_autosave and elapsed_since_autosave >= interval_sec


func on_day_changed(day_count: int, can_autosave: bool) -> bool:
	var safe_day: int = maxi(1, day_count)
	if safe_day <= last_recorded_day:
		return false
	last_recorded_day = safe_day
	if not enabled or not can_autosave:
		return false
	return elapsed_since_autosave >= min_cooldown_sec


func mark_autosaved() -> void:
	elapsed_since_autosave = 0.0


func mark_failed() -> void:
	## Un autoguardado fallido se reintenta tras `min_cooldown_sec`, no en el frame siguiente.
	elapsed_since_autosave = maxf(0.0, interval_sec - maxf(min_cooldown_sec, 0.0))


static func is_autosave_slot(slot_name: String) -> bool:
	return SaveRepositoryLogic.sanitize_slot_name(slot_name) == SLOT_AUTOSAVE


static func get_slot_display_name(slot_name: String) -> String:
	var clean: String = SaveRepositoryLogic.sanitize_slot_name(slot_name)
	match clean:
		SLOT_AUTOSAVE:
			return "AUTOGUARDADO"
		SLOT_QUICKSAVE:
			return "GUARDADO RÁPIDO"
		"slot_1":
			return "RANURA 1"
		"slot_2":
			return "RANURA 2"
		"slot_3":
			return "RANURA 3"
		_:
			return clean.to_upper()
