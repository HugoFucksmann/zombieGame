class_name BaseInteractResolver
extends RefCounted

## Resuelve qué estructura interactiva (puerta o andamio) apunta/usa el jugador con `[E]`:
## prioriza el colisionador apuntado y, si no hay, el mejor candidato por cono de mirada.

const DOOR_INTERACT_RADIUS: float = 2.8


static func resolve(
	grid: BaseGridLogic,
	door_ids: Dictionary,
	scaffold_ids: Dictionary,
	structures_3d: Dictionary,
	player_pos: Vector3,
	look_origin: Vector3 = Vector3.ZERO,
	look_dir: Vector3 = Vector3.ZERO,
	aim_collider: Object = null
) -> Dictionary:
	for sid_var: Variant in scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d != null and node3d.is_world_pos_on_scaffold(player_pos):
			return {"id": sid_var as StringName, "kind": &"scaffold_down"}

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
			if scaffold_ids.has(col_sid) and grid.structures.has(col_sid):
				var scaf_node: BaseStructure3D = structures_3d.get(col_sid, null) as BaseStructure3D
				if scaf_node != null:
					var base_pos: Vector3 = scaf_node.global_position if scaf_node.is_inside_tree() else scaf_node.position
					var rel: Vector3 = (player_pos - base_pos).rotated(Vector3.UP, -scaf_node.rotation.y)
					if rel.z >= 0.0:
						var ladder_pos: Vector3 = base_pos + Vector3(0.0, 0.0, 1.45).rotated(Vector3.UP, scaf_node.rotation.y)
						if absf(player_pos.y - base_pos.y) <= 1.8 and (
							SimLod.flat_distance(player_pos, ladder_pos) <= DOOR_INTERACT_RADIUS + 0.6
							or SimLod.flat_distance(player_pos, base_pos) <= DOOR_INTERACT_RADIUS + 0.6
						):
							return {"id": col_sid, "kind": &"scaffold_up"}
			return {"id": &"", "kind": &""}
		if col_node.has_method("is_player_in_range"):
			return {"id": &"", "kind": &""}

	var dir_norm: Vector3 = look_dir.normalized() if look_dir.length_squared() > 0.0001 else Vector3.ZERO
	if dir_norm == Vector3.ZERO:
		return {"id": &"", "kind": &""}

	var best_id: StringName = &""
	var best_kind: StringName = &""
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
			best_kind = &"door"

	for sid_var: Variant in scaffold_ids.keys():
		var snode: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if snode == null or snode.piece_data == null or not snode.piece_data.scaffold_enabled:
			continue
		var base_pos: Vector3 = snode.global_position if snode.is_inside_tree() else snode.position
		if absf(player_pos.y - base_pos.y) > 1.8:
			continue
		var rel: Vector3 = (player_pos - base_pos).rotated(Vector3.UP, -snode.rotation.y)
		if rel.z < 0.0:
			continue
		var ladder_pos: Vector3 = base_pos + Vector3(0.0, 0.0, 1.45).rotated(Vector3.UP, snode.rotation.y)
		if SimLod.flat_distance_sq(player_pos, ladder_pos) > DOOR_INTERACT_RADIUS * DOOR_INTERACT_RADIUS:
			continue
		var horiz_dist: float = SimLod.flat_distance(look_origin, ladder_pos)
		var deck_y: float = maxf(1.2, snode.piece_data.scaffold_deck_y)
		var target_y: float = clampf(look_origin.y + dir_norm.y * horiz_dist, base_pos.y + 0.35, base_pos.y + deck_y - 0.25)
		var ladder_target: Vector3 = Vector3(ladder_pos.x, target_y, ladder_pos.z)
		var diff: Vector3 = ladder_target - look_origin
		var score: float = 1.0 if diff.length_squared() < 0.0001 else dir_norm.dot(diff.normalized())
		if score > best_score:
			best_score = score
			best_id = sid_var as StringName
			best_kind = &"scaffold_up"

	return {"id": best_id, "kind": best_kind}
