class_name MedicineData
extends Resource

## Definición de suministro médico almacenable en la grilla del inventario.
## Cubre al menos 3 tipos: Venda (2x1), Analgésico (1x2) y Botiquín (2x2).

@export var item_id: StringName = &"med_bandage"
@export var display_name: String = "Venda Estéril"
@export_multiline var description: String = "Curación rápida de heridas leves."
@export var grid_size: Vector2i = Vector2i(2, 1)
@export var max_stack: int = 3
@export var heal_amount: float = 20.0
@export var supports_medic_aura: bool = false
