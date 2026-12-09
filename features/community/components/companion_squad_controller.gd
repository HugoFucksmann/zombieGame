class_name CompanionSquadController
extends Node3D

## Controlador en escena del escuadrón de acompañantes (CompanionFollower3D):
## administra su ciclo de vida, órdenes (seguir, mantener, sigilo), validación
## espacial de relevo y serialización de posiciones/órdenes.

var nodes: Dictionary = {} # char_id -> CompanionFollower3D
var orders: Dictionary = {} # char_id -> StringName


func clear() -> void:
	for existing_id: StringName in nodes.keys():
		var node: Node = nodes[existing_id] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	nodes.clear()
	orders.clear()


func erase_member(char_id: StringName) -> void:
	orders.erase(char_id)


func has_companion_node(char_id: StringName) -> bool:
	return nodes.has(char_id)


func get_node_position(char_id: StringName, fallback: Vector3) -> Vector3:
	if nodes.has(char_id):
		var node := nodes[char_id] as Node3D
		if node != null and is_instance_valid(node):
			return node.global_position
	return fallback


func get_live_mag_ammo(char_id: StringName) -> int:
	if not nodes.has(char_id):
		return -1
	var comp := nodes[char_id] as CompanionFollower3D
	if comp == null or not is_instance_valid(comp):
		return -1
	return comp.get_live_mag_ammo()


func can_switch_to(
	roster: CommunityRosterLogic,
	target_char_id: StringName,
	player_node: Node3D,
	is_in_base: bool,
	max_switch_distance: float
) -> Dictionary:
	## Solo permite cambiar a un personaje que esté cerca del jugador activo o ambos en la base.
	if target_char_id == roster.active_char_id or not roster.is_alive(target_char_id):
		return {"allowed": false, "reason": "No disponible"}
	if player_node == null:
		return {"allowed": true, "reason": ""}

	if nodes.has(target_char_id):
		var comp: Node3D = nodes[target_char_id] as Node3D
		var dist: float = player_node.global_position.distance_to(comp.global_position)
		if dist <= max_switch_distance:
			return {"allowed": true, "reason": ""}
		return {"allowed": false, "reason": "Demasiado lejos (%.0fm)" % dist}

	if is_in_base:
		return {"allowed": true, "reason": ""}
	return {"allowed": false, "reason": "Volvé a la base para cambiar"}


func pick_quick_switch_target(
	roster: CommunityRosterLogic,
	player_node: Node3D,
	max_switch_distance: float
) -> StringName:
	var best_id: StringName = &""
	var best_dist: float = INF
	for cid: StringName in roster.companion_ids:
		if nodes.has(cid) and player_node != null:
			var d: float = player_node.global_position.distance_to((nodes[cid] as Node3D).global_position)
			if d <= max_switch_distance and d < best_dist:
				best_dist = d
				best_id = cid
		elif player_node == null:
			best_id = cid
			break
	return best_id


func get_order(char_id: StringName) -> StringName:
	return StringName(orders.get(char_id, EntityTags.ORDER_FOLLOW))


func on_order_changed(roster: CommunityRosterLogic, char_id: StringName, order_id: StringName) -> void:
	if roster.companion_ids.has(char_id) and EntityTags.is_valid_companion_order(order_id):
		orders[char_id] = order_id


func set_order(
	roster: CommunityRosterLogic,
	char_id: StringName,
	order_id: StringName,
	player_node: Node3D,
	notify: bool = true
) -> bool:
	if not EntityTags.is_valid_companion_order(order_id):
		return false
	var targets: Array[StringName] = []
	if char_id == &"":
		targets = roster.companion_ids.duplicate()
	elif roster.companion_ids.has(char_id):
		targets.append(char_id)
	else:
		return false
	if targets.is_empty():
		return false

	for cid: StringName in targets:
		var hold_pos: Vector3 = Vector3.ZERO
		if order_id == EntityTags.ORDER_HOLD:
			if nodes.has(cid):
				hold_pos = (nodes[cid] as Node3D).global_position
			elif player_node != null:
				hold_pos = player_node.global_position
		orders[cid] = order_id
		if nodes.has(cid):
			var comp_target := nodes[cid] as CompanionFollower3D
			if comp_target != null and is_instance_valid(comp_target):
				comp_target.apply_order(order_id, hold_pos)

	if notify:
		var label: String = order_display_name(order_id)
		if char_id == &"":
			EventBus.system_notification.emit("Escuadrón: %s" % label)
		else:
			var cname: String = str(roster.members.get(targets[0], {}).get("name", String(targets[0])))
			EventBus.system_notification.emit("%s: %s" % [cname, label])
	return true


