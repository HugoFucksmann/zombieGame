class_name BaseScaffoldCoordinator
extends RefCounted

## Coordinador de escena para andamios elevados de `BaseService`: publica la escalera (enlace de traversal) y la
## cubierta (superficie), sincroniza ocupantes vivos, expulsa al suelo al demoler y aplica daño por derrumbe
## (50% de HP actual sin mitigar). Subir y bajar es un cruce animado del sistema de traversal.


## Enlaces de traversal (escalera vertical de doble sentido: pie → cubierta) de los andamios construidos.
static func build_links(scaffold_ids: Dictionary, structures_3d: Dictionary) -> Array[TraversalLink]:
	var links: Array[TraversalLink] = []
	for sid_var: Variant in scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d == null or node3d.piece_data == null or not node3d.piece_data.scaffold_enabled:
			continue
		var foot: Vector3 = node3d.get_scaffold_ladder_foot_world_pos()
		var deck: Vector3 = node3d.get_scaffold_deck_world_pos()
		var ladder: TraversalLink = TraversalLink.crossing(TraversalLink.Kind.LADDER, foot, deck, deck.y, true)
		ladder.survivors_only = true # los mutados solo llegan arriba apilándose contra el muro
		links.append(ladder)
	return links


## Cubiertas de los andamios construidos como superficies elevadas (la simulación sin física camina sobre ellas).
static func build_surfaces(scaffold_ids: Dictionary, structures_3d: Dictionary) -> Array[TraversalSurface]:
	var out: Array[TraversalSurface] = []
	for sid_var: Variant in scaffold_ids.keys():
		var node3d: BaseStructure3D = structures_3d.get(sid_var, null) as BaseStructure3D
		if node3d == null or node3d.piece_data == null or not node3d.piece_data.scaffold_enabled:
			continue
		out.append(node3d.get_scaffold_deck_surface())
	return out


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
