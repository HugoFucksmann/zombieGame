class_name WorldTownBuilder
extends RefCounted

## Construye los pueblos generados por semilla: genera el trazado de cada chunk con `WorldTownGeneratorLogic`,
## dibuja las calles (asfalto y línea central) y delega las piezas en `WorldCityBuilder`.

const ROAD_THICKNESS_M: float = 0.06
const DASH_LENGTH_M: float = 2.4
const DASH_GAP_M: float = 3.6
const DASH_WIDTH_M: float = 0.18

var _data: WorldTownData
var _pieces: WorldCityBuilder
var _catalog: Dictionary = {}
var _asphalt_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D


func setup(town: WorldTownData, piece_builder: WorldCityBuilder) -> void:
	_data = town
	_pieces = piece_builder
	if town == null or not town.enabled or piece_builder == null or not piece_builder.has_pack():
		return
	if not FileAccess.file_exists(town.manifest_path):
		return
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(town.manifest_path))
	if not (manifest is Array):
		return
	_catalog = WorldTownGeneratorLogic.build_catalog(manifest as Array)
	_asphalt_mat = StandardMaterial3D.new()
	_asphalt_mat.albedo_color = town.asphalt_color
	_asphalt_mat.roughness = 1.0
	_line_mat = StandardMaterial3D.new()
	_line_mat.albedo_color = town.line_color
	_line_mat.roughness = 1.0


func is_active() -> bool:
	return not _catalog.is_empty()


## Trazado del chunk (calles, piezas, círculos reservados); vacío si la zona no es urbana.
func generate(coord: Vector2i, origin: Vector3, chunk_size_m: float, zone_id: StringName, world_seed: int) -> Dictionary:
	if not is_active():
		return {"pieces": [], "streets": [], "footprints": []}
	return WorldTownGeneratorLogic.generate_chunk(coord, origin, chunk_size_m, zone_id, world_seed, _data, _catalog)


func build_chunk(chunk_root: Node3D, generated: Dictionary) -> Array[TraversalLink]:
	for street_var: Variant in generated["streets"] as Array:
		_build_street(chunk_root, street_var as Dictionary)
	return _pieces.build_piece_list(chunk_root, generated["pieces"] as Array)


func _build_street(chunk_root: Node3D, street: Dictionary) -> void:
	var a: Vector3 = street["a"] as Vector3
	var b: Vector3 = street["b"] as Vector3
	var width: float = float(street["width"])
	var length: float = a.distance_to(b)
	var along_x: bool = StringName(street["axis"]) == WorldTownGeneratorLogic.AXIS_X
	var root := Node3D.new()
	root.name = "Street_%s" % String(street["axis"])
	root.position = (a + b) * 0.5
	root.rotation.y = 0.0 if along_x else PI * 0.5
	chunk_root.add_child(root)
	root.add_child(_box(Vector3(length, ROAD_THICKNESS_M, width), Vector3(0.0, ROAD_THICKNESS_M * 0.5, 0.0), _asphalt_mat))
	var skip: float = width * 0.5 + 1.5
	var t: float = -length * 0.5 + DASH_GAP_M
	while t + DASH_LENGTH_M < length * 0.5 - 1.0:
		var mid: float = t + DASH_LENGTH_M * 0.5
		if absf(mid) > skip:
			root.add_child(_box(
				Vector3(DASH_LENGTH_M, 0.02, DASH_WIDTH_M),
				Vector3(mid, ROAD_THICKNESS_M + 0.01, 0.0),
				_line_mat
			))
		t += DASH_LENGTH_M + DASH_GAP_M


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst
