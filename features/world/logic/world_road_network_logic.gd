class_name WorldRoadNetworkLogic
extends RefCounted

## Red de calles del generador sobre la cuadrícula de nodos en el centro de cada chunk.
## - Tramo horizontal H(i, j): del nodo (i, j) al (i+1, j), en z = (j + 0.5)·S. Vertical V(i, j): de (i, j) a (i, j+1).
## - Avenidas: una de cada `arterial_every_lines` líneas en la ciudad; en el campo (temas `wilderness`) solo una
##   de cada dos de ellas sigue como carretera, así el campo no queda cuadriculado.
## - Calles locales: cada distrito decide por línea si la tiene (`street_density` de su tema), así su trama es
##   coherente y cambia en el borde con el distrito vecino. Sin `allow_dead_ends` se quitan los tramos que no
##   conectan por un extremo.
## - Nada se dibuja dentro de las zonas fijas (los tramos se recortan en su borde).
## Lógica pura: devuelve datos de tramos y rectángulos de dibujo en coordenadas de mundo.

const AXIS_H: StringName = &"h"
const AXIS_V: StringName = &"v"
const KIND_ASPHALT: StringName = &"asphalt"
const KIND_DIRT: StringName = &"dirt"
const KIND_SIDEWALK: StringName = &"sidewalk"
const KIND_LINE: StringName = &"line"
const DASH_LENGTH_M: float = 2.4
const DASH_GAP_M: float = 3.6

var districts: WorldDistrictLogic
var data: WorldGenerationData
var size_m: float = 64.0
var world_seed: int = 0
var _edge_cache: Dictionary = {} # "h|i|j" -> Dictionary
var _raw_cache: Dictionary = {}
var _alive_cache: Dictionary = {}
var _arterial_offset: Vector2i = Vector2i.ZERO


func _init(p_districts: WorldDistrictLogic) -> void:
	districts = p_districts
	data = p_districts.data
	size_m = p_districts.chunk_size_m
	world_seed = p_districts.world_seed
	var every: int = maxi(1, data.arterial_every_lines)
	_arterial_offset = Vector2i(
		WorldDistrictLogic.hash2(world_seed, 41, Vector2i.ZERO) % every,
		WorldDistrictLogic.hash2(world_seed, 42, Vector2i.ZERO) % every
	)


func node_pos(i: int, j: int) -> Vector3:
	var x: float = (float(i) + 0.5) * size_m
	var z: float = (float(j) + 0.5) * size_m
	return Vector3(x, WorldGround.sample_y(x, z), z)


## ¿La línea es avenida? Líneas H se indexan por j (fila), V por i (columna).
func is_arterial_line(axis: StringName, index: int) -> bool:
	var every: int = maxi(1, data.arterial_every_lines)
	var off: int = _arterial_offset.y if axis == AXIS_H else _arterial_offset.x
	return posmod(index - off, every) == 0


## Carretera: una de cada dos avenidas, la única que cruza el campo.
func is_highway_line(axis: StringName, index: int) -> bool:
	var every: int = maxi(1, data.arterial_every_lines) * 2
	var off: int = _arterial_offset.y if axis == AXIS_H else _arterial_offset.x
	return posmod(index - off, every) == 0


static func is_rural(theme: WorldDistrictThemeData) -> bool:
	return theme != null and theme.zone_class == "wilderness"


## ¿El tramo es vía principal (existe siempre)? Avenida en ciudad, carretera en el campo.
func is_main_road(axis: StringName, index: int, theme: WorldDistrictThemeData) -> bool:
	if not is_arterial_line(axis, index):
		return false
	return not is_rural(theme) or is_highway_line(axis, index)


func _mid(axis: StringName, i: int, j: int) -> Vector2:
	var a: Vector3 = node_pos(i, j)
	return Vector2(a.x + size_m * 0.5, a.z) if axis == AXIS_H else Vector2(a.x, a.z + size_m * 0.5)


## Existencia del tramo sin podar calles sin salida.
func raw_exists(axis: StringName, i: int, j: int) -> bool:
	var key: String = "%s|%d|%d" % [axis, i, j]
	if _raw_cache.has(key):
		return bool(_raw_cache[key])
	var line_index: int = j if axis == AXIS_H else i
	var exists: bool = false
	var a: Vector3 = node_pos(i, j)
	var b: Vector3 = node_pos(i + 1, j) if axis == AXIS_H else node_pos(i, j + 1)
	var seg := Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(b.x - a.x), absf(b.z - a.z)))
	var m: Vector2 = _mid(axis, i, j)
	var cell: Vector2i = districts.district_at(m.x, m.y)
	var theme: WorldDistrictThemeData = districts.district_theme(cell)
	if _segment_fully_fixed(seg):
		exists = false
	elif is_main_road(axis, line_index, theme):
		exists = true
	else:
		if theme != null:
			var salt: int = 51 if axis == AXIS_H else 52
			var roll: float = WorldDistrictLogic.unit(WorldDistrictLogic.hash2(world_seed, salt * 1000 + line_index, cell))
			exists = roll < theme.street_density
	_raw_cache[key] = exists
	return exists


