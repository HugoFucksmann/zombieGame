class_name IdGenerator
extends RefCounted

## Generador de identificadores únicos (StringName) por prefijo.
## Soporta exportar e importar contadores para mantener unicidad tras guardar/cargar partida.

var _counters: Dictionary = {}


func next_id(prefix: StringName) -> StringName:
	var key: String = String(prefix)
	var current: int = int(_counters.get(key, 0)) + 1
	_counters[key] = current
	return StringName("%s_%06d" % [key, current])


func export_counters() -> Dictionary:
	return _counters.duplicate(true)


func import_counters(saved_counters: Dictionary) -> void:
	_counters.clear()
	for key: Variant in saved_counters.keys():
		_counters[str(key)] = maxi(0, int(saved_counters[key]))


func reset() -> void:
	_counters.clear()


static func is_valid_id(id: StringName) -> bool:
	return id != &"" and String(id).contains("_")


static func get_prefix(id: StringName) -> StringName:
	var text: String = String(id)
	var idx: int = text.rfind("_")
	if idx <= 0:
		return &""
	return StringName(text.substr(0, idx))
