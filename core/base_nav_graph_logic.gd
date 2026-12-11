class_name BaseNavGraphLogic
extends RefCounted

## Grafo de navegación 2D compartido sobre la grilla de construcción de 2.0 m (sin dependencia de nodos ni física).
## Celdas = nodos; aristas entre celdas vecinas = bordes con costo estimado de superación (tiempo de romper o cruzar).
## Calcula campos de costo por Dijkstra inverso desde cada objetivo vivo para elegir el objetivo de menor costo
## de ruta y guiar el rodeo hacia puertas abiertas o puntos débiles.

const SQRT2: float = 1.41421356

var base_center: Vector3 = Vector3.ZERO
var cell_size_m: float = 2.0
var build_radius_m: float = 26.0
var half_extent_cells: int = 16
var grid_width: int = 33

var edges_by_key: Dictionary = {} # "cx,cz,axis" -> Dictionary
var edges_by_id: Dictionary = {} # StringName -> Dictionary
var pit_cells_by_key: Dictionary = {} # "cx,cz" -> Dictionary
var _dirty_edges: bool = true

## Campos precalculados por objetivo: target_id (StringName) -> {"target_pos": Vector3, "target_cell": Vector2i, "costs": PackedFloat32Array, "next_idx": PackedInt32Array}
var _target_fields: Dictionary = {}
## Campos de objetivos que no están en la lista viva (fuente de un ruido, aliado muerto, última posición vista):
## target_id -> campo, válido mientras el objetivo siga en la misma celda. Sin esto se recalcula el Dijkstra entero en
## cada consulta de cada mutado que los persigue.
var _extra_fields: Dictionary = {}
const EXTRA_FIELDS_MAX: int = 16
var _last_targets_sig: String = ""
var _last_ref_speed: float = 3.5
var _last_ref_dps: float = 18.0


static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


static func edge_key(canon_cell: Vector2i, edge_axis: int) -> String:
	return "%d,%d,%d" % [canon_cell.x, canon_cell.y, edge_axis]


func clear() -> void:
	edges_by_key.clear()
	edges_by_id.clear()
	pit_cells_by_key.clear()
	_target_fields.clear()
	_extra_fields.clear()
	_last_targets_sig = ""
	_dirty_edges = true


func has_edges() -> bool:
	return not edges_by_key.is_empty()


func has_data() -> bool:
	return not edges_by_key.is_empty() or not pit_cells_by_key.is_empty()


func set_edges(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	edges: Array
) -> void:
	base_center = p_base_center
	cell_size_m = maxf(0.5, p_cell_size_m)
	build_radius_m = maxf(2.0, p_build_radius_m)
	half_extent_cells = clampi(int(ceilf(build_radius_m / cell_size_m)) + 3, 6, 22)
	grid_width = half_extent_cells * 2 + 1

	edges_by_key.clear()
	edges_by_id.clear()
	for raw_var: Variant in edges:
		if not (raw_var is Dictionary):
			continue
		var raw := raw_var as Dictionary
		var sid := StringName(str(raw.get("structure_id", "")))
		var axis: int = int(raw.get("edge_axis", -1))
		if sid == &"" or (axis != 0 and axis != 1):
			continue
		var c_raw: Variant = raw.get("canon_cell", Vector2i.ZERO)
		var canon_cell: Vector2i = c_raw as Vector2i if c_raw is Vector2i else Vector2i.ZERO
		var entry: Dictionary = {
			"structure_id": sid,
			"piece_id": StringName(str(raw.get("piece_id", ""))),
			"canon_cell": canon_cell,
			"edge_axis": axis,
			"level": int(raw.get("level", 0)),
			"height_m": float(raw.get("height_m", 2.0)),
			"hp": maxf(0.0, float(raw.get("hp", 100.0))),
			"max_hp": maxf(1.0, float(raw.get("max_hp", 100.0))),
			"allows_vision_and_shot": bool(raw.get("allows_vision_and_shot", false)),
			"is_door": bool(raw.get("is_door", false)),
			"is_open": bool(raw.get("is_open", false)),
			"is_half_wall": bool(raw.get("is_half_wall", false)),
			"blocks_mutants": bool(raw.get("blocks_mutants", true)) and not bool(raw.get("is_open", false)),
			"allow_stacking": bool(raw.get("allow_stacking", false)),
			"climb_wear_per_cross": float(raw.get("climb_wear_per_cross", 0.0)),
		}
		edges_by_key[edge_key(canon_cell, axis)] = entry
		edges_by_id[sid] = entry

	_dirty_edges = true
	_target_fields.clear()
	_extra_fields.clear()


