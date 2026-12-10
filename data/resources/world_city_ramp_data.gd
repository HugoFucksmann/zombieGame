class_name WorldCityRampData
extends Resource

## Rampa de colisión invisible sobre una escalera de la ciudad. El modelo conserva sus escalones visuales;
## el cuerpo del personaje sube por esta pendiente lisa (el motor resuelve la altura sin lógica extra).
## Coordenadas locales de la pieza (origen en el centro de su base, Y arriba), sin espejar.

## Extremo bajo, a nivel del suelo.
@export var foot: Vector3 = Vector3.ZERO
## Extremo alto, a la altura del piso al que llega la escalera.
@export var top: Vector3 = Vector3.ZERO
## Ancho caminable (m). Debe caber entre las barandas de la escalera.
@export_range(0.5, 6.0, 0.05) var width: float = 1.0
@export_range(0.1, 1.0, 0.05) var thickness: float = 0.3

@export_group("Enlace de subida")
## Si es true, los mutados usan esta rampa para llegar a objetivos en la plataforma de arriba.
@export var climb_link: bool = false
## Punto de la plataforma de arriba al que se dirigen al terminar la rampa (local, sin espejar).
@export var link_exit: Vector3 = Vector3.ZERO
