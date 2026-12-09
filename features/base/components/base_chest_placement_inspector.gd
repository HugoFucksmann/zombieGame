class_name BaseChestPlacementInspector
extends RefCounted

## Inspección física (raycast + volumen libre) del terreno donde se despliega un objeto 3D como el cofre de base.

const CHEST_INSPECT_HALF_X: float = 0.68
const CHEST_INSPECT_HALF_Z: float = 0.44
const CHEST_INSPECT_BOX_SIZE: Vector3 = Vector3(1.38, 0.80, 0.90)
const CHEST_GROUND_NORMAL_MIN_Y: float = 0.88
const CHEST_GROUND_HEIGHT_TOL_M: float = 0.18


static func inspect_placement_area(
	space_state: PhysicsDirectSpaceState3D,
	world_pos: Vector3,
	p_rot_steps: int,
	piece: BasePieceData,
	_grid: BaseGridLogic,
	exclude_rids: Array[RID] = []
) -> Dictionary:
	if space_state == null or piece == null or not piece.is_chest:
		return {"ok": true, "reason": ""}

	var yaw: float = BasePlacementRulesLogic.rot_steps_to_yaw(p_rot_steps)
	var basis_rot := Basis(Vector3.UP, yaw)
	var sample_offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(-CHEST_INSPECT_HALF_X, 0.0, -CHEST_INSPECT_HALF_Z),
		Vector3(CHEST_INSPECT_HALF_X, 0.0, -CHEST_INSPECT_HALF_Z),
		Vector3(-CHEST_INSPECT_HALF_X, 0.0, CHEST_INSPECT_HALF_Z),
		Vector3(CHEST_INSPECT_HALF_X, 0.0, CHEST_INSPECT_HALF_Z),
	]
	var floor_rids: Array[RID] = exclude_rids.duplicate()
	for offset: Vector3 in sample_offsets:
		var wp: Vector3 = world_pos + basis_rot * offset
		var ray_q := PhysicsRayQueryParameters3D.create(
			wp + Vector3(0.0, 0.65, 0.0),
			wp + Vector3(0.0, -0.45, 0.0),
			EntityTags.MASK_ACTOR_MOVE_ENV
		)
		ray_q.exclude = exclude_rids
		var g_res: Dictionary = space_state.intersect_ray(ray_q)
		if g_res.is_empty():
			return {"ok": false, "reason": "El terreno no tiene soporte para el cofre"}
		var g_pos: Vector3 = g_res.get("position", Vector3.ZERO) as Vector3
		var g_norm: Vector3 = g_res.get("normal", Vector3.UP) as Vector3
		if g_norm.y < CHEST_GROUND_NORMAL_MIN_Y or absf(g_pos.y - world_pos.y) > CHEST_GROUND_HEIGHT_TOL_M:
			return {"ok": false, "reason": "El terreno no es plano o está obstruido"}
		var g_rid_var: Variant = g_res.get("rid", RID())
		if g_rid_var is RID:
			var g_rid: RID = g_rid_var as RID
			if g_rid.is_valid() and not floor_rids.has(g_rid):
				floor_rids.append(g_rid)

	var box := BoxShape3D.new()
	box.size = CHEST_INSPECT_BOX_SIZE
	var shape_q := PhysicsShapeQueryParameters3D.new()
	shape_q.shape = box
	shape_q.transform = Transform3D(basis_rot, world_pos + Vector3(0.0, 0.52, 0.0))
	shape_q.collision_mask = EntityTags.MASK_ACTOR_MOVE_ENV
	shape_q.collide_with_areas = false
	shape_q.exclude = floor_rids
	var hits: Array[Dictionary] = space_state.intersect_shape(shape_q, 4)
	if not hits.is_empty():
		return {"ok": false, "reason": "Zona obstruida para colocar el cofre"}
	return {"ok": true, "reason": ""}
