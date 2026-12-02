class_name AmmoTypeData
extends Resource

## Tipo de munición único por categoría de arma a distancia.
## Ocupa 1x1 en la grilla y se apila hasta max_stack.

@export var item_id: StringName = &"ammo_pistol"
@export var display_name: String = "Munición 9mm"
@export var weapon_category: int = RangedWeaponData.WeaponCategory.PISTOL
@export var grid_size: Vector2i = Vector2i(1, 1)
@export var max_stack: int = 45
@export_multiline var description: String = "Munición para armas a distancia."
