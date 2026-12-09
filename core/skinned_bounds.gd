class_name SkinnedBounds
extends RefCounted

## Mide la malla ya deformada por el esqueleto (skinning en CPU). El AABB de reposo no sirve para apoyar
## personajes en el suelo: la pose de una animación desplaza el cuerpo respecto a él.


## Punto más bajo (eje Y) de todas las mallas de `root`, expresado en el espacio local de `root`.
## Devuelve `0.0` si `root` no contiene geometría medible (evita propagar `INF` a posiciones).
static func lowest_y(root: Node3D) -> float:
	var lo: float = INF
	var to_local: Transform3D = root.global_transform.affine_inverse()
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		for si: int in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			if sk == null or mi.skin == null or bones.is_empty() or verts.is_empty():
				for v: Vector3 in verts:
					lo = minf(lo, (to_local * (mi.global_transform * v)).y)
				continue
			var per: int = bones.size() / verts.size()
			var mats: Array[Transform3D] = []
			for bi: int in mi.skin.get_bind_count():
				var bone: int = mi.skin.get_bind_bone(bi)
				if bone < 0:
					bone = sk.find_bone(mi.skin.get_bind_name(bi))
				if bone < 0:
					mats.append(Transform3D.IDENTITY)
					continue
				mats.append(to_local * sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bi))
			for vi: int in verts.size():
				var p := Vector3.ZERO
				var wsum: float = 0.0
				for k: int in per:
					var w: float = weights[vi * per + k]
					if w > 0.0:
						p += (mats[bones[vi * per + k]] * verts[vi]) * w
						wsum += w
				if wsum > 0.0:
					lo = minf(lo, p.y / wsum)
	if is_inf(lo):
		return 0.0
	return lo
