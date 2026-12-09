class_name AssetTestItemPlacer
extends RefCounted

## Utilidades de presentación para la escena de prueba de assets: medir, ubicar, rotular y
## darle colisión a cada modelo exhibido.


static func merged_aabb(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root.get_parent():
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var box: AABB = xf * mi.mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


## `item`: {path, stem, node, aabb, scale, yaw, footprint}. `pos` es el centro de la base en el suelo.
static func place_item(parent: Node3D, item: Dictionary, pos: Vector3, collide: bool, lift: float) -> void:
	var model: Node3D = item["node"] as Node3D
	var aabb: AABB = item["aabb"] as AABB
	var s: float = float(item["scale"])
	var footprint: Vector3 = item["footprint"] as Vector3
	var root: Node3D
	if collide and footprint.y > 0.05:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		if footprint.y >= 1.0:
			body.add_to_group(EntityTags.GROUP_HIGH_OBSTACLE)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = footprint
		col.shape = shape
		col.position = Vector3(0.0, footprint.y * 0.5, 0.0)
		body.add_child(col)
		root = body
	else:
		root = Node3D.new()
	root.name = str(item["stem"]).left(40)
	root.position = pos + Vector3(0.0, lift, 0.0)
	root.rotation.y = float(item["yaw"])
	parent.add_child(root)
	root.add_child(model)
	model.scale = Vector3.ONE * s
	var c: Vector3 = aabb.get_center()
	model.position = -Vector3(c.x, aabb.position.y, c.z) * s
	var size_text: String = "%.1f×%.1f×%.1f m" % [footprint.x, footprint.y, footprint.z]
	add_label(root, "%s\n%s  ·  %.1f MB" % [str(item["stem"]).left(34), size_text, _file_mb(str(item["path"]))],
		Vector3(0.0, footprint.y + 0.35, 0.0))


static func add_label(parent: Node3D, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 40
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.outline_size = 10
	label.position = pos
	parent.add_child(label)


static func add_zone_title(parent: Node3D, title: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = title
	label.font_size = 160
	label.pixel_size = 0.02
	label.modulate = Color(1.0, 0.85, 0.4)
	label.outline_size = 24
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos + Vector3(0.0, 5.0, 0.0)
	parent.add_child(label)


static func add_table(parent: Node3D, center: Vector3, width: float, depth: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = center + Vector3(0.0, 0.45, 0.0)
	parent.add_child(body)
	var size := Vector3(width, 0.9, depth)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.26, 0.2, 0.15)
	mat.roughness = 0.9
	mesh.material_override = mat
	body.add_child(mesh)


static func _file_mb(path: String) -> float:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0.0
	return float(f.get_length()) / 1048576.0
