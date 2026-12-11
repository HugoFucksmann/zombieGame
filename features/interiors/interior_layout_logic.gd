class_name InteriorLayoutLogic
extends RefCounted

## Generador PURO de la distribución de un interior (sin nodos, sin assets). Determinista por `spec.interior_seed`.
## Pasos: plantas/sótano -> escaleras (alternadas A/B, reservadas) -> por planta: BSP de cuartos, puertas
## (árbol de expansión + algunos bucles), paredes, pisos con hueco de escalera, muebles, botín y mutados.

const KIND_HOUSE: StringName = &"house"
const KIND_BUILDING: StringName = &"building"
const KIND_SHOP: StringName = &"shop"
const KIND_INDUSTRIAL: StringName = &"industrial"
const KIND_FARM: StringName = &"farm"

## floors_min/max: plantas sobre el suelo. entry: tipo del cuarto de la puerta. Editá a gusto.
const KIND_RULES: Dictionary = {
	&"house": {"floors_min": 1, "floors_max": 2, "basement_chance": 0.30, "entry": &"living"},
	&"building": {"floors_min": 2, "floors_max": 5, "basement_chance": 0.50, "entry": &"lobby"},
	&"shop": {"floors_min": 1, "floors_max": 2, "basement_chance": 0.25, "entry": &"shop_floor"},
	&"industrial": {"floors_min": 1, "floors_max": 2, "basement_chance": 0.20, "entry": &"workshop"},
	&"farm": {"floors_min": 1, "floors_max": 2, "basement_chance": 0.15, "entry": &"living"},
}

## [tipo de cuarto, peso, área mínima (celdas), área máxima (celdas)]
const ROOM_TABLE: Dictionary = {
	&"house": [
		[&"living", 3.0, 12, 999], [&"kitchen", 2.0, 9, 40], [&"bedroom", 3.0, 9, 40],
		[&"bathroom", 1.5, 4, 12], [&"storage", 1.0, 4, 16],
	],
	&"building": [
		[&"office", 4.0, 9, 999], [&"break_room", 1.0, 9, 30], [&"bathroom", 1.0, 4, 12], [&"storage", 1.5, 4, 20],
	],
	&"shop": [
		[&"shop_floor", 4.0, 16, 999], [&"storage", 2.0, 4, 25], [&"office", 1.0, 6, 25], [&"bathroom", 0.5, 4, 12],
	],
	&"industrial": [
		[&"workshop", 4.0, 16, 999], [&"storage", 2.0, 4, 30], [&"office", 1.0, 6, 25], [&"bathroom", 0.5, 4, 12],
	],
	&"farm": [
		[&"living", 2.0, 12, 999], [&"kitchen", 1.0, 9, 40], [&"bedroom", 2.0, 9, 40],
		[&"storage", 2.0, 4, 30], [&"workshop", 1.5, 12, 60],
	],
	&"basement": [
		[&"storage", 3.0, 4, 999], [&"utility", 2.0, 6, 40], [&"workshop", 1.0, 12, 999],
	],
}

