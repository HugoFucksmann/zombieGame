class_name SaveEnvelopeLogic
extends RefCounted

## Contrato de sobre (envelope) versionado para partidas guardadas.
## Lógica pura (sin I/O ni nodos): encapsula metadatos y validación estricta de versión.

const FORMAT_ID: String = "deadline_sanctuary_save"
const SCHEMA_VERSION: int = 3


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
	if version < SCHEMA_VERSION:
		return {
			"ok": false,
			"error": "Partida incompatible (v%d): solo se admiten guardados v%d. Inicia una nueva partida." % [version, SCHEMA_VERSION],
		}
	if version > SCHEMA_VERSION:
		return {"ok": false, "error": "Versión de guardado no soportada (v%d)." % version}

	var secs: Variant = dict.get("sections", null)
	if not (secs is Dictionary):
		return {"ok": false, "error": "Falta el bloque 'sections' en el guardado."}

	return {"ok": true, "error": ""}
