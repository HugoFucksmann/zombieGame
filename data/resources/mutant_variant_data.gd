class_name MutantVariantData
extends Resource

## Variación visual para mutados (ropa, piel, proporciones y accesorios low-poly).

enum AccessoryType {
	NONE = 0,
	BACKPACK = 1,
	CAP = 2,
	VEST = 3,
	SHOULDER_PLATES = 4,
}

@export var variant_id: StringName = &"civilian"
@export var skin_color: Color = Color(0.50, 0.56, 0.44, 1.0)
@export var torso_color: Color = Color(0.32, 0.36, 0.42, 1.0)
@export var pants_color: Color = Color(0.20, 0.22, 0.26, 1.0)
@export var scale_width: float = 1.0
@export var scale_height: float = 1.0
@export var accessory: AccessoryType = AccessoryType.NONE

## Modelo `.glb` rigueado (esqueleto humanoide). Vacío = usa el cuerpo de cajas.
@export_file("*.glb") var model_path: String = ""
