class_name MutantBarrierPressureLogic
extends RefCounted

## Coordina los cupos de ataque por celda de contacto (máx. 2 atacantes simultáneos), la cola de presión en la
## celda pegada al borde y la histéresis de apilamiento U(h) = U_reja * (h/2)^2. Con la pila activa, informa la cara
## y su cola a `MutantPileLogic`, que forma la pila física y decide quién trepa. Los ya apilados siguen sumando presión.

var faces: Dictionary = {} # face_key ("structure_id:side") -> Dictionary


static func compute_threshold(height_m: float, u_reja: float) -> float:
	var h: float = maxf(0.5, height_m)
	return maxf(0.5, u_reja) * pow(h / 2.0, 2.0)


func clear() -> void:
	faces.clear()


func get_face_state(structure_id: StringName, contact_side: int) -> Dictionary:
	var k: String = _face_key(structure_id, contact_side)
	return (faces.get(k, {}) as Dictionary).duplicate(true)


## Devuelve las caras con pila activa: `{face: MutantWallFace, contributors: Array[StringName]}` para `MutantPileLogic`.
func step_barriers(
	dt: float,
	records: Dictionary,
	nav_graph: BaseNavGraphLogic,
	archetypes: Dictionary,
	config: MutantHordeConfigData
) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []

	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null:
			continue
		rec.barrier_role = MutantRecord.BarrierRole.NONE
		rec.barrier_queue_structure_id = &""
		rec.barrier_queue_face_pos = Vector3.ZERO
		rec.barrier_queue_hold_pos = Vector3.ZERO

	if nav_graph == null or not nav_graph.has_edges():
		faces.clear()
		return reports

	var fallback_arch := MutantArchetypeData.new()
	if not archetypes.is_empty():
		fallback_arch = archetypes.values()[0] as MutantArchetypeData

	# 0. Presión de los ya apilados en cada cara (no hacen cola, pero su peso sigue empujando)
	var pile_pressure: Dictionary = {} # face_key -> float
	for rec_var: Variant in records.values():
		var prec := rec_var as MutantRecord
		if prec == null or prec.is_dead or prec.pile_key == "" or not MutantStateMachine.is_held(prec.ai_state):
			continue
		var parch: MutantArchetypeData = (archetypes[prec.archetype_id] as MutantArchetypeData) if archetypes.has(prec.archetype_id) else fallback_arch
		pile_pressure[prec.pile_key] = float(pile_pressure.get(prec.pile_key, 0.0)) + maxf(0.0, parch.pressure_weight)

	# 1. Agrupar mutados elegibles que están interactuando con cada cara de borde bloqueante
	var candidates_by_face: Dictionary = {} # face_key -> {"edge": Dictionary, "side": int, "items": Array[Dictionary]}

	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead:
			continue
		if rec.lod_tier == SimLod.Tier.FAR:
			continue
		if rec.ai_state != MutantStateMachine.AiState.CHASE and rec.ai_state != MutantStateMachine.AiState.ATTACK:
			continue
		if rec.target_id == &"":
			continue

		var match_info: Dictionary = _detect_mutant_barrier_face(rec, nav_graph)
		if match_info.is_empty():
			continue

		var edge: Dictionary = match_info["edge"] as Dictionary
		var side: int = int(match_info["side"])
		var sid: StringName = edge["structure_id"] as StringName
		var fk: String = _face_key(sid, side)
		if not candidates_by_face.has(fk):
			candidates_by_face[fk] = {
				"edge": edge,
				"side": side,
				"items": [],
			}
		var off: Vector2 = nav_graph.edge_local_offsets(rec.position, edge)
		(candidates_by_face[fk]["items"] as Array).append({
			"rec": rec,
			"perp_dist": off.x,
		})

	# 2. Limpiar caras obsoletas (destruidas, abiertas o vacías)
	for existing_k_var: Variant in faces.keys().duplicate():
		var existing_k := str(existing_k_var)
		if not candidates_by_face.has(existing_k):
			faces.erase(existing_k)

	var max_attackers: int = maxi(1, config.max_attackers_per_barrier_cell)
	var u_reja: float = maxf(0.5, config.pressure_threshold_fence_2m)
	var collapse_ratio: float = clampf(config.pressure_collapse_ratio, 0.1, 0.95)

	# 3. Asignar cupos (máx. 2 atacantes), calcular presión, histéresis e informe a la pila
	for fk_var: Variant in candidates_by_face.keys():
		var fk := str(fk_var)
		var group: Dictionary = candidates_by_face[fk] as Dictionary
		var edge: Dictionary = group["edge"] as Dictionary
		var side: int = int(group["side"])
		var sid: StringName = edge["structure_id"] as StringName
		var height_m: float = float(edge["height_m"])
		var allow_stacking: bool = bool(edge.get("allow_stacking", false))
		var items: Array = group["items"] as Array

		var face: Dictionary
		if faces.has(fk):
			face = faces[fk] as Dictionary
		else:
			face = {
				"structure_id": sid,
				"contact_side": side,
				"active_attackers": [],
				"queued_mutants": [],
				"pressure": 0.0,
				"threshold": compute_threshold(height_m, u_reja),
				"collapse_threshold": compute_threshold(height_m, u_reja) * collapse_ratio,
				"pile_active": false,
				"height_m": height_m,
				"allow_stacking": allow_stacking,
			}

		var threshold: float = compute_threshold(height_m, u_reja)
		var collapse_threshold: float = threshold * collapse_ratio
		face["height_m"] = height_m
		face["allow_stacking"] = allow_stacking
		face["threshold"] = threshold
		face["collapse_threshold"] = collapse_threshold

		var present_by_id: Dictionary = {}
		for item_var: Variant in items:
			var item := item_var as Dictionary
			var r := item["rec"] as MutantRecord
			present_by_id[r.mutant_id] = item

		# Mantener atacantes previos válidos hasta max_attackers
		var new_attackers: Array[StringName] = []
		var prev_attackers: Array = face.get("active_attackers", []) as Array
		for att_var: Variant in prev_attackers:
			var aid := att_var as StringName
			if present_by_id.has(aid) and new_attackers.size() < max_attackers:
				new_attackers.append(aid)

		# Ordenar restantes por cercanía al plano de la barrera
		var remaining: Array[Dictionary] = []
		for item_var: Variant in items:
			var item := item_var as Dictionary
			var r := item["rec"] as MutantRecord
			if not new_attackers.has(r.mutant_id):
				remaining.append(item)

		remaining.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["perp_dist"]) < float(b["perp_dist"])
		)

		var queued_ids: Array[StringName] = []
		for item: Dictionary in remaining:
			var r := item["rec"] as MutantRecord
			if new_attackers.size() < max_attackers:
				new_attackers.append(r.mutant_id)
			else:
				queued_ids.append(r.mutant_id)

		# Aplicar roles en los MutantRecord
		for aid: StringName in new_attackers:
			var arec := (present_by_id[aid] as Dictionary)["rec"] as MutantRecord
			arec.barrier_role = MutantRecord.BarrierRole.ATTACKER
			arec.barrier_queue_structure_id = sid
			arec.barrier_queue_face_pos = nav_graph.compute_attack_point(arec.position, edge)
			arec.barrier_queue_hold_pos = arec.barrier_queue_face_pos

		var pressure: float = float(pile_pressure.get(fk, 0.0))
		for qid: StringName in queued_ids:
			var qrec := (present_by_id[qid] as Dictionary)["rec"] as MutantRecord
			var qarch: MutantArchetypeData = (archetypes[qrec.archetype_id] as MutantArchetypeData) if archetypes.has(qrec.archetype_id) else fallback_arch
			pressure += maxf(0.0, qarch.pressure_weight)
			qrec.barrier_role = MutantRecord.BarrierRole.QUEUED
			qrec.barrier_queue_structure_id = sid
			qrec.barrier_queue_face_pos = nav_graph.compute_attack_point(qrec.position, edge)
			qrec.barrier_queue_hold_pos = nav_graph.compute_queue_hold_point(qrec.position, edge, side)
			# Si quedó desplazado del cupo de ataque, volver a CHASE en cola
			if qrec.ai_state == MutantStateMachine.AiState.ATTACK or qrec.barrier_target_id == sid:
				qrec.ai_state = MutantStateMachine.AiState.CHASE
				qrec.barrier_target_id = &""
				qrec.attack_pending = false

		face["active_attackers"] = new_attackers
		face["queued_mutants"] = queued_ids
		face["pressure"] = pressure

		var pile_active: bool = bool(face.get("pile_active", false))
		if not allow_stacking:
			pile_active = false
		elif not pile_active:
			if pressure >= threshold:
				pile_active = true
		else:
			if pressure < collapse_threshold:
				pile_active = false
		face["pile_active"] = pile_active

		if allow_stacking and pile_active:
			var contributors: Array[StringName] = []
			contributors.append_array(queued_ids)
			contributors.append_array(new_attackers)
			reports.append({
				"face": MutantWallFace.from_base_edge(nav_graph, edge, side, fk),
				"contributors": contributors,
			})

		faces[fk] = face

	return reports