## Muebles placeholder (se usan si el catálogo no define ninguno). size = ancho x fondo en celdas.
const DEFAULT_FURNITURE: Array[Dictionary] = [
	{"id": &"sofa", "size": Vector2i(2, 1), "rooms": [&"living"], "wall": true, "container": false, "weight": 2.0, "height": 0.9},
	{"id": &"coffee_table", "size": Vector2i(1, 1), "rooms": [&"living"], "wall": false, "container": false, "weight": 1.0, "height": 0.5},
	{"id": &"cabinet", "size": Vector2i(1, 1), "rooms": [&"living", &"bedroom", &"office", &"break_room"], "wall": true, "container": true, "weight": 2.0, "height": 1.8},
	{"id": &"bed", "size": Vector2i(1, 2), "rooms": [&"bedroom"], "wall": true, "container": false, "weight": 3.0, "height": 0.6},
	{"id": &"wardrobe", "size": Vector2i(1, 1), "rooms": [&"bedroom"], "wall": true, "container": true, "weight": 2.0, "height": 2.0},
	{"id": &"kitchen_counter", "size": Vector2i(2, 1), "rooms": [&"kitchen"], "wall": true, "container": true, "weight": 3.0, "height": 0.95},
	{"id": &"fridge", "size": Vector2i(1, 1), "rooms": [&"kitchen"], "wall": true, "container": true, "weight": 1.0, "height": 1.9},
	{"id": &"dining_table", "size": Vector2i(2, 1), "rooms": [&"kitchen", &"break_room"], "wall": false, "container": false, "weight": 1.5, "height": 0.8},
	{"id": &"toilet", "size": Vector2i(1, 1), "rooms": [&"bathroom"], "wall": true, "container": false, "weight": 1.0, "height": 0.5},
	{"id": &"sink_cabinet", "size": Vector2i(1, 1), "rooms": [&"bathroom"], "wall": true, "container": true, "weight": 1.0, "height": 0.9},
	{"id": &"desk", "size": Vector2i(2, 1), "rooms": [&"office"], "wall": false, "container": false, "weight": 3.0, "height": 0.8},
	{"id": &"filing_cabinet", "size": Vector2i(1, 1), "rooms": [&"office"], "wall": true, "container": true, "weight": 2.0, "height": 1.4},
	{"id": &"reception_desk", "size": Vector2i(2, 1), "rooms": [&"lobby"], "wall": false, "container": false, "weight": 2.0, "height": 1.1},
	{"id": &"bench", "size": Vector2i(2, 1), "rooms": [&"lobby"], "wall": true, "container": false, "weight": 1.0, "height": 0.5},
	{"id": &"vending_machine", "size": Vector2i(1, 1), "rooms": [&"lobby", &"break_room"], "wall": true, "container": true, "weight": 1.0, "height": 1.9},
	{"id": &"shelf", "size": Vector2i(2, 1), "rooms": [&"shop_floor", &"storage"], "wall": true, "container": true, "weight": 4.0, "height": 1.9},
	{"id": &"shop_counter", "size": Vector2i(2, 1), "rooms": [&"shop_floor"], "wall": false, "container": false, "weight": 1.5, "height": 1.0},
	{"id": &"crate_stack", "size": Vector2i(1, 1), "rooms": [&"storage", &"workshop", &"utility"], "wall": false, "container": true, "weight": 3.0, "height": 1.0},
	{"id": &"locker", "size": Vector2i(1, 1), "rooms": [&"workshop", &"break_room", &"utility"], "wall": true, "container": true, "weight": 2.0, "height": 1.9},
	{"id": &"workbench", "size": Vector2i(2, 1), "rooms": [&"workshop"], "wall": true, "container": false, "weight": 3.0, "height": 0.95},
	{"id": &"generator", "size": Vector2i(1, 1), "rooms": [&"utility"], "wall": true, "container": false, "weight": 1.5, "height": 1.0},
	{"id": &"boiler", "size": Vector2i(1, 1), "rooms": [&"utility"], "wall": true, "container": false, "weight": 1.0, "height": 1.6},
	{"id": &"chair", "size": Vector2i(1, 1), "rooms": [&"living", &"kitchen", &"office", &"break_room", &"bedroom"], "wall": false, "container": false, "weight": 1.0, "height": 0.9},
]

const _DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const _ORIENT_YAW: Array[float] = [0.0, PI * 0.5, PI, -PI * 0.5]

var _spec: InteriorSpec
var _config: InteriorConfig
var _defs: Array[Dictionary] = []
var _pool_cache: Dictionary = {}
var _w: int = 0
var _h: int = 0
var _rules: Dictionary = {}
var _stairs: Array[Dictionary] = []
var _reserved: Array[Rect2i] = []
var _reserved_mask: PackedByteArray = PackedByteArray()


static func generate(spec: InteriorSpec, config: InteriorConfig, furniture_defs: Array[Dictionary] = []) -> InteriorLayout:
	var logic := InteriorLayoutLogic.new()
	return logic._run(spec, config, furniture_defs)


