class_name CombatSceneUtils
extends RefCounted

## Utilidades compartidas de consulta en escena para servicios de combate (`features/combat/`).


static func find_actor_by_id(
	tree: SceneTree,
	entity_id: StringName,
	groups: Array[StringName]
) -> Node3D:
	if tree == null or entity_id == &"":
		return null
	for grp: StringName in groups:
		for n: Node in tree.get_nodes_in_group(grp):
			var n3 := n as Node3D
			if n3 != null and n3.has_meta(EntityTags.META_ENTITY_ID) and n3.get_meta(EntityTags.META_ENTITY_ID) == entity_id:
				return n3
	return null