func set_pit_cells(
	p_base_center: Vector3,
	p_cell_size_m: float,
	p_build_radius_m: float,
	cells: Array
) -> void:
	base_center = p_base_center
	cell_size_m = maxf(0.5, p_cell_size_m)
	build_radius_m = maxf(2.0, p_build_radius_m)
	half_extent_cells = clampi(int(ceilf(build_radius_m / cell_size_m)) + 3, 6, 22)
	grid_width = half_extent_cells * 2 + 1

	pit_cells_by_key.clear()
	for raw_var: Variant in cells:
		if not (raw_var is Dictionary):
			continue
		var raw := raw_var as Dictionary
		if bool(raw.get("exhausted", false)):
			continue
		var c_raw: Variant = raw.get("cell", Vector2i.ZERO)
		if not (c_raw is Vector2i):
			continue
		var c: Vector2i = c_raw as Vector2i
		pit_cells_by_key[cell_key(c)] = {
			"structure_id": StringName(str(raw.get("structure_id", ""))),
			"cell": c,
			"extra_cost": maxf(0.0, float(raw.get("extra_cost", 2.0))),
		}
	_dirty_edges = true
	_target_fields.clear()
	_extra_fields.clear()


func is_pit_cell(cell: Vector2i) -> bool:
	return pit_cells_by_key.has(cell_key(cell))


func find_best_pit_exit_pos(pit_center: Vector3, target_pos: Vector3) -> Vector3:
	var pit_cell: Vector2i = world_to_cell(pit_center)
	var best_cell: Vector2i = pit_cell
	var best_dist_sq: float = INF
	var found: bool = false

	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = pit_cell + dir
		var edge: Dictionary = get_edge_between(pit_cell, nb)
		if not edge.is_empty() and bool(edge.get("blocks_mutants", true)) and not bool(edge.get("is_open", false)):
			continue
		if is_pit_cell(nb):
			continue
		var nb_pos: Vector3 = cell_to_world(nb, pit_center.y)
		var d_sq: float = SimLod.flat_distance_sq(nb_pos, target_pos)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_cell = nb
			found = true

	if not found:
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = pit_cell + dir
			var nb_pos: Vector3 = cell_to_world(nb, pit_center.y)
			var d_sq: float = SimLod.flat_distance_sq(nb_pos, target_pos)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_cell = nb
				found = true

	if not found:
		return pit_center
	return cell_to_world(best_cell, pit_center.y)


func get_edge_by_id(structure_id: StringName) -> Dictionary:
	return edges_by_id.get(structure_id, {}) as Dictionary


func get_edge_between(cell_a: Vector2i, cell_b: Vector2i) -> Dictionary:
	var dx: int = cell_b.x - cell_a.x
	var dz: int = cell_b.y - cell_a.y
	if abs(dx) + abs(dz) != 1:
		return {}
	if dx == 1:
		return edges_by_key.get(edge_key(cell_b, 1), {}) as Dictionary
	if dx == -1:
		return edges_by_key.get(edge_key(cell_a, 1), {}) as Dictionary
	if dz == 1:
		return edges_by_key.get(edge_key(cell_b, 0), {}) as Dictionary
	return edges_by_key.get(edge_key(cell_a, 0), {}) as Dictionary


