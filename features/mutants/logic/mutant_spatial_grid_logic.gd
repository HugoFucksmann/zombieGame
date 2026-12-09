class_name MutantSpatialGridLogic
extends RefCounted

## Grilla espacial hash 2D O(N) para separación anti-aglomeración (NEAR y MID)
## y cálculo de presión colectiva frente a barricadas bajas.

var cell_size: float = 2.2
var _cells: Dictionary = {} # Vector2i -> Array[MutantRecord]


func rebuild(records: Dictionary, cell_size_value: float = 2.2) -> void:
	_cells.clear()
	cell_size = maxf(0.8, cell_size_value)
	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead:
			continue
		if rec.lod_tier == SimLod.Tier.FAR:
			continue
		if rec.ai_state == MutantStateMachine.AiState.VAULTING:
			continue
		var key: Vector2i = _cell_of(rec.position)
		if not _cells.has(key):
			var bucket: Array[MutantRecord] = [rec]
			_cells[key] = bucket
		else:
			(_cells[key] as Array[MutantRecord]).append(rec)


func query_neighborhood(
	rec: MutantRecord,
	forward_dir: Vector3,
	separation_radius: float,
	crowd_radius: float
) -> Dictionary:
	var sep := Vector3.ZERO
	var behind_crowd_count: int = 0
	var nearby_count: int = 0
	var sep_r: float = maxf(0.2, separation_radius)
	var sep_r_sq: float = sep_r * sep_r
	var crowd_r: float = maxf(sep_r, crowd_radius)
	var crowd_r_sq: float = crowd_r * crowd_r
	var span: int = maxi(1, ceili(crowd_r / cell_size))
	var center_cell: Vector2i = _cell_of(rec.position)

	var fwd_flat := Vector3(forward_dir.x, 0.0, forward_dir.z)
	var has_fwd: bool = fwd_flat.length_squared() > 0.001
	if has_fwd:
		fwd_flat = fwd_flat.normalized()

	for gx: int in range(center_cell.x - span, center_cell.x + span + 1):
		for gz: int in range(center_cell.y - span, center_cell.y + span + 1):
			var bucket_var: Variant = _cells.get(Vector2i(gx, gz), null)
			if bucket_var == null:
				continue
			var bucket: Array[MutantRecord] = bucket_var as Array[MutantRecord]
			for other: MutantRecord in bucket:
				if other == rec or other.mutant_id == rec.mutant_id:
					continue
				var delta := Vector3(rec.position.x - other.position.x, 0.0, rec.position.z - other.position.z)
				var d_sq: float = delta.length_squared()
				if d_sq > crowd_r_sq:
					continue

				nearby_count += 1
				if d_sq < sep_r_sq:
					if d_sq > 0.0001:
						var d: float = sqrt(d_sq)
						var strength: float = (sep_r - d) / sep_r
						sep += (delta / d) * strength
					else:
						# Desempate determinista si dos mutados coinciden exactamente en XZ
						var ang: float = float(posmod(rec.mutant_id.hash(), 360)) * (TAU / 360.0)
						sep += Vector3(cos(ang), 0.0, sin(ang))

				if has_fwd and MutantStateMachine.can_move(other.ai_state):
					var to_other: Vector3 = -delta # de rec hacia other
					var other_dist: float = sqrt(maxf(0.0001, d_sq))
					var to_other_dir: Vector3 = to_other / other_dist
					# Cuenta compañeros detrás o empujando junto a este mutado hacia adelante
					if to_other_dir.dot(fwd_flat) <= 0.35:
						var other_fwd := Vector3(-sin(other.yaw), 0.0, -cos(other.yaw))
						if other_fwd.dot(fwd_flat) >= 0.30:
							behind_crowd_count += 1

	return {
		"separation": sep,
		"behind_crowd_count": behind_crowd_count,
		"nearby_count": nearby_count,
	}


func _cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / cell_size), floori(pos.z / cell_size))
