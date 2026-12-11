class_name TraversalRegistry
extends RefCounted

## Enlaces y superficies elevadas de traversal cargados, agrupados por chunk (se añaden y quitan con el streaming del
## mundo). Ofrece consultas espaciales, la altura de apoyo de un punto y una caché de rutas (`TraversalRouter`).

## Clave de "chunk" para enlaces que no pertenecen a un chunk del mundo (la base portátil). Nunca se descarga.
const BASE_KEY: Vector2i = Vector2i(1073741823, 1073741823)

## Tamaño de celda del índice espacial (m); debe ser mayor que el mayor alcance de consulta habitual.
const CELL_M: float = 16.0

## Subida máxima de un paso sin física (rampa, bordillo) y tolerancia de altura para "estar sobre" una superficie.
const STEP_UP_M: float = 0.8
const ON_SURFACE_TOL_M: float = 1.0
## Margen en planta para dar por dentro de una superficie un punto de su borde (salidas de rampa y escalera).
const SURFACE_EDGE_MARGIN_M: float = 0.4

var _by_chunk: Dictionary = {} # Vector2i -> Array[TraversalLink]
var _surfaces_by_chunk: Dictionary = {} # Vector2i -> Array[TraversalSurface]
var _dirty: bool = false
var _surfaces: Array[TraversalSurface] = []
## Caché de campos de ruta de `TraversalRouter`; se vacía con cualquier cambio de enlaces o superficies.
var route_cache: Dictionary = {}
var _all: Array[TraversalLink] = []
var _ramps: Array[TraversalLink] = []
var _grid: Dictionary = {} # Vector2i (celda) -> Array[TraversalLink], indexado por ambos extremos
## Superficies (por índice en `_surfaces`, en orden creciente) y rampas por cada celda que tocan: las consultas de
## altura de la simulación sin física miran solo la celda del punto en vez de todo lo cargado.
var _surface_grid: Dictionary = {} # Vector2i -> Array[int]
var _ramp_grid: Dictionary = {} # Vector2i -> Array[TraversalLink]


## Sustituye enlaces y superficies de un chunk (lo que publica `EventBus.traversal_changed`).
func set_chunk(coord: Vector2i, links: Array, surfaces: Array) -> void:
	set_chunk_links(coord, links)
	set_chunk_surfaces(coord, surfaces)


func set_chunk_links(coord: Vector2i, links: Array) -> void:
	_dirty = true
	if links.is_empty():
		_by_chunk.erase(coord)
		return
	_by_chunk[coord] = links.duplicate()


func set_chunk_surfaces(coord: Vector2i, surfaces: Array) -> void:
	_dirty = true
	if surfaces.is_empty():
		_surfaces_by_chunk.erase(coord)
		return
	_surfaces_by_chunk[coord] = surfaces.duplicate()


func clear_chunk(coord: Vector2i) -> void:
	var removed_links: bool = _by_chunk.erase(coord)
	var removed_surfaces: bool = _surfaces_by_chunk.erase(coord)
	if removed_links or removed_surfaces:
		_dirty = true


func clear() -> void:
	_by_chunk.clear()
	_surfaces_by_chunk.clear()
	_dirty = true


func is_empty() -> bool:
	return _by_chunk.is_empty() and _surfaces_by_chunk.is_empty()


## Superficies elevadas cargadas. Lista compartida y cacheada: el índice de cada una es su id hasta el próximo cambio.
func surfaces() -> Array[TraversalSurface]:
	_rebuild_if_dirty()
	return _surfaces


## Id (índice en `surfaces()`) de la superficie sobre la que está `pos`, o -1.
func surface_at(pos: Vector3) -> int:
	_rebuild_if_dirty()
	var best: int = -1
	var best_dy: float = ON_SURFACE_TOL_M
	for i: int in _surface_grid.get(_cell(pos.x, pos.z), []) as Array:
		var s: TraversalSurface = _surfaces[i]
		var dy: float = absf(pos.y - s.height())
		if dy <= best_dy and s.contains_xz(pos, SURFACE_EDGE_MARGIN_M):
			best_dy = dy
			best = i
	return best


