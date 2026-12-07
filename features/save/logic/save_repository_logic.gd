class_name SaveRepositoryLogic
extends RefCounted

## Repositorio JSON en disco para ranuras de guardado bajo `user://`.
## Escritura segura mediante archivo temporal + respaldo `.bak` para recuperación ante fallos.

var base_dir: String = "user://saves"


func _init(p_base_dir: String = "user://saves") -> void:
	if not p_base_dir.strip_edges().is_empty():
		base_dir = p_base_dir.strip_edges()


static func sanitize_slot_name(slot_name: String) -> String:
	var cleaned: String = ""
	var trimmed: String = slot_name.strip_edges()
	for i: int in trimmed.length():
		var ch: String = trimmed.substr(i, 1)
		var code: int = ch.unicode_at(0)
		var is_alnum: bool = (
			(code >= 48 and code <= 57) or
			(code >= 65 and code <= 90) or
			(code >= 97 and code <= 122) or
			ch == "_" or ch == "-"
		)
		cleaned += ch if is_alnum else "_"
	cleaned = cleaned.strip_edges()
	if cleaned.is_empty():
		return "quicksave"
	return cleaned


func get_slot_path(slot_name: String) -> String:
	return base_dir.path_join("%s.json" % sanitize_slot_name(slot_name))


func get_backup_path(slot_name: String) -> String:
	return base_dir.path_join("%s.json.bak" % sanitize_slot_name(slot_name))


func get_temp_path(slot_name: String) -> String:
	return base_dir.path_join("%s.json.tmp" % sanitize_slot_name(slot_name))


func ensure_directory() -> Error:
	return DirAccess.make_dir_recursive_absolute(base_dir)


func has_slot(slot_name: String) -> bool:
	return FileAccess.file_exists(get_slot_path(slot_name)) or FileAccess.file_exists(get_backup_path(slot_name))


func save_slot(slot_name: String, envelope: Dictionary) -> Dictionary:
	var dir_err: Error = ensure_directory()
	if dir_err != OK:
		return {"ok": false, "error": "No se pudo crear la carpeta de guardados (err %d)." % dir_err, "path": ""}

	var json_text: String = JSON.stringify(envelope, "\t")
	if json_text.is_empty():
		return {"ok": false, "error": "Error al serializar el guardado a JSON.", "path": ""}

	var tmp_path: String = get_temp_path(slot_name)
	var slot_path: String = get_slot_path(slot_name)
	var bak_path: String = get_backup_path(slot_name)

	var tmp_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		return {
			"ok": false,
			"error": "No se pudo abrir archivo temporal para guardar (err %d)." % FileAccess.get_open_error(),
			"path": slot_path,
		}
	tmp_file.store_string(json_text)
	tmp_file.flush()
	tmp_file.close()

	if FileAccess.file_exists(slot_path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_path)
		var bak_err: Error = DirAccess.rename_absolute(slot_path, bak_path)
		if bak_err != OK:
			DirAccess.copy_absolute(slot_path, bak_path)
			DirAccess.remove_absolute(slot_path)

	var ren_err: Error = DirAccess.rename_absolute(tmp_path, slot_path)
	if ren_err != OK:
		var copy_err: Error = DirAccess.copy_absolute(tmp_path, slot_path)
		DirAccess.remove_absolute(tmp_path)
		if copy_err != OK:
			return {"ok": false, "error": "No se pudo consolidar el guardado final (err %d)." % copy_err, "path": slot_path}

	return {"ok": true, "error": "", "path": slot_path}


func load_slot(slot_name: String) -> Dictionary:
	var slot_path: String = get_slot_path(slot_name)
	var bak_path: String = get_backup_path(slot_name)
	var has_primary: bool = FileAccess.file_exists(slot_path)
	var has_bak: bool = FileAccess.file_exists(bak_path)

	var primary_res: Dictionary = {}
	if has_primary:
		primary_res = _try_read_and_validate(slot_path)
		if bool(primary_res["ok"]):
			return {
				"ok": true,
				"error": "",
				"data": (primary_res["data"] as Dictionary).duplicate(true),
				"from_backup": false,
			}

	var bak_res: Dictionary = {}
	if has_bak:
		bak_res = _try_read_and_validate(bak_path)
		if bool(bak_res["ok"]):
			return {
				"ok": true,
				"error": "",
				"data": (bak_res["data"] as Dictionary).duplicate(true),
				"from_backup": true,
			}

	if not has_primary and not has_bak:
		return {
			"ok": false,
			"error": "No hay partida guardada en '%s'." % sanitize_slot_name(slot_name),
			"data": {},
			"from_backup": false,
		}

	var err_msg: String = str(primary_res.get("error", "")) if has_primary else str(bak_res.get("error", ""))
	if err_msg.is_empty():
		err_msg = "Partida guardada inválida o incompatible en '%s'." % sanitize_slot_name(slot_name)
	return {"ok": false, "error": err_msg, "data": {}, "from_backup": false}


