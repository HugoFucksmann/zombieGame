class_name WeaponModelSpec
extends Resource

## Cómo colocar un modelo `.glb` de arma en la mano (datos editables en el Inspector).
## Se convierte a la especificación de `WeaponModelRegistry` / `WeaponModelFitLogic`, que detectan solos los ejes
## del modelo (eje largo = cañón/hoja, siguiente = arriba); los flags solo corrigen lo que sale al revés.

@export_file("*.glb") var model_path: String = ""
## Largo final del arma en metros (de culata a boca, o de mango a punta).
@export_range(0.05, 3.0, 0.01) var length_m: float = 0.8
## Punto de agarre a lo largo del arma: 0 = culata/extremo del mango, 1 = boca/punta.
@export_range(0.0, 1.0, 0.01) var grip_t: float = 0.3
## Solo melee: la cabeza pesada (hacha, martillo) apunta hacia adelante.
@export var heavy_forward: bool = false
## Invierte el sentido del cañón/punta si el autodetectado queda al revés.
@export var flip: bool = false
## Alinea el modelo con sus ejes principales (PCA) antes de medirlo: para modelos guardados con rotación arbitraria.
@export var auto_orient: bool = false


func to_registry_spec() -> Dictionary:
	return {
		"path": model_path,
		"length": length_m,
		"grip_t": grip_t,
		"heavy_forward": heavy_forward,
		"flip": flip,
		"auto_orient": auto_orient,
	}