func world_to_cell(world_pos: Vector3) -> Vector2i:
	return Vector2i(
		int(roundf((world_pos.x - base_center.x) / cell_size_m)),
		int(roundf((world_pos.z - base_center.z) / cell_size_m))
	)


func cell_to_world(cell: Vector2i, y_val: float = 0.0) -> Vector3:
	return Vector3(
		base_center.x + float(cell.x) * cell_size_m,
		y_val,
		base_center.z + float(cell.y) * cell_size_m
	)


func edge_to_world(edge: Dictionary, y_val: float = 0.0) -> Vector3:
	var cc: Vector2i = edge["canon_cell"] as Vector2i
	var axis: int = int(edge["edge_axis"])
	var c := cell_to_world(cc, y_val)
	if axis == 0:
		return c + Vector3(0.0, 0.0, -cell_size_m * 0.5)
	return c + Vector3(-cell_size_m * 0.5, 0.0, 0.0)


## Lado de contacto (-1 o +1 sobre el eje normal de la arista) desde `world_pos`.
func get_contact_side(world_pos: Vector3, edge: Dictionary) -> int:
	var edge_pos: Vector3 = edge_to_world(edge, world_pos.y)
	if int(edge["edge_axis"]) == 0:
		return -1 if world_pos.z < edge_pos.z else 1
	return -1 if world_pos.x < edge_pos.x else 1


func get_contact_cell(edge: Dictionary, contact_side: int) -> Vector2i:
	var cc: Vector2i = edge["canon_cell"] as Vector2i
	if int(edge["edge_axis"]) == 0:
		return cc + Vector2i(0, -1) if contact_side < 0 else cc
	return cc + Vector2i(-1, 0) if contact_side < 0 else cc


## Distancia perpendicular y tangencial (metros) de `world_pos` respecto al centro de `edge`.
func edge_local_offsets(world_pos: Vector3, edge: Dictionary) -> Vector2:
	var ep: Vector3 = edge_to_world(edge, world_pos.y)
	if int(edge["edge_axis"]) == 0:
		# Normal en Z, tangente en X
		return Vector2(absf(world_pos.z - ep.z), absf(world_pos.x - ep.x))
	# Normal en X, tangente en Z
	return Vector2(absf(world_pos.x - ep.x), absf(world_pos.z - ep.z))


func compute_crossing_landing(from_pos: Vector3, edge: Dictionary, side_override: int = 0) -> Vector3:
	var side: int = side_override if side_override != 0 else get_contact_side(from_pos, edge)
	var ep: Vector3 = edge_to_world(edge, base_center.y + 0.05)
	var cross_offset: float = maxf(0.95, cell_size_m * 0.48)
	var half_span: float = maxf(0.25, cell_size_m * 0.36)
	if int(edge["edge_axis"]) == 0:
		var z_dir: float = 1.0 if side < 0 else -1.0
		var clamped_x: float = clampf(from_pos.x, ep.x - half_span, ep.x + half_span)
		return Vector3(clamped_x, base_center.y + 0.05, ep.z + z_dir * cross_offset)
	var x_dir: float = 1.0 if side < 0 else -1.0
	var clamped_z: float = clampf(from_pos.z, ep.z - half_span, ep.z + half_span)
	return Vector3(ep.x + x_dir * cross_offset, base_center.y + 0.05, clamped_z)


func compute_attack_point(from_pos: Vector3, edge: Dictionary) -> Vector3:
	var ep: Vector3 = edge_to_world(edge, base_center.y + 0.5)
	var half_span: float = maxf(0.25, cell_size_m * 0.36)
	if int(edge["edge_axis"]) == 0:
		return Vector3(clampf(from_pos.x, ep.x - half_span, ep.x + half_span), ep.y, ep.z)
	return Vector3(ep.x, ep.y, clampf(from_pos.z, ep.z - half_span, ep.z + half_span))


