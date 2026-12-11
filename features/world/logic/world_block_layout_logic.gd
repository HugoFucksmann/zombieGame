class_name WorldBlockLayoutLogic
extends RefCounted

## Relleno de una manzana del generador. La manzana (bi, bj) es la celda entre los nodos de calle (bi, bj) y
## (bi+1, bj+1): está centrada en una esquina de chunk y la reparten cuatro chunks. Su contenido depende solo de
## (semilla, manzana, tema, densidad, calles que la rodean), así cualquier chunk la recalcula igual y se queda con
## las piezas cuyo centro cae dentro de él.
## Recetas (`WorldBlockRecipeData.style`): fachadas en fila mirando a cada calle, un edificio grande, un grupo
## suelto (granja, depósito) o solo árboles/props alrededor de una pieza central. Las piezas usan el mismo formato
## que la ciudad fija (+Z local = frente). Lógica pura.

const SIDE_N: int = 0 # calle en z baja
const SIDE_S: int = 1 # calle en z alta
const SIDE_W: int = 2 # calle en x baja
const SIDE_E: int = 3 # calle en x alta
const NO_STREET_INSET_M: float = 0.8
const PLACE_MARGIN_M: float = 0.6
const MAX_FENCES_PER_BLOCK: int = 18
const MAX_TREES_PER_BLOCK: int = 60
const CAR_CLEAR_FROM_NODE_M: float = 4.0
const CURB_CAR_INSET_M: float = 1.3

var catalog: Dictionary = {}
var roads: WorldRoadNetworkLogic
var districts: WorldDistrictLogic
var _cache: Dictionary = {} # Vector2i -> Array (piezas)


func _init(p_roads: WorldRoadNetworkLogic, p_catalog: Dictionary) -> void:
	roads = p_roads
	districts = p_roads.districts
	catalog = p_catalog


func block_rect(bi: int, bj: int) -> Rect2:
	var s: float = roads.size_m
	return Rect2((float(bi) + 0.5) * s, (float(bj) + 0.5) * s, s, s)


## Calles de los cuatro lados de la manzana (índice = SIDE_*).
func block_edges(bi: int, bj: int) -> Array[Dictionary]:
	return [
		roads.edge(WorldRoadNetworkLogic.AXIS_H, bi, bj),
		roads.edge(WorldRoadNetworkLogic.AXIS_H, bi, bj + 1),
		roads.edge(WorldRoadNetworkLogic.AXIS_V, bi, bj),
		roads.edge(WorldRoadNetworkLogic.AXIS_V, bi + 1, bj),
	]


## Espacio edificable: la celda menos calzada y acera de cada lado con calle.
func usable_rect(bi: int, bj: int, edges: Array[Dictionary]) -> Rect2:
	var r: Rect2 = block_rect(bi, bj)
	var inset: Array[float] = []
	for e: Dictionary in edges:
		inset.append(roads.edge_half_extent(e) if bool(e["exists"]) else NO_STREET_INSET_M)
	return Rect2(r.position.x + inset[SIDE_W], r.position.y + inset[SIDE_N],
		r.size.x - inset[SIDE_W] - inset[SIDE_E], r.size.y - inset[SIDE_N] - inset[SIDE_S])


func block_info(bi: int, bj: int) -> Dictionary:
	var r: Rect2 = block_rect(bi, bj)
	var c: Vector2 = r.get_center()
	var theme: WorldDistrictThemeData = districts.theme_at(c.x, c.y)
	return {"theme": theme, "density": districts.density_at(c.x, c.y, theme)}


## Piezas de la manzana (en caché). Vacío dentro de una zona fija; nada pisa su borde.
func pieces(bi: int, bj: int) -> Array:
	var key := Vector2i(bi, bj)
	if _cache.has(key):
		return _cache[key] as Array
	if _cache.size() > 512:
		_cache.clear()
	var out: Array = _generate(bi, bj)
	var kept: Array = []
	for p: Variant in out:
		if not districts.rect_hits_fixed_zone(piece_rect(p as Dictionary)):
			kept.append(p)
	_cache[key] = kept
	return kept