func _segment_fully_fixed(seg: Rect2) -> bool:
	for r: Rect2 in districts.fixed_rects:
		# Un tramo es un segmento recto y la zona es convexa: dentro si lo están sus dos extremos.
		if r.has_point(seg.position) and r.has_point(seg.end):
			return true
	return false


## Niveles de poda de calles sin salida: quitar un tramo puede dejar sin salida al vecino, así que la poda se
## propaga hasta esta profundidad (las cadenas más largas que esto son rarísimas con calles por línea).
const PRUNE_DEPTH: int = 4


## ¿Sigue el tramo tras `depth` niveles de poda? Un tramo local de un tema sin calles sin salida necesita, en cada
## extremo, otro tramo que siga tras `depth - 1` niveles.
func _alive(axis: StringName, i: int, j: int, depth: int) -> bool:
	if not raw_exists(axis, i, j):
		return false
	if depth <= 0:
		return true
	var key: String = "%s|%d|%d|%d" % [axis, i, j, depth]
	if _alive_cache.has(key):
		return bool(_alive_cache[key])
	var m: Vector2 = _mid(axis, i, j)
	var theme: WorldDistrictThemeData = districts.theme_at(m.x, m.y)
	var alive: bool = true
	if not is_main_road(axis, j if axis == AXIS_H else i, theme) and (theme == null or not theme.allow_dead_ends):
		var ni: int = i + 1 if axis == AXIS_H else i
		var nj: int = j if axis == AXIS_H else j + 1
		alive = _node_supported(i, j, axis, i, j, depth - 1) and _node_supported(ni, nj, axis, i, j, depth - 1)
	_alive_cache[key] = alive
	return alive


## ¿Llega al nodo (ni, nj) otro tramo, distinto de (axis, i, j), que siga tras `depth` niveles de poda?
func _node_supported(ni: int, nj: int, axis: StringName, i: int, j: int, depth: int) -> bool:
	for e: Array in [[AXIS_H, ni, nj], [AXIS_H, ni - 1, nj], [AXIS_V, ni, nj], [AXIS_V, ni, nj - 1]]:
		if e[0] == axis and int(e[1]) == i and int(e[2]) == j:
			continue
		if _alive(e[0] as StringName, int(e[1]), int(e[2]), depth):
			return true
	return false


## Datos del tramo: {exists, arterial, width, sidewalk, surface, theme, a, b, axis}.
func edge(axis: StringName, i: int, j: int) -> Dictionary:
	var key: String = "%s|%d|%d" % [axis, i, j]
	if _edge_cache.has(key):
		return _edge_cache[key] as Dictionary
	var a: Vector3 = node_pos(i, j)
	var b: Vector3 = node_pos(i + 1, j) if axis == AXIS_H else node_pos(i, j + 1)
	var m: Vector2 = _mid(axis, i, j)
	var theme: WorldDistrictThemeData = districts.theme_at(m.x, m.y)
	var arterial: bool = is_main_road(axis, j if axis == AXIS_H else i, theme)
	var exists: bool = _alive(axis, i, j, PRUNE_DEPTH)
	var dirt: bool = theme != null and theme.road_surface == "dirt"
	var width: float = data.local_width_m
	var surface: StringName = KIND_ASPHALT
	if arterial:
		# En el campo la carretera es más estrecha que una avenida, pero de asfalto.
		width = data.local_width_m if is_rural(theme) else data.arterial_width_m
	elif dirt:
		width = data.country_width_m
		surface = KIND_DIRT
	elif is_rural(theme):
		width = data.country_width_m
	var info: Dictionary = {
		"exists": exists,
		"arterial": arterial,
		"width": width,
		"sidewalk": exists and surface == KIND_ASPHALT and theme != null and theme.sidewalks,
		"surface": surface,
		"theme": theme.id if theme != null else &"",
		"a": a,
		"b": b,
		"axis": axis,
	}
	_edge_cache[key] = info
	return info


## Medio ancho ocupado por un tramo (calzada + acera), 0 si no existe.
func edge_half_extent(e: Dictionary) -> float:
	if not bool(e["exists"]):
		return 0.0
	return float(e["width"]) * 0.5 + (data.sidewalk_width_m if bool(e["sidewalk"]) else 0.0)


## Espacio a dejar libre en un nodo para los tramos de un eje: el mayor medio ancho de los cruces.
func node_clearance(i: int, j: int, cross_axis: StringName) -> float:
	var out: float = 0.0
	if cross_axis == AXIS_V:
		out = maxf(edge_half_extent(edge(AXIS_V, i, j)), edge_half_extent(edge(AXIS_V, i, j - 1)))
	else:
		out = maxf(edge_half_extent(edge(AXIS_H, i, j)), edge_half_extent(edge(AXIS_H, i - 1, j)))
	return out


