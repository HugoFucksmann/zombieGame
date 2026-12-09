class_name BaseStructureMeshFactory
extends RefCounted

## Fachada estática que construye la geometría de cada tipo de estructura de base para `BaseStructure3D`.
## Delega en los constructores por familia (`BaseWallMeshBuilder`, `BaseOpeningMeshBuilder`, `BaseHazardMeshBuilder`),
## que comparten mallas y materiales vía `BaseMeshAssets`, conservando nombres y jerarquía de nodos exactos.


static func build_geometry(
	owner_node: Node3D,
	structure_id: StringName,
	piece_data: BasePieceData,
	config_data: BaseConfigData,
	pit_exhausted: bool
) -> Dictionary:
	var ctx: Dictionary = {
		"door_pivot": null,
		"door_leaf_body": null,
		"door_leaf_col": null,
		"pit_exhausted_mesh": null,
		"fire_flames": [] as Array[MeshInstance3D],
		"prompt_label": null,
		"tint_entries": [] as Array[Dictionary],
	}
	if owner_node == null or piece_data == null:
		return ctx

	var cs: float = config_data.cell_size_m if config_data != null else 2.0
	var lh: float = config_data.level_height_m if config_data != null else 2.0
	var h: float = piece_data.height_m if piece_data.height_m > 0.0 else lh

	if piece_data.is_chest:
		return ctx
	if piece_data.is_door:
		BaseOpeningMeshBuilder.build_door(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_fence:
		BaseOpeningMeshBuilder.build_fence(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_half_wall:
		BaseWallMeshBuilder.build_half_wall(owner_node, structure_id, cs, h, ctx)
	elif piece_data.is_pit:
		BaseHazardMeshBuilder.build_pit(owner_node, cs, pit_exhausted, ctx)
	elif piece_data.is_fire_trap:
		BaseHazardMeshBuilder.build_fire_trap(owner_node, structure_id, piece_data, cs, ctx)
	elif piece_data.is_trap:
		BaseHazardMeshBuilder.build_spikes(owner_node, cs, ctx)
	elif piece_data.scaffold_enabled or h >= 3.2:
		BaseWallMeshBuilder.build_high_wall(owner_node, structure_id, piece_data, cs, h, ctx)
	else:
		BaseWallMeshBuilder.build_wall(owner_node, structure_id, cs, h, ctx)

	return ctx