func _generate(bi: int, bj: int) -> Array:
	var out: Array = []
	var r: Rect2 = block_rect(bi, bj)
	var c: Vector2 = r.get_center()
	if districts.is_in_fixed_zone(c.x, c.y) and districts.rect_hits_fixed_zone(r.grow(-r.size.x * 0.3)):
		return out
	var info: Dictionary = block_info(bi, bj)
	var theme: WorldDistrictThemeData = info["theme"] as WorldDistrictThemeData
	if theme == null:
		return out
	var density: float = float(info["density"])
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldDistrictLogic.hash2(districts.world_seed, 61, Vector2i(bi, bj))
	var edges: Array[Dictionary] = block_edges(bi, bj)
	var usable: Rect2 = usable_rect(bi, bj, edges)
	var placed: Array[Rect2] = []
	var recipe: WorldBlockRecipeData = pick_recipe(theme, density, rng.randf())
	if recipe != null:
		var style := StringName(recipe.style)
		if style == WorldBlockRecipeData.STYLE_FRONTAGE:
			_frontage(out, placed, recipe, edges, usable, density, rng)
		elif style == WorldBlockRecipeData.STYLE_SINGLE:
			_single(out, placed, recipe, edges, usable, rng)
		elif style == WorldBlockRecipeData.STYLE_CLUSTER:
			_cluster(out, placed, recipe, usable, rng)
		else:
			_scatter_feature(out, placed, recipe, usable, rng)
		_fill(out, placed, recipe, usable, density, rng)
	_street_cars(out, theme, edges, bi, bj, rng)
	return out


static func pick_recipe(theme: WorldDistrictThemeData, density: float, roll: float) -> WorldBlockRecipeData:
	var total: float = 0.0
	for rc: WorldBlockRecipeData in theme.recipes:
		if rc != null and density >= rc.min_density and density <= rc.max_density:
			total += maxf(0.0, rc.weight)
	if total <= 0.0:
		return theme.recipes[0] if not theme.recipes.is_empty() else null
	var acc: float = roll * total
	for rc: WorldBlockRecipeData in theme.recipes:
		if rc != null and density >= rc.min_density and density <= rc.max_density:
			acc -= maxf(0.0, rc.weight)
			if acc <= 0.0:
				return rc
	return null


# ---------------------------------------------------------------- recetas


## Edificios en fila a lo largo de cada calle, mirando a ella.
func _frontage(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, edges: Array[Dictionary], usable: Rect2, density: float, rng: RandomNumberGenerator) -> void:
	var vacancy: float = lerpf(rc.vacancy, rc.vacancy * 0.25, density)
	var gap_lo: float = lerpf(rc.gap_max_m * 0.5, rc.gap_min_m, density)
	var gap_hi: float = lerpf(rc.gap_max_m, rc.gap_min_m * 1.5, density)
	var rows: Array[int] = []
	for side: int in 4:
		if bool(edges[side]["exists"]):
			rows.append(side)
	if rows.is_empty():
		rows.append(SIDE_S if rng.randf() < 0.5 else SIDE_W)
	for side: int in rows:
		var horizontal: bool = side == SIDE_N or side == SIDE_S
		var lo: float = usable.position.x if horizontal else usable.position.y
		var hi: float = usable.end.x if horizontal else usable.end.y
		var full_depth: float = usable.size.y if horizontal else usable.size.x
		var opposite: int = _opposite(side)
		var max_depth: float = full_depth * (0.5 if rows.has(opposite) else 0.8) - rc.setback_m - PLACE_MARGIN_M
		var t: float = lo + rng.randf_range(0.0, gap_lo)
		while t < hi - 4.0:
			if rng.randf() < vacancy:
				t += rng.randf_range(8.0, 14.0)
				continue
			var placed_one: bool = false
			for _try: int in 6:
				var entry: Dictionary = _pick(rc.buildings, rng)
				if entry.is_empty():
					break
				var s: Array = entry["size"] as Array
				var width: float = float(s[0])
				var depth: float = float(s[2])
				if width > hi - t or depth > max_depth:
					continue
				var along: float = t + width * 0.5
				var piece: Dictionary = _facing_piece(entry, side, usable, along, rc.setback_m + depth * 0.5, rng.randf() < 0.5)
				if _try_place(out, placed, piece):
					if not rc.front_props.is_empty() and rng.randf() < rc.front_prop_chance:
						var prop_entry: Dictionary = _pick(rc.front_props, rng)
						if not prop_entry.is_empty():
							var fp: Dictionary = _facing_piece(prop_entry, side, usable, along + width * 0.35, rc.setback_m * 0.45, false)
							_try_place(out, placed, fp)
					t += width + rng.randf_range(gap_lo, gap_hi)
					placed_one = true
					break
			if not placed_one:
				t += 3.0
	if not rc.fences.is_empty() and rng.randf() < rc.fence_chance:
		_back_fences(out, placed, rc, rows, usable, rng)


