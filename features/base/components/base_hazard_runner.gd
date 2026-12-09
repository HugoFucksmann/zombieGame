class_name BaseHazardRunner
extends RefCounted

## Ejecutor de peligros de celda y visuales de escombros para `BaseService`:
## - Paso de trampas (`step_traps`) con filtro único de actores por tick.
## - Paso de fosos (`step_pits`) con cooldowns, colmatado tras 8 caídas y protección frente a colmatado en el mismo tick.
## - Ciclo de vida y recursos compartidos de nodos 3D de escombros.

static var _debris_mat: StandardMaterial3D
static var _debris_meshes: Array[BoxMesh] = []

var _pit_cooldowns: Dictionary = {} # "pit_id|actor_id" -> remaining_sec


func reset() -> void:
	_pit_cooldowns.clear()


func step_traps(
	delta: float,
	tree: SceneTree,
	trap_ids: Dictionary,
	structures_3d: Dictionary
) -> Array[Dictionary]:
	var wear_events: Array[Dictionary] = []
	if trap_ids.is_empty() or tree == null:
		return wear_events

	var target_nodes: Array[Node] = []
	for group_name: StringName in [EntityTags.GROUP_MUTANT, EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for node: Node in tree.get_nodes_in_group(group_name):
			var n3 := node as Node3D
			if n3 == null or not is_instance_valid(n3) or not n3.visible:
				continue
			if EntityTags.is_actor_dead(n3) or EntityTags.is_actor_invulnerable(n3):
				continue
			target_nodes.append(n3)

	for sid_var: Variant in trap_ids.keys().duplicate():
		var sid := sid_var as StringName
		var trap_node: BaseStructure3D = structures_3d.get(sid, null) as BaseStructure3D
		if trap_node == null:
			continue
		var res: Dictionary = trap_node.step_trap(delta, target_nodes)
		var wear: float = float(res.get("total_wear", 0.0))
		if wear > 0.0:
			wear_events.append({"structure_id": sid, "wear": wear})

	return wear_events


func step_pits(
	delta: float,
	tree: SceneTree,
	grid: BaseGridLogic,
	pit_ids: Dictionary,
	structures_3d: Dictionary,
	mutant_cooldown: float,
	player_cooldown: float
) -> bool:
	if not _pit_cooldowns.is_empty():
		var expired: Array[String] = []
		for k_var: Variant in _pit_cooldowns.keys():
			var rem: float = float(_pit_cooldowns[k_var]) - delta
			if rem <= 0.0:
				expired.append(str(k_var))
			else:
				_pit_cooldowns[k_var] = rem
		for ek: String in expired:
			_pit_cooldowns.erase(ek)

	if pit_ids.is_empty() or tree == null or grid == null:
		return false

	var active_pits: Array[StringName] = []
	for sid_var: Variant in pit_ids.keys():
		if not grid.structures.has(sid_var):
			continue
		var rec: Dictionary = grid.structures[sid_var] as Dictionary
		if not grid.is_pit_exhausted(rec):
			active_pits.append(sid_var as StringName)
	if active_pits.is_empty():
		return false

	var mutants: Array[Node3D] = []
	for z_var: Variant in tree.get_nodes_in_group(EntityTags.GROUP_MUTANT):
		var zn := z_var as Node3D
		if zn != null and is_instance_valid(zn) and zn.visible and not EntityTags.is_actor_dead(zn):
			mutants.append(zn)
	var allies: Array[Node3D] = []
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION]:
		for a_var: Variant in tree.get_nodes_in_group(grp):
			var an := a_var as Node3D
			if an != null and is_instance_valid(an) and an.visible and not EntityTags.is_actor_dead(an):
				allies.append(an)

	var half_xz: float = grid.config.cell_size_m * 0.46
	var nav_dirty: bool = false

	for pid: StringName in active_pits:
		if not grid.structures.has(pid):
			continue
		var rec: Dictionary = grid.structures[pid] as Dictionary
		if grid.is_pit_exhausted(rec):
			continue
		var piece: BasePieceData = grid.get_piece(rec["piece_id"] as StringName)
		if piece == null:
			continue
		var center: Vector3 = grid.get_structure_world_pos(rec)
		var pit_node: BaseStructure3D = structures_3d.get(pid, null) as BaseStructure3D

		for zn: Node3D in mutants:
			if not grid.structures.has(pid) or grid.is_pit_exhausted(grid.structures[pid] as Dictionary):
				break
			var zpos: Vector3 = zn.global_position if zn.is_inside_tree() else zn.position
			if absf(zpos.x - center.x) > half_xz or absf(zpos.z - center.z) > half_xz or absf(zpos.y - center.y) > 0.75:
				continue
			var zid: StringName = zn.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if zid == &"":
				continue
			var ck: String = "%s|%s" % [String(pid), String(zid)]
			if _pit_cooldowns.has(ck):
				continue

			_pit_cooldowns[ck] = piece.pit_trap_sec + mutant_cooldown
			EventBus.pit_trap_triggered.emit(
				pid, zid, center, piece.pit_trap_sec, piece.pit_tank_trap_sec, piece.pit_player_damage
			)
			var fall_res: Dictionary = grid.record_pit_fall(pid)
			if bool(fall_res.get("exhausted", false)):
				if pit_node != null:
					pit_node.set_pit_exhausted(true)
				nav_dirty = true

		# Si un mutado colmató el foso en este mismo tick, pasa a ser transitable sin dañar aliados
		if not grid.structures.has(pid) or grid.is_pit_exhausted(grid.structures[pid] as Dictionary):
			continue

		for an: Node3D in allies:
			if EntityTags.is_actor_invulnerable(an):
				continue
			var apos: Vector3 = an.global_position if an.is_inside_tree() else an.position
			if absf(apos.x - center.x) > half_xz or absf(apos.z - center.z) > half_xz or absf(apos.y - center.y) > 0.75:
				continue
			var aid: StringName = an.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if aid == &"":
				continue
			var ack: String = "%s|%s" % [String(pid), String(aid)]
			if _pit_cooldowns.has(ack):
				continue

			_pit_cooldowns[ack] = player_cooldown
			EventBus.damage_requested.emit(aid, piece.pit_player_damage, pid, center, true, &"")
			EventBus.entity_slow_requested.emit(aid, piece.trap_slow_factor, piece.trap_slow_duration_sec)

	return nav_dirty


