class_name BaseHazardMeshBuilder
extends RefCounted

## Geometría de trampas (`GROUP_HAZARD_TRAP`): foso, brasero de fuego y pinchos.


static func build_pit(
	owner_node: Node3D,
	cs: float,
	pit_exhausted: bool,
	ctx: Dictionary
) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)

	var rim_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.38, 0.30, 0.22, 1.0))
	var void_mat: StandardMaterial3D = BaseMeshAssets.get_pit_void_mat()
	var inner_wall_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.16, 0.13, 0.11, 1.0))
	var rim_w: float = 0.16
	var outer: float = cs * 0.94
	var half_span: float = outer * 0.5 - rim_w * 0.5

	var z_beam_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(outer, 0.09, rim_w))
	for side_z: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		beam.mesh = z_beam_bm
		beam.position = Vector3(0.0, 0.045, side_z * half_span)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, beam, rim_mat)
		owner_node.add_child(beam)
	var x_beam_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(rim_w, 0.09, outer - rim_w * 2.0))
	for side_x: float in [-1.0, 1.0]:
		var beam := MeshInstance3D.new()
		beam.mesh = x_beam_bm
		beam.position = Vector3(side_x * half_span, 0.045, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, beam, rim_mat)
		owner_node.add_child(beam)

	var hole_span: float = outer - rim_w * 2.0
	var dark_floor := MeshInstance3D.new()
	dark_floor.mesh = BaseMeshAssets.get_box_mesh(Vector3(hole_span, 0.02, hole_span))
	dark_floor.position = Vector3(0.0, 0.015, 0.0)
	dark_floor.material_override = void_mat
	owner_node.add_child(dark_floor)

	# Paredes internas bajas sobre la ilusión oscura para dar lectura de profundidad -2 m
	var iw_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(hole_span, 0.05, 0.06))
	for side_z: float in [-1.0, 1.0]:
		var iw := MeshInstance3D.new()
		iw.mesh = iw_bm
		iw.position = Vector3(0.0, 0.035, side_z * (hole_span * 0.5 - 0.03))
		BaseMeshAssets.assign_tinted_mesh_material(ctx, iw, inner_wall_mat)
		owner_node.add_child(iw)

	# Tablones de colmatado visibles cuando el foso alcanza las 8 caídas
	var exhausted_mesh := Node3D.new()
	exhausted_mesh.name = "PitExhaustedBridge"
	exhausted_mesh.visible = pit_exhausted
	owner_node.add_child(exhausted_mesh)
	ctx["pit_exhausted_mesh"] = exhausted_mesh

	var fill_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.32, 0.28, 0.24, 1.0))
	var plank_bm: BoxMesh = BaseMeshAssets.get_box_mesh(Vector3(hole_span + 0.08, 0.06, 0.24))
	for pz: float in [-0.42, 0.0, 0.42]:
		var plank := MeshInstance3D.new()
		plank.mesh = plank_bm
		plank.position = Vector3(0.0, 0.055, pz)
		plank.rotation_degrees = Vector3(0.0, pz * 14.0, 0.0)
		BaseMeshAssets.assign_tinted_mesh_material(ctx, plank, fill_mat)
		exhausted_mesh.add_child(plank)


static func build_fire_trap(
	owner_node: Node3D,
	structure_id: StringName,
	piece_data: BasePieceData,
	cs: float,
	ctx: Dictionary
) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	var aoe_r: float = piece_data.fire_aoe_radius if piece_data != null else 1.65
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.48)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, aoe_r)

	var pick_area := Area3D.new()
	pick_area.name = "FireTrapPickArea"
	pick_area.collision_layer = EntityTags.LAYER_BALLISTIC_TRANSPARENT
	pick_area.collision_mask = 0
	pick_area.monitoring = false
	pick_area.monitorable = true
	pick_area.set_meta(EntityTags.META_STRUCTURE_REF, structure_id)
	owner_node.add_child(pick_area)

	var pick_col := CollisionShape3D.new()
	var pick_cyl := CylinderShape3D.new()
	pick_cyl.radius = cs * 0.43
	pick_cyl.height = 0.36
	pick_col.shape = pick_cyl
	pick_col.position = Vector3(0.0, 0.18, 0.0)
	pick_area.add_child(pick_col)

	var iron_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.22, 0.20, 0.20, 1.0), 0.78, 0.52)
	var ember_mat: StandardMaterial3D = BaseMeshAssets.get_fire_ember_mat()
	var flame_mat: StandardMaterial3D = BaseMeshAssets.get_fire_flame_mat()

	var ring := MeshInstance3D.new()
	ring.mesh = BaseMeshAssets.get_cylinder_mesh(cs * 0.36, cs * 0.42, 0.14, 12)
	ring.position = Vector3(0.0, 0.07, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, ring, iron_mat)
	owner_node.add_child(ring)

	var ember_bed := MeshInstance3D.new()
	ember_bed.mesh = BaseMeshAssets.get_cylinder_mesh(cs * 0.31, cs * 0.31, 0.06, 12)
	ember_bed.position = Vector3(0.0, 0.13, 0.0)
	ember_bed.material_override = ember_mat
	owner_node.add_child(ember_bed)

	var flame_mesh: CylinderMesh = BaseMeshAssets.get_cylinder_mesh(0.02, 0.14, 0.34, 6)
	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.28, 0.0),
		Vector3(-0.24, 0.24, -0.18),
		Vector3(0.24, 0.24, -0.16),
		Vector3(0.0, 0.24, 0.25),
	]
	var flames: Array[MeshInstance3D] = ctx["fire_flames"] as Array[MeshInstance3D]
	for off: Vector3 in offsets:
		var fl := MeshInstance3D.new()
		fl.mesh = flame_mesh
		fl.position = off
		fl.material_override = flame_mat
		owner_node.add_child(fl)
		flames.append(fl)


static func build_spikes(owner_node: Node3D, cs: float, ctx: Dictionary) -> void:
	owner_node.add_to_group(EntityTags.GROUP_HAZARD_TRAP)
	owner_node.set_meta(EntityTags.META_HAZARD_HALF_EXTENT, cs * 0.47)
	owner_node.set_meta(EntityTags.META_HAZARD_RADIUS, cs * 0.65)
	var base_mat: StandardMaterial3D = BaseMeshAssets.make_wood_mat(Color(0.36, 0.28, 0.22, 1.0))
	var spike_mat: StandardMaterial3D = BaseMeshAssets.make_metal_mat(Color(0.58, 0.60, 0.62, 1.0), 0.80, 0.36)

	var base_plate := MeshInstance3D.new()
	base_plate.mesh = BaseMeshAssets.get_box_mesh(Vector3(cs * 0.90, 0.08, cs * 0.90))
	base_plate.position = Vector3(0.0, 0.04, 0.0)
	BaseMeshAssets.assign_tinted_mesh_material(ctx, base_plate, base_mat)
	owner_node.add_child(base_plate)

	var spike_mesh: CylinderMesh = BaseMeshAssets.get_cylinder_mesh(0.012, 0.050, 0.38, 6)
	var span: float = cs * 0.28
	var offsets: Array[float] = [-span, 0.0, span]
	for ox: float in offsets:
		for oz: float in offsets:
			var sp := MeshInstance3D.new()
			sp.mesh = spike_mesh
			sp.position = Vector3(ox, 0.22, oz)
			sp.rotation_degrees = Vector3(12.0 if oz < 0.0 else -12.0, 0.0, 10.0 if ox > 0.0 else -10.0)
			BaseMeshAssets.assign_tinted_mesh_material(ctx, sp, spike_mat)
			owner_node.add_child(sp)