func inspect_slot(slot_name: String) -> Dictionary:
	## Inspección de solo lectura de una ranura sin modificar ni borrar archivos en disco.
	var clean_slot: String = sanitize_slot_name(slot_name)
	var slot_path: String = get_slot_path(clean_slot)
	var bak_path: String = get_backup_path(clean_slot)
	var has_primary: bool = FileAccess.file_exists(slot_path)
	var has_bak: bool = FileAccess.file_exists(bak_path)
	if not has_primary and not has_bak:
		return {
			"slot_name": clean_slot,
			"exists": false,
			"ok": false,
			"error": "",
			"saved_at_unix": 0,
			"saved_at_iso": "",
			"playtime_sec": 0.0,
			"summary": {},
			"from_backup": false,
		}

	var primary_res: Dictionary = {}
	if has_primary:
		primary_res = _try_read_and_validate(slot_path)
		if bool(primary_res.get("ok", false)):
			var p_data: Dictionary = primary_res["data"] as Dictionary
			return {
				"slot_name": clean_slot,
				"exists": true,
				"ok": true,
				"error": "",
				"saved_at_unix": int(p_data.get("saved_at_unix", 0)),
				"saved_at_iso": str(p_data.get("saved_at_iso", "")),
				"playtime_sec": float(p_data.get("playtime_sec", 0.0)),
				"summary": (p_data.get("summary", {}) as Dictionary).duplicate(true),
				"from_backup": false,
			}

	var bak_res: Dictionary = {}
	if has_bak:
		bak_res = _try_read_and_validate(bak_path)
		if bool(bak_res.get("ok", false)):
			var b_data: Dictionary = bak_res["data"] as Dictionary
			return {
				"slot_name": clean_slot,
				"exists": true,
				"ok": true,
				"error": "",
				"saved_at_unix": int(b_data.get("saved_at_unix", 0)),
				"saved_at_iso": str(b_data.get("saved_at_iso", "")),
				"playtime_sec": float(b_data.get("playtime_sec", 0.0)),
				"summary": (b_data.get("summary", {}) as Dictionary).duplicate(true),
				"from_backup": true,
			}

	var err_msg: String = str(primary_res.get("error", "")) if has_primary else str(bak_res.get("error", ""))
	if err_msg.is_empty():
		err_msg = "Partida guardada inválida o incompatible en '%s'." % clean_slot
	return {
		"slot_name": clean_slot,
		"exists": true,
		"ok": false,
		"error": err_msg,
		"saved_at_unix": 0,
		"saved_at_iso": "",
		"playtime_sec": 0.0,
		"summary": {},
		"from_backup": false,
	}


func inspect_slots(slot_names: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sname: String in slot_names:
		out.append(inspect_slot(sname))
	return out


func delete_slot(slot_name: String) -> bool:
	var removed_any: bool = false
	for p: String in [get_slot_path(slot_name), get_backup_path(slot_name), get_temp_path(slot_name)]:
		if FileAccess.file_exists(p):
			if DirAccess.remove_absolute(p) == OK:
				removed_any = true
	return removed_any


func list_slots() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open(base_dir)
	if dir == null:
		return items

	var seen_slots: Dictionary = {} # String -> bool
	var ordered_slots: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir():
			var slot_name: String = ""
			if fname.ends_with(".json"):
				slot_name = fname.trim_suffix(".json")
			elif fname.ends_with(".json.bak"):
				slot_name = fname.trim_suffix(".json.bak")
			if not slot_name.is_empty() and not seen_slots.has(slot_name):
				seen_slots[slot_name] = true
				ordered_slots.append(slot_name)
		fname = dir.get_next()
	dir.list_dir_end()

	for slot_name: String in ordered_slots:
		var info: Dictionary = inspect_slot(slot_name)
		if bool(info.get("ok", false)):
			items.append({
				"slot_name": slot_name,
				"saved_at_unix": int(info.get("saved_at_unix", 0)),
				"saved_at_iso": str(info.get("saved_at_iso", "")),
				"playtime_sec": float(info.get("playtime_sec", 0.0)),
				"summary": (info.get("summary", {}) as Dictionary).duplicate(true),
				"from_backup": bool(info.get("from_backup", false)),
			})

	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a["saved_at_unix"])
		var tb: int = int(b["saved_at_unix"])
		if ta != tb:
			return ta > tb
		return str(a["slot_name"]) < str(b["slot_name"])
	)
	return items


func get_latest_slot() -> Dictionary:
	var slots: Array[Dictionary] = list_slots()
	if slots.is_empty():
		return {}
	return slots[0]


func _try_read_and_validate(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "Archivo no encontrado.", "data": {}}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "No se pudo leer '%s' (err %d)." % [path, FileAccess.get_open_error()], "data": {}}
	var text: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		return {"ok": false, "error": "JSON corrupto en '%s'." % path, "data": {}}
	var val: Dictionary = SaveEnvelopeLogic.validate(parsed)
	if not bool(val["ok"]):
		return {"ok": false, "error": str(val["error"]), "data": {}}
	return {"ok": true, "error": "", "data": parsed as Dictionary}
