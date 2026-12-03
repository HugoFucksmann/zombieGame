class_name SaveEnvelopeLogic
extends RefCounted

## Contrato de sobre (envelope) versionado para partidas guardadas.
## Lógica pura (sin I/O ni nodos): encapsula metadatos, validación y migración futura.

const FORMAT_ID: String = "deadline_sanctuary_save"
const SCHEMA_VERSION: int = 2


static func create_envelope(
	sections: Dictionary,
	summary: Dictionary = {},
	playtime_sec: float = 0.0
) -> Dictionary:
	return {
		"format": FORMAT_ID,
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"saved_at_iso": Time.get_datetime_string_from_system(true, true),
		"playtime_sec": maxf(0.0, playtime_sec),
		"summary": summary.duplicate(true),
		"sections": sections.duplicate(true),
	}


static func validate(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "error": "Archivo de guardado inválido (no es un objeto JSON)."}

	var dict := raw as Dictionary
	if dict.is_empty():
		return {"ok": false, "error": "Archivo de guardado vacío."}

	var fmt: String = str(dict.get("format", ""))
	if fmt != FORMAT_ID:
		return {"ok": false, "error": "Formato de guardado incompatible: '%s'." % fmt}

	var version: int = int(dict.get("schema_version", 0))
	if version < 1 or version > SCHEMA_VERSION:
		return {"ok": false, "error": "Versión de guardado no soportada (v%d)." % version}

	var secs: Variant = dict.get("sections", null)
	if not (secs is Dictionary):
		return {"ok": false, "error": "Falta el bloque 'sections' en el guardado."}

	return {"ok": true, "error": ""}


static func migrate(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var version: int = int(out.get("schema_version", SCHEMA_VERSION))

	out["playtime_sec"] = maxf(0.0, float(out.get("playtime_sec", 0.0)))
	if not (out.get("summary", null) is Dictionary):
		out["summary"] = {}
	if not (out.get("sections", null) is Dictionary):
		out["sections"] = {}

	if version < 2:
		_migrate_v1_to_v2(out)

	if version < SCHEMA_VERSION:
		out["schema_version"] = SCHEMA_VERSION

	return out


static func _migrate_v1_to_v2(envelope: Dictionary) -> void:
	var cfg: ProgressionConfigData = GameDataCatalog.load_progression_config()
	var sections: Dictionary = envelope["sections"] as Dictionary

	var prog_sec_var: Variant = sections.get("progression", null)
	if prog_sec_var is Dictionary:
		var prog_sec := prog_sec_var as Dictionary
		var profiles_var: Variant = prog_sec.get("profiles", null)
		if profiles_var is Dictionary:
			var profiles_dict := profiles_var as Dictionary
			for k: Variant in profiles_dict.keys():
				var entry_var: Variant = profiles_dict[k]
				if not (entry_var is Dictionary):
					continue
				var p := entry_var as Dictionary
				var lvl: int = clampi(int(p.get("level", 1)), 1, cfg.max_level)
				var req_xp: int = cfg.get_xp_for_level(lvl)
				p["level"] = lvl
				p["xp_to_next"] = req_xp
				p["xp"] = clampi(int(p.get("xp", 0)), 0, maxi(0, req_xp - 1))
				p["skill_ranks"] = {}
				p["stat_upgrade_levels"] = {}
				p["available_skill_points"] = lvl * cfg.skill_points_per_level
				p["available_stat_points"] = lvl * cfg.stat_points_per_level
				var rolled_var: Variant = p.get("rolled_base_stats", null)
				if rolled_var is Dictionary:
					_migrate_rolled_stats_dict(rolled_var as Dictionary)

	var comm_sec_var: Variant = sections.get("community", null)
	if comm_sec_var is Dictionary:
		var comm_sec := comm_sec_var as Dictionary
		var roster_var: Variant = comm_sec.get("roster", null)
		if roster_var is Dictionary:
			var roster_d := roster_var as Dictionary
			var members_var: Variant = roster_d.get("members", null)
			if members_var is Dictionary:
				var members_d := members_var as Dictionary
				for mk: Variant in members_d.keys():
					var mem_var: Variant = members_d[mk]
					if not (mem_var is Dictionary):
						continue
					var mem := mem_var as Dictionary
					var mem_rolled: Variant = mem.get("rolled_stats", null)
					if mem_rolled is Dictionary:
						_migrate_rolled_stats_dict(mem_rolled as Dictionary)

		var invs_var: Variant = comm_sec.get("inventories", null)
		if invs_var is Dictionary:
			var invs_d := invs_var as Dictionary
			for ik: Variant in invs_d.keys():
				var inv_var: Variant = invs_d[ik]
				if not (inv_var is Dictionary):
					continue
				var inv := inv_var as Dictionary
				inv["carry_stat_rows_bonus"] = 0
				var bp_var: Variant = inv.get("backpack", null)
				if bp_var is Dictionary:
					var bp := bp_var as Dictionary
					bp["max_rows"] = cfg.max_grid_rows


static func _migrate_rolled_stats_dict(d: Dictionary) -> void:
	var has_mob: bool = d.has("mobility") or d.has(&"mobility")
	var walk_val: Variant = d.get("walk_speed", d.get(&"walk_speed", null))
	var sprint_val: Variant = d.get("sprint_speed", d.get(&"sprint_speed", null))
	if not has_mob:
		var mob_int: int = 10
		if walk_val != null and sprint_val != null:
			mob_int = int(roundf((float(walk_val) + float(sprint_val)) * 0.5))
		elif walk_val != null:
			mob_int = int(walk_val)
		elif sprint_val != null:
			mob_int = int(sprint_val)
		d["mobility"] = clampi(mob_int, 3, 18)
	d.erase("walk_speed")
	d.erase(&"walk_speed")
	d.erase("sprint_speed")
	d.erase(&"sprint_speed")
