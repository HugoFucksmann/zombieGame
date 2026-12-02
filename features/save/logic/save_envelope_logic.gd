class_name SaveEnvelopeLogic
extends RefCounted

## Contrato de sobre (envelope) versionado para partidas guardadas.
## Lógica pura (sin I/O ni nodos): encapsula metadatos, validación y migración futura.

const FORMAT_ID: String = "deadline_sanctuary_save"
const SCHEMA_VERSION: int = 1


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
	# Punto de extensión para futuras migraciones (p. ej. v1 -> v2).
	if version < SCHEMA_VERSION:
		out["schema_version"] = SCHEMA_VERSION

	out["playtime_sec"] = maxf(0.0, float(out.get("playtime_sec", 0.0)))
	if not (out.get("summary", null) is Dictionary):
		out["summary"] = {}
	if not (out.get("sections", null) is Dictionary):
		out["sections"] = {}
	return out