## Un edificio grande contra la calle principal (avenida si hay) y su pavimento/vehículos alrededor.
func _single(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, edges: Array[Dictionary], usable: Rect2, rng: RandomNumberGenerator) -> void:
	var side: int = SIDE_S
	var best: int = -1
	for s: int in 4:
		if bool(edges[s]["exists"]):
			var score: int = 2 if bool(edges[s]["arterial"]) else 1
			if score > best:
				best = score
				side = s
	var horizontal: bool = side == SIDE_N or side == SIDE_S
	var frontage: float = usable.size.x if horizontal else usable.size.y
	var depth_room: float = (usable.size.y if horizontal else usable.size.x) - rc.setback_m - PLACE_MARGIN_M
	for _try: int in 8:
		var entry: Dictionary = _pick(rc.buildings, rng)
		if entry.is_empty():
			return
		var s: Array = entry["size"] as Array
		var width: float = float(s[0])
		var depth: float = float(s[2])
		if width > frontage - 1.0 or depth > depth_room:
			continue
		var lo: float = usable.position.x if horizontal else usable.position.y
		var slack: float = frontage - width
		var along: float = lo + width * 0.5 + slack * rng.randf_range(0.2, 0.8)
		if _try_place(out, placed, _facing_piece(entry, side, usable, along, rc.setback_m + depth * 0.5, false)):
			break
	for _f: int in rng.randi_range(1, 3):
		var entry_f: Dictionary = _pick(rc.features, rng)
		if entry_f.is_empty():
			break
		_place_free(out, placed, entry_f, usable, rng, true)
	_vehicles(out, placed, rc, usable, rng)


## Unos pocos edificios sueltos (granja, depósito) con giro de 90°.
func _cluster(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, rng: RandomNumberGenerator) -> void:
	for _n: int in rng.randi_range(rc.cluster_min, rc.cluster_max):
		var entry: Dictionary = _pick(rc.buildings, rng)
		if entry.is_empty():
			break
		_place_free(out, placed, entry, usable.grow(-2.0), rng, true, 3.0)
	_vehicles(out, placed, rc, usable, rng)
	if not rc.fences.is_empty() and rng.randf() < rc.fence_chance:
		_perimeter_fences(out, placed, rc, usable, rng)


## Pieza central opcional (parque, cancha) y el resto lo pone `_fill`.
func _scatter_feature(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, rng: RandomNumberGenerator) -> void:
	if rc.features.is_empty():
		_vehicles(out, placed, rc, usable, rng)
		return
	var entry: Dictionary = _pick(rc.features, rng)
	if not entry.is_empty():
		var c: Vector2 = usable.get_center()
		var yaw: float = 0.0 if rng.randf() < 0.5 else PI * 0.5
		_try_place(out, placed, make_piece(entry, Vector3(c.x, 0.0, c.y), yaw, false))
	_vehicles(out, placed, rc, usable, rng)


## Árboles y props en el espacio libre (más árboles cuanto menos denso).
func _fill(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, density: float, rng: RandomNumberGenerator) -> void:
	if not rc.trees.is_empty() and rc.tree_density > 0.0:
		var free_area: float = usable.get_area()
		for p: Rect2 in placed:
			free_area -= p.intersection(usable).get_area()
		var count: int = mini(MAX_TREES_PER_BLOCK, int(round(maxf(0.0, free_area) / 100.0 * rc.tree_density * lerpf(1.25, 0.75, density))))
		if rc.tree_rows:
			_tree_rows(out, placed, rc, usable, count, rng)
		else:
			for _t: int in count:
				var entry: Dictionary = _pick(rc.trees, rng)
				if entry.is_empty():
					break
				_place_point(out, placed, entry, usable.grow(-1.5), rng, 1.4)
	for _p: int in rng.randi_range(rc.prop_min, rc.prop_max):
		var entry_p: Dictionary = _pick(rc.props, rng)
		if entry_p.is_empty():
			break
		_place_point(out, placed, entry_p, usable.grow(-1.0), rng, 0.4)


