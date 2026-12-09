class_name BaseObstructionInspector
extends RefCounted

## Inspección física de colisión con el mundo para las piezas de base que no son el cofre
## (el cofre usa `BaseChestPlacementInspector`): impide construir sobre rocas, cajas de botín,
## muros del mapa, supervivientes por rescatar u otros sólidos estáticos.
##
## Consulta un volumen (`BoxShape3D`) con el tamaño de la pieza, levemente elevado del suelo y acortado
## en los bordes para no tocar muros vecinos. Ignora estructuras de base (`GROUP_BASE_STRUCTURE`):
## la ocupación entre piezas ya la valida `BaseGridLogic`. Los actores se validan aparte
## (`BasePlacementRulesLogic.would_overlap_actor`).

const GROUND_CLEARANCE_M: float = 0.25
const CELL_FOOTPRINT_RATIO: float = 0.9
const EDGE_LENGTH_RATIO: float = 0.8
const EDGE_THICKNESS_M: float = 0.3
const MIN_BOX_HEIGHT_M: float = 0.3
const MAX_HITS: int = 8
const OBSTRUCTED_REASON: String = "Obstruido por el terreno u objetos del mundo"


## Tamaño y orientación del volumen a inspeccionar. `center` ya incluye la elevación sobre el suelo.
static func compute_footprint(
	world_pos: Vector3,
	p_rot_steps: int,
	piece: BasePieceData,
	cell_size: float
) -> Dictionary:
	var full_height: float = maxf(piece.height_m, GROUND_CLEARANCE_M + MIN_BOX_HEIGHT_M)
	var box_h: float = maxf(MIN_BOX_HEIGHT_M, full_height - GROUND_CLEARANCE_M)
	var center: Vector3 = world_pos + Vector3(0.0, GROUND_CLEARANCE_M + box_h * 0.5, 0.0)
	if not piece.is_edge_piece():
		var side: float = cell_size * CELL_FOOTPRINT_RATIO
		return {"size": Vector3(side, box_h, side), "center": center, "yaw": 0.0}
	var axis: int = int(BasePlacementRulesLogic.normalize_edge(Vector2i.ZERO, p_rot_steps)["edge_axis"])
	var length: float = cell_size * EDGE_LENGTH_RATIO
	if axis == BasePlacementRulesLogic.EDGE_AXIS_X:
		return {"size": Vector3(length, box_h, EDGE_THICKNESS_M), "center": center, "yaw": 0.0}
	return {"size": Vector3(EDGE_THICKNESS_M, box_h, length), "center": center, "yaw": 0.0}


## `true` si algún sólido del mundo (no estructura de base) ocupa el volumen indicado.
static func is_obstructed(hit_colliders: Array) -> bool:
	for collider_var: Variant in hit_colliders:
		var collider := collider_var as Node
		if collider == null:
			continue
		if collider.is_in_group(EntityTags.GROUP_BASE_STRUCTURE):
			continue
		return true
	return false


static func inspect_placement_area(
	space_state: PhysicsDirectSpaceState3D,
	world_pos: Vector3,
	p_rot_steps: int,
	piece: BasePieceData,
	grid: BaseGridLogic,
	exclude_rids: Array[RID] = []
) -> Dictionary:
	if space_state == null or piece == null or piece.is_chest or grid == null or grid.config == null:
		return {"ok": true, "reason": ""}
	var fp: Dictionary = compute_footprint(world_pos, p_rot_steps, piece, grid.config.cell_size_m)
	var box := BoxShape3D.new()
	box.size = fp["size"] as Vector3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, fp["center"] as Vector3)
	q.collision_mask = EntityTags.LAYER_WORLD_SOLID
	q.collide_with_areas = false
	q.exclude = exclude_rids
	var colliders: Array = []
	for hit: Dictionary in space_state.intersect_shape(q, MAX_HITS):
		var c: Variant = hit.get("collider", null)
		if c != null:
			colliders.append(c)
	if is_obstructed(colliders):
		return {"ok": false, "reason": OBSTRUCTED_REASON}
	return {"ok": true, "reason": ""}
