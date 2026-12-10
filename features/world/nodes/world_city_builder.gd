class_name WorldCityBuilder
extends RefCounted

## Instancia la ciudad fija (piezas del pack) dentro de los chunks. Sin estado de streaming:
## el servicio de terreno le pide las piezas de cada chunk y la zona reservada para el relleno procedural.

var layout: WorldCityLayoutLogic

var _data: WorldCityData
var _material: StandardMaterial3D
var _scenes: Dictionary = {} # String (archivo) -> PackedScene
var _shapes: Dictionary = {} # String (archivo|espejo) -> Shape3D
var _trunks: Dictionary = {} # String (archivo) -> Dictionary (tronco) o {} si no hay


## Carga el layout y prepara el material de paleta. Sin datos (o deshabilitada) la ciudad queda inactiva.
func setup(data: WorldCityData, chunk_size_m: float) -> void:
	_data = data
	if data == null:
		return
	layout = WorldCityLayoutLogic.load_from_data(data, chunk_size_m)
	_material = StandardMaterial3D.new()
	_material.albedo_texture = data.palette
	_material.albedo_color = data.tint
	_material.roughness = data.roughness
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


## Hay datos de pack cargados (modelos y paleta), aunque la ciudad fija esté desactivada.
func has_pack() -> bool:
	return _data != null


func is_active() -> bool:
	return layout != null


func covers_chunk(coord: Vector2i) -> bool:
	return layout != null and layout.covers_chunk(coord)


func reserved_footprints(coord: Vector2i) -> Array[Dictionary]:
	if layout == null:
		return []
	return layout.reserved_footprints(coord)


## Instancia las piezas del chunk. Cada pieza es un cuerpo estático (si tiene colisión) con el modelo dentro de
## un contenedor propio para poder espejarlo sin escalar el cuerpo.
func build_pieces(chunk_root: Node3D, coord: Vector2i) -> Array[TraversalLink]:
	if layout == null:
		return []
	return build_piece_list(chunk_root, layout.pieces_in_chunk(coord))


## Instancia una lista de piezas ya resueltas (las del layout fijo o las del generador de pueblos).
## Devuelve los enlaces de subida de las piezas que los tienen (rampas de pasarelas).
func build_piece_list(chunk_root: Node3D, pieces: Array) -> Array[TraversalLink]:
	var links: Array[TraversalLink] = []
	if _data == null:
		return links
	for piece_var: Variant in pieces:
		var piece: Dictionary = piece_var as Dictionary
		var file: String = String(piece["file"])
		var inst: Node3D = _instantiate(file)
		if inst == null:
			continue
		_apply_material(inst)
		_apply_cull_range(inst, piece["size"] as Vector3)
		var mirrored: bool = bool(piece["mirror"])
		var holder := Node3D.new()
		if mirrored:
			holder.scale.x = -1.0
		holder.add_child(inst)
		var root: Node3D = _make_piece_root(piece, inst, mirrored)
		root.name = String(piece["id"])
		root.position = piece["pos"] as Vector3
		root.rotation.y = float(piece["yaw"])
		root.add_child(holder)
		chunk_root.add_child(root)
		links.append_array(WorldCityProxyLogic.traversal_links(piece, WorldCityProxyLogic.find_proxy(_data.piece_proxies, StringName(piece["id"]))))
	return links


func _instantiate(file: String) -> Node3D:
	var packed: PackedScene = _scenes.get(file, null) as PackedScene
	if packed == null:
		var path: String = "%s/%s" % [_data.models_dir.trim_suffix("/"), file]
		if not ResourceLoader.exists(path):
			return null
		packed = load(path) as PackedScene
		if packed == null:
			return null
		_scenes[file] = packed
	return packed.instantiate() as Node3D