static func _detect_mutant_barrier_face(rec: MutantRecord, nav_graph: BaseNavGraphLogic) -> Dictionary:
	var max_perp: float = nav_graph.cell_size_m + 0.15
	var max_tang: float = nav_graph.cell_size_m * 0.65

	# A. Ya fijado atacando una estructura bloqueante de la base
	if rec.barrier_target_id != &"":
		var b_edge: Dictionary = nav_graph.get_edge_by_id(rec.barrier_target_id)
		if not b_edge.is_empty() and bool(b_edge["blocks_mutants"]):
			var off: Vector2 = nav_graph.edge_local_offsets(rec.position, b_edge)
			if off.x <= max_perp + 0.25 and off.y <= max_tang + 0.25:
				return {
					"edge": b_edge,
					"side": nav_graph.get_contact_side(rec.position, b_edge),
				}

	# B. Consultar la ruta elegida por el grafo compartido
	var nav_res: Dictionary = nav_graph.query_navigation(rec.position, rec.target_id, rec.target_pos)
	var next_edge: Dictionary = nav_res.get("next_edge", {}) as Dictionary
	if not next_edge.is_empty() and bool(next_edge["blocks_mutants"]):
		var side: int = nav_graph.get_contact_side(rec.position, next_edge)
		var contact_cell: Vector2i = nav_graph.get_contact_cell(next_edge, side)
		var z_cell: Vector2i = nav_graph.world_to_cell(rec.position)
		var off: Vector2 = nav_graph.edge_local_offsets(rec.position, next_edge)
		if (z_cell == contact_cell or off.x <= max_perp) and off.x <= max_perp and off.y <= max_tang:
			return {
				"edge": next_edge,
				"side": side,
			}

	# C. Sonda física bloqueada directamente frente a una estructura bloqueante de la base
	var sensor: Dictionary = rec.last_sensor
	if not sensor.is_empty() and bool(sensor.get("is_base_structure", false)):
		var sid: StringName = sensor.get("structure_id", &"") as StringName
		var hit_dist: float = float(sensor.get("hit_distance", 99.0))
		if sid != &"" and hit_dist <= 2.10:
			var s_edge: Dictionary = nav_graph.get_edge_by_id(sid)
			if not s_edge.is_empty() and bool(s_edge["blocks_mutants"]):
				var both_blocked: bool = bool(sensor.get("left_blocked", false)) and bool(sensor.get("right_blocked", false))
				var stalled_front: bool = rec.stuck_timer >= 0.25 or rec.stuck_escape_timer > 0.0
				var route_matches: bool = (not next_edge.is_empty() and next_edge.get("structure_id", &"") == sid)
				if both_blocked or stalled_front or route_matches:
					return {
						"edge": s_edge,
						"side": nav_graph.get_contact_side(rec.position, s_edge),
					}

	return {}


static func _face_key(structure_id: StringName, contact_side: int) -> String:
	return "%s:%d" % [String(structure_id), contact_side]
