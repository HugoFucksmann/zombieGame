class_name GameDataCatalog
extends RefCounted

## Catálogo centralizado de rutas de Resources (.tres) y metadatos compartidos.
## Incluye las 6 clases jugables, armas, equipamiento por zona, mods de armas, medicinas y munición.

const PROGRESSION_CONFIG_PATH: String = "res://data/progression/progression_config.tres"
const SHARED_SKILL_TREE_PATH: String = "res://data/progression/shared_skill_tree.tres"
const TREE_LAYOUT_CONFIG_PATH: String = "res://data/progression/tree_layout_config.tres"

const CLASS_PATHS: Array[String] = [
	"res://data/classes/breacher.tres",
	"res://data/classes/sniper.tres",
	"res://data/classes/gunslinger.tres",
	"res://data/classes/hunter.tres",
	"res://data/classes/soldier.tres",
	"res://data/classes/raider.tres",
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

const EQUIPMENT_PATHS: Array[String] = [
	"res://data/equipment/eq_head_cap.tres",
	"res://data/equipment/eq_head_riot.tres",
	"res://data/equipment/eq_head_ballistic.tres",
	"res://data/equipment/eq_body_jacket.tres",
	"res://data/equipment/eq_body_vest.tres",
	"res://data/equipment/eq_body_heavy.tres",
	"res://data/equipment/eq_legs_jeans.tres",
	"res://data/equipment/eq_legs_cargo.tres",
	"res://data/equipment/eq_legs_riot.tres",
	"res://data/equipment/eq_feet_sneakers.tres",
	"res://data/equipment/eq_feet_boots.tres",
	"res://data/equipment/eq_feet_stealth.tres",
]

const WEAPON_MOD_PATHS: Array[String] = [
	"res://data/mods/mod_suppressor.tres",
	"res://data/mods/mod_compensator.tres",
	"res://data/mods/mod_choke.tres",
	"res://data/mods/mod_red_dot.tres",
	"res://data/mods/mod_scope_4x.tres",
	"res://data/mods/mod_mag_extended.tres",
	"res://data/mods/mod_mag_fast.tres",
	"res://data/mods/mod_string_reinforced.tres",
	"res://data/mods/mod_grip_vertical.tres",
	"res://data/mods/mod_bipod.tres",
	"res://data/mods/mod_laser_light.tres",
]

const MEDICINE_PATHS: Array[String] = [
	"res://data/items/med_bandage.tres",
	"res://data/items/med_painkiller.tres",
	"res://data/items/med_medkit.tres",
]

const AMMO_PATHS: Array[String] = [
	"res://data/items/ammo_shotgun.tres",
	"res://data/items/ammo_sniper.tres",
	"res://data/items/ammo_pistol.tres",
	"res://data/items/ammo_bolt.tres",
	"res://data/items/ammo_rifle.tres",
	"res://data/items/ammo_smg.tres",
]

const WEAPON_DISPLAY_NAMES: Dictionary = {
	&"shotgun": "Escopeta",
	&"sniper": "Rifle Francotirador",
	&"pistol": "Pistola 9mm",
	&"crossbow": "Ballesta",
	&"assault_rifle": "Rifle de Asalto",
	&"smg": "Subfusil",
	&"crowbar": "Palanca",
	&"combat_knife": "Cuchillo de Combate",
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

const DEFAULT_SURVIVOR_TINT: Color = Color(0.24, 0.36, 0.52, 1.0)
const DEFAULT_SKIN_ID: StringName = &"soldier"

const STARTER_RANGED_ID: StringName = &"pistol"
const STARTER_MELEE_ID: StringName = &"combat_knife"
const COMPANION_STARTER_MELEE_ID: StringName = &"crowbar"
const STARTER_AMMO: Dictionary = {
	&"ammo_pistol": 45,
}
const STARTER_MEDICINES: Dictionary = {
	&"med_bandage": 2,
	&"med_painkiller": 1,
}

const SURVIVOR_SKINS: Array[Dictionary] = [
	{"id": &"soldier", "label": "Táctico", "tint": Color(0.24, 0.36, 0.52, 1.0)},
	{"id": &"breacher", "label": "Asalto", "tint": Color(0.55, 0.32, 0.24, 1.0)},
	{"id": &"sniper", "label": "Centinela", "tint": Color(0.38, 0.34, 0.52, 1.0)},
	{"id": &"hunter", "label": "Explorador", "tint": Color(0.28, 0.45, 0.28, 1.0)},
	{"id": &"raider", "label": "Incursor", "tint": Color(0.52, 0.44, 0.22, 1.0)},
	{"id": &"gunslinger", "label": "Tirador", "tint": Color(0.24, 0.44, 0.48, 1.0)},
]

const CLASS_TINTS: Dictionary = {
	&"soldier": Color(0.24, 0.36, 0.52, 1.0),
	&"breacher": Color(0.55, 0.32, 0.24, 1.0),
	&"sniper": Color(0.38, 0.34, 0.52, 1.0),
	&"medic": Color(0.24, 0.48, 0.44, 1.0),
	&"mechanic": Color(0.48, 0.38, 0.24, 1.0),
	&"hunter": Color(0.28, 0.45, 0.28, 1.0),
	&"raider": Color(0.52, 0.44, 0.22, 1.0),
	&"gunslinger": Color(0.24, 0.44, 0.48, 1.0),
}


static func load_progression_config() -> ProgressionConfigData:
	var cfg := load(PROGRESSION_CONFIG_PATH) as ProgressionConfigData
	return cfg if cfg != null else ProgressionConfigData.new()


static func load_skill_tree() -> SkillTreeData:
	var tree := load(SHARED_SKILL_TREE_PATH) as SkillTreeData
	return tree if tree != null else SkillTreeData.new()


static func load_tree_layout_config() -> SkillTreeLayoutConfig:
	var cfg := load(TREE_LAYOUT_CONFIG_PATH) as SkillTreeLayoutConfig
	return cfg if cfg != null else SkillTreeLayoutConfig.new()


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


static func load_equipment() -> Array[EquipmentData]:
	var result: Array[EquipmentData] = []
	for path: String in EQUIPMENT_PATHS:
		var eq := load(path) as EquipmentData
		if eq != null:
			result.append(eq)
	return result


static func load_equipment_map() -> Dictionary:
	var result: Dictionary = {}
	for eq: EquipmentData in load_equipment():
		result[eq.item_id] = eq
	return result


static func load_weapon_mods() -> Array[WeaponModData]:
	var result: Array[WeaponModData] = []
	for path: String in WEAPON_MOD_PATHS:
		var mod := load(path) as WeaponModData
		if mod != null:
			result.append(mod)
	return result


static func load_weapon_mod_map() -> Dictionary:
	var result: Dictionary = {}
	for mod: WeaponModData in load_weapon_mods():
		result[mod.item_id] = mod
	return result


static func load_medicines() -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	for path: String in MEDICINE_PATHS:
		var med := load(path) as MedicineData
		if med != null:
			result.append(med)
	return result


static func load_medicine_map() -> Dictionary:
	var result: Dictionary = {}
	for med: MedicineData in load_medicines():
		result[med.item_id] = med
	return result


static func load_ammo_types() -> Array[AmmoTypeData]:
	var result: Array[AmmoTypeData] = []
	for path: String in AMMO_PATHS:
		var am := load(path) as AmmoTypeData
		if am != null:
			result.append(am)
	return result


static func load_ammo_map() -> Dictionary:
	var result: Dictionary = {}
	for am: AmmoTypeData in load_ammo_types():
		result[am.item_id] = am
	return result


static func load_all_item_templates() -> Dictionary:
	## Devuelve diccionario unificado item_id -> Resource (armas, equipo, mods, medicinas y munición).
	var result: Dictionary = {}
	for rw: RangedWeaponData in load_ranged_weapons():
		result[rw.weapon_id] = rw
	for mw: MeleeWeaponData in load_melee_weapons():
		result[mw.weapon_id] = mw
	for eq: EquipmentData in load_equipment():
		result[eq.item_id] = eq
	for mod: WeaponModData in load_weapon_mods():
		result[mod.item_id] = mod
	for med: MedicineData in load_medicines():
		result[med.item_id] = med
	for am: AmmoTypeData in load_ammo_types():
		result[am.item_id] = am
	return result


static func get_item_grid_size(template: Resource) -> Vector2i:
	if template == null:
		return Vector2i.ONE
	if template is RangedWeaponData:
		return (template as RangedWeaponData).grid_size
	if template is MeleeWeaponData:
		return (template as MeleeWeaponData).grid_size
	if template is EquipmentData:
		return (template as EquipmentData).grid_size
	if template is WeaponModData:
		return (template as WeaponModData).grid_size
	if template is MedicineData:
		return (template as MedicineData).grid_size
	if template is AmmoTypeData:
		return (template as AmmoTypeData).grid_size
	return Vector2i.ONE


static func get_item_max_stack(template: Resource) -> int:
	if template is MedicineData:
		return maxi(1, (template as MedicineData).max_stack)
	if template is AmmoTypeData:
		return maxi(1, (template as AmmoTypeData).max_stack)
	return 1


static func get_item_display_name(item_id: StringName, templates: Dictionary = {}) -> String:
	var tmpl: Resource = templates.get(item_id, null) as Resource
	if tmpl != null:
		var dn: Variant = tmpl.get("display_name")
		if dn != null and not str(dn).is_empty():
			return str(dn)
	if WEAPON_DISPLAY_NAMES.has(item_id):
		return str(WEAPON_DISPLAY_NAMES[item_id])
	return String(item_id)


static func get_weapon_display_name(weapon_id: StringName) -> String:
	return str(WEAPON_DISPLAY_NAMES.get(weapon_id, String(weapon_id)))


static func get_blueprint_display_name(bp_id: StringName) -> String:
	return str(BLUEPRINT_DISPLAY_NAMES.get(bp_id, String(bp_id)))


static func get_skin_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry: Dictionary in SURVIVOR_SKINS:
		ids.append(entry["id"] as StringName)
	return ids


static func get_skin_label(skin_id: StringName) -> String:
	for entry: Dictionary in SURVIVOR_SKINS:
		if entry["id"] == skin_id:
			return str(entry.get("label", String(skin_id)))
	return String(skin_id).capitalize()


static func get_skin_tint(skin_id: StringName) -> Color:
	for entry: Dictionary in SURVIVOR_SKINS:
		if entry["id"] == skin_id:
			return entry["tint"] as Color
	return CLASS_TINTS.get(skin_id, DEFAULT_SURVIVOR_TINT) as Color


static func pick_random_skin_id(exclude_id: StringName = &"") -> StringName:
	var pool: Array[StringName] = []
	for sid: StringName in get_skin_ids():
		if sid != exclude_id:
			pool.append(sid)
	if pool.is_empty():
		return DEFAULT_SKIN_ID
	return pool[randi() % pool.size()]


static func get_class_tint(class_id: StringName) -> Color:
	return get_skin_tint(class_id)


static func format_blueprint_list(bp_ids: Array) -> String:
	var names: Array[String] = []
	for bp_var: Variant in bp_ids:
		names.append(get_blueprint_display_name(StringName(str(bp_var))))
	return ", ".join(names)
