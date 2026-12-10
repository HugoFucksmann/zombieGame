class_name WeaponHoldTemplate
extends Resource

## Plantilla de agarre de una clase de arma (pistola, arma larga, melee de una mano...). Todas las armas de la clase
## se normalizan a la misma plantilla (sockets Grip / OffHand / Muzzle en el .glb, ver tools/blender/), de modo que la
## animación de la clase encaja sin ajustes por arma.

@export var hold_id: StringName = &""
## Si es false la mano izquierda sigue solo la animación (melee de una mano).
@export var two_handed: bool = true
## Giro de la palma de apoyo alrededor del arma: 0 = palma abajo (desde arriba), 180 = palma arriba (desde abajo),
## 90 / -90 = palma hacia un costado.
@export_range(-180.0, 180.0, 1.0) var offhand_roll_deg: float = 0.0
