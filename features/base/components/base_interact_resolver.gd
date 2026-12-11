class_name BaseInteractResolver
extends RefCounted

## Resuelve qué puerta apunta/usa el jugador con `[E]`: prioriza el colisionador apuntado y, si no hay, el mejor
## candidato por cono de mirada. Subir/bajar andamios no pasa por aquí: es una escalera de traversal animada.

const DOOR_INTERACT_RADIUS: float = 2.8


static func resolve(
	grid: BaseGridLogic,
	door_ids: Dictionary,
	player_pos: Vector3,
	look_origin: Vector3 = Vector3.ZERO,
	look_dir: Vector3 = Vector3.ZERO,
	aim_collider: Object = null
) -> Dictionary:
	if aim_collider is Node:
		var col_node := aim_collider as Node
		var col_sid: StringName = col_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		if col_sid == &"":
			col_sid = col_node.get_meta(EntityTags.META_STRUCTURE_REF, &"") as StringName
		if col_sid != &"":
			if door_ids.has(col_sid) and grid.structures.has(col_sid):
				var door_rec: Dictionary = grid.structures[col_sid] as Dictionary
				var door_pos: Vector3 = grid.get_structure_world_pos(door_rec) + Vector3(0.0, 1.0, 0.0)
				if absf(player_pos.y - float(door_rec["level"]) * grid.config.level_height_m) <= 1.8 and SimLod.flat_distance(player_pos, door_pos) <= DOOR_INTERACT_RADIUS + 0.6:
					return {"id": col_sid, "kind": &"door"}
			return {"id": &"", "kind": &""}
		if col_node.is_in_group(EntityTags.GROUP_SELF_INTERACTABLE):
			return {"id": &"", "kind": &""}

	var dir_norm: Vector3 = look_dir.normalized() if look_dir.length_squared() > 0.0001 else Vector3.ZERO
	if dir_norm == Vector3.ZERO:
		return {"id": &"", "kind": &""}

	var best_id: StringName = &""
	var best_score: float = 0.68

	for sid_var: Variant in door_ids.keys():
		if not grid.structures.has(sid_var):
			continue
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		if absf(player_pos.y - float(rec["level"]) * grid.config.level_height_m) > 1.8:
			continue
		var door_pos: Vector3 = grid.get_structure_world_pos(rec) + Vector3(0.0, 1.0, 0.0)
		if SimLod.flat_distance_sq(player_pos, door_pos) > DOOR_INTERACT_RADIUS * DOOR_INTERACT_RADIUS:
			continue
		var to_door: Vector3 = (door_pos - look_origin).normalized()
		var score: float = dir_norm.dot(to_door)
		if score > best_score:
			best_score = score
			best_id = sid_var as StringName

	return {"id": best_id, "kind": &"door" if best_id != &"" else &""}