func _tree_rows(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, count: int, rng: RandomNumberGenerator) -> void:
	var spacing: float = rng.randf_range(6.0, 8.0)
	var inner: Rect2 = usable.grow(-3.0)
	var along_x: bool = rng.randf() < 0.5
	var row_entry: Dictionary = _pick(rc.trees, rng)
	var n: int = 0
	var a: float = inner.position.y if along_x else inner.position.x
	var a_end: float = inner.end.y if along_x else inner.end.x
	while a <= a_end and n < count:
		var b: float = inner.position.x if along_x else inner.position.y
		var b_end: float = inner.end.x if along_x else inner.end.y
		while b <= b_end and n < count:
			var pos := Vector3(b, 0.0, a) if along_x else Vector3(a, 0.0, b)
			var piece: Dictionary = make_piece(row_entry, pos, rng.randf() * TAU, false)
			if _try_place_circle(out, placed, piece, 1.4):
				n += 1
			b += spacing
		a += spacing


func _vehicles(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, rng: RandomNumberGenerator) -> void:
	for _v: int in rng.randi_range(rc.vehicle_min, rc.vehicle_max):
		var entry: Dictionary = _pick(rc.vehicles, rng)
		if entry.is_empty():
			break
		_place_free(out, placed, entry, usable.grow(-1.0), rng, true, 0.8)


## Vallas en la línea de fondo entre filas opuestas y en los lados sin calle.
func _back_fences(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, rows: Array[int], usable: Rect2, rng: RandomNumberGenerator) -> void:
	var budget: Array[int] = [MAX_FENCES_PER_BLOCK]
	var c: Vector2 = usable.get_center()
	if rows.has(SIDE_N) and rows.has(SIDE_S):
		_fence_line(out, placed, rc, Vector2(usable.position.x, c.y), Vector2(usable.end.x, c.y), rng, budget)
	if rows.has(SIDE_W) and rows.has(SIDE_E):
		_fence_line(out, placed, rc, Vector2(c.x, usable.position.y), Vector2(c.x, usable.end.y), rng, budget)
	if rows.size() == 1:
		match rows[0]:
			SIDE_N: _fence_line(out, placed, rc, Vector2(usable.position.x, usable.end.y - 0.3), Vector2(usable.end.x, usable.end.y - 0.3), rng, budget)
			SIDE_S: _fence_line(out, placed, rc, Vector2(usable.position.x, usable.position.y + 0.3), Vector2(usable.end.x, usable.position.y + 0.3), rng, budget)
			SIDE_W: _fence_line(out, placed, rc, Vector2(usable.end.x - 0.3, usable.position.y), Vector2(usable.end.x - 0.3, usable.end.y), rng, budget)
			SIDE_E: _fence_line(out, placed, rc, Vector2(usable.position.x + 0.3, usable.position.y), Vector2(usable.position.x + 0.3, usable.end.y), rng, budget)


func _perimeter_fences(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, usable: Rect2, rng: RandomNumberGenerator) -> void:
	var budget: Array[int] = [MAX_FENCES_PER_BLOCK]
	var r: Rect2 = usable.grow(-0.5)
	_fence_line(out, placed, rc, r.position, Vector2(r.end.x, r.position.y), rng, budget)
	_fence_line(out, placed, rc, Vector2(r.position.x, r.end.y), r.end, rng, budget)
	_fence_line(out, placed, rc, r.position, Vector2(r.position.x, r.end.y), rng, budget)
	_fence_line(out, placed, rc, Vector2(r.end.x, r.position.y), r.end, rng, budget)


## Tramo de valla de `a` a `b` (alineado a un eje), saltando lo que choca con piezas ya puestas.
func _fence_line(out: Array, placed: Array[Rect2], rc: WorldBlockRecipeData, a: Vector2, b: Vector2, rng: RandomNumberGenerator, budget: Array[int]) -> void:
	var entry: Dictionary = _pick(rc.fences, rng)
	if entry.is_empty():
		return
	var seg_len: float = float((entry["size"] as Array)[0])
	if seg_len < 0.5:
		return
	var along_x: bool = absf(b.x - a.x) >= absf(b.y - a.y)
	var length: float = a.distance_to(b)
	var t: float = seg_len * 0.5
	while t <= length - seg_len * 0.5 and budget[0] > 0:
		var p: Vector2 = a.lerp(b, t / length)
		var piece: Dictionary = make_piece(entry, Vector3(p.x, 0.0, p.y), 0.0 if along_x else PI * 0.5, false)
		if not _overlaps(placed, piece_rect(piece).grow(-0.05)):
			out.append(piece)
			budget[0] -= 1
		t += seg_len


