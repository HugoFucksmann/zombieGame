class_name AssetTestCatalogLogic
extends RefCounted

## Lógica pura de la escena de prueba de assets: decide qué arma base (plantilla de stats) usa cada
## modelo, su largo real y a qué escala se muestra cada categoría. Sin nodos ni escena.

const ROOT_DIR: String = "res://assets/models_v4"

const EXCLUDED_STEMS: Array[String] = [
	"low_poly_guns",  # pack de varias armas en un solo archivo
	"holosun_hs403",  # mira, no arma
	"free_-_futuristic_g17_kit",  # kit modular con piezas sueltas
	"industrial_-_rusty_tool_cabinet",  # mueble, no arma
	"kotor-class_frigate",  # nave, fuera de tema
]

## Plantilla de stats por patrón de nombre (el primero que coincida gana).
const FIREARM_RULES: Array[Dictionary] = [
	{"rx": "g17|m1911|desert_eagle|p99", "template": &"pistol", "length": 0.22, "grip_t": 0.30},
	{"rx": "mp5|mp7|mp9|mp40|p90|scorpion|tec-9", "template": &"smg", "length": 0.50, "grip_t": 0.30},
	{"rx": "benelli|toz", "template": &"shotgun", "length": 1.00, "grip_t": 0.30},
	{"rx": "ar10|gepard|beowulf|uar-10", "template": &"sniper", "length": 1.15, "grip_t": 0.30},
	{"rx": "rpg7", "template": &"crossbow", "length": 0.95, "grip_t": 0.35},
]
const FIREARM_DEFAULT: Dictionary = {"template": &"assault_rifle", "length": 0.95, "grip_t": 0.32}

const MELEE_RULES: Array[Dictionary] = [
	{"rx": "knife|cleaver|raven", "template": &"combat_knife", "length": 0.30, "grip_t": 0.15, "heavy_forward": false},
	{"rx": "sword", "template": &"machete", "length": 0.85, "grip_t": 0.12, "heavy_forward": false},
	{"rx": "axe|tomahawk", "template": &"fire_axe", "length": 0.80, "grip_t": 0.10, "heavy_forward": true},
	{"rx": "sledgehammer", "template": &"spiked_bat", "length": 0.90, "grip_t": 0.10, "heavy_forward": true},
	{"rx": "hammer|shovel|spade", "template": &"spiked_bat", "length": 0.95, "grip_t": 0.10, "heavy_forward": true},
	{"rx": "baton", "template": &"spiked_bat", "length": 0.55, "grip_t": 0.12, "heavy_forward": false},
	{"rx": "screwdriver", "template": &"crowbar", "length": 0.30, "grip_t": 0.15, "heavy_forward": false},
	{"rx": "crowbar|bolt_cutter", "template": &"crowbar", "length": 0.65, "grip_t": 0.12, "heavy_forward": false},
]
const MELEE_DEFAULT: Dictionary = {
	"template": &"crowbar", "length": 0.60, "grip_t": 0.12, "heavy_forward": false,
}

## Largo (m) de los vehículos que no son un auto común.
const VEHICLE_LENGTHS: Dictionary = {
	"m1083": 7.5, "stryker": 7.0, "jltv": 4.8, "ah-64e": 12.0, "kornet": 5.0,
}
const VEHICLE_DEFAULT_LENGTH: float = 4.6

## Tamaño con el que se exhibe cada categoría (lado mayor, m). `clamp` mantiene la escala nativa
## salvo que quede fuera de [lo, hi].
const DISPLAY_FIT: Dictionary = {
	"vehiculo_destruido": {"mode": "fixed", "value": 4.4},
	"accesorio_arma": {"mode": "fixed", "value": 0.30},
	"equipo_cuerpo": {"mode": "fixed", "value": 0.35},
	"explosivo": {"mode": "fixed", "value": 0.15},
	"mutado": {"mode": "height", "value": 1.9},
	"barrera_cerca": {"mode": "clamp", "lo": 1.5, "hi": 6.0},
	"prop": {"mode": "clamp", "lo": 0.4, "hi": 3.5},
	"entorno_ciudad": {"mode": "clamp", "lo": 8.0, "hi": 40.0},
}


static func is_excluded(stem: String) -> bool:
	return EXCLUDED_STEMS.has(stem)


static func firearm_spec(stem: String) -> Dictionary:
	return _match_rule(FIREARM_RULES, FIREARM_DEFAULT, stem)


static func melee_spec(stem: String) -> Dictionary:
	return _match_rule(MELEE_RULES, MELEE_DEFAULT, stem)


## Spec listo para `WeaponModelRegistry` (agrega path y flags por defecto).
static func registry_spec(path: String, rule: Dictionary) -> Dictionary:
	return {
		"path": path,
		"length": float(rule["length"]),
		"grip_t": float(rule["grip_t"]),
		"heavy_forward": bool(rule.get("heavy_forward", false)),
		"flip": bool(rule.get("flip", false)),
	}


static func vehicle_length(stem: String) -> float:
	for key: String in VEHICLE_LENGTHS:
		if stem.contains(key):
			return float(VEHICLE_LENGTHS[key])
	return VEHICLE_DEFAULT_LENGTH


## Escala uniforme para exhibir un modelo de `category` cuyo AABB nativo es `size`.
static func display_scale(category: String, size: Vector3, stem: String = "") -> float:
	var longest: float = maxf(size.x, maxf(size.y, size.z))
	if longest <= 0.00001:
		return 1.0
	if category == "vehiculo":
		return vehicle_length(stem) / maxf(size.x, size.z) if maxf(size.x, size.z) > 0.00001 else 1.0
	var rule: Dictionary = DISPLAY_FIT.get(category, {"mode": "clamp", "lo": 0.4, "hi": 3.5})
	match str(rule["mode"]):
		"fixed":
			return float(rule["value"]) / longest
		"height":
			return float(rule["value"]) / maxf(size.y, 0.00001)
		_:
			return clampf(longest, float(rule["lo"]), float(rule["hi"])) / longest


## Reparte elementos con anchos dados en filas de hasta `max_row_width` m.
## Devuelve por elemento `Vector2(x_centro, fila)`, con cada fila centrada en x = 0.
static func pack_rows(widths: PackedFloat32Array, gap: float, max_row_width: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	result.resize(widths.size())
	var row: int = 0
	var cursor: float = 0.0
	var row_start: int = 0
	for i: int in widths.size():
		if cursor > 0.0 and cursor + widths[i] > max_row_width:
			_center_row(result, row_start, i, cursor - gap)
			row += 1
			row_start = i
			cursor = 0.0
		result[i] = Vector2(cursor + widths[i] * 0.5, float(row))
		cursor += widths[i] + gap
	_center_row(result, row_start, widths.size(), cursor - gap)
	return result


static func _center_row(points: Array[Vector2], from: int, to: int, row_width: float) -> void:
	for i: int in range(from, to):
		points[i].x -= row_width * 0.5


static func _match_rule(rules: Array[Dictionary], fallback: Dictionary, stem: String) -> Dictionary:
	var low: String = stem.to_lower()
	for rule: Dictionary in rules:
		var rx := RegEx.new()
		rx.compile(str(rule["rx"]))
		if rx.search(low) != null:
			return rule
	return fallback
