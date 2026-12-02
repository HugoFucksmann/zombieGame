class_name ClassCatalog
extends RefCounted

## Catálogo de las 6 clases jugables cargadas desde Resource .tres.

var _by_id: Dictionary = {}
var _ordered: Array[CharacterClassData] = []


func load_defaults() -> void:
	_by_id.clear()
	_ordered = GameDataCatalog.load_all_classes()
	for cls: CharacterClassData in _ordered:
		_by_id[cls.class_id] = cls


func get_all() -> Array[CharacterClassData]:
	return _ordered


func get_by_id(class_id: StringName) -> CharacterClassData:
	return _by_id.get(class_id, null) as CharacterClassData