## Yaw de Godot (frente = -Z) para mirar hacia `dir` (plano XZ).
static func facing_yaw(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


static func _mix(a: int, b: int, c: int) -> int:
	var h: int = (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	return h & 0x7FFFFFFF


func _run(spec: InteriorSpec, config: InteriorConfig, furniture_defs: Array[Dictionary]) -> InteriorLayout:
	_spec = spec
	_config = config
	_defs = furniture_defs if not furniture_defs.is_empty() else DEFAULT_FURNITURE
	var cell: float = config.cell_m
	_w = clampi(floori(spec.footprint_m.x / cell), config.min_grid_cells, config.max_grid_cells)
	_h = clampi(floori(spec.footprint_m.y / cell), config.min_grid_cells, config.max_grid_cells)
	_rules = KIND_RULES.get(spec.kind, KIND_RULES[KIND_HOUSE]) as Dictionary

	var top := RandomNumberGenerator.new()
	top.seed = _mix(spec.interior_seed, 11, 1)
	var rolled_floors: int = top.randi_range(int(_rules["floors_min"]), int(_rules["floors_max"]))
	var rolled_basement: bool = top.randf() < float(_rules["basement_chance"])
	var floors: int = maxi(1, spec.floors if spec.floors > 0 else rolled_floors)
	var basement: bool = rolled_basement if spec.basement < 0 else spec.basement == 1

	# Escaleras: A y B alternadas. Si no entran en la rejilla se baja la cantidad de plantas.
	var transitions: int = floors + (1 if basement else 0) - 1
	var placed: Array[Dictionary] = []
	if transitions > 0:
		placed = _place_stairwells(mini(transitions, 2), top)
	if placed.is_empty():
		floors = 1
		basement = false
	elif placed.size() == 1 and transitions > 1:
		basement = false
		floors = mini(floors, 2)
	var lo: int = -1 if basement else 0
	var hi: int = floors - 1

	_reserved_mask.resize(_w * _h)
	_reserved_mask.fill(0)
	for entry: Dictionary in placed:
		var rr: Rect2i = entry["rect"] as Rect2i
		_reserved.append(rr)
		for y: int in range(rr.position.y, rr.end.y):
			for x: int in range(rr.position.x, rr.end.x):
				_reserved_mask[y * _w + x] = 1
	for k: int in range(hi - lo):
		var entry2: Dictionary = placed[k % placed.size()]
		_stairs.append(_make_stair(lo + k, entry2["rect"] as Rect2i, bool(entry2["along_x"]), bool(entry2["positive"])))

	var layout := InteriorLayout.new()
	layout.interior_id = spec.interior_id
	layout.cell_m = cell
	layout.floor_height_m = config.floor_height_m
	layout.grid_size = Vector2i(_w, _h)
	layout.level_min = lo
	layout.level_max = hi
	layout.stairs = _stairs
	for level: int in range(lo, hi + 1):
		var data: Dictionary = _build_level(level)
		layout.levels[level] = data
		if level == 0:
			layout.entrance = data["entrance"] as Dictionary

	for st: Dictionary in _stairs:
		layout.links.append(TraversalLink.ramp(st["low_pos"] as Vector3, st["high_pos"] as Vector3))
	for level2: int in range(lo, hi + 1):
		layout.surfaces.append(TraversalSurface.make(
			Vector3(float(_w) * cell * 0.5, layout.level_y(level2), float(_h) * cell * 0.5),
			Vector2(float(_w) * cell, float(_h) * cell), 0.0
		))
	return layout


# ---------------------------------------------------------------- escaleras

func _place_stairwells(count: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for _i: int in count:
		var done: bool = false
		for _attempt: int in 40:
			var along_x: bool = rng.randf() < 0.5
			var length: int = _config.stair_length_cells
			var width: int = _config.stair_width_cells
			var sz: Vector2i = Vector2i(length, width) if along_x else Vector2i(width, length)
			if sz.x + 2 > _w or sz.y + 2 > _h:
				continue
			var pos := Vector2i(rng.randi_range(1, _w - sz.x - 1), rng.randi_range(1, _h - sz.y - 1))
			var rect := Rect2i(pos, sz)
			var clash: bool = false
			for other: Dictionary in out:
				if rect.grow(1).intersects(other["rect"] as Rect2i):
					clash = true
					break
			if clash:
				continue
			out.append({"rect": rect, "along_x": along_x, "positive": rng.randf() < 0.5})
			done = true
			break
		if not done:
			break
	return out


func _make_stair(from_level: int, rect: Rect2i, along_x: bool, positive: bool) -> Dictionary:
	var cell: float = _config.cell_m
	var n: int = _config.stair_length_cells
	var wc: int = _config.stair_width_cells
	var y_low: float = float(from_level) * _config.floor_height_m
	var y_high: float = float(from_level + 1) * _config.floor_height_m
	var sgn: float = 1.0 if positive else -1.0
	var dir: Vector3 = Vector3(sgn, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, sgn)
	var center := Vector3(
		(float(rect.position.x) + float(rect.size.x) * 0.5) * cell, 0.0,
		(float(rect.position.y) + float(rect.size.y) * 0.5) * cell
	)
	var low_start: Vector3 = center - dir * (float(n) * cell * 0.5)
	var high_start: Vector3 = low_start + dir * (float(n - 1) * cell)
	low_start.y = y_low
	high_start.y = y_high
	var low_pos: Vector3 = low_start + dir * (cell * 0.5)
	var high_pos: Vector3 = high_start + dir * (cell * 0.5)
	var hole: Rect2i
	var low_cell: Vector2i
	var landing_cell: Vector2i
	if along_x:
		hole = Rect2i(rect.position.x if positive else rect.position.x + 1, rect.position.y, n - 1, wc)
		low_cell = Vector2i(rect.position.x if positive else rect.end.x - 1, rect.position.y)
		landing_cell = Vector2i(rect.end.x - 1 if positive else rect.position.x, rect.position.y)
	else:
		hole = Rect2i(rect.position.x, rect.position.y if positive else rect.position.y + 1, wc, n - 1)
		low_cell = Vector2i(rect.position.x, rect.position.y if positive else rect.end.y - 1)
		landing_cell = Vector2i(rect.position.x, rect.end.y - 1 if positive else rect.position.y)
	return {
		"from_level": from_level, "to_level": from_level + 1, "rect": rect, "along_x": along_x, "dir": dir,
		"low_start": low_start, "high_start": high_start, "low_pos": low_pos, "high_pos": high_pos,
		"width_m": float(wc) * cell, "hole": hole, "low_cell": low_cell, "landing_cell": landing_cell,
	}


# ---------------------------------------------------------------- planta

func _build_level(level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = _mix(_spec.interior_seed, level + 50, 3)
	var cell: float = _config.cell_m
	var level_y: float = float(level) * _config.floor_height_m
	var is_ground: bool = level == 0

	var rects: Array[Rect2i] = _split_rooms(rng)
	var rooms: Array[Dictionary] = []
	var grid: PackedInt32Array = PackedInt32Array()
	grid.resize(_w * _h)
	grid.fill(-1)
	for i: int in rects.size():
		var r: Rect2i = rects[i]
		rooms.append({"id": i, "rect": r, "kind": &""})
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				grid[y * _w + x] = i

	var entrance: Dictionary = {}
	var entry_room: int = -1
	if is_ground:
		entrance = _pick_entrance(rng)
		entry_room = _room_at(grid, entrance["inside_cell"] as Vector2i)

	# Tipos de cuarto.
	var table_key: StringName = &"basement"
	if level >= 0:
		table_key = _spec.kind if ROOM_TABLE.has(_spec.kind) else KIND_HOUSE
	for room: Dictionary in rooms:
		var rect: Rect2i = room["rect"] as Rect2i
		if is_ground and int(room["id"]) == entry_room:
			room["kind"] = _rules["entry"] as StringName
		else:
			room["kind"] = _pick_room_kind(table_key, rect.size.x * rect.size.y, rng)

	# Puertas.
	var doors: Array[Dictionary] = _build_doors(grid, rooms.size(), rng)
	if is_ground:
		doors.append({
			"axis": int(entrance["axis"]), "line": int(entrance["line"]), "at": int(entrance["at"]),
			"a": entry_room, "b": -1, "entrance": true,
		})
	var door_set: Dictionary = {}
	for d: Dictionary in doors:
		door_set[Vector3i(int(d["axis"]), int(d["line"]), int(d["at"]))] = true

	var walls: Array[Dictionary] = _wall_runs(grid, door_set)

	# Suelos: cada cuarto menos los huecos de las escaleras que llegan a esta planta.
	var holes: Array[Rect2i] = []
	for st: Dictionary in _stairs:
		if int(st["to_level"]) == level:
			holes.append(st["hole"] as Rect2i)
	var floor_rects: Array[Rect2i] = []
	for room2: Dictionary in rooms:
		var pieces: Array[Rect2i] = [room2["rect"] as Rect2i]
		for hole: Rect2i in holes:
			var next_pieces: Array[Rect2i] = []
			for piece: Rect2i in pieces:
				next_pieces.append_array(_subtract_rect(piece, hole))
			pieces = next_pieces
		floor_rects.append_array(pieces)

	# Ocupación: blocked = reservado/pasillos de puerta; furn = muebles y huecos (no caminable).
	var blocked: PackedByteArray = _reserved_mask.duplicate()
	var furn: PackedByteArray = PackedByteArray()
	furn.resize(_w * _h)
	furn.fill(0)
	for hole2: Rect2i in holes:
		for y: int in range(hole2.position.y, hole2.end.y):
			for x: int in range(hole2.position.x, hole2.end.x):
				furn[y * _w + x] = 1
	var anchors_by_room: Dictionary = {}
	for d2: Dictionary in doors:
		var axis: int = int(d2["axis"])
		var line: int = int(d2["line"])
		var at: int = int(d2["at"])
		var cells: Array[Vector2i] = _edge_cells(axis, line, at)
		for c: Vector2i in cells:
			var rid: int = _room_at(grid, c)
			if rid >= 0:
				_add_anchor(anchors_by_room, rid, c)
				_mark(blocked, c)
		# Un paso extra de despeje a cada lado de la puerta.
		if axis == 0:
			_mark(blocked, Vector2i(at, line - 2))
			_mark(blocked, Vector2i(at, line + 1))
		else:
			_mark(blocked, Vector2i(line - 2, at))
			_mark(blocked, Vector2i(line + 1, at))
	for st2: Dictionary in _stairs:
		if int(st2["from_level"]) == level:
			_add_anchor(anchors_by_room, _room_at(grid, st2["low_cell"] as Vector2i), st2["low_cell"] as Vector2i)
		if int(st2["to_level"]) == level:
			_add_anchor(anchors_by_room, _room_at(grid, st2["landing_cell"] as Vector2i), st2["landing_cell"] as Vector2i)
	if is_ground:
		var inside: Vector2i = entrance["inside_cell"] as Vector2i
		var inward: Vector2i = -Vector2i(int(roundf((entrance["outward"] as Vector3).x)), int(roundf((entrance["outward"] as Vector3).z)))
		for step: int in 3:
			_mark(blocked, inside + inward * step)

	var furniture: Array[Dictionary] = []
	var loot_spots: Array[Dictionary] = []
	_furnish(level, rooms, blocked, furn, anchors_by_room, rng, furniture, loot_spots)

	var mutant_spots: Array[Dictionary] = []
	if _config.mutants_enabled:
		_place_mutants(level, grid, blocked, furn, entry_room, entrance, rng, mutant_spots)

	var data: Dictionary = {
		"level": level, "y": level_y, "rooms": rooms, "grid": grid, "walls": walls, "doors": doors,
		"floor_rects": floor_rects, "furniture": furniture, "loot_spots": loot_spots, "mutant_spots": mutant_spots,
	}
	if is_ground:
		data["entrance"] = entrance
	return data


func _pick_entrance(rng: RandomNumberGenerator) -> Dictionary:
	var side: int = _spec.entrance_side
	var along_len: int = _w if side < 2 else _h
	var margin: int = 1 if along_len >= 3 else 0
	var cands: Array[int] = []
	for at_c: int in range(margin, along_len - margin):
		if _reserved_mask[_entrance_inside(side, at_c).y * _w + _entrance_inside(side, at_c).x] == 0:
			cands.append(at_c)
	if cands.is_empty():
		for at_f: int in along_len:
			cands.append(at_f)
	var at: int = cands[rng.randi_range(0, cands.size() - 1)]
	var cell: float = _config.cell_m
	var axis: int = 0 if side < 2 else 1
	var line: int = 0
	var outward: Vector3 = Vector3.ZERO
	match side:
		0:
			line = _h
			outward = Vector3(0.0, 0.0, 1.0)
		1:
			line = 0
			outward = Vector3(0.0, 0.0, -1.0)
		2:
			line = _w
			outward = Vector3(1.0, 0.0, 0.0)
		_:
			line = 0
			outward = Vector3(-1.0, 0.0, 0.0)
	var center: Vector3 = Vector3((float(at) + 0.5) * cell, 0.0, float(line) * cell) if axis == 0 else Vector3(float(line) * cell, 0.0, (float(at) + 0.5) * cell)
	var spawn: Vector3 = center - outward * cell
	return {
		"axis": axis, "line": line, "at": at, "side": side, "center": center, "outward": outward,
		"spawn_pos": spawn, "spawn_yaw": facing_yaw(-outward), "inside_cell": _entrance_inside(side, at),
	}


func _entrance_inside(side: int, at: int) -> Vector2i:
	match side:
		0:
			return Vector2i(at, _h - 1)
		1:
			return Vector2i(at, 0)
		2:
			return Vector2i(_w - 1, at)
		_:
			return Vector2i(0, at)


func _pick_room_kind(table_key: StringName, area: int, rng: RandomNumberGenerator) -> StringName:
	var table: Array = ROOM_TABLE.get(table_key, ROOM_TABLE[KIND_HOUSE]) as Array
	var fits: Array = []
	var total: float = 0.0
	for e_var: Variant in table:
		var e: Array = e_var as Array
		if area >= int(e[2]) and area <= int(e[3]):
			fits.append(e)
			total += float(e[1])
	if fits.is_empty():
		return &"storage"
	var roll: float = rng.randf() * total
	for f_var: Variant in fits:
		var f: Array = f_var as Array
		roll -= float(f[1])
		if roll <= 0.0:
			return f[0] as StringName
	return (fits.back() as Array)[0] as StringName


# ---------------------------------------------------------------- cuartos (BSP)

func _split_rooms(rng: RandomNumberGenerator) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var stack: Array[Rect2i] = [Rect2i(0, 0, _w, _h)]
	var min_c: int = _config.min_room_cells
	while not stack.is_empty():
		var r: Rect2i = stack.pop_back()
		var must: bool = r.size.x * r.size.y > _config.max_room_cells_area
		if not must and rng.randf() > _config.split_chance:
			out.append(r)
			continue
		var parts: Array[Rect2i] = _try_split(r, min_c, rng)
		if parts.is_empty():
			out.append(r)
		else:
			stack.append(parts[0])
			stack.append(parts[1])
	return out


func _try_split(r: Rect2i, min_c: int, rng: RandomNumberGenerator) -> Array[Rect2i]:
	var prefer_x: bool = r.size.x >= r.size.y
	if r.size.x == r.size.y:
		prefer_x = rng.randf() < 0.5
	for attempt: int in 2:
		var cut_x: bool = prefer_x if attempt == 0 else not prefer_x
		var lo: int = (r.position.x if cut_x else r.position.y) + min_c
		var hi: int = (r.end.x if cut_x else r.end.y) - min_c
		if hi < lo:
			continue
		var opts: Array[int] = []
		for s: int in range(lo, hi + 1):
			if not _cut_hits_reserved(r, cut_x, s):
				opts.append(s)
		if opts.is_empty():
			continue
		var cut: int = opts[rng.randi_range(0, opts.size() - 1)]
		var res: Array[Rect2i] = []
		if cut_x:
			res.append(Rect2i(r.position, Vector2i(cut - r.position.x, r.size.y)))
			res.append(Rect2i(Vector2i(cut, r.position.y), Vector2i(r.end.x - cut, r.size.y)))
		else:
			res.append(Rect2i(r.position, Vector2i(r.size.x, cut - r.position.y)))
			res.append(Rect2i(Vector2i(r.position.x, cut), Vector2i(r.size.x, r.end.y - cut)))
		return res
	return []


func _cut_hits_reserved(r: Rect2i, cut_x: bool, s: int) -> bool:
	for rr: Rect2i in _reserved:
		if not rr.intersects(r):
			continue
		if cut_x:
			if rr.position.x < s and s < rr.end.x:
				return true
		elif rr.position.y < s and s < rr.end.y:
			return true
	return false


# ---------------------------------------------------------------- puertas y paredes

## Aristas: axis 0 = horizontal (corre en X) en z=line, separa celdas (at,line-1) y (at,line).
## axis 1 = vertical (corre en Z) en x=line, separa (line-1,at) y (line,at).
func _edge_cells(axis: int, line: int, at: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if axis == 0:
		out.append(Vector2i(at, line - 1))
		out.append(Vector2i(at, line))
	else:
		out.append(Vector2i(line - 1, at))
		out.append(Vector2i(line, at))
	return out


func _edge_rooms(grid: PackedInt32Array, axis: int, line: int, at: int) -> Vector2i:
	var cells: Array[Vector2i] = _edge_cells(axis, line, at)
	return Vector2i(_room_at(grid, cells[0]), _room_at(grid, cells[1]))


func _room_at(grid: PackedInt32Array, c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _h:
		return -1
	return grid[c.y * _w + c.x]


func _is_reserved_cell(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _h:
		return false
	return _reserved_mask[c.y * _w + c.x] != 0


func _build_doors(grid: PackedInt32Array, room_count: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var cand_ok: Dictionary = {}
	var cand_any: Dictionary = {}
	var order: Array[Vector2i] = []
	for axis: int in 2:
		var lines: int = _h if axis == 0 else _w
		var span: int = _w if axis == 0 else _h
		for line: int in range(1, lines):
			for at: int in span:
				var ab: Vector2i = _edge_rooms(grid, axis, line, at)
				if ab.x == ab.y:
					continue
				var key := Vector2i(mini(ab.x, ab.y), maxi(ab.x, ab.y))
				if not cand_any.has(key):
					cand_any[key] = []
					cand_ok[key] = []
					order.append(key)
				var edge := Vector3i(axis, line, at)
				(cand_any[key] as Array).append(edge)
				var cells: Array[Vector2i] = _edge_cells(axis, line, at)
				if not _is_reserved_cell(cells[0]) and not _is_reserved_cell(cells[1]):
					(cand_ok[key] as Array).append(edge)
	_shuffle(order, rng)
	var parent: Array[int] = []
	for i: int in room_count:
		parent.append(i)
	var doors: Array[Dictionary] = []
	for key2: Vector2i in order:
		var ra: int = _find(parent, key2.x)
		var rb: int = _find(parent, key2.y)
		var joins: bool = ra != rb
		if not joins and rng.randf() >= _config.extra_door_chance:
			continue
		var pool: Array = cand_ok[key2] as Array
		if pool.is_empty():
			pool = cand_any[key2] as Array
		var pick: Vector3i = pool[rng.randi_range(0, pool.size() - 1)] as Vector3i
		doors.append({"axis": pick.x, "line": pick.y, "at": pick.z, "a": key2.x, "b": key2.y, "entrance": false})
		if joins:
			parent[ra] = rb
	return doors


func _find(parent: Array[int], i: int) -> int:
	var r: int = i
	while parent[r] != r:
		r = parent[r]
	return r


func _wall_runs(grid: PackedInt32Array, door_set: Dictionary) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for axis: int in 2:
		var lines: int = _h if axis == 0 else _w
		var span: int = _w if axis == 0 else _h
		for line: int in range(0, lines + 1):
			var states: PackedInt32Array = PackedInt32Array()
			states.resize(span)
			for at: int in span:
				var ab: Vector2i = _edge_rooms(grid, axis, line, at)
				if ab.x == ab.y:
					states[at] = 0
				elif door_set.has(Vector3i(axis, line, at)):
					states[at] = 2
				else:
					states[at] = 1
			var start: int = -1
			for at2: int in range(0, span + 1):
				var st: int = states[at2] if at2 < span else 0
				if st == 1:
					if start < 0:
						start = at2
				elif start >= 0:
					runs.append({
						"axis": axis, "line": line, "from": start, "to": at2,
						"ext_a": not (start > 0 and states[start - 1] == 2),
						"ext_b": not (at2 < span and st == 2),
						"exterior": line == 0 or line == lines,
					})
					start = -1
	return runs


func _subtract_rect(r: Rect2i, hole: Rect2i) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var inter: Rect2i = r.intersection(hole)
	if inter.size.x <= 0 or inter.size.y <= 0:
		out.append(r)
		return out
	if inter.position.y > r.position.y:
		out.append(Rect2i(r.position.x, r.position.y, r.size.x, inter.position.y - r.position.y))
	if inter.end.y < r.end.y:
		out.append(Rect2i(r.position.x, inter.end.y, r.size.x, r.end.y - inter.end.y))
	if inter.position.x > r.position.x:
		out.append(Rect2i(r.position.x, inter.position.y, inter.position.x - r.position.x, inter.size.y))
	if inter.end.x < r.end.x:
		out.append(Rect2i(inter.end.x, inter.position.y, r.end.x - inter.end.x, inter.size.y))
	return out


# ---------------------------------------------------------------- contenido

func _mark(mask: PackedByteArray, c: Vector2i) -> void:
	if c.x >= 0 and c.y >= 0 and c.x < _w and c.y < _h:
		mask[c.y * _w + c.x] = 1


func _add_anchor(dict: Dictionary, rid: int, c: Vector2i) -> void:
	if rid < 0:
		return
	var arr: Array = dict.get(rid, []) as Array
	arr.append(c)
	dict[rid] = arr


func _defs_for(kind: StringName) -> Array[Dictionary]:
	if _pool_cache.has(kind):
		return _pool_cache[kind] as Array[Dictionary]
	var pool: Array[Dictionary] = []
	for d: Dictionary in _defs:
		if (d["rooms"] as Array).has(kind):
			pool.append(d)
	_pool_cache[kind] = pool
	return pool


func _pick_def(pool: Array[Dictionary], rng: RandomNumberGenerator, containers_only: bool) -> Dictionary:
	var list: Array[Dictionary] = []
	var total: float = 0.0
	for d: Dictionary in pool:
		if containers_only and not bool(d["container"]):
			continue
		list.append(d)
		total += float(d["weight"])
	if list.is_empty():
		if containers_only:
			return _pick_def(pool, rng, false)
		return {}
	var roll: float = rng.randf() * total
	for d2: Dictionary in list:
		roll -= float(d2["weight"])
		if roll <= 0.0:
			return d2
	return list.back()


func _furnish(
	level: int, rooms: Array[Dictionary], blocked: PackedByteArray, furn: PackedByteArray, anchors_by_room: Dictionary,
	rng: RandomNumberGenerator, out_furniture: Array[Dictionary], out_loot: Array[Dictionary]
) -> void:
	var cell: float = _config.cell_m
	var level_y: float = float(level) * _config.floor_height_m
	var tier: int = maxi(0, _spec.danger_tier + (1 if level < 0 else 0))
	var loot_n: int = 0
	for room: Dictionary in rooms:
		var rid: int = int(room["id"])
		var rect: Rect2i = room["rect"] as Rect2i
		var kind: StringName = room["kind"] as StringName
		var area: int = rect.size.x * rect.size.y
		var pool: Array[Dictionary] = _defs_for(kind)
		if pool.is_empty():
			continue
		var target: int = clampi(
			roundi(float(area) * _config.furniture_density * rng.randf_range(0.7, 1.3)), 0, _config.max_furniture_per_room
		)
		if area >= 6:
			target = maxi(target, 1)
		var anchors: Array = anchors_by_room.get(rid, []) as Array
		var placed: int = 0
		var has_container: bool = false
		var attempts: int = 0
		while placed < target and attempts < target * 8 + 8:
			attempts += 1
			var def: Dictionary = _pick_def(pool, rng, area >= 9 and not has_container)
			if def.is_empty():
				break
			var spot: Dictionary = _find_placement(def, rect, rng, blocked, furn)
			if spot.is_empty():
				continue
			var fr: Rect2i = spot["rect"] as Rect2i
			_set_cells(furn, fr, 1)
			if not _connected(rect, furn, anchors):
				_set_cells(furn, fr, 0)
				continue
			placed += 1
			var orient: int = int(spot["orient"])
			var size: Vector2i = def["size"] as Vector2i
			var pos := Vector3(
				(float(fr.position.x) + float(fr.size.x) * 0.5) * cell, level_y,
				(float(fr.position.y) + float(fr.size.y) * 0.5) * cell
			)
			var is_container: bool = bool(def["container"])
			has_container = has_container or is_container
			out_furniture.append({
				"id": def["id"], "level": level, "room": rid, "rect": fr, "yaw": _ORIENT_YAW[orient], "pos": pos,
				"footprint_m": Vector2(float(size.x) * cell, float(size.y) * cell), "height_m": float(def["height"]),
				"container": is_container,
			})
			if is_container:
				out_loot.append({
					"pos": pos, "yaw": _ORIENT_YAW[orient], "tier": tier, "level": level, "room_kind": kind,
					"furniture_id": def["id"],
					"loot_key": StringName("%s_L%d_%d" % [String(_spec.interior_id), level, loot_n]),
				})
				loot_n += 1


func _find_placement(
	def: Dictionary, rect: Rect2i, rng: RandomNumberGenerator, blocked: PackedByteArray, furn: PackedByteArray
) -> Dictionary:
	var size: Vector2i = def["size"] as Vector2i
	var options: Array[Dictionary] = []
	if bool(def["wall"]):
		for orient: int in 4:
			var dims: Vector2i = size if orient % 2 == 0 else Vector2i(size.y, size.x)
			if dims.x > rect.size.x or dims.y > rect.size.y:
				continue
			if orient == 0 or orient == 2:
				var z: int = rect.position.y if orient == 0 else rect.end.y - dims.y
				for x: int in range(rect.position.x, rect.end.x - dims.x + 1):
					_try_option(options, Rect2i(Vector2i(x, z), dims), orient, blocked, furn)
			else:
				var x2: int = rect.position.x if orient == 1 else rect.end.x - dims.x
				for z2: int in range(rect.position.y, rect.end.y - dims.y + 1):
					_try_option(options, Rect2i(Vector2i(x2, z2), dims), orient, blocked, furn)
	else:
		for _t: int in 10:
			var orient2: int = rng.randi_range(0, 3)
			var dims2: Vector2i = size if orient2 % 2 == 0 else Vector2i(size.y, size.x)
			if dims2.x > rect.size.x or dims2.y > rect.size.y:
				continue
			var pos := Vector2i(
				rng.randi_range(rect.position.x, rect.end.x - dims2.x), rng.randi_range(rect.position.y, rect.end.y - dims2.y)
			)
			_try_option(options, Rect2i(pos, dims2), orient2, blocked, furn)
			if not options.is_empty():
				break
	if options.is_empty():
		return {}
	return options[rng.randi_range(0, options.size() - 1)]


func _try_option(options: Array[Dictionary], r: Rect2i, orient: int, blocked: PackedByteArray, furn: PackedByteArray) -> void:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var i: int = y * _w + x
			if blocked[i] != 0 or furn[i] != 0:
				return
	options.append({"rect": r, "orient": orient})


func _set_cells(mask: PackedByteArray, r: Rect2i, value: int) -> void:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			mask[y * _w + x] = value


## Todas las anclas (puertas, escaleras) del cuarto siguen conectadas entre sí tras poner un mueble.
func _connected(rect: Rect2i, furn: PackedByteArray, anchors: Array) -> bool:
	if anchors.size() <= 1:
		return true
	var start: Vector2i = anchors[0] as Vector2i
	var seen: Dictionary = {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in _DIRS:
			var n: Vector2i = c + d
			if rect.has_point(n) and furn[n.y * _w + n.x] == 0 and not seen.has(n):
				seen[n] = true
				stack.append(n)
	for a_var: Variant in anchors:
		if not seen.has(a_var as Vector2i):
			return false
	return true


func _place_mutants(
	level: int, grid: PackedInt32Array, blocked: PackedByteArray, furn: PackedByteArray, entry_room: int,
	entrance: Dictionary, rng: RandomNumberGenerator, out: Array[Dictionary]
) -> void:
	var cell: float = _config.cell_m
	var level_y: float = float(level) * _config.floor_height_m
	var free: Array[Vector2i] = []
	for y: int in _h:
		for x: int in _w:
			var i: int = y * _w + x
			if blocked[i] != 0 or furn[i] != 0 or grid[i] < 0:
				continue
			if level == 0:
				if grid[i] == entry_room:
					continue
				var ins: Vector2i = entrance["inside_cell"] as Vector2i
				if absi(ins.x - x) + absi(ins.y - y) <= 6:
					continue
			free.append(Vector2i(x, y))
	_shuffle(free, rng)
	var count: int = clampi(
		roundi(float(free.size()) * _config.mutant_density * (1.0 + 0.25 * float(_spec.danger_tier))),
		0, _config.max_mutants_per_level
	)
	var n: int = 0
	for c: Vector2i in free:
		if n >= count:
			break
		var near: bool = false
		for m: Dictionary in out:
			var mc: Vector2i = m["cell"] as Vector2i
			if maxi(absi(mc.x - c.x), absi(mc.y - c.y)) < 2:
				near = true
				break
		if near:
			continue
		out.append({
			"key": StringName("%s_L%d_M%d" % [String(_spec.interior_id), level, n]), "cell": c, "level": level,
			"pos": Vector3((float(c.x) + 0.5) * cell, level_y, (float(c.y) + 0.5) * cell),
			"yaw": rng.randf() * TAU, "room_id": grid[c.y * _w + c.x],
		})
		n += 1


func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