static func _ensure_debris_resources() -> void:
	if _debris_mat == null:
		_debris_mat = StandardMaterial3D.new()
		_debris_mat.albedo_color = Color(0.28, 0.25, 0.22, 1.0)
		_debris_mat.roughness = 0.94
	if _debris_meshes.is_empty():
		for i: int in range(3):
			var bm := BoxMesh.new()
			bm.size = Vector3(0.42 - float(i) * 0.05, 0.14, 0.26)
			_debris_meshes.append(bm)


func spawn_debris_node(
	drec: Dictionary,
	debris_root: Node3D,
	debris_nodes: Dictionary,
	grid: BaseGridLogic
) -> void:
	if debris_root == null or drec.is_empty():
		return
	var did: StringName = drec.get("id", &"") as StringName
	if did == &"":
		return
	if debris_nodes.has(did):
		despawn_debris_node(did, debris_nodes)

	_ensure_debris_resources()

	var deb := Node3D.new()
	deb.name = String(did)
	deb.position = grid.get_structure_world_pos(drec)
	deb.rotation.y = BasePlacementRulesLogic.rot_steps_to_yaw(int(drec.get("rot_steps", 0)))
	deb.set_meta(EntityTags.META_ENTITY_ID, did)

	var is_edge: bool = int(drec.get("edge_axis", -1)) >= 0
	var count: int = _debris_meshes.size()
	for i: int in range(count):
		var chunk := MeshInstance3D.new()
		chunk.mesh = _debris_meshes[i]
		var ox: float = (-0.52 + float(i) * 0.52) if is_edge else (-0.35 + float(i) * 0.35)
		var oz: float = 0.08 * float((i % 2) * 2 - 1) if is_edge else (-0.28 + float(i) * 0.26)
		chunk.position = Vector3(ox, 0.07, oz)
		chunk.rotation_degrees = Vector3(0.0, 18.0 * float(i - 1), 6.0 * float((i % 2) * 2 - 1))
		chunk.material_override = _debris_mat
		deb.add_child(chunk)

	debris_root.add_child(deb)
	debris_nodes[did] = deb


func despawn_debris_node(debris_id: StringName, debris_nodes: Dictionary) -> void:
	var node: Node3D = debris_nodes.get(debris_id, null) as Node3D
	debris_nodes.erase(debris_id)
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()


func sync_debris_nodes(
	debris_root: Node3D,
	debris_nodes: Dictionary,
	grid: BaseGridLogic
) -> void:
	for did_var: Variant in debris_nodes.keys().duplicate():
		if not grid.debris.has(did_var):
			despawn_debris_node(did_var as StringName, debris_nodes)
	for did_var: Variant in grid.debris.keys():
		if not debris_nodes.has(did_var):
			spawn_debris_node(grid.debris[did_var] as Dictionary, debris_root, debris_nodes, grid)
