class_name SkillTreeSectionData
extends Resource

## Sección modular del árbol compartido de habilidades (centro, anillo, sector de clase o zona).
## Los `.tres` en `res://data/progression/sections/` son la fuente de verdad editable en el Inspector.

enum SectionKind {
	CENTER_RING = 0,
	OUTER_RING = 1,
	CLASS_SECTOR = 2,
	UTILITY_ZONE = 3,
}

@export var section_id: StringName = &""
@export var section_title: String = ""
@export var section_kind: SectionKind = SectionKind.CLASS_SECTOR
@export var label_text: String = ""
@export var label_pos: Vector2 = Vector2.ZERO
@export var nodes: Array[SkillNodeData] = []
