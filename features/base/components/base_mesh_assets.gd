class_name BaseMeshAssets
extends RefCounted

## Cachés compartidas de mallas (`BoxMesh`, `CylinderMesh`) y materiales (`StandardMaterial3D`) de las
## estructuras de base, más utilidades comunes para etiquetar cuerpos físicos y registrar tintes de daño.

static var _shared_box_meshes: Dictionary = {} # Vector3i -> BoxMesh
static var _shared_cyl_meshes: Dictionary = {} # Vector4i -> CylinderMesh
static var _shared_materials: Dictionary = {} # String -> StandardMaterial3D


static func tag_structure_body(
	body: StaticBody3D,
	structure_id: StringName,
	obstacle_kind: StringName = EntityTags.OBSTACLE_KIND_WALL,
	p_collision_layer: int = EntityTags.LAYER_WORLD_SOLID,
	is_high_obstacle: bool = true,
	is_climbable: bool = false
) -> void:
	body.collision_layer = p_collision_layer
	body.collision_mask = 0
	body.add_to_group(EntityTags.GROUP_BASE_STRUCTURE)
	if is_high_obstacle:
		body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
	if is_climbable:
		body.add_to_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE)
	body.set_meta(EntityTags.META_ENTITY_ID, structure_id)
	body.set_meta(EntityTags.META_OBSTACLE_KIND, obstacle_kind)


static func assign_tinted_mesh_material(
	ctx: Dictionary,
	mesh_inst: MeshInstance3D,
	shared_mat: StandardMaterial3D
) -> void:
	mesh_inst.material_override = shared_mat
	var tint_entries: Array[Dictionary] = ctx["tint_entries"] as Array[Dictionary]
	tint_entries.append({
		"mesh": mesh_inst,
		"shared_mat": shared_mat,
		"unique_mat": null,
		"base_color": shared_mat.albedo_color,
	})


static func get_box_mesh(size: Vector3) -> BoxMesh:
	var key := Vector3i(roundi(size.x * 1000.0), roundi(size.y * 1000.0), roundi(size.z * 1000.0))
	if _shared_box_meshes.has(key):
		return _shared_box_meshes[key] as BoxMesh
	var bm := BoxMesh.new()
	bm.size = size
	_shared_box_meshes[key] = bm
	return bm


static func get_cylinder_mesh(top_r: float, bot_r: float, height: float, segs: int) -> CylinderMesh:
	var key := Vector4i(roundi(top_r * 1000.0), roundi(bot_r * 1000.0), roundi(height * 1000.0), segs)
	if _shared_cyl_meshes.has(key):
		return _shared_cyl_meshes[key] as CylinderMesh
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = height
	cm.radial_segments = segs
	_shared_cyl_meshes[key] = cm
	return cm


static func make_wood_mat(tint: Color) -> StandardMaterial3D:
	var key: String = "wood|%d" % tint.to_rgba32()
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	m.albedo_color = tint
	m.roughness = 0.88
	_shared_materials[key] = m
	return m


static func make_metal_mat(tint: Color, metallic: float = 0.65, roughness: float = 0.48) -> StandardMaterial3D:
	var key: String = "metal|%d|%d|%d" % [tint.to_rgba32(), roundi(metallic * 100.0), roundi(roughness * 100.0)]
	if _shared_materials.has(key):
		return _shared_materials[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	m.albedo_color = tint
	m.metallic = metallic
	m.roughness = roughness
	_shared_materials[key] = m
	return m


static func get_pit_void_mat() -> StandardMaterial3D:
	if _shared_materials.has("pit_void"):
		return _shared_materials["pit_void"] as StandardMaterial3D
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.03, 0.03, 0.035, 1.0)
	void_mat.roughness = 1.0
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_materials["pit_void"] = void_mat
	return void_mat


static func get_fire_ember_mat() -> StandardMaterial3D:
	if _shared_materials.has("fire_ember"):
		return _shared_materials["fire_ember"] as StandardMaterial3D
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.95, 0.34, 0.08, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.08, 1.0)
	ember_mat.emission_energy_multiplier = 2.0
	_shared_materials["fire_ember"] = ember_mat
	return ember_mat


static func get_fire_flame_mat() -> StandardMaterial3D:
	if _shared_materials.has("fire_flame"):
		return _shared_materials["fire_flame"] as StandardMaterial3D
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.56, 0.12, 0.78)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.48, 0.10, 1.0)
	flame_mat.emission_energy_multiplier = 2.4
	_shared_materials["fire_flame"] = flame_mat
	return flame_mat


static func create_prompt_label(text: String, pos: Vector3) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.outline_size = 8
	lbl.modulate = Color(0.94, 0.86, 0.58, 1.0)
	lbl.visible = false
	return lbl