func _make_piece_root(piece: Dictionary, inst: Node3D, mirrored: bool) -> Node3D:
	var mode: StringName = StringName(piece["collision"])
	if mode == WorldCityLayoutLogic.COLLISION_NONE:
		return Node3D.new()
	if mode == WorldCityLayoutLogic.COLLISION_TRUNK:
		return _make_trunk_body(String(piece["file"]), inst, mirrored)
	var size: Vector3 = piece["size"] as Vector3
	var body := StaticBody3D.new()
	body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	body.collision_mask = 0
	var proxy: WorldCityPieceProxyData = WorldCityProxyLogic.find_proxy(_data.piece_proxies, StringName(piece["id"]))
	var col := CollisionShape3D.new()
	col.shape = _collision_shape(String(piece["file"]), mirrored, inst, size, proxy)
	body.add_child(col)
	if proxy != null:
		_add_proxy_ramps(body, proxy, mirrored)
	if mode == WorldCityLayoutLogic.COLLISION_CLIMBABLE:
		body.add_to_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
		body.set_meta(&"footprint_r", 0.5 * sqrt(size.x * size.x + size.z * size.z) + 1.4)
	else:
		body.add_to_group(EntityTags.GROUP_CITY_STRUCTURE)
	return body


## Cuerpo con un cilindro bajo la copa; los arbustos (sin tronco) no tienen colisión.
func _make_trunk_body(file: String, inst: Node3D, mirrored: bool) -> Node3D:
	var trunk: Dictionary = _trunks.get(file, {}) as Dictionary
	if not _trunks.has(file):
		trunk = WorldMeshCollisionBuilder.find_trunk(inst)
		_trunks[file] = trunk
	if trunk.is_empty():
		return Node3D.new()
	var body := StaticBody3D.new()
	body.collision_layer = EntityTags.LAYER_WORLD_SOLID
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = float(trunk["radius"])
	shape.height = float(trunk["height"])
	var col := CollisionShape3D.new()
	col.shape = shape
	var center: Vector2 = trunk["center"] as Vector2
	col.position = Vector3(-center.x if mirrored else center.x, shape.height * 0.5, center.y)
	body.add_child(col)
	return body


## Colisión con la forma real de la pieza (bordes, voladizos, rampas, pisos elevados), una vez por modelo y
## variante espejada. Usa la forma horneada si existe; las piezas con proxy (recortes) se calculan desde la malla.
func _collision_shape(file: String, mirrored: bool, inst: Node3D, size: Vector3, proxy: WorldCityPieceProxyData) -> Shape3D:
	var key: String = "%s|%d" % [file, 1 if mirrored else 0]
	var cached: Shape3D = _shapes.get(key, null) as Shape3D
	if cached != null:
		return cached
	var faces: PackedVector3Array = PackedVector3Array()
	var baked: ConcavePolygonShape3D = null
	if proxy == null:
		baked = _load_baked(file)
	if baked != null:
		faces = baked.get_faces()
		if mirrored:
			faces = WorldMeshCollisionBuilder.mirror_faces(faces)
	else:
		var carve: Array[AABB] = []
		if proxy != null:
			carve = proxy.carve_boxes
		faces = WorldMeshCollisionBuilder.collect_faces(inst, mirrored, carve)
		if proxy == null:
			faces = WorldMeshCollisionBuilder.drop_small_faces(faces, _data.collision_min_area_m2)
	var shape: Shape3D = WorldMeshCollisionBuilder.shape_from_faces(faces, size)
	_shapes[key] = shape
	return shape


func _load_baked(file: String) -> ConcavePolygonShape3D:
	var path: String = WorldCityLayoutLogic.baked_collision_path(_data.collision_dir, file)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as ConcavePolygonShape3D


## Rampas lisas e invisibles sobre las escaleras (el personaje las sube por física normal, sin lógica vertical).
func _add_proxy_ramps(body: StaticBody3D, proxy: WorldCityPieceProxyData, mirrored: bool) -> void:
	for ramp: WorldCityRampData in proxy.ramps:
		var box: Dictionary = WorldCityProxyLogic.ramp_box(ramp, mirrored)
		var shape := BoxShape3D.new()
		shape.size = box["size"] as Vector3
		var col := CollisionShape3D.new()
		col.shape = shape
		col.transform = box["transform"] as Transform3D
		body.add_child(col)


## Piezas pequeñas dejan de dibujarse lejos del jugador (menos draw calls sin tocar la colisión).
func _apply_cull_range(inst: Node3D, size: Vector3) -> void:
	if _data.small_piece_cull_m <= 0.0 or maxf(size.x, maxf(size.y, size.z)) >= _data.small_piece_max_size_m:
		return
	_set_visibility_end(inst, _data.small_piece_cull_m)


func _set_visibility_end(node: Node, distance_m: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = distance_m
	for child: Node in node.get_children():
		_set_visibility_end(child, distance_m)


func _apply_material(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = _material
	for child: Node in node.get_children():
		_apply_material(child)
