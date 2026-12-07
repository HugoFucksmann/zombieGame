class_name PlayerRosterStateLogic
extends RefCounted

## Caché de vitales, estadísticas y loadouts por superviviente para el controlador del jugador.
## Gestiona transiciones de relevo, delta de vida máxima y muerte permanente sin nodos 3D.

var char_vitals: Dictionary = {} # char_id -> {"hp": float, "stamina": float}
var stats_cache: Dictionary = {} # char_id -> Dictionary
var loadout_cache: Dictionary = {} # char_id -> Dictionary
var active_initialized_char_id: StringName = &""
var prev_hp: float = 100.0


func reset() -> void:
	char_vitals.clear()
	stats_cache.clear()
	loadout_cache.clear()
	active_initialized_char_id = &""
	prev_hp = 100.0


func erase_member(char_id: StringName) -> void:
	char_vitals.erase(char_id)
	stats_cache.erase(char_id)
	loadout_cache.erase(char_id)


func record_vitals_if_inactive(active_entity_id: StringName, char_id: StringName, current_hp: float) -> void:
	if char_id == active_entity_id:
		return
	_store_hp(char_id, current_hp)


func record_vitals_for_load_or_inactive(active_entity_id: StringName, char_id: StringName, current_hp: float) -> void:
	if char_id == active_entity_id and active_initialized_char_id == active_entity_id:
		return
	_store_hp(char_id, current_hp)


func _store_hp(char_id: StringName, current_hp: float) -> void:
	var entry: Dictionary = char_vitals.get(char_id, {})
	entry["hp"] = current_hp
	char_vitals[char_id] = entry


func save_before_switch(previous_active_id: StringName, health: HealthLogic, stamina: StaminaLogic) -> void:
	if previous_active_id != &"" and health != null and not health.is_dead:
		char_vitals[previous_active_id] = {
			"hp": health.current_hp,
			"stamina": stamina.current_stamina if stamina != null else 100.0,
		}
	active_initialized_char_id = &""


func apply_effective_stats_for_active(
	char_id: StringName,
	stats: Dictionary,
	health: HealthLogic,
	stamina: StaminaLogic,
	mods: CombatStatsSnapshot,
	dodge: DodgeLogic
) -> void:
	var old_max_hp: float = health.max_hp
	var new_max_hp: float = float(stats.get("max_hp", 100.0))
	var new_max_stam: float = float(stats.get("max_stamina", 100.0))

	health.max_hp = new_max_hp
	health.set_damage_reduction(float(stats.get("damage_reduction", 0.0)))
	stamina.max_stamina = new_max_stam
	stamina.regen_rate = float(stats.get("stamina_regen", 22.0))

	if active_initialized_char_id != char_id:
		active_initialized_char_id = char_id
		if char_vitals.has(char_id):
			var saved: Dictionary = char_vitals[char_id] as Dictionary
			health.current_hp = clampf(float(saved.get("hp", new_max_hp)), 1.0, new_max_hp)
			stamina.current_stamina = clampf(float(saved.get("stamina", new_max_stam)), 0.0, new_max_stam)
		else:
			health.current_hp = new_max_hp
			stamina.current_stamina = new_max_stam
	else:
		var hp_delta: float = maxf(0.0, new_max_hp - old_max_hp)
		health.current_hp = clampf(health.current_hp + hp_delta, 1.0, new_max_hp)
		stamina.current_stamina = clampf(stamina.current_stamina, 0.0, new_max_stam)

	prev_hp = health.current_hp
	char_vitals[char_id] = {
		"hp": health.current_hp,
		"stamina": stamina.current_stamina,
	}
	mods.apply(stats)
	health.set_melee_damage_reduction(mods.melee_incoming_dr_pct)
	health.set_situational_damage_reduction(mods.not_sprinting_dr_pct)
	dodge.cooldown_duration = mods.dodge_cooldown


func export_char_vitals(active_entity_id: StringName, health: HealthLogic, stamina: StaminaLogic) -> Dictionary:
	var vitals_out: Dictionary = {}
	var active_max_stam: float = stamina.max_stamina if stamina != null else 100.0
	for cid: StringName in char_vitals.keys():
		var entry: Dictionary = char_vitals[cid] as Dictionary
		var cid_stats_var: Variant = stats_cache.get(cid, {})
		var cid_stats: Dictionary = cid_stats_var as Dictionary if cid_stats_var is Dictionary else {}
		var fallback_stam: float = active_max_stam if cid == active_entity_id else float(cid_stats.get("max_stamina", 100.0))
		vitals_out[String(cid)] = {
			"hp": float(entry.get("hp", 100.0)),
			"stamina": float(entry.get("stamina", fallback_stam)),
		}
	if active_entity_id != &"" and health != null:
		vitals_out[String(active_entity_id)] = {
			"hp": health.current_hp,
			"stamina": stamina.current_stamina if stamina != null else active_max_stam,
		}
	return vitals_out


func import_char_vitals(
	raw_vitals: Variant,
	active_entity_id: StringName,
	health: HealthLogic,
	stamina: StaminaLogic
) -> bool:
	if raw_vitals is Dictionary:
		var vd := raw_vitals as Dictionary
		var active_max_stam: float = stamina.max_stamina if stamina != null else 100.0
		for k: Variant in vd.keys():
			var item: Variant = vd[k]
			if item is Dictionary:
				var cid := StringName(str(k))
				var entry := item as Dictionary
				var existing: Dictionary = char_vitals.get(cid, {})
				var cid_stats_var: Variant = stats_cache.get(cid, {})
				var cid_stats: Dictionary = cid_stats_var as Dictionary if cid_stats_var is Dictionary else {}
				var default_stam: float = active_max_stam if cid == active_entity_id else float(cid_stats.get("max_stamina", 100.0))
				char_vitals[cid] = {
					"hp": float(entry.get("hp", existing.get("hp", 100.0))),
					"stamina": float(entry.get("stamina", existing.get("stamina", default_stam))),
				}

	if active_entity_id != &"" and char_vitals.has(active_entity_id):
		var active_vit: Dictionary = char_vitals[active_entity_id] as Dictionary
		if health != null:
			health.is_dead = false
			health.invulnerable = false
			health.current_hp = clampf(float(active_vit.get("hp", health.max_hp)), 1.0, health.max_hp)
			prev_hp = health.current_hp
		if stamina != null:
			stamina.current_stamina = clampf(float(active_vit.get("stamina", stamina.max_stamina)), 0.0, stamina.max_stamina)
		return health != null
	return false