## Altura del apoyo más alto bajo `pos` alcanzable sin trepar (suelo, rampa o superficie a como mucho `STEP_UP_M` por
## encima). Para la simulación sin física: un registro que camina sube rampas y se mantiene sobre las cubiertas.
func support_height(pos: Vector3, ground_y: float = 0.0) -> float:
	_rebuild_if_dirty()
	var best: float = ground_y
	var limit: float = pos.y + STEP_UP_M
	var cell: Vector2i = _cell(pos.x, pos.z)
	for i: int in _surface_grid.get(cell, []) as Array:
		var s: TraversalSurface = _surfaces[i]
		var h: float = s.height()
		if h > best and h <= limit and s.contains_xz(pos):
			best = h
	for ramp: TraversalLink in _ramp_grid.get(cell, []) as Array:
		var h_r: float = TraversalRouter.ramp_height_at(pos, ramp)
		if h_r > best and h_r <= limit:
			best = h_r
	return best


func link_count() -> int:
	_rebuild_if_dirty()
	return _all.size()


## Todos los enlaces cargados. Lista compartida y cacheada: quien la llame no debe modificarla.
func all_links() -> Array[TraversalLink]:
	_rebuild_if_dirty()
	return _all


## Solo las rampas peatonales (pocas): las usa el seguimiento de rampas sin recorrer vallas y demás cruces.
func ramp_links() -> Array[TraversalLink]:
	_rebuild_if_dirty()
	return _ramps


## Enlaces con algún extremo a menos de ~`radius` m (plano) de `pos`; puede incluir alguno algo más lejano.
## Evita recorrer todos los enlaces del mundo en cada consulta (mutados y jugador consultan cada frame).
func links_near(pos: Vector3, radius: float) -> Array[TraversalLink]:
	_rebuild_if_dirty()
	var out: Array[TraversalLink] = []
	if _all.is_empty():
		return out
	var c0: Vector2i = _cell(pos.x - radius, pos.z - radius)
	var c1: Vector2i = _cell(pos.x + radius, pos.z + radius)
	var seen: Dictionary = {}
	for cx: int in range(c0.x, c1.x + 1):
		for cz: int in range(c0.y, c1.y + 1):
			var bucket: Array = _grid.get(Vector2i(cx, cz), []) as Array
			for link_var: Variant in bucket:
				var link: TraversalLink = link_var as TraversalLink
				var key: int = link.get_instance_id()
				if not seen.has(key):
					seen[key] = true
					out.append(link)
	return out


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(int(floorf(x / CELL_M)), int(floorf(z / CELL_M)))


func _rebuild_if_dirty() -> void:
	if not _dirty:
		return
	_dirty = false
	_all = []
	_ramps = []
	_surfaces = []
	_grid.clear()
	_surface_grid.clear()
	_ramp_grid.clear()
	route_cache.clear()
	for surf_var: Variant in _surfaces_by_chunk.values():
		for s_var: Variant in surf_var as Array:
			var surf: TraversalSurface = s_var as TraversalSurface
			# Radio que cubre la superficie girada más el margen de borde de `surface_at`
			var r: float = surf.half_size.length() + SURFACE_EDGE_MARGIN_M
			_index_area(_surface_grid, surf.center.x - r, surf.center.z - r, surf.center.x + r, surf.center.z + r, _surfaces.size())
			_surfaces.append(surf)
	for links_var: Variant in _by_chunk.values():
		for link_var: Variant in links_var as Array:
			var link: TraversalLink = link_var as TraversalLink
			_all.append(link)
			if link.kind == TraversalLink.Kind.WALK_RAMP:
				_ramps.append(link)
				var w: float = TraversalRouter.RAMP_HALF_WIDTH_M
				_index_area(
					_ramp_grid,
					minf(link.from_pos.x, link.to_pos.x) - w, minf(link.from_pos.z, link.to_pos.z) - w,
					maxf(link.from_pos.x, link.to_pos.x) + w, maxf(link.from_pos.z, link.to_pos.z) + w,
					link
				)
			var ca: Vector2i = _cell(link.from_pos.x, link.from_pos.z)
			var cb: Vector2i = _cell(link.to_pos.x, link.to_pos.z)
			_index(ca, link)
			if cb != ca:
				_index(cb, link)


func _index(cell: Vector2i, link: TraversalLink) -> void:
	if not _grid.has(cell):
		_grid[cell] = []
	(_grid[cell] as Array).append(link)


## Añade `value` a cada celda que toca el rectángulo en planta [min, max].
func _index_area(grid: Dictionary, min_x: float, min_z: float, max_x: float, max_z: float, value: Variant) -> void:
	var c0: Vector2i = _cell(min_x, min_z)
	var c1: Vector2i = _cell(max_x, max_z)
	for cx: int in range(c0.x, c1.x + 1):
		for cz: int in range(c0.y, c1.y + 1):
			var cell := Vector2i(cx, cz)
			if not grid.has(cell):
				grid[cell] = []
			(grid[cell] as Array).append(value)