func compute_queue_hold_point(from_pos: Vector3, edge: Dictionary, contact_side: int) -> Vector3:
	var ep: Vector3 = edge_to_world(edge, base_center.y)
	var back_dist: float = cell_size_m * 0.58
	var half_span: float = maxf(0.25, cell_size_m * 0.38)
	if int(edge["edge_axis"]) == 0:
		var z_sign: float = -1.0 if contact_side < 0 else 1.0
		return Vector3(clampf(from_pos.x, ep.x - half_span, ep.x + half_span), from_pos.y, ep.z + z_sign * back_dist)
	var x_sign: float = -1.0 if contact_side < 0 else 1.0
	return Vector3(ep.x + x_sign * back_dist, from_pos.y, clampf(from_pos.z, ep.z - half_span, ep.z + half_span))


## Busca un medio muro de la base justo en la celda/dirección de avance (útil para NEAR y MID).
func find_half_wall_ahead(from_pos: Vector3, move_dir: Vector3, max_dist: float = 1.25) -> Dictionary:
	if edges_by_key.is_empty():
		return {}
	var flat_dir: Vector3 = Vector3(move_dir.x, 0.0, move_dir.z)
	if flat_dir.length_squared() < 0.001:
		return {}
	flat_dir = flat_dir.normalized()

	var c0: Vector2i = world_to_cell(from_pos)
	var best_edge: Dictionary = {}
	var best_dist: float = max_dist
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c: Vector2i = c0 + Vector2i(dx, dz)
			for axis: int in [0, 1]:
				var k: String = edge_key(c, axis)
				if not edges_by_key.has(k):
					continue
				var e: Dictionary = edges_by_key[k] as Dictionary
				if not bool(e["is_half_wall"]):
					continue
				var off: Vector2 = edge_local_offsets(from_pos, e)
				if off.x > best_dist or off.y > cell_size_m * 0.56:
					continue
				var ep: Vector3 = edge_to_world(e, from_pos.y)
				var to_edge := Vector3(ep.x - from_pos.x, 0.0, ep.z - from_pos.z)
				if to_edge.length_squared() > 0.01 and to_edge.normalized().dot(flat_dir) <= 0.20:
					continue
				best_dist = off.x
				best_edge = e
	return best_edge


func update_target_fields(
	targets: Array[Dictionary],
	ref_speed: float = 3.5,
	ref_break_dps: float = 18.0
) -> void:
	if not has_data() or targets.is_empty():
		if not _target_fields.is_empty():
			_target_fields.clear()
			_extra_fields.clear()
		_last_targets_sig = ""
		_dirty_edges = false
		return

	var eff_speed: float = maxf(0.5, ref_speed)
	var eff_dps: float = maxf(1.0, ref_break_dps)
	var sig_parts: PackedStringArray = PackedStringArray()
	for t: Dictionary in targets:
		var tid := String(t.get("id", &""))
		var tpos: Vector3 = t.get("pos", Vector3.ZERO) as Vector3
		var tc: Vector2i = world_to_cell(tpos)
		sig_parts.append("%s:%d,%d" % [tid, tc.x, tc.y])
	var new_sig: String = "|".join(sig_parts)

	if (
		not _dirty_edges
		and new_sig == _last_targets_sig
		and absf(eff_speed - _last_ref_speed) < 0.05
		and absf(eff_dps - _last_ref_dps) < 0.5
	):
		return

	_last_targets_sig = new_sig
	_last_ref_speed = eff_speed
	_last_ref_dps = eff_dps
	_dirty_edges = false
	_target_fields.clear()
	_extra_fields.clear()

	for t: Dictionary in targets:
		var tid: StringName = t.get("id", &"") as StringName
		if tid == &"":
			continue
		var tpos: Vector3 = t.get("pos", Vector3.ZERO) as Vector3
		_target_fields[tid] = _build_field_for_point(tpos, eff_speed, eff_dps)


