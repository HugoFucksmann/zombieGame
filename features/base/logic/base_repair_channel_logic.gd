class_name BaseRepairChannelLogic
extends RefCounted

## Lógica pura de canales de reparación interrumpibles.
## Gestiona temporizadores, validaciones de distancia/movimiento y cancelación
## sin acoplamiento a nodos de escena ni a `EventBus`.

const DEFAULT_DURATION: float = 1.6
const MAX_MOVE_DIST: float = 1.5
const MAX_TARGET_DIST: float = 4.6

var _channels: Dictionary = {} # StringName (actor_id) -> Dictionary


func clear() -> void:
	_channels.clear()


func has_channel(actor_id: StringName) -> bool:
	return _channels.has(actor_id)


func start_channel(
	actor_id: StringName,
	structure_id: StringName,
	start_pos: Vector3,
	free_cost: bool = false,
	duration: float = DEFAULT_DURATION
) -> void:
	_channels[actor_id] = {
		"actor_id": actor_id,
		"structure_id": structure_id,
		"elapsed": 0.0,
		"duration": maxf(0.1, duration),
		"start_pos": start_pos,
		"free_cost": free_cost,
	}


func cancel_channel(actor_id: StringName, reason: String = "Reparación cancelada") -> Dictionary:
	if not _channels.has(actor_id):
		return {"cancelled": false, "actor_id": actor_id, "structure_id": &"", "reason": ""}
	var ch: Dictionary = _channels[actor_id] as Dictionary
	_channels.erase(actor_id)
	return {
		"cancelled": true,
		"actor_id": actor_id,
		"structure_id": ch.get("structure_id", &"") as StringName,
		"reason": reason,
	}


func cancel_for_structure(structure_id: StringName, reason: String = "Estructura destruida") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for actor_var: Variant in _channels.keys().duplicate():
		var ch: Dictionary = _channels[actor_var] as Dictionary
		if ch.get("structure_id", &"") == structure_id:
			var res: Dictionary = cancel_channel(actor_var as StringName, reason)
			if bool(res.get("cancelled", false)):
				out.append(res)
	return out


func get_snapshot(actor_id: StringName) -> Dictionary:
	if actor_id == &"" or not _channels.has(actor_id):
		return {
			"active": false,
			"structure_id": &"",
			"progress": 0.0,
			"elapsed": 0.0,
			"duration": DEFAULT_DURATION,
		}
	var ch: Dictionary = _channels[actor_id] as Dictionary
	var dur: float = maxf(0.1, float(ch.get("duration", DEFAULT_DURATION)))
	var el: float = float(ch.get("elapsed", 0.0))
	return {
		"active": true,
		"structure_id": ch.get("structure_id", &""),
		"progress": clampf(el / dur, 0.0, 1.0),
		"elapsed": el,
		"duration": dur,
	}


func step(
	delta: float,
	grid: BaseGridLogic,
	actor_state_provider: Callable,
	max_move_dist: float = MAX_MOVE_DIST,
	max_target_dist: float = MAX_TARGET_DIST
) -> Dictionary:
	var cancelled: Array[Dictionary] = []
	var completed: Array[Dictionary] = []
	if _channels.is_empty():
		return {"cancelled": cancelled, "completed": completed}

	for actor_var: Variant in _channels.keys().duplicate():
		var actor_id := actor_var as StringName
		var ch: Dictionary = _channels[actor_id] as Dictionary
		var sid := ch.get("structure_id", &"") as StringName
		if grid == null or not grid.structures.has(sid):
			cancelled.append(cancel_channel(actor_id, "Estructura destruida"))
			continue

		if actor_state_provider.is_valid():
			var actor_state: Dictionary = actor_state_provider.call(actor_id) as Dictionary
			if not actor_state.is_empty():
				if bool(actor_state.get("dead", false)):
					cancelled.append(cancel_channel(actor_id, "Reparación cancelada"))
					continue
				var actor_pos: Vector3 = actor_state.get("pos", Vector3.ZERO) as Vector3
				var start_pos: Vector3 = ch.get("start_pos", Vector3.ZERO) as Vector3
				if SimLod.flat_distance(actor_pos, start_pos) > max_move_dist:
					cancelled.append(cancel_channel(actor_id, "Reparación cancelada por movimiento"))
					continue
				var s_pos: Vector3 = grid.get_structure_world_pos(grid.get_structure(sid))
				if SimLod.flat_distance(actor_pos, s_pos) > max_target_dist:
					cancelled.append(cancel_channel(actor_id, "Demasiado lejos para reparar"))
					continue

		var elapsed: float = float(ch.get("elapsed", 0.0)) + delta
		var dur: float = maxf(0.1, float(ch.get("duration", DEFAULT_DURATION)))
		ch["elapsed"] = elapsed
		if elapsed >= dur:
			_channels.erase(actor_id)
			completed.append({
				"actor_id": actor_id,
				"structure_id": sid,
				"free_cost": bool(ch.get("free_cost", false)),
			})

	return {"cancelled": cancelled, "completed": completed}
