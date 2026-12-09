class_name AudioCueLogic
extends RefCounted

## Traductor puro y determinista de eventos de juego/UI a especificaciones de cue de audio
## con control anti-spam por ventana temporal (`ms`), asignación de bus y ruteo 2D/3D.

const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"

const SHOT_COOLDOWN_MS: int = 35
const MELEE_COOLDOWN_MS: int = 80
const HIT_COOLDOWN_MS: int = 45
const FOOTSTEP_COOLDOWN_MS: int = 180
const BARRIER_IMPACT_COOLDOWN_MS: int = 260
const ENTITY_DEATH_COOLDOWN_MS: int = 90
const DODGE_COOLDOWN_MS: int = 120
const TRAP_COOLDOWN_MS: int = 120
const BASE_IMPACT_COOLDOWN_MS: int = 450
const UI_NOTIFY_COOLDOWN_MS: int = 180

const CUE_SHOT_PISTOL: StringName = &"sfx_shot_pistol"
const CUE_SHOT_SMG: StringName = &"sfx_shot_smg"
const CUE_SHOT_RIFLE: StringName = &"sfx_shot_rifle"
const CUE_SHOT_SHOTGUN: StringName = &"sfx_shot_shotgun"
const CUE_SHOT_CROSSBOW: StringName = &"sfx_shot_crossbow"
const CUE_SHOT_GENERIC: StringName = &"sfx_shot_generic"

var _ranged_categories: Dictionary = {} # weapon_id -> RangedWeaponData.WeaponCategory
var _cooldown_until_ms: Dictionary = {} # throttle_key -> int


func load_weapon_categories(weapon_map: Dictionary = {}) -> void:
	_ranged_categories.clear()
	var catalog: Dictionary = weapon_map if not weapon_map.is_empty() else GameDataCatalog.load_ranged_weapon_map()
	for wid_var: Variant in catalog.keys():
		var rw := catalog[wid_var] as RangedWeaponData
		if rw != null:
			_ranged_categories[StringName(str(wid_var))] = int(rw.category)


func reset() -> void:
	_cooldown_until_ms.clear()


func resolve_shot_cue_id(weapon_id: StringName) -> StringName:
	var cat: int = int(_ranged_categories.get(weapon_id, -1))
	match cat:
		RangedWeaponData.WeaponCategory.PISTOL:
			return CUE_SHOT_PISTOL
		RangedWeaponData.WeaponCategory.SMG:
			return CUE_SHOT_SMG
		RangedWeaponData.WeaponCategory.SHOTGUN:
			return CUE_SHOT_SHOTGUN
		RangedWeaponData.WeaponCategory.ASSAULT_RIFLE, RangedWeaponData.WeaponCategory.SNIPER_RIFLE:
			return CUE_SHOT_RIFLE
		RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
			return CUE_SHOT_CROSSBOW
		_:
			return CUE_SHOT_GENERIC


func build_shot_cue(
	shooter_id: StringName,
	origin: Vector3,
	weapon_id: StringName,
	now_ms: int
) -> Dictionary:
	var cue_id: StringName = resolve_shot_cue_id(weapon_id)
	var tkey: StringName = StringName("shot_%s_%s" % [String(shooter_id), String(cue_id)])
	if not _try_consume_cooldown(tkey, now_ms, SHOT_COOLDOWN_MS):
		return {}
	return _make_cue(cue_id, BUS_SFX, true, origin, 0.0)


func build_melee_cue(attacker_id: StringName, origin: Vector3, now_ms: int) -> Dictionary:
	var tkey: StringName = StringName("melee_%s" % String(attacker_id))
	if not _try_consume_cooldown(tkey, now_ms, MELEE_COOLDOWN_MS):
		return {}
	return _make_cue(&"sfx_melee_swing", BUS_SFX, true, origin, 0.0)


func build_hit_cue(target_id: StringName, killed: bool, hit_pos: Vector3, now_ms: int) -> Dictionary:
	if killed:
		return _make_cue(&"sfx_hit_kill", BUS_SFX, true, hit_pos, 0.0)
	if not _try_consume_cooldown(&"hit_impact", now_ms, HIT_COOLDOWN_MS):
		return {}
	var cue_id: StringName = &"sfx_hit_dummy" if String(target_id).begins_with("dummy") else &"sfx_hit_flesh"
	return _make_cue(cue_id, BUS_SFX, true, hit_pos, 0.0)


func build_melee_outcome_cue(
	dismembered: bool,
	knocked_down: bool,
	instant_kill: bool,
	hit_pos: Vector3,
	now_ms: int
) -> Dictionary:
	var cue_id: StringName = &""
	if dismembered:
		cue_id = &"sfx_melee_dismember"
	elif instant_kill:
		cue_id = &"sfx_melee_finish"
	elif knocked_down:
		cue_id = &"sfx_melee_knockdown"
	if cue_id == &"":
		return {}
	var tkey: StringName = StringName("outcome_%s" % String(cue_id))
	if not _try_consume_cooldown(tkey, now_ms, HIT_COOLDOWN_MS):
		return {}
	return _make_cue(cue_id, BUS_SFX, true, hit_pos, 0.0)


