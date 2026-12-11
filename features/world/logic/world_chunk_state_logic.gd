class_name WorldChunkStateLogic
extends RefCounted

## Estado persistente disperso (solo deltas) por chunk visitado o modificado.
## Evita serializar chunks intactos; registra descubrimiento, botín recogido,
## spawners limpiados y obstáculos destruidos con soporte de enfriamiento por tiempo de juego.

var _chunk_deltas: Dictionary = {} # String ("cx,cz") -> Dictionary


func reset() -> void:
	_chunk_deltas.clear()


func has_chunk_record(coord: Vector2i) -> bool:
	return _chunk_deltas.has(WorldChunkGridLogic.chunk_key(coord))


func get_discovered_count() -> int:
	var count: int = 0
	for rec_var: Variant in _chunk_deltas.values():
		var rec := rec_var as Dictionary
		if rec != null and bool(rec.get("visited", false)):
			count += 1
	return count


func mark_chunk_visited(coord: Vector2i, total_world_hours: float) -> bool:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	var rec: Dictionary = _get_or_create_record(key)
	var is_first: bool = not bool(rec.get("visited", false))
	rec["visited"] = true
	if is_first:
		rec["first_visited_hours"] = total_world_hours
	rec["last_visited_hours"] = total_world_hours
	return is_first


func mark_loot_taken(coord: Vector2i, loot_key: StringName, total_world_hours: float) -> void:
	if loot_key == &"":
		return
	var rec: Dictionary = _get_or_create_record(WorldChunkGridLogic.chunk_key(coord))
	var looted: Dictionary = rec.get("looted", {}) as Dictionary
	var lk: String = String(loot_key)
	looted[lk] = total_world_hours
	rec["looted"] = looted
	var rem_var: Variant = rec.get("loot_remainders", {})
	if rem_var is Dictionary:
		(rem_var as Dictionary).erase(lk)


func is_loot_taken(
	coord: Vector2i,
	loot_key: StringName,
	total_world_hours: float,
	respawn_hours: float = 0.0
) -> bool:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if not _chunk_deltas.has(key):
		return false
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	var looted_var: Variant = rec.get("looted", {})
	if not (looted_var is Dictionary):
		return false
	var looted: Dictionary = looted_var as Dictionary
	var lk: String = String(loot_key)
	if not looted.has(lk):
		return false
	if respawn_hours > 0.0 and total_world_hours - float(looted[lk]) >= respawn_hours:
		looted.erase(lk)
		return false
	return true


func set_loot_remainder(
	coord: Vector2i,
	loot_key: StringName,
	items: Array[Dictionary],
	total_world_hours: float
) -> void:
	if loot_key == &"":
		return
	var sanitized: Array[Dictionary] = _sanitize_loot_items(items)
	if sanitized.is_empty():
		mark_loot_taken(coord, loot_key, total_world_hours)
		return
	var rec: Dictionary = _get_or_create_record(WorldChunkGridLogic.chunk_key(coord))
	var lk: String = String(loot_key)
	var looted_var: Variant = rec.get("looted", {})
	if looted_var is Dictionary:
		(looted_var as Dictionary).erase(lk)
	var rem_dict: Dictionary = rec.get("loot_remainders", {}) as Dictionary
	rem_dict[lk] = {
		"hours": total_world_hours,
		"items": sanitized,
	}
	rec["loot_remainders"] = rem_dict


func get_loot_remainder(
	coord: Vector2i,
	loot_key: StringName,
	total_world_hours: float,
	respawn_hours: float = 0.0
) -> Dictionary:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if not _chunk_deltas.has(key):
		return {"has_remainder": false, "items": []}
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	var rem_var: Variant = rec.get("loot_remainders", {})
	if not (rem_var is Dictionary):
		return {"has_remainder": false, "items": []}
	var rem_dict: Dictionary = rem_var as Dictionary
	var lk: String = String(loot_key)
	if not rem_dict.has(lk):
		return {"has_remainder": false, "items": []}
	var entry_var: Variant = rem_dict[lk]
	if not (entry_var is Dictionary):
		rem_dict.erase(lk)
		return {"has_remainder": false, "items": []}
	var entry := entry_var as Dictionary
	if respawn_hours > 0.0 and total_world_hours - float(entry.get("hours", 0.0)) >= respawn_hours:
		rem_dict.erase(lk)
		return {"has_remainder": false, "items": []}
	var clean_items: Array[Dictionary] = _sanitize_loot_items(entry.get("items", []))
	return {
		"has_remainder": true,
		"items": clean_items,
	}