func get_target_route_cost(from_pos: Vector3, target_id: StringName, target_pos: Vector3) -> float:
	if not has_data() or not _target_fields.has(target_id):
		return SimLod.flat_distance(from_pos, target_pos) / maxf(0.5, _last_ref_speed)

	var field: Dictionary = _target_fields[target_id] as Dictionary
	var costs: PackedFloat32Array = field["costs"] as PackedFloat32Array
	var raw_cell: Vector2i = world_to_cell(from_pos)
	var clamped: Vector2i = _clamp_cell(raw_cell)
	var idx: int = _cell_to_idx(clamped)
	var field_cost: float = costs[idx]

	var entry_extra: float = 0.0
	if raw_cell != clamped:
		var clamped_world: Vector3 = cell_to_world(clamped, from_pos.y)
		entry_extra = SimLod.flat_distance(from_pos, clamped_world) / maxf(0.5, _last_ref_speed)
	return field_cost + entry_extra


func query_navigation(
	from_pos: Vector3,
	target_id: StringName,
	target_pos: Vector3
) -> Dictionary:
	if not has_data():
		return {
			"has_path": false,
			"waypoint": target_pos,
			"direct_to_target": true,
			"route_cost": SimLod.flat_distance(from_pos, target_pos) / maxf(0.5, _last_ref_speed),
			"next_edge": {},
		}

	var field: Dictionary
	if _target_fields.has(target_id):
		field = _target_fields[target_id] as Dictionary
	else:
		field = _extra_field_for(target_id, target_pos)

	var raw_from: Vector2i = world_to_cell(from_pos)
	var clamped_from: Vector2i = _clamp_cell(raw_from)
	var from_idx: int = _cell_to_idx(clamped_from)

	var costs: PackedFloat32Array = field["costs"] as PackedFloat32Array
	var next_idx_arr: PackedInt32Array = field["next_idx"] as PackedInt32Array
	var target_cell: Vector2i = field["target_cell"] as Vector2i

	var route_cost: float = costs[from_idx]
	if raw_from != clamped_from:
		route_cost += SimLod.flat_distance(from_pos, cell_to_world(clamped_from, from_pos.y)) / maxf(0.5, _last_ref_speed)

	# Si está fuera de la grilla de Dijkstra, entra por la celda perimetral correspondiente
	if raw_from != clamped_from:
		return {
			"has_path": true,
			"waypoint": cell_to_world(clamped_from, target_pos.y),
			"direct_to_target": false,
			"route_cost": route_cost,
			"next_edge": {},
		}

	if clamped_from == target_cell:
		return {
			"has_path": true,
			"waypoint": target_pos,
			"direct_to_target": true,
			"route_cost": route_cost,
			"next_edge": {},
		}

	var nxt_idx: int = next_idx_arr[from_idx]
	if nxt_idx < 0:
		return {
			"has_path": false,
			"waypoint": target_pos,
			"direct_to_target": true,
			"route_cost": route_cost,
			"next_edge": {},
		}

	var nxt_cell: Vector2i = _idx_to_cell(nxt_idx)
	var nxt_edge: Dictionary = get_edge_between(clamped_from, nxt_cell)

	# Si la siguiente celda es exactamente la del objetivo y no hay barrera entre medio, ir directo al objetivo
	if nxt_cell == target_cell and nxt_edge.is_empty():
		return {
			"has_path": true,
			"waypoint": target_pos,
			"direct_to_target": true,
			"route_cost": route_cost,
			"next_edge": {},
		}

	# Lookahead de un paso libre en línea recta/diagonal para suavizar esquinas sin cortar muros
	var steer_cell: Vector2i = nxt_cell
	if nxt_edge.is_empty():
		var nxt2_idx: int = next_idx_arr[nxt_idx]
		if nxt2_idx >= 0:
			var nxt2_cell: Vector2i = _idx_to_cell(nxt2_idx)
			var nxt2_edge: Dictionary = get_edge_between(nxt_cell, nxt2_cell)
			if nxt2_edge.is_empty():
				steer_cell = nxt2_cell

	var wp: Vector3 = cell_to_world(steer_cell, target_pos.y)
	if steer_cell == target_cell and get_edge_between(nxt_cell, target_cell).is_empty():
		wp = target_pos

	return {
		"has_path": true,
		"waypoint": wp,
		"direct_to_target": false,
		"route_cost": route_cost,
		"next_edge": nxt_edge,
	}


