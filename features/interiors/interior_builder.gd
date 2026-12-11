class_name InteriorBuilder
extends RefCounted

## Convierte un `InteriorLayout` en nodos. Todo lo que falte en el `InteriorCatalog` se dibuja con cajas de color,
## así funciona sin assets. Se construye por "operaciones" (cascarón, escaleras, muebles por planta) para repartir
## el trabajo por presupuesto de frame: `build_level_now` arma una planta ya, `step` avanza el resto.

var _config: InteriorConfig
var _catalog: InteriorCatalog
var _layout: InteriorLayout
var _root: Node3D
var _ops: Array[Dictionary] = []
var _next_op: int = 0
var _level_roots: Dictionary = {}
var _mats: Dictionary = {}


func _init(p_config: InteriorConfig, p_catalog: InteriorCatalog) -> void:
	_config = p_config
	_catalog = p_catalog


func begin(p_layout: InteriorLayout, p_root: Node3D, priority_level: int = 0) -> void:
	_layout = p_layout
	_root = p_root
	_ops.clear()
	_next_op = 0
	var levels: Array[int] = []
	for lv: int in range(_layout.level_min, _layout.level_max + 1):
		levels.append(lv)
		var node := Node3D.new()
		node.name = "Level_%d" % lv
		_root.add_child(node)
		_level_roots[lv] = node
	levels.sort_custom(func(a: int, b: int) -> bool: return absi(a - priority_level) < absi(b - priority_level))
	for lv2: int in levels:
		for phase: StringName in [&"shell", &"stairs", &"furniture"]:
			_ops.append({"level": lv2, "phase": phase, "done": false})


func is_done() -> bool:
	return _next_op >= _ops.size()


func build_level_now(level: int) -> void:
	for op: Dictionary in _ops:
		if int(op["level"]) == level and not bool(op["done"]):
			_run_op(op)


## Avanza operaciones hasta agotar el presupuesto. Devuelve true al terminar todo.
func step(budget_ms: float) -> bool:
	var start_us: int = Time.get_ticks_usec()
	while _next_op < _ops.size():
		var op: Dictionary = _ops[_next_op]
		_next_op += 1
		if not bool(op["done"]):
			_run_op(op)
		if float(Time.get_ticks_usec() - start_us) / 1000.0 >= budget_ms:
			break
	return is_done()


func _run_op(op: Dictionary) -> void:
	op["done"] = true
	var level: int = int(op["level"])
	match op["phase"]:
		&"shell":
			_build_shell(level)
		&"stairs":
			_build_stairs(level)
		&"furniture":
			_build_furniture(level)


# ---------------------------------------------------------------- cascarón