## Coches aparcados junto a cada acera de la manzana y, en los tramos N/O, algún choque en la calzada.
func _street_cars(out: Array, theme: WorldDistrictThemeData, edges: Array[Dictionary], bi: int, bj: int, rng: RandomNumberGenerator) -> void:
	if theme.cars.is_empty():
		return
	for side: int in 4:
		var e: Dictionary = edges[side]
		if not bool(e["exists"]) or e["surface"] != WorldRoadNetworkLogic.KIND_ASPHALT:
			continue
		var horizontal: bool = side == SIDE_N or side == SIDE_S
		var a: Vector3 = e["a"] as Vector3
		var b: Vector3 = e["b"] as Vector3
		var s0: float = (a.x if horizontal else a.z) + CAR_CLEAR_FROM_NODE_M + roads.data.local_width_m * 0.5
		var s1: float = (b.x if horizontal else b.z) - CAR_CLEAR_FROM_NODE_M - roads.data.local_width_m * 0.5
		var c: float = a.z if horizontal else a.x
		# Carril junto a la acera de ESTA manzana: la calle N queda por encima (z menor), así que su acera es la de z mayor.
		var toward_block: float = 1.0 if side == SIDE_N or side == SIDE_W else -1.0
		var lane: float = c + toward_block * (float(e["width"]) * 0.5 - CURB_CAR_INSET_M)
		var count: int = int(round((s1 - s0) / 100.0 * theme.parked_cars_per_100m * rng.randf_range(0.5, 1.5)))
		var used: Array[float] = []
		for _n: int in count:
			var s: float = rng.randf_range(s0, s1)
			var clash: bool = false
			for u: float in used:
				if absf(u - s) < 6.0:
					clash = true
					break
			if clash:
				continue
			var entry: Dictionary = _pick(theme.cars, rng)
			if entry.is_empty():
				break
			used.append(s)
			var pos := Vector3(s, 0.0, lane) if horizontal else Vector3(lane, 0.0, s)
			# El largo del coche va en su eje X local: alineado con la calle.
			var yaw: float = (0.0 if horizontal else PI * 0.5) + (PI if rng.randf() < 0.5 else 0.0)
			out.append(make_piece(entry, pos, yaw, false))
		if (side == SIDE_N or side == SIDE_W) and rng.randf() < theme.wreck_chance:
			var wreck: Dictionary = _pick(theme.cars, rng)
			if not wreck.is_empty():
				var ws: float = rng.randf_range(s0, s1)
				var wpos := Vector3(ws, 0.0, c + rng.randf_range(-1.0, 1.0)) if horizontal else Vector3(c + rng.randf_range(-1.0, 1.0), 0.0, ws)
				out.append(make_piece(wreck, wpos, rng.randf_range(-0.7, 0.7) + (0.0 if horizontal else PI * 0.5), false))


# ---------------------------------------------------------------- colocación


static func _opposite(side: int) -> int:
	match side:
		SIDE_N: return SIDE_S
		SIDE_S: return SIDE_N
		SIDE_W: return SIDE_E
		_: return SIDE_W


## Pieza en una fila de fachada: `along` sobre el eje de la calle y `inward` desde el borde edificable.
## El frente (+Z local) mira a la calle del lado `side`.
func _facing_piece(entry: Dictionary, side: int, usable: Rect2, along: float, inward: float, mirror: bool) -> Dictionary:
	var pos: Vector3
	var yaw: float
	match side:
		SIDE_N:
			pos = Vector3(along, 0.0, usable.position.y + inward)
			yaw = PI
		SIDE_S:
			pos = Vector3(along, 0.0, usable.end.y - inward)
			yaw = 0.0
		SIDE_W:
			pos = Vector3(usable.position.x + inward, 0.0, along)
			yaw = -PI * 0.5
		_:
			pos = Vector3(usable.end.x - inward, 0.0, along)
			yaw = PI * 0.5
	return make_piece(entry, pos, yaw, mirror)


func _try_place(out: Array, placed: Array[Rect2], piece: Dictionary) -> bool:
	var r: Rect2 = piece_rect(piece)
	if _overlaps(placed, r.grow(PLACE_MARGIN_M * 0.5)):
		return false
	out.append(piece)
	placed.append(r)
	return true


## Pieza pequeña de giro libre: ocupa un círculo (se guarda como su cuadrado).
func _try_place_circle(out: Array, placed: Array[Rect2], piece: Dictionary, radius: float) -> bool:
	var p: Vector3 = piece["pos"] as Vector3
	var r := Rect2(p.x - radius, p.z - radius, radius * 2.0, radius * 2.0)
	if _overlaps(placed, r):
		return false
	out.append(piece)
	placed.append(r)
	return true


