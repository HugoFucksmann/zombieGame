class_name BaseScaffoldCoordinator
extends RefCounted

## Coordinador de escena para andamios elevados de `BaseService`:
## subida/bajada con [E], detección de proximidad, sincronización de ocupantes vivos,
## eyección segura al demoler y daño por derrumbe (50% de HP actual sin mitigar).


## Enlaces de traversal (escalera vertical de doble sentido: pie → cubierta) de los andamios construidos.
static func build_links(scaffold_ids: Dictionary, structures_3d: Dictionary) -> Array[TraversalLink]:
	var links: Array[TraversalLink] = []
	for sid_var: Variant in scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d == null or node3d.piece_data == null or not node3d.piece_data.scaffold_enabled:
			continue
		var foot: Vector3 = node3d.get_scaffold_ladder_foot_world_pos()
		var deck: Vector3 = node3d.get_scaffold_deck_world_pos()
		links.append(TraversalLink.crossing(TraversalLink.Kind.LADDER, foot, deck, deck.y, true))
	return links


func find_nearest_scaffold_id(
	world_pos: Vector3,
	scaffold_ids: Dictionary,
	structures_3d: Dictionary,
	max_dist: float
) -> StringName:
	if scaffold_ids.is_empty():
		return &""
	var best_id: StringName = &""
	var best_sq: float = max_dist * max_dist
	for sid_var: Variant in scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d == null or node3d.piece_data == null or not node3d.piece_data.scaffold_enabled:
			continue
		if node3d.is_world_pos_on_scaffold(world_pos):
			return sid_var as StringName
		var base_pos: Vector3 = node3d.global_position if node3d.is_inside_tree() else node3d.position
		var rel: Vector3 = (world_pos - base_pos).rotated(Vector3.UP, -node3d.rotation.y)
		if rel.z < 0.0:
			continue
		var rear_ladder_pos: Vector3 = base_pos + Vector3(0.0, 0.0, 1.45).rotated(Vector3.UP, node3d.rotation.y)
		if absf(world_pos.y - base_pos.y) > 1.8:
			continue
		var d_sq: float = SimLod.flat_distance_sq(world_pos, rear_ladder_pos)
		if d_sq <= best_sq:
			best_sq = d_sq
			best_id = sid_var as StringName
	return best_id


func execute_toggle(
	sid: StringName,
	p_actor_id: StringName,
	grid: BaseGridLogic,
	scaffold_ids: Dictionary,
	structures_3d: Dictionary,
	actor_lookup: Callable,
	player_node: Node3D
) -> Dictionary:
	if sid == &"" or not grid.has_scaffold(sid):
		return {"ok": false, "reason": "Andamio no encontrado"}
	var node3d: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
	if node3d == null:
		return {"ok": false, "reason": "Andamio no disponible"}

	var actor_id: StringName = p_actor_id
	var actor_node: Node3D = actor_lookup.call(actor_id) as Node3D if actor_lookup.is_valid() else null
	if actor_node == null and player_node != null and is_instance_valid(player_node):
		actor_node = player_node
		actor_id = player_node.get_meta(EntityTags.META_ENTITY_ID, &"player") as StringName
	if actor_id == &"":
		actor_id = &"player"

	var on_scaffold: bool = false
	for occ_sid_var: Variant in scaffold_ids.keys():
		if grid.get_scaffold_occupants(occ_sid_var as StringName).has(actor_id):
			on_scaffold = true
			break
	if not on_scaffold and actor_node != null and node3d.is_world_pos_on_scaffold(actor_node.global_position):
		on_scaffold = true

	if on_scaffold:
		for occ_sid_var: Variant in scaffold_ids.keys():
			grid.remove_scaffold_occupant(occ_sid_var as StringName, actor_id)
		if actor_node != null:
			actor_node.global_position = node3d.get_scaffold_ground_exit_world_pos()
			EntityTags.reset_actor_velocity(actor_node)
		return {"ok": true, "on_scaffold": false, "structure_id": sid}

	if not grid.can_enter_scaffold(sid, actor_id):
		return {"ok": false, "reason": "Andamio lleno (máx. 2)"}
	grid.add_scaffold_occupant(sid, actor_id)
	if actor_node != null:
		actor_node.global_position = node3d.get_scaffold_deck_world_pos()
		EntityTags.reset_actor_velocity(actor_node)
	return {"ok": true, "on_scaffold": true, "structure_id": sid}