func _build_shell(level: int) -> void:
	var data: Dictionary = _layout.level_data(level)
	var parent: Node3D = _level_roots[level] as Node3D
	var cell: float = _config.cell_m
	var fh: float = _config.floor_height_m
	var t: float = _config.wall_thickness_m
	var st: float = _config.slab_thickness_m
	var ly: float = float(data["y"])
	var body := _new_body("Solids")
	parent.add_child(body)

	# Pisos.
	var floor_mat: Material = _mat(&"floor")
	for r: Rect2i in data["floor_rects"] as Array:
		var size := Vector3(float(r.size.x) * cell, st, float(r.size.y) * cell)
		var center := Vector3((float(r.position.x) + float(r.size.x) * 0.5) * cell, ly - st * 0.5, (float(r.position.y) + float(r.size.y) * 0.5) * cell)
		_add_shape(body, size, center)
		if _catalog != null and _catalog.floor_scene != null:
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					_place_scene(parent, _catalog.floor_scene, Vector3((float(x) + 0.5) * cell, ly, (float(y) + 0.5) * cell), 0.0)
		else:
			_add_box_visual(parent, size, center, floor_mat)
	# Techo de la última planta.
	if level == _layout.level_max:
		var gs: Vector2 = _layout.size_m()
		var rsize := Vector3(gs.x, st, gs.y)
		var rcenter := Vector3(gs.x * 0.5, ly + fh + st * 0.5, gs.y * 0.5)
		_add_shape(body, rsize, rcenter)
		_add_box_visual(parent, rsize, rcenter, floor_mat)

	# Paredes.
	var wall_mat: Material = _mat(&"wall")
	var use_wall_scene: bool = _catalog != null and _catalog.wall_scene != null
	for w: Dictionary in data["walls"] as Array:
		var axis: int = int(w["axis"])
		var line: int = int(w["line"])
		var from_c: int = int(w["from"])
		var to_c: int = int(w["to"])
		var a: float = float(from_c) * cell - (t * 0.5 if bool(w["ext_a"]) else 0.0)
		var b: float = float(to_c) * cell + (t * 0.5 if bool(w["ext_b"]) else 0.0)
		var mid: float = (a + b) * 0.5
		var length: float = b - a
		var size2: Vector3
		var center2: Vector3
		if axis == 0:
			size2 = Vector3(length, fh, t)
			center2 = Vector3(mid, ly + fh * 0.5, float(line) * cell)
		else:
			size2 = Vector3(t, fh, length)
			center2 = Vector3(float(line) * cell, ly + fh * 0.5, mid)
		_add_shape(body, size2, center2)
		if use_wall_scene:
			for at: int in range(from_c, to_c):
				var p: Vector3 = Vector3((float(at) + 0.5) * cell, ly, float(line) * cell) if axis == 0 else Vector3(float(line) * cell, ly, (float(at) + 0.5) * cell)
				_place_scene(parent, _catalog.wall_scene, p, 0.0 if axis == 0 else PI * 0.5)
		else:
			_add_box_visual(parent, size2, center2, wall_mat)

	# Puertas: dintel sobre el hueco (o el módulo de puerta del catálogo).
	var lintel_h: float = fh - _config.door_height_m
	for d: Dictionary in data["doors"] as Array:
		var daxis: int = int(d["axis"])
		var dline: int = int(d["line"])
		var dat: int = int(d["at"])
		var dc: Vector3 = Vector3((float(dat) + 0.5) * cell, ly, float(dline) * cell) if daxis == 0 else Vector3(float(dline) * cell, ly, (float(dat) + 0.5) * cell)
		if _catalog != null and _catalog.door_scene != null:
			_place_scene(parent, _catalog.door_scene, dc, 0.0 if daxis == 0 else PI * 0.5)
		if lintel_h > 0.05:
			var lsize: Vector3 = Vector3(cell, lintel_h, t) if daxis == 0 else Vector3(t, lintel_h, cell)
			var lcenter: Vector3 = dc + Vector3(0.0, _config.door_height_m + lintel_h * 0.5, 0.0)
			_add_shape(body, lsize, lcenter)
			if _catalog == null or _catalog.door_scene == null:
				_add_box_visual(parent, lsize, lcenter, wall_mat)

	# Entrada (planta baja): descansillo afuera para no caer al vacío al salir.
	if level == 0 and not _layout.entrance.is_empty():
		var out_dir: Vector3 = _layout.entrance["outward"] as Vector3
		var door_center: Vector3 = _layout.entrance["center"] as Vector3
		var depth: float = 3.0
		var psize: Vector3 = Vector3(depth, st, cell * 3.0) if absf(out_dir.x) > 0.5 else Vector3(cell * 3.0, st, depth)
		var pcenter: Vector3 = door_center + out_dir * (depth * 0.5 + t * 0.5) + Vector3(0.0, -st * 0.5, 0.0)
		_add_shape(body, psize, pcenter)
		_add_box_visual(parent, psize, pcenter, floor_mat)

	# Luces opcionales por cuarto.
	if _config.room_lights:
		for room: Dictionary in data["rooms"] as Array:
			var rr: Rect2i = room["rect"] as Rect2i
			var light := OmniLight3D.new()
			light.position = Vector3(
				(float(rr.position.x) + float(rr.size.x) * 0.5) * cell, ly + fh - 0.4,
				(float(rr.position.y) + float(rr.size.y) * 0.5) * cell
			)
			light.omni_range = float(maxi(rr.size.x, rr.size.y)) * cell
			light.light_energy = 0.8
			light.shadow_enabled = false
			parent.add_child(light)


# ---------------------------------------------------------------- escaleras