func mark_spawner_cleared(coord: Vector2i, spawner_key: StringName, total_world_hours: float) -> void:
	if spawner_key == &"":
		return
	var rec: Dictionary = _get_or_create_record(WorldChunkGridLogic.chunk_key(coord))
	var cleared: Dictionary = rec.get("cleared_spawners", {}) as Dictionary
	cleared[String(spawner_key)] = total_world_hours
	rec["cleared_spawners"] = cleared


func is_spawner_cleared(
	coord: Vector2i,
	spawner_key: StringName,
	total_world_hours: float,
	respawn_hours: float = 0.0
) -> bool:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if not _chunk_deltas.has(key):
		return false
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	var cleared_var: Variant = rec.get("cleared_spawners", {})
	if not (cleared_var is Dictionary):
		return false
	var cleared: Dictionary = cleared_var as Dictionary
	var sk: String = String(spawner_key)
	if not cleared.has(sk):
		return false
	if respawn_hours > 0.0 and total_world_hours - float(cleared[sk]) >= respawn_hours:
		cleared.erase(sk)
		return false
	return true


func mark_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> void:
	if obstacle_key == &"":
		return
	var rec: Dictionary = _get_or_create_record(WorldChunkGridLogic.chunk_key(coord))
	var destroyed: Array = rec.get("destroyed_obstacles", []) as Array
	var ok: String = String(obstacle_key)
	if not destroyed.has(ok):
		destroyed.append(ok)
	rec["destroyed_obstacles"] = destroyed


func is_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> bool:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if not _chunk_deltas.has(key):
		return false
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	var destroyed_var: Variant = rec.get("destroyed_obstacles", [])
	if not (destroyed_var is Array):
		return false
	return (destroyed_var as Array).has(String(obstacle_key))


func mark_encounter_resolved(coord: Vector2i, encounter_key: StringName, total_world_hours: float) -> void:
	if encounter_key == &"":
		return
	var rec: Dictionary = _get_or_create_record(WorldChunkGridLogic.chunk_key(coord))
	var resolved: Dictionary = rec.get("resolved_encounters", {}) as Dictionary
	resolved[String(encounter_key)] = total_world_hours
	rec["resolved_encounters"] = resolved


func is_encounter_resolved(coord: Vector2i, encounter_key: StringName) -> bool:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if not _chunk_deltas.has(key):
		return false
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	var resolved_var: Variant = rec.get("resolved_encounters", {})
	if not (resolved_var is Dictionary):
		return false
	return (resolved_var as Dictionary).has(String(encounter_key))


## Guarda solo lo que no está vacío: un chunk solo visitado ocupa `visited` y sus horas, no 6 contenedores vacíos
## (la partida acumula un registro por chunk explorado). Los lectores toleran claves ausentes.
func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for key_var: Variant in _chunk_deltas.keys():
		var rec: Dictionary = _chunk_deltas[key_var] as Dictionary
		var compact: Dictionary = {}
		for field_var: Variant in rec.keys():
			var value: Variant = rec[field_var]
			if (value is Dictionary and (value as Dictionary).is_empty()) or (value is Array and (value as Array).is_empty()):
				continue
			compact[field_var] = value
		out[key_var] = compact.duplicate(true)
	return {"chunks": out}


func from_dict(data: Dictionary) -> void:
	_chunk_deltas.clear()
	var raw_chunks: Variant = data.get("chunks", {})
	if not (raw_chunks is Dictionary):
		return
	var chunks_dict: Dictionary = raw_chunks as Dictionary
	for key_var: Variant in chunks_dict.keys():
		var item: Variant = chunks_dict[key_var]
		if item is Dictionary:
			_chunk_deltas[str(key_var)] = (item as Dictionary).duplicate(true)


func _get_or_create_record(key: String) -> Dictionary:
	if not _chunk_deltas.has(key):
		_chunk_deltas[key] = {
			"visited": false,
			"first_visited_hours": 0.0,
			"last_visited_hours": 0.0,
			"looted": {},
			"loot_remainders": {},
			"cleared_spawners": {},
			"destroyed_obstacles": [],
			"resolved_encounters": {},
		}
	var rec: Dictionary = _chunk_deltas[key] as Dictionary
	if not (rec.get("loot_remainders", null) is Dictionary):
		rec["loot_remainders"] = {}
	return rec


static func _sanitize_loot_items(raw_items: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw_items is Array):
		return out
	for entry_var: Variant in (raw_items as Array):
		if not (entry_var is Dictionary):
			continue
		var entry := entry_var as Dictionary
		var iid := StringName(str(entry.get("item_id", "")))
		var amt: int = int(entry.get("amount", 0))
		if iid != &"" and amt > 0:
			out.append({"item_id": iid, "amount": amt})
	return out