func _extra_field_for(target_id: StringName, target_pos: Vector3) -> Dictionary:
	var goal_cell: Vector2i = _clamp_cell(world_to_cell(target_pos))
	var key: String = String(target_id) if target_id != &"" else "@" + cell_key(goal_cell)
	var cached: Dictionary = _extra_fields.get(key, {}) as Dictionary
	if not cached.is_empty() and (cached["target_cell"] as Vector2i) == goal_cell:
		return cached
	if _extra_fields.size() >= EXTRA_FIELDS_MAX:
		_extra_fields.clear()
	var field: Dictionary = _build_field_for_point(target_pos, maxf(0.5, _last_ref_speed), maxf(1.0, _last_ref_dps))
	_extra_fields[key] = field
	return field


func _build_field_for_point(goal_pos: Vector3, ref_speed: float, ref_break_dps: float) -> Dictionary:
	var n: int = grid_width * grid_width
	var costs := PackedFloat32Array()
	costs.resize(n)
	costs.fill(INF)
	var next_idx := PackedInt32Array()
	next_idx.resize(n)
	next_idx.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)
	closed.fill(0)

	var raw_goal: Vector2i = world_to_cell(goal_pos)
	var clamped_goal: Vector2i = _clamp_cell(raw_goal)
	var goal_idx: int = _cell_to_idx(clamped_goal)
	var start_cost: float = 0.0
	if raw_goal != clamped_goal:
		start_cost = SimLod.flat_distance(goal_pos, cell_to_world(clamped_goal, goal_pos.y)) / ref_speed
	costs[goal_idx] = start_cost

	var step_cost: float = cell_size_m / ref_speed
	var half_wall_extra: float = 1.35

	var heap_idx: Array[int] = [goal_idx]
	var heap_cost: Array[float] = [start_cost]

	while not heap_idx.is_empty():
		var u_cost: float = heap_cost[0]
		var u_idx: int = heap_idx[0]
		var last_idx: int = heap_idx.pop_back() as int
		var last_cost: float = heap_cost.pop_back() as float
		if not heap_idx.is_empty():
			heap_idx[0] = last_idx
			heap_cost[0] = last_cost
			_sift_down(heap_idx, heap_cost, 0)

		if closed[u_idx] != 0:
			continue
		closed[u_idx] = 1

		var ux: int = (u_idx % grid_width) - half_extent_cells
		var uz: int = (u_idx / grid_width) - half_extent_cells
		var u_cell := Vector2i(ux, uz)

		# 4 vecinos cardinales (pueden cruzar aristas con costo de rotura/cruce)
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var vx: int = ux + dir.x
			var vz: int = uz + dir.y
			if vx < -half_extent_cells or vx > half_extent_cells or vz < -half_extent_cells or vz > half_extent_cells:
				continue
			var v_idx: int = (vz + half_extent_cells) * grid_width + (vx + half_extent_cells)
			if closed[v_idx] != 0:
				continue
			var v_cell := Vector2i(vx, vz)
			var t_cost: float = _edge_traversal_cost(v_cell, u_cell, step_cost, half_wall_extra, ref_break_dps)
			var cand: float = u_cost + t_cost
			if cand < costs[v_idx]:
				costs[v_idx] = cand
				next_idx[v_idx] = u_idx
				_heap_push(heap_idx, heap_cost, v_idx, cand)

		# 4 vecinos diagonales SOLO si todas las aristas alrededor de la esquina están libres
		for diag: Vector2i in [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var vx: int = ux + diag.x
			var vz: int = uz + diag.y
			if vx < -half_extent_cells or vx > half_extent_cells or vz < -half_extent_cells or vz > half_extent_cells:
				continue
			var v_idx: int = (vz + half_extent_cells) * grid_width + (vx + half_extent_cells)
			if closed[v_idx] != 0:
				continue
			var c_hx := Vector2i(ux + diag.x, uz)
			var c_vz := Vector2i(ux, uz + diag.y)
			var v_cell := Vector2i(vx, vz)
			if not _is_edge_free(u_cell, c_hx) or not _is_edge_free(u_cell, c_vz):
				continue
			if not _is_edge_free(c_hx, v_cell) or not _is_edge_free(c_vz, v_cell):
				continue
			if is_pit_cell(u_cell) or is_pit_cell(c_hx) or is_pit_cell(c_vz) or is_pit_cell(v_cell):
				continue
			var diag_cand: float = u_cost + step_cost * SQRT2
			if diag_cand < costs[v_idx]:
				costs[v_idx] = diag_cand
				next_idx[v_idx] = u_idx
				_heap_push(heap_idx, heap_cost, v_idx, diag_cand)

	return {
		"target_pos": goal_pos,
		"target_cell": clamped_goal,
		"costs": costs,
		"next_idx": next_idx,
	}


func _is_edge_free(a: Vector2i, b: Vector2i) -> bool:
	var e: Dictionary = get_edge_between(a, b)
	if e.is_empty():
		return true
	return not bool(e["blocks_mutants"]) and not bool(e["is_half_wall"])


func _edge_traversal_cost(
	from_cell: Vector2i,
	to_cell: Vector2i,
	step_cost: float,
	half_wall_extra: float,
	ref_break_dps: float
) -> float:
	var pit_extra: float = 0.0
	var to_pk: String = cell_key(to_cell)
	if pit_cells_by_key.has(to_pk):
		pit_extra = float((pit_cells_by_key[to_pk] as Dictionary).get("extra_cost", 2.0))
	var e: Dictionary = get_edge_between(from_cell, to_cell)
	if e.is_empty():
		return step_cost + pit_extra
	if bool(e["is_open"]):
		return step_cost + pit_extra
	if bool(e["is_half_wall"]):
		return step_cost + half_wall_extra + pit_extra
	if bool(e["blocks_mutants"]):
		return step_cost + maxf(0.4, float(e["hp"]) / ref_break_dps) + pit_extra
	return step_cost + pit_extra


func _clamp_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(
		clampi(cell.x, -half_extent_cells, half_extent_cells),
		clampi(cell.y, -half_extent_cells, half_extent_cells)
	)


func _cell_to_idx(cell: Vector2i) -> int:
	return (cell.y + half_extent_cells) * grid_width + (cell.x + half_extent_cells)


func _idx_to_cell(idx: int) -> Vector2i:
	return Vector2i((idx % grid_width) - half_extent_cells, (idx / grid_width) - half_extent_cells)


static func _heap_push(heap_idx: Array[int], heap_cost: Array[float], idx: int, cost: float) -> void:
	heap_idx.append(idx)
	heap_cost.append(cost)
	var i: int = heap_idx.size() - 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if heap_cost[p] <= heap_cost[i]:
			break
		var ti: int = heap_idx[p]
		var tc: float = heap_cost[p]
		heap_idx[p] = heap_idx[i]
		heap_cost[p] = heap_cost[i]
		heap_idx[i] = ti
		heap_cost[i] = tc
		i = p


static func _sift_down(heap_idx: Array[int], heap_cost: Array[float], start: int) -> void:
	var n: int = heap_idx.size()
	var i: int = start
	while true:
		var left: int = (i << 1) + 1
		var right: int = left + 1
		var smallest: int = i
		if left < n and heap_cost[left] < heap_cost[smallest]:
			smallest = left
		if right < n and heap_cost[right] < heap_cost[smallest]:
			smallest = right
		if smallest == i:
			break
		var ti: int = heap_idx[i]
		var tc: float = heap_cost[i]
		heap_idx[i] = heap_idx[smallest]
		heap_cost[i] = heap_cost[smallest]
		heap_idx[smallest] = ti
		heap_cost[smallest] = tc
		i = smallest
