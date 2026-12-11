class_name InteriorLayout
extends RefCounted

## Resultado puro del generador: solo datos, sin nodos. Coordenadas LOCALES del interior:
## x/z desde la esquina (0,0), y = nivel * floor_height_m. Nivel 0 = planta baja, -1 = sótano.
##
## levels[nivel] = {
##   level, y, rooms[{id, rect: Rect2i, kind}], grid: PackedInt32Array (id de cuarto por celda, -1 vacío),
##   walls[{axis, line, from, to, ext_a, ext_b, exterior}], doors[{axis, line, at, a, b, entrance}],
##   floor_rects: Array[Rect2i], furniture[...], loot_spots[...], mutant_spots[...]
## }
## walls: axis 0 = corre a lo largo de X en z = line*cell; axis 1 = a lo largo de Z en x = line*cell.
## from/to en celdas. doors.at = celda a lo largo de la pared. b = -1 => puerta al exterior.

var interior_id: StringName = &""
var cell_m: float = 1.5
var floor_height_m: float = 3.0
var grid_size: Vector2i = Vector2i.ZERO
var level_min: int = 0
var level_max: int = 0
var levels: Dictionary = {}
## {from_level, to_level, rect, along_x, dir, low_start, high_start, low_pos, high_pos, width_m, hole, low_cell, landing_cell}
var stairs: Array[Dictionary] = []
## {axis, line, at, side, center, outward, spawn_pos, spawn_yaw, inside_cell}
var entrance: Dictionary = {}
var links: Array[TraversalLink] = []
var surfaces: Array[TraversalSurface] = []


func level_data(level: int) -> Dictionary:
	return levels.get(level, {}) as Dictionary


func level_y(level: int) -> float:
	return float(level) * floor_height_m


func size_m() -> Vector2:
	return Vector2(float(grid_size.x) * cell_m, float(grid_size.y) * cell_m)


func cell_center(cell: Vector2i, level: int) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * cell_m, level_y(level), (float(cell.y) + 0.5) * cell_m)


func debug_ascii(level: int) -> String:
	var data: Dictionary = level_data(level)
	if data.is_empty():
		return ""
	var grid: PackedInt32Array = data["grid"] as PackedInt32Array
	var chars: PackedStringArray = PackedStringArray()
	chars.resize(grid.size())
	for i: int in grid.size():
		chars[i] = char(97 + (grid[i] % 26)) if grid[i] >= 0 else "."
	for st: Dictionary in stairs:
		if int(st["from_level"]) == level or int(st["to_level"]) == level:
			var r: Rect2i = st["rect"] as Rect2i
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					chars[y * grid_size.x + x] = "S"
	for f: Dictionary in data["furniture"] as Array:
		var fr: Rect2i = f["rect"] as Rect2i
		for y: int in range(fr.position.y, fr.end.y):
			for x: int in range(fr.position.x, fr.end.x):
				chars[y * grid_size.x + x] = "L" if bool(f["container"]) else "f"
	for m: Dictionary in data["mutant_spots"] as Array:
		var c: Vector2i = m["cell"] as Vector2i
		chars[c.y * grid_size.x + c.x] = "M"
	var out: String = ""
	for y: int in grid_size.y:
		var line: String = ""
		for x: int in grid_size.x:
			line += chars[y * grid_size.x + x]
		out += line + "\n"
	return out