func _build_stairs(level: int) -> void:
	var parent: Node3D = _level_roots[level] as Node3D
	for stair: Dictionary in _layout.stairs:
		if int(stair["from_level"]) != level:
			continue
		var dir: Vector3 = stair["dir"] as Vector3
		var low: Vector3 = stair["low_start"] as Vector3
		var high: Vector3 = stair["high_start"] as Vector3
		var width: float = float(stair["width_m"])
		var run: float = _horizontal_run(low, high)
		var rise: float = high.y - low.y
		var slope_dir: Vector3 = (high - low).normalized()
		var basis: Basis = Basis.looking_at(slope_dir, Vector3.UP)
		var thick: float = 0.2
		var body := _new_body("Stairs")
		parent.add_child(body)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(width, thick, (high - low).length())
		shape.shape = box
		shape.transform = Transform3D(basis, (low + high) * 0.5 - basis.y * (thick * 0.5))
		body.add_child(shape)
		if _catalog != null and _catalog.stair_scene != null:
			_place_scene(parent, _catalog.stair_scene, low, InteriorLayoutLogic.facing_yaw(dir))
		else:
			var steps: int = maxi(2, roundi(rise / 0.2))
			var step_h: float = rise / float(steps)
			var step_run: float = run / float(steps)
			var mat: Material = _mat(&"stairs")
			for i: int in steps:
				var along: float = (float(i) + 0.5) * step_run
				var sy: float = low.y + step_h * float(i + 1) * 0.5
				var pos: Vector3 = Vector3(low.x, 0.0, low.z) + dir * along
				pos.y = sy
				var ssize: Vector3 = Vector3(width, step_h * float(i + 1), step_run) if absf(dir.z) > 0.5 else Vector3(step_run, step_h * float(i + 1), width)
				_add_box_visual(parent, ssize, pos, mat)


func _horizontal_run(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


# ---------------------------------------------------------------- muebles

func _build_furniture(level: int) -> void:
	var data: Dictionary = _layout.level_data(level)
	var parent: Node3D = _level_roots[level] as Node3D
	var holder := Node3D.new()
	holder.name = "Furniture"
	parent.add_child(holder)
	for f: Dictionary in data["furniture"] as Array:
		var id: StringName = f["id"] as StringName
		var fp: Vector2 = f["footprint_m"] as Vector2
		var height: float = float(f["height_m"])
		var pos: Vector3 = f["pos"] as Vector3
		var yaw: float = float(f["yaw"])
		var def: InteriorFurnitureData = _catalog.find_furniture(id) if _catalog != null else null
		var node := Node3D.new()
		node.name = String(id)
		node.position = pos
		node.rotation.y = yaw
		holder.add_child(node)
		if def != null and def.scene != null:
			var inst: Node = def.scene.instantiate()
			if inst != null:
				node.add_child(inst)
		else:
			var mat: Material = _furniture_material(id)
			_add_box_visual(node, Vector3(fp.x * 0.92, height, fp.y * 0.92), Vector3(0.0, height * 0.5, 0.0), mat)
		if def == null or def.auto_collision:
			var body := _new_body("Body")
			node.add_child(body)
			_add_shape(body, Vector3(fp.x * 0.92, height, fp.y * 0.92), Vector3(0.0, height * 0.5, 0.0))
		if _config.debug_labels:
			var label := Label3D.new()
			label.text = String(id)
			label.position = Vector3(0.0, height + 0.3, 0.0)
			label.pixel_size = 0.005
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			node.add_child(label)


# ---------------------------------------------------------------- utilidades

func _new_body(body_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	body.collision_mask = 0
	return body


func _add_shape(body: StaticBody3D, size: Vector3, center: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)


func _add_box_visual(parent: Node3D, size: Vector3, center: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)


func _place_scene(parent: Node3D, scene: PackedScene, pos: Vector3, yaw: float) -> void:
	var inst: Node3D = scene.instantiate() as Node3D
	if inst == null:
		return
	inst.position = pos
	inst.rotation.y = yaw
	parent.add_child(inst)


func _mat(role: StringName) -> Material:
	if _mats.has(role):
		return _mats[role] as Material
	var override: Material = null
	if _catalog != null:
		match role:
			&"wall":
				override = _catalog.wall_material
			&"floor":
				override = _catalog.floor_material
			&"stairs":
				override = _catalog.stair_material
	if override == null:
		var m := StandardMaterial3D.new()
		m.roughness = 0.9
		match role:
			&"wall":
				m.albedo_color = Color(0.64, 0.61, 0.56)
			&"floor":
				m.albedo_color = Color(0.36, 0.33, 0.30)
			_:
				m.albedo_color = Color(0.52, 0.40, 0.30)
		override = m
	_mats[role] = override
	return override


func _furniture_material(id: StringName) -> Material:
	if _catalog != null and _catalog.furniture_material != null:
		return _catalog.furniture_material
	var key: StringName = StringName("furn_" + String(id))
	if _mats.has(key):
		return _mats[key] as Material
	var m := StandardMaterial3D.new()
	m.roughness = 0.8
	m.albedo_color = Color.from_hsv(float(String(id).hash() % 360) / 360.0, 0.35, 0.75)
	_mats[key] = m
	return m