func build_noise_cue(
	origin: Vector3,
	radius: float,
	source_id: StringName,
	noise_type: StringName,
	now_ms: int
) -> Dictionary:
	if noise_type == &"footstep":
		var tkey: StringName = StringName("step_%s" % String(source_id))
		if not _try_consume_cooldown(tkey, now_ms, FOOTSTEP_COOLDOWN_MS):
			return {}
		var cue_id: StringName = &"sfx_footstep_walk"
		var vol_db: float = -4.0
		if radius >= 9.0:
			cue_id = &"sfx_footstep_sprint"
			vol_db = 0.0
		elif radius <= 2.2:
			cue_id = &"sfx_footstep_crouch"
			vol_db = -10.0
		return _make_cue(cue_id, BUS_SFX, true, origin, vol_db)

	if noise_type == &"barrier_impact":
		if not _try_consume_cooldown(&"barrier_impact", now_ms, BARRIER_IMPACT_COOLDOWN_MS):
			return {}
		return _make_cue(&"sfx_barrier_impact", BUS_SFX, true, origin, -2.0)

	return {}


func build_entity_death_cue(
	entity_type: StringName,
	position: Vector3,
	now_ms: int
) -> Dictionary:
	if entity_type == EntityTags.TYPE_TARGET_DUMMY or entity_type == EntityTags.TYPE_BASE_STRUCTURE:
		return {}
	var is_ally: bool = (
		entity_type == EntityTags.TYPE_PLAYER
		or entity_type == EntityTags.TYPE_SURVIVOR
		or entity_type == EntityTags.TYPE_COMPANION
	)
	var cue_id: StringName = &"sfx_ally_death" if is_ally else &"sfx_zombie_death"
	if not is_ally and not _try_consume_cooldown(&"zombie_death", now_ms, ENTITY_DEATH_COOLDOWN_MS):
		return {}
	return _make_cue(cue_id, BUS_SFX, true, position, 0.0)


func build_dodge_cue(origin: Vector3, now_ms: int) -> Dictionary:
	if not _try_consume_cooldown(&"player_dodge", now_ms, DODGE_COOLDOWN_MS):
		return {}
	return _make_cue(&"sfx_dodge", BUS_SFX, true, origin, -2.0)


func build_heal_cue() -> Dictionary:
	return _make_cue(&"sfx_medkit_use", BUS_SFX, false, Vector3.ZERO, 0.0)


func build_trap_cue(pit_center: Vector3, now_ms: int) -> Dictionary:
	if not _try_consume_cooldown(&"pit_trap", now_ms, TRAP_COOLDOWN_MS):
		return {}
	return _make_cue(&"sfx_trap_trigger", BUS_SFX, true, pit_center, 0.0)


func build_base_damaged_cue(source_id: StringName, now_ms: int) -> Dictionary:
	if source_id == &"trap_wear" or source_id == &"player_demolish":
		return {}
	if not _try_consume_cooldown(&"base_impact", now_ms, BASE_IMPACT_COOLDOWN_MS):
		return {}
	return _make_cue(&"sfx_base_impact", BUS_SFX, false, Vector3.ZERO, -2.0)


func build_base_destroyed_cue(source_id: StringName) -> Dictionary:
	var cue_id: StringName = &"sfx_base_demolish" if source_id == &"player_demolish" else &"sfx_base_destroyed"
	return _make_cue(cue_id, BUS_SFX, false, Vector3.ZERO, 0.0)


func build_skill_unlock_cue() -> Dictionary:
	return _make_cue(&"ui_skill_unlock", BUS_UI, false, Vector3.ZERO, 0.0)


func build_stat_upgrade_cue() -> Dictionary:
	return _make_cue(&"ui_stat_upgrade", BUS_UI, false, Vector3.ZERO, 0.0)


func build_character_switch_cue(previous_id: StringName) -> Dictionary:
	if previous_id == &"":
		return {}
	return _make_cue(&"ui_character_switch", BUS_UI, false, Vector3.ZERO, -2.0)


func build_menu_window_cue(window_id: StringName, opened: bool) -> Dictionary:
	if opened:
		var cue_open: StringName = &"ui_pause_open" if window_id == &"pause" else &"ui_menu_open"
		return _make_cue(cue_open, BUS_UI, false, Vector3.ZERO, -2.0)
	var cue_close: StringName = &"ui_pause_close" if window_id == &"pause" else &"ui_menu_close"
	return _make_cue(cue_close, BUS_UI, false, Vector3.ZERO, -3.0)


func build_save_load_cue(is_load: bool, success: bool) -> Dictionary:
	if not success:
		return _make_cue(&"ui_error", BUS_UI, false, Vector3.ZERO, -1.0)
	return _make_cue(&"ui_load_ok" if is_load else &"ui_save_ok", BUS_UI, false, Vector3.ZERO, -2.0)


func build_notification_cue(now_ms: int) -> Dictionary:
	if not _try_consume_cooldown(&"ui_notify", now_ms, UI_NOTIFY_COOLDOWN_MS):
		return {}
	return _make_cue(&"ui_notify", BUS_UI, false, Vector3.ZERO, -4.0)


func _try_consume_cooldown(key: StringName, now_ms: int, cooldown_ms: int) -> bool:
	if cooldown_ms <= 0:
		return true
	var next_allowed: int = int(_cooldown_until_ms.get(key, -1))
	if next_allowed > now_ms:
		return false
	_cooldown_until_ms[key] = now_ms + cooldown_ms
	return true


static func _make_cue(
	cue_id: StringName,
	bus_name: StringName,
	spatial: bool,
	position: Vector3,
	volume_db: float
) -> Dictionary:
	return {
		"cue_id": cue_id,
		"bus": bus_name,
		"spatial": spatial,
		"position": position,
		"volume_db": volume_db,
	}