## Tramos que tocan el chunk (H de su fila, V de su columna).
func edges_for_chunk(coord: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in [coord.x - 1, coord.x]:
		var h: Dictionary = edge(AXIS_H, i, coord.y)
		if bool(h["exists"]):
			out.append(h.merged({"i": i, "j": coord.y}))
	for j: int in [coord.y - 1, coord.y]:
		var v: Dictionary = edge(AXIS_V, coord.x, j)
		if bool(v["exists"]):
			out.append(v.merged({"i": coord.x, "j": j}))
	return out


## Rectángulos de dibujo (`{kind, rect}`) de las calles que tocan `clip`, recortados a él y fuera de las zonas fijas.
func draw_rects(coord: Vector2i, clip: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in edges_for_chunk(coord):
		for item: Dictionary in _edge_rects(e):
			var r: Rect2 = item["rect"] as Rect2
			for piece: Rect2 in _subtract_fixed(r.intersection(clip) if r.intersects(clip) else Rect2()):
				if piece.size.x > 0.05 and piece.size.y > 0.05:
					out.append({"kind": item["kind"], "rect": piece})
	return out


func _edge_rects(e: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var axis: StringName = e["axis"] as StringName
	var i: int = int(e["i"])
	var j: int = int(e["j"])
	var a: Vector3 = e["a"] as Vector3
	var b: Vector3 = e["b"] as Vector3
	var w: float = float(e["width"])
	var along_h: bool = axis == AXIS_H
	var cross_axis: StringName = AXIS_V if along_h else AXIS_H
	var ni: int = i + 1 if along_h else i
	var nj: int = j if along_h else j + 1
	var clear_a: float = node_clearance(i, j, cross_axis)
	var clear_b: float = node_clearance(ni, nj, cross_axis)
	var s0: float = a.x if along_h else a.z
	var s1: float = b.x if along_h else b.z
	var c: float = a.z if along_h else a.x
	# Calzada: de nodo a nodo, más medio ancho de cruce para cerrar la esquina.
	out.append({"kind": e["surface"], "rect": _axis_rect(along_h, s0 - clear_a, s1 + clear_b, c - w * 0.5, c + w * 0.5)})
	if bool(e["sidewalk"]):
		var sw: float = data.sidewalk_width_m
		for side: float in [-1.0, 1.0]:
			var inner: float = c + side * w * 0.5
			var outer: float = c + side * (w * 0.5 + sw)
			out.append({"kind": KIND_SIDEWALK, "rect": _axis_rect(along_h, s0 + clear_a, s1 - clear_b, minf(inner, outer), maxf(inner, outer))})
	if e["surface"] == KIND_ASPHALT and w >= 6.5:
		var t: float = s0 + maxf(clear_a, 1.0) + DASH_GAP_M * 0.5
		while t + DASH_LENGTH_M <= s1 - maxf(clear_b, 1.0):
			out.append({"kind": KIND_LINE, "rect": _axis_rect(along_h, t, t + DASH_LENGTH_M, c - 0.09, c + 0.09)})
			t += DASH_LENGTH_M + DASH_GAP_M
	return out


static func _axis_rect(along_h: bool, s0: float, s1: float, c0: float, c1: float) -> Rect2:
	if along_h:
		return Rect2(s0, c0, s1 - s0, c1 - c0)
	return Rect2(c0, s0, c1 - c0, s1 - s0)


## Parte de `r` fuera de las zonas fijas (cada zona puede partirla en hasta 4 trozos).
func _subtract_fixed(r: Rect2) -> Array[Rect2]:
	var parts: Array[Rect2] = []
	if r.get_area() > 0.0:
		parts.append(r)
	for z: Rect2 in districts.fixed_rects:
		var next: Array[Rect2] = []
		for p: Rect2 in parts:
			next.append_array(subtract_rect(p, z))
		parts = next
	return parts


## `r` menos `hole`: hasta 4 rectángulos.
static func subtract_rect(r: Rect2, hole: Rect2) -> Array[Rect2]:
	if not r.intersects(hole):
		return [r]
	var out: Array[Rect2] = []
	var h: Rect2 = r.intersection(hole)
	if h.position.y > r.position.y:
		out.append(Rect2(r.position.x, r.position.y, r.size.x, h.position.y - r.position.y))
	if h.end.y < r.end.y:
		out.append(Rect2(r.position.x, h.end.y, r.size.x, r.end.y - h.end.y))
	if h.position.x > r.position.x:
		out.append(Rect2(r.position.x, h.position.y, h.position.x - r.position.x, h.size.y))
	if h.end.x < r.end.x:
		out.append(Rect2(h.end.x, h.position.y, r.end.x - h.end.x, h.size.y))
	return out
