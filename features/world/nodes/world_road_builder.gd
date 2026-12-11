class_name WorldRoadBuilder
extends RefCounted

## Dibuja las calles generadas de un chunk: cajas planas por rectángulo (`{kind, rect}` de
## `WorldRoadNetworkLogic.draw_rects`) con alturas escalonadas para que no parpadeen al solaparse
## (tierra < asfalto < línea < acera). El trazado lo calcula `WorldChunkContentLogic`; las piezas las construye
## `WorldCityBuilder`. Sin colisión: el suelo del chunk ya la tiene y el desnivel es de centímetros.

const HEIGHTS: Dictionary = {
	&"dirt": 0.03,
	&"asphalt": 0.06,
	&"line": 0.075,
	&"sidewalk": 0.12,
}

var _mats: Dictionary = {} # StringName -> StandardMaterial3D


func setup(data: WorldGenerationData) -> void:
	_mats.clear()
	if data == null:
		return
	_mats[&"asphalt"] = _mat(data.asphalt_color)
	_mats[&"dirt"] = _mat(data.dirt_road_color)
	_mats[&"line"] = _mat(data.line_color)
	_mats[&"sidewalk"] = _mat(data.sidewalk_color)


func is_ready() -> bool:
	return not _mats.is_empty()


## Calles del chunk en una sola malla (una superficie por material); las piezas las construye quien llama.
func build_roads(chunk_root: Node3D, content: Dictionary) -> void:
	if _mats.is_empty():
		return
	var roads: Array = content.get("roads", []) as Array
	if roads.is_empty():
		return
	var tools: Dictionary = {} # StringName -> SurfaceTool
	for item_var: Variant in roads:
		var item: Dictionary = item_var as Dictionary
		var kind: StringName = item["kind"] as StringName
		if not _mats.has(kind):
			continue
		if not tools.has(kind):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[kind] = st
		_add_slab(tools[kind] as SurfaceTool, item["rect"] as Rect2, float(HEIGHTS.get(kind, 0.05)))
	if tools.is_empty():
		return
	var mesh := ArrayMesh.new()
	for kind: StringName in [&"dirt", &"asphalt", &"line", &"sidewalk"]:
		if tools.has(kind):
			var st: SurfaceTool = tools[kind] as SurfaceTool
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[kind] as Material)
	var inst := MeshInstance3D.new()
	inst.name = "Roads"
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(inst)


## Losa de altura `h` sobre el suelo: cara superior y cuatro laterales (en coordenadas de mundo).
static func _add_slab(st: SurfaceTool, r: Rect2, h: float) -> void:
	var c: Vector2 = r.get_center()
	var y0: float = WorldGround.sample_y(c.x, c.y)
	var y1: float = y0 + h
	var x0: float = r.position.x
	var x1: float = r.end.x
	var z0: float = r.position.y
	var z1: float = r.end.y
	_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP)
	_quad(st, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.BACK)
	_quad(st, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.FORWARD)
	_quad(st, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT)
	_quad(st, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.RIGHT)


## Cuadrilátero a-b-c-d en sentido horario visto desde fuera (cara frontal de Godot).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(normal)
		st.add_vertex(v)


static func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	# Los laterales de las losas son de centímetros: sin descarte de caras se evita revisar su orientación.
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
