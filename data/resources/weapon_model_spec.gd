class_name WeaponModelSpec
extends Resource

## Cómo colocar un modelo `.glb` de arma en la mano (datos editables en el Inspector).
## Se convierte a la especificación de `WeaponModelRegistry` / `WeaponModelFitLogic`, que detectan solos los ejes
## del modelo (eje largo = cañón/hoja, siguiente = arriba); los flags solo corrigen lo que sale al revés.

@export_file("*.glb") var model_path: String = ""
## Plantilla de agarre de la clase (pistola, arma larga...). Con un .glb normalizado (sockets Grip/OffHand/Muzzle)
## sustituye a los campos de ajuste manual de más abajo.
@export var hold: WeaponHoldTemplate
## Largo final del arma en metros (de culata a boca, o de mango a punta).
@export_range(0.05, 3.0, 0.01) var length_m: float = 0.8
## Punto de agarre a lo largo del arma: 0 = culata/extremo del mango, 1 = boca/punta.
@export_range(0.0, 1.0, 0.01) var grip_t: float = 0.3
## Solo melee: la cabeza pesada (hacha, martillo) apunta hacia adelante.
@export var heavy_forward: bool = false
## Invierte el sentido del cañón/punta si el autodetectado queda al revés.
@export var flip: bool = false
## Dónde apoya la mano izquierda (IK): 0 = culata, 1 = boca; -1 = automático (45% del tramo entre agarre y boca).
## También se puede marcar en el .glb con un empty llamado `OffHand`, que tiene prioridad.
@export_range(-1.0, 1.0, 0.01) var offhand_t: float = -1.0
## Desplazamiento vertical de la mano de apoyo respecto al eje del arma (m; negativo = por debajo).
@export_range(-0.2, 0.2, 0.005) var offhand_drop: float = -0.03
## Desplazamiento lateral de la mano de apoyo (m; negativo = hacia la izquierda del arma).
@export_range(-0.2, 0.2, 0.005) var offhand_side: float = 0.0
## Giro de la palma de apoyo alrededor del arma: 0 = palma abajo (agarre desde arriba), 180 = palma arriba (desde abajo),
## 90 / -90 = palma hacia un costado.
@export_range(-180.0, 180.0, 1.0) var offhand_roll_deg: float = 0.0
## Sube el arma respecto a la mano derecha (m): los modelos se centran en altura por su caja, y en una pistola la
## empuñadura queda por debajo de ese centro. Con el valor correcto la empuñadura cae en la palma.
@export_range(-0.2, 0.2, 0.005) var grip_drop: float = 0.0
## Si es false la mano izquierda sigue solo la animación (armas de una mano).
@export var two_handed: bool = true
## Alinea el modelo con sus ejes principales (PCA) antes de medirlo: para modelos guardados con rotación arbitraria.
@export var auto_orient: bool = false


## Punto de apoyo de la mano izquierda en el espacio del arma (agarre en el origen, boca hacia -Z).
func offhand_local() -> Vector3:
	var t: float = offhand_t if offhand_t >= 0.0 else grip_t + (1.0 - grip_t) * 0.45
	return Vector3(offhand_side, offhand_drop + grip_drop, -(t - grip_t) * length_m)


## Giro de la palma de apoyo: de la plantilla si existe, si no el valor manual (legado).
func effective_offhand_roll() -> float:
	return hold.offhand_roll_deg if hold != null else offhand_roll_deg


func effective_two_handed() -> bool:
	return hold.two_handed if hold != null else two_handed


func to_registry_spec() -> Dictionary:
	return {
		"path": model_path,
		"length": length_m,
		"grip_t": grip_t,
		"heavy_forward": heavy_forward,
		"flip": flip,
		"auto_orient": auto_orient,
		"grip_drop": grip_drop,
	}