func sync_live_occupants(
	tree: SceneTree,
	grid: BaseGridLogic,
	scaffold_ids: Dictionary,
	structures_3d: Dictionary
) -> void:
	if scaffold_ids.is_empty() or tree == null:
		return
	var actors: Array[Node3D] = []
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(grp):
			var n3 := node as Node3D
			if n3 != null and is_instance_valid(n3) and n3.visible and not EntityTags.is_actor_dead(n3):
				actors.append(n3)
	for an: Node3D in actors:
		var aid: StringName = an.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		if aid == &"":
			continue
		var matched_sid: StringName = &""
		for sid_var: Variant in scaffold_ids.keys():
			var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
			if node3d != null and node3d.is_world_pos_on_scaffold(an.global_position):
				matched_sid = sid_var as StringName
				break
		for sid_var: Variant in scaffold_ids.keys():
			var sid := sid_var as StringName
			if sid == matched_sid:
				grid.add_scaffold_occupant(sid, aid)
			else:
				grid.remove_scaffold_occupant(sid, aid)


func collect_actors(
	structure_id: StringName,
	tree: SceneTree,
	grid: BaseGridLogic,
	structures_3d: Dictionary,
	actor_lookup: Callable
) -> Array[Node3D]:
	var victims: Array[Node3D] = []
	var seen: Dictionary = {}
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	for aid: StringName in grid.get_scaffold_occupants(structure_id):
		var an: Node3D = actor_lookup.call(aid) as Node3D if actor_lookup.is_valid() else null
		if an != null and is_instance_valid(an) and not EntityTags.is_actor_dead(an):
			var apos: Vector3 = an.global_position if an.is_inside_tree() else an.position
			if node3d != null and not node3d.is_world_pos_on_scaffold(apos):
				continue
			seen[an.get_instance_id()] = true
			victims.append(an)
	if node3d != null and tree != null:
		for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
			for node: Node in tree.get_nodes_in_group(grp):
				var n3 := node as Node3D
				if n3 == null or not is_instance_valid(n3) or EntityTags.is_actor_dead(n3):
					continue
				if seen.has(n3.get_instance_id()):
					continue
				var n3_pos: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
				if node3d.is_world_pos_on_scaffold(n3_pos):
					seen[n3.get_instance_id()] = true
					victims.append(n3)
	return victims


func apply_collapse_damage(victims: Array[Node3D], base_center: Vector3) -> void:
	for actor_node: Node3D in victims:
		if actor_node == null or not is_instance_valid(actor_node) or EntityTags.is_actor_dead(actor_node):
			continue
		var aid: StringName = actor_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
		var ground_y: float = base_center.y + 0.05
		var pos: Vector3 = actor_node.global_position
		actor_node.global_position = Vector3(pos.x, ground_y, pos.z)
		EntityTags.reset_actor_velocity(actor_node)
		var cur_hp: float = EntityTags.get_actor_current_hp(actor_node)
		var fall_dmg: float = maxf(1.0, cur_hp * 0.5) if cur_hp > 0.0 else 50.0
		if aid != &"":
			EventBus.damage_requested.emit(
				aid,
				fall_dmg,
				EntityTags.SOURCE_HIGH_WALL_COLLAPSE,
				actor_node.global_position,
				false,
				&""
			)


func eject_on_demolish(
	structure_id: StringName,
	tree: SceneTree,
	grid: BaseGridLogic,
	structures_3d: Dictionary,
	actor_lookup: Callable
) -> void:
	var victims: Array[Node3D] = collect_actors(structure_id, tree, grid, structures_3d, actor_lookup)
	var node3d: BaseStructure3D = structures_3d.get(structure_id, null) as BaseStructure3D
	for actor_node: Node3D in victims:
		if actor_node == null or not is_instance_valid(actor_node):
			continue
		if node3d != null:
			actor_node.global_position = node3d.get_scaffold_ground_exit_world_pos()
		else:
			var p: Vector3 = actor_node.global_position
			actor_node.global_position = Vector3(p.x, grid.base_center.y + 0.05, p.z)
		EntityTags.reset_actor_velocity(actor_node)