func cycle_order(roster: CommunityRosterLogic, player_node: Node3D) -> StringName:
	if roster.companion_ids.is_empty():
		EventBus.system_notification.emit("No tenés acompañantes en expedición")
		return &""
	var cur_order: StringName = get_order(roster.companion_ids[0])
	var idx: int = EntityTags.ORDER_CYCLE.find(cur_order)
	var next_order: StringName = EntityTags.ORDER_CYCLE[(idx + 1) % EntityTags.ORDER_CYCLE.size()]
	set_order(roster, &"", next_order, player_node, false)
	EventBus.system_notification.emit("Escuadrón: %s" % order_display_name(next_order))
	return next_order


static func order_display_name(order_id: StringName) -> String:
	match order_id:
		EntityTags.ORDER_HOLD:
			return "MANTENER POSICIÓN"
		EntityTags.ORDER_STEALTH:
			return "MODO SIGILO"
		_:
			return "SEGUIR AL LÍDER"


func sync_nodes(
	roster: CommunityRosterLogic,
	inventories: Dictionary,
	stats_cache: Dictionary,
	ranged_catalog: Dictionary,
	melee_catalog: Dictionary,
	ai_config: CompanionAiConfigData,
	player_node: Node3D,
	swapped_prev_id: StringName = &"",
	swapped_prev_pos: Vector3 = Vector3.ZERO
) -> void:
	for existing_id: StringName in nodes.keys():
		if not roster.companion_ids.has(existing_id):
			var node: Node = nodes[existing_id] as Node
			nodes.erase(existing_id)
			orders.erase(existing_id)
			node.queue_free()

	for i: int in roster.companion_ids.size():
		var cid: StringName = roster.companion_ids[i]
		var rec: Dictionary = roster.members[cid]
		var inv: CharacterInventoryLogic = inventories.get(cid, null) as CharacterInventoryLogic
		var loadout: Dictionary = CommunitySupplyLogic.build_loadout_snapshot(inv, rec) if inv != null else {}
		var r_id: StringName = inv.get_equipped_ranged_id() if inv != null else &""
		var m_id: StringName = inv.get_equipped_melee_id() if inv != null else &"combat_knife"
		var r_data: RangedWeaponData = ranged_catalog.get(r_id, null) as RangedWeaponData
		var m_data: MeleeWeaponData = melee_catalog.get(m_id, null) as MeleeWeaponData

		var comp_node: CompanionFollower3D
		if nodes.has(cid):
			comp_node = nodes[cid] as CompanionFollower3D
		else:
			comp_node = CompanionFollower3D.new()
			comp_node.name = "Companion_%s" % String(cid)
			add_child(comp_node)
			nodes[cid] = comp_node
			if cid == swapped_prev_id and swapped_prev_pos != Vector3.ZERO:
				comp_node.global_position = swapped_prev_pos
			elif player_node != null:
				comp_node.global_position = player_node.global_position + Vector3(-2.1 + float(i) * 4.2, 0.0, 2.2)

		if orders.has(cid):
			comp_node.current_order = get_order(cid)
		comp_node.set_ai_config(ai_config)
		comp_node.configure(
			cid,
			str(rec["name"]),
			rec["tint_color"],
			i,
			float(rec["hp"]),
			float(rec["max_hp"]),
			stats_cache.get(cid, {}),
			loadout,
			r_data,
			m_data
		)
		comp_node.set_leader(player_node)


func export_states() -> Dictionary:
	var comp_positions: Dictionary = {}
	var comp_orders: Dictionary = {}
	for cid: StringName in nodes.keys():
		var comp_node := nodes[cid] as CompanionFollower3D
		if comp_node != null and is_instance_valid(comp_node):
			comp_positions[String(cid)] = MathUtils.vec3_to_array(comp_node.global_position)
			comp_orders[String(cid)] = comp_node.export_order_state()
	return {
		"companion_positions": comp_positions,
		"companion_orders": comp_orders,
	}


func import_states(data: Dictionary) -> void:
	var comp_pos_raw: Variant = data.get("companion_positions", {})
	var comp_ord_raw: Variant = data.get("companion_orders", {})
	var comp_pos_dict: Dictionary = comp_pos_raw as Dictionary if comp_pos_raw is Dictionary else {}
	var comp_ord_dict: Dictionary = comp_ord_raw as Dictionary if comp_ord_raw is Dictionary else {}
	for cid: StringName in nodes.keys():
		var raw_node: Variant = nodes[cid]
		if not is_instance_valid(raw_node):
			continue
		var comp_n := raw_node as CompanionFollower3D
		if comp_n == null:
			continue
		if comp_pos_dict.has(String(cid)):
			comp_n.global_position = MathUtils.array_to_vec3(comp_pos_dict[String(cid)], comp_n.global_position)
		var ord_var: Variant = comp_ord_dict.get(String(cid), null)
		if ord_var is Dictionary:
			comp_n.import_order_state(ord_var as Dictionary)
		else:
			EventBus.companion_order_changed.emit(cid, comp_n.current_order)
		orders[cid] = comp_n.current_order
		comp_n.reset_after_load()
