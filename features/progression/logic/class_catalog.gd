class_name ClassCatalog
extends RefCounted

## Catálogo de las 8 clases jugables cargadas desde Resource .tres.

const CLASS_PATHS: Array[String] = [
	"res://data/classes/breacher.tres",
	"res://data/classes/sniper.tres",
	"res://data/classes/gunslinger.tres",
	"res://data/classes/hunter.tres",
	"res://data/classes/soldier.tres",
	"res://data/classes/raider.tres",
	"res://data/classes/medic.tres",
	"res://data/classes/mechanic.tres",
]

var _by_id: Dictionary = {}
var _ordered: Array[CharacterClassData] = []


func load_defaults() -> void:
	_by_id.clear()
	_ordered.clear()
	for path: String in CLASS_PATHS:
		var cls := load(path) as CharacterClassData
		if cls != null:
			_by_id[cls.class_id] = cls
			_ordered.append(cls)


func get_all() -> Array[CharacterClassData]:
	return _ordered


func get_by_id(class_id: StringName) -> CharacterClassData:
	return _by_id.get(class_id, null) as CharacterClassData
