class_name WorldMeshCollisionBuilder
extends RefCounted

## Construye formas de colisión a partir de las mallas de un modelo instanciado (trimesh fiel a la geometría).

## Transform de `node` relativo a `root` (acumula los transforms de los ancestros hasta `root`).
static func relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Triángulos de todas las mallas bajo `inst`, en su marco local. Con `mirrored` se espeja X e invierte el
## orden de los vértices para conservar las caras hacia afuera. `carve_boxes` (sin espejar) descarta triángulos.
static func collect_faces(inst: Node3D, mirrored: bool, carve_boxes: Array[AABB] = []) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var rel: Transform3D = relative_transform(mi, inst)
			var local_faces: PackedVector3Array = mi.mesh.get_faces()
			for i: int in range(0, local_faces.size() - 2, 3):
				var a: Vector3 = rel * local_faces[i]
				var b: Vector3 = rel * local_faces[i + 1]
				var c: Vector3 = rel * local_faces[i + 2]
				if not carve_boxes.is_empty() and WorldCityProxyLogic.is_carved(a, b, c, carve_boxes, false):
					continue
				if mirrored:
					a.x = -a.x
					b.x = -b.x
					c.x = -c.x
					faces.append_array(PackedVector3Array([a, c, b]))
				else:
					faces.append_array(PackedVector3Array([a, b, c]))
		for child: Node in n.get_children():
			stack.append(child)
	return faces


## Descarta los triángulos de área menor a `min_area_m2` (molduras, ventanas, barandas): conserva paredes y pisos
## y baja el trimesh de decenas de miles de triángulos a cientos.
static func drop_small_faces(faces: PackedVector3Array, min_area_m2: float) -> PackedVector3Array:
	if min_area_m2 <= 0.0:
		return faces
	var out := PackedVector3Array()
	var min_cross: float = min_area_m2 * 2.0
	for i: int in range(0, faces.size() - 2, 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() >= min_cross:
			out.append_array(PackedVector3Array([faces[i], faces[i + 1], faces[i + 2]]))
	return out


## Espeja las caras en X conservando su orientación (invierte el orden de los vértices).
static func mirror_faces(faces: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in range(0, faces.size() - 2, 3):
		var a: Vector3 = faces[i]
		var b: Vector3 = faces[i + 1]
		var c: Vector3 = faces[i + 2]
		a.x = -a.x
		b.x = -b.x
		c.x = -c.x
		out.append_array(PackedVector3Array([a, c, b]))
	return out


## Forma trimesh con las caras dadas; si no hay malla, una caja del tamaño de respaldo.
## Sólido convexo cerrado que envuelve las caras (coches, cajas, barriles): se puede pisar encima y no tiene huecos
## por donde colarse. Los vértices se agrupan a 5 cm para que el casco quede chico.
static func hull_shape(faces: PackedVector3Array, fallback_size: Vector3) -> Shape3D:
	var seen: Dictionary = {}
	var points := PackedVector3Array()
	for v: Vector3 in faces:
		var key: Vector3 = v.snapped(Vector3.ONE * 0.05)
		if not seen.has(key):
			seen[key] = true
			points.append(key)
	if points.size() < 4:
		var box := BoxShape3D.new()
		box.size = fallback_size
		return box
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


static func shape_from_faces(faces: PackedVector3Array, fallback_size: Vector3) -> Shape3D:
	if faces.size() >= 3:
		var concave := ConcavePolygonShape3D.new()
		concave.backface_collision = true
		concave.set_faces(faces)
		return concave
	var box := BoxShape3D.new()
	box.size = fallback_size
	return box


const TRUNK_BAND_M: float = 1.2
const TRUNK_MIN_RADIUS_M: float = 0.2
const TRUNK_MAX_RADIUS_M: float = 0.8
## Más ancho que esto en la base es un arbusto o seto, no un tronco: sin colisión.
const TRUNK_BUSH_RADIUS_M: float = 1.5
const TRUNK_HEIGHT_M: float = 3.0


## Tronco de un árbol: vértices por debajo de `TRUNK_BAND_M` -> `{center: Vector2 (x, z), radius, height}`.
## Vacío si no hay malla o la base es demasiado ancha (arbusto).
static func find_trunk(inst: Node3D) -> Dictionary:
	var low := PackedVector3Array()
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var rel: Transform3D = relative_transform(mi, inst)
			for surface: int in mi.mesh.get_surface_count():
				var arrays: Array = mi.mesh.surface_get_arrays(surface)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				for v: Vector3 in verts:
					var w: Vector3 = rel * v
					if w.y < TRUNK_BAND_M:
						low.append(w)
		for child: Node in n.get_children():
			stack.append(child)
	if low.is_empty():
		return {}
	var center := Vector2.ZERO
	for v: Vector3 in low:
		center += Vector2(v.x, v.z)
	center /= float(low.size())
	var radius: float = 0.0
	for v: Vector3 in low:
		radius = maxf(radius, Vector2(v.x, v.z).distance_to(center))
	if radius > TRUNK_BUSH_RADIUS_M:
		return {}
	return {"center": center, "radius": clampf(radius, TRUNK_MIN_RADIUS_M, TRUNK_MAX_RADIUS_M), "height": TRUNK_HEIGHT_M}