static func _overlaps(placed: Array[Rect2], r: Rect2) -> bool:
	for p: Rect2 in placed:
		if p.intersects(r):
			return true
	return false


## Pieza con giro de 90° en un punto libre del rect.
func _place_free(out: Array, placed: Array[Rect2], entry: Dictionary, area: Rect2, rng: RandomNumberGenerator, quarter_turns: bool, margin: float = 0.6) -> bool:
	for _try: int in 10:
		var yaw: float = float(rng.randi_range(0, 3)) * PI * 0.5 if quarter_turns else 0.0
		var piece: Dictionary = make_piece(entry, Vector3.ZERO, yaw, false)
		var r: Rect2 = piece_rect(piece)
		if r.size.x > area.size.x or r.size.y > area.size.y:
			continue
		var x: float = rng.randf_range(area.position.x + r.size.x * 0.5, area.end.x - r.size.x * 0.5)
		var z: float = rng.randf_range(area.position.y + r.size.y * 0.5, area.end.y - r.size.y * 0.5)
		piece = make_piece(entry, Vector3(x, 0.0, z), yaw, false)
		r = piece_rect(piece)
		if not _overlaps(placed, r.grow(margin)):
			out.append(piece)
			placed.append(r)
			return true
	return false


## Pieza pequeña (árbol, prop) en un punto libre con giro libre. Ocupa al menos `radius`; un prop, su media
## diagonal (girado en cualquier ángulo cabe en ese cuadrado) y un árbol algo menos que su copa (puede rozar la de
## otro árbol, no un edificio).
func _place_point(out: Array, placed: Array[Rect2], entry: Dictionary, area: Rect2, rng: RandomNumberGenerator, radius: float) -> bool:
	var s: Array = entry["size"] as Array
	var is_tree: bool = String(entry["family"]) == "tree"
	var extent: float = maxf(float(s[0]), float(s[2])) * 0.5 * 0.7 if is_tree else Vector2(float(s[0]), float(s[2])).length() * 0.5
	radius = maxf(radius, extent)
	area = area.grow(-radius)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return false
	for _try: int in 6:
		var pos := Vector3(rng.randf_range(area.position.x, area.end.x), 0.0, rng.randf_range(area.position.y, area.end.y))
		if _try_place_circle(out, placed, make_piece(entry, pos, rng.randf() * TAU, false), radius):
			return true
	return false


func _pick(pool: PackedStringArray, rng: RandomNumberGenerator) -> Dictionary:
	if pool.is_empty():
		return {}
	return catalog.get(StringName(pool[rng.randi() % pool.size()]), {}) as Dictionary


## Pieza en el formato de la ciudad fija, apoyada en el suelo (`WorldGround`).
static func make_piece(entry: Dictionary, pos: Vector3, yaw: float, mirror: bool) -> Dictionary:
	var s: Array = entry["size"] as Array
	return {
		"id": StringName(String(entry["id"])),
		"file": String(entry["file"]),
		"category": StringName(String(entry["category"])),
		"pos": Vector3(pos.x, WorldGround.sample_y(pos.x, pos.z), pos.z),
		"yaw": yaw,
		"mirror": mirror,
		"size": Vector3(float(s[0]), float(s[1]), float(s[2])),
		"collision": WorldCityLayoutLogic.collision_mode(
			StringName(String(entry["category"])), String(entry["family"]), float(s[1])
		),
	}


## Rectángulo XZ de una pieza; con giros que no son de 90° usa el cuadrado que la contiene.
static func piece_rect(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"] as Vector3
	var pos: Vector3 = piece["pos"] as Vector3
	var yaw: float = float(piece["yaw"])
	var c: float = absf(cos(yaw))
	var s: float = absf(sin(yaw))
	var ex: float = size.x * c + size.z * s
	var ez: float = size.x * s + size.z * c
	return Rect2(pos.x - ex * 0.5, pos.z - ez * 0.5, ex, ez)


## Índice id -> entrada del manifest (`{id, family, category, file, size}`).
static func build_catalog(manifest: Array) -> Dictionary:
	var out: Dictionary = {}
	for entry_var: Variant in manifest:
		var entry: Dictionary = entry_var as Dictionary
		out[StringName(String(entry["id"]))] = entry
	return out
