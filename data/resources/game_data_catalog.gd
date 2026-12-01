class_name GameDataCatalog
extends RefCounted

## Catálogo centralizado de rutas de Resources (.tres) y nombres legibles compartidos.
## Evita duplicar listas de rutas y diccionarios de nombres en múltiples módulos.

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

const RANGED_WEAPON_PATHS: Array[String] = [
	"res://data/weapons/shotgun.tres",
	"res://data/weapons/sniper.tres",
	"res://data/weapons/pistol.tres",
	"res://data/weapons/crossbow.tres",
	"res://data/weapons/assault_rifle.tres",
	"res://data/weapons/smg.tres",
]

const MELEE_WEAPON_PATHS: Array[String] = [
	"res://data/weapons/crowbar.tres",
	"res://data/weapons/combat_knife.tres",
	"res://data/weapons/spiked_bat.tres",
	"res://data/weapons/machete.tres",
	"res://data/weapons/fire_axe.tres",
]

const WEAPON_DISPLAY_NAMES: Dictionary = {
	&"shotgun": "Escopeta de Combate",
	&"sniper": "Rifle Francotirador",
	&"pistol": "Pistola Táctica 9mm",
	&"crossbow": "Ballesta Silenciosa",
	&"assault_rifle": "Rifle de Asalto",
	&"smg": "Subfusil SMG",
	&"crowbar": "Palanca",
	&"combat_knife": "Cuchillo Táctico",
	&"spiked_bat": "Bate con Clavos",
	&"machete": "Machete",
	&"fire_axe": "Hacha de Bombero",
}

const BLUEPRINT_DISPLAY_NAMES: Dictionary = {
	&"reinforced_wall": "Muro Reforzado",
	&"spike_barricade": "Barricada con Pinchos",
	&"trap_plate": "Placa Trampa",
	&"ammo_workbench": "Banco de Munición",
	&"generator": "Generador Eléctrico",
	&"watchtower": "Torre de Vigilancia",
	&"auto_turret": "Torreta Automática",
}


static func load_all_classes() -> Array[CharacterClassData]:
	var result: Array[CharacterClassData] = []
	for path: String in CLASS_PATHS:
		var cls := load(path) as CharacterClassData
		if cls != null:
			result.append(cls)
	return result


static func load_class_map() -> Dictionary:
	var result: Dictionary = {}
	for cls: CharacterClassData in load_all_classes():
		result[cls.class_id] = cls
	return result


static func load_ranged_weapons() -> Array[RangedWeaponData]:
	var result: Array[RangedWeaponData] = []
	for path: String in RANGED_WEAPON_PATHS:
		var rw := load(path) as RangedWeaponData
		if rw != null:
			result.append(rw)
	return result


static func load_ranged_weapon_map() -> Dictionary:
	var result: Dictionary = {}
	for rw: RangedWeaponData in load_ranged_weapons():
		result[rw.weapon_id] = rw
	return result


static func load_melee_weapons() -> Array[MeleeWeaponData]:
	var result: Array[MeleeWeaponData] = []
	for path: String in MELEE_WEAPON_PATHS:
		var mw := load(path) as MeleeWeaponData
		if mw != null:
			result.append(mw)
	return result


static func load_melee_weapon_map() -> Dictionary:
	var result: Dictionary = {}
	for mw: MeleeWeaponData in load_melee_weapons():
		result[mw.weapon_id] = mw
	return result


static func get_weapon_display_name(weapon_id: StringName) -> String:
	return str(WEAPON_DISPLAY_NAMES.get(weapon_id, String(weapon_id)))


static func get_blueprint_display_name(bp_id: StringName) -> String:
	return str(BLUEPRINT_DISPLAY_NAMES.get(bp_id, String(bp_id)))


static func format_weapon_list(weapon_ids: Array) -> String:
	var names: Array[String] = []
	for w_var: Variant in weapon_ids:
		names.append(get_weapon_display_name(StringName(str(w_var))))
	return ", ".join(names)


static func format_blueprint_list(bp_ids: Array) -> String:
	var names: Array[String] = []
	for bp_var: Variant in bp_ids:
		names.append(get_blueprint_display_name(StringName(str(bp_var))))
	return ", ".join(names)
