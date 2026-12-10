class_name WeaponModelRegistry
extends RefCounted

## Registro de modelos `.glb` que reemplazan al arma procedural de un `weapon_id`.
## `HumanoidRigBuilder` lo consulta al construir las armas de mano/espalda.
##
## Especificación (`Dictionary`): `path` (res://...glb), `length` (m), `grip_t` (0..1, desde atrás),
## `heavy_forward` (melee: la cabeza pesada apunta adelante), `flip` (invierte el sentido detectado)
## y `auto_orient` (endereza por ejes principales un modelo guardado con rotación arbitraria).

static var _overrides: Dictionary = {}
static var _scene_cache: Dictionary = {}


static func set_override(weapon_id: StringName, spec: Dictionary) -> void:
	_overrides[weapon_id] = spec


static func clear_override(weapon_id: StringName) -> void:
	_overrides.erase(weapon_id)


static func clear_all() -> void:
	_overrides.clear()


static func has_override(weapon_id: StringName) -> bool:
	return _overrides.has(weapon_id)


static func get_muzzle_z(weapon_id: StringName) -> float:
	var spec: Dictionary = _overrides.get(weapon_id, {})
	if spec.is_empty():
		return -0.52
	return -WeaponModelFitLogic.muzzle_distance(float(spec.get("length", 0.9)), float(spec.get("grip_t", 0.3)))


## Devuelve el modelo ya orientado y escalado, o `null` si no hay override o no carga.
static func build_for(weapon_id: StringName) -> Node3D:
	var spec: Dictionary = _overrides.get(weapon_id, {})
	return build_model(spec) if not spec.is_empty() else null


static func build_model(spec: Dictionary) -> Node3D:
	var path: String = str(spec.get("path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = _scene_cache.get(path, null) as PackedScene
	if scene == null:
		scene = load(path) as PackedScene
		if scene == null:
			return null
		_scene_cache[path] = scene
	var inst: Node3D = scene.instantiate() as Node3D
	if inst == null:
		return null
	var holder := Node3D.new()
	holder.name = "WeaponModel"
	holder.add_child(inst)  # antes de medir: `measure` usa el padre de `inst` como referencia
	var grip_socket: Node3D = inst.find_child("Grip", true, false) as Node3D
	if grip_socket != null:
		# Modelo normalizado (tools/blender/normalize_weapon.py): origen = agarre, boca a -Z, escala real; sin heurísticas.
		_read_sockets(holder, inst)
		return holder
	if bool(spec.get("auto_orient", false)):
		inst.transform = Transform3D(WeaponModelFitLogic.principal_axes(_collect_points(inst)).transposed(), Vector3.ZERO) * inst.transform
	var bounds: Dictionary = measure(inst)
	if not bool(bounds["valid"]):
		holder.queue_free()
		return null
	holder.transform = WeaponModelFitLogic.compute_fit(
		bounds["aabb"] as AABB,
		bounds["centroid"] as Vector3,
		float(spec.get("length", 0.9)),
		float(spec.get("grip_t", 0.3)),
		bool(spec.get("heavy_forward", false)),
		bool(spec.get("flip", false))
	)
	holder.transform.origin += Vector3(0.0, float(spec.get("grip_drop", 0.0)), 0.0)
	var marker: Node3D = inst.find_child("OffHand", true, false) as Node3D
	if marker != null:
		holder.set_meta("offhand_local", holder.transform * (_relative_to(marker, inst.get_parent()).origin))
	return holder


static func _read_sockets(holder: Node3D, inst: Node3D) -> void:
	holder.set_meta("normalized", true)
	for pair: Array in [["OffHand", "offhand_local"], ["Muzzle", "muzzle_local"]]:
		var socket: Node3D = inst.find_child(String(pair[0]), true, false) as Node3D
		if socket != null:
			holder.set_meta(String(pair[1]), _relative_to(socket, holder).origin)


## Transformación de `node` respecto a `ancestor` (acumulando las transformaciones locales de la cadena).
static func _relative_to(node: Node3D, ancestor: Node) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Vértices (muestreados) de todas las mallas bajo `root`, en el espacio del padre de `root`.
static func _collect_points(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = _relative_transform(root, mi)
		for s: int in mi.mesh.get_surface_count():
			var pts := mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var stride: int = maxi(1, pts.size() / 1500)
			for i: int in range(0, pts.size(), stride):
				out.append(xf * pts[i])
	return out


## AABB y centroide (media de vértices) de todas las mallas bajo `root`, en el espacio de `root`.
static func measure(root: Node3D) -> Dictionary:
	var result := {"valid": false, "aabb": AABB(), "centroid": Vector3.ZERO}
	var sum: Vector3 = Vector3.ZERO
	var count: int = 0
	var box: AABB = AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = _relative_transform(root, mi)
		var part: AABB = xf * mi.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
		for s: int in mi.mesh.get_surface_count():
			var verts: Variant = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if verts == null:
				continue
			var pts: PackedVector3Array = verts as PackedVector3Array
			var stride: int = maxi(1, pts.size() / 2000)
			for i: int in range(0, pts.size(), stride):
				sum += xf * pts[i]
				count += 1
	if count > 0:
		result["valid"] = true
		result["aabb"] = box
		result["centroid"] = sum / float(count)
	return result


## Transformación de `node` en el espacio del padre de `root` (incluye la propia transformación de `root`).
static func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var stop: Node = root.get_parent()
	var cur: Node = node
	while cur != null and cur != stop:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
