class_name MutantWallFace
extends RefCounted

## Cara de un muro contra la que se forma una pila de mutados: dónde está su pie, hacia dónde mira (lado de los
## atacantes), su altura y dónde se cae del otro lado. Dato puro; lo construye quien conoce el muro (base o sonda).

## Identificador estable de la cara (el mismo cada tick mientras el muro exista).
var key: String = ""
## Pie del muro en el lado de los atacantes, a ras de suelo y en el centro de la cara.
var foot: Vector3 = Vector3.ZERO
## Normal en planta hacia los atacantes y tangente a lo largo de la cara.
var normal: Vector3 = Vector3.FORWARD
var tangent: Vector3 = Vector3.RIGHT
var ground_y: float = 0.0
var top_y: float = 2.0
## Punto de aterrizaje del otro lado.
var landing: Vector3 = Vector3.ZERO
var width: float = 2.0


static func make(face_key: String, face_foot: Vector3, face_normal: Vector3, face_top_y: float, face_landing: Vector3, face_width: float = 2.0) -> MutantWallFace:
	var f := MutantWallFace.new()
	f.key = face_key
	f.foot = face_foot
	f.normal = Vector3(face_normal.x, 0.0, face_normal.z).normalized()
	f.tangent = Vector3(-f.normal.z, 0.0, f.normal.x)
	f.ground_y = face_foot.y
	f.top_y = face_top_y
	f.landing = face_landing
	f.width = face_width
	return f


## Cara de un tramo de muro de la base (arista del grafo de navegación) vista desde `side`.
static func from_base_edge(nav: BaseNavGraphLogic, edge: Dictionary, side: int, face_key: String) -> MutantWallFace:
	var ground: float = nav.base_center.y + 0.05
	var center: Vector3 = nav.edge_to_world(edge, ground)
	var n: Vector3
	if int(edge["edge_axis"]) == 0:
		n = Vector3(0.0, 0.0, -1.0 if side < 0 else 1.0)
	else:
		n = Vector3(-1.0 if side < 0 else 1.0, 0.0, 0.0)
	var top: float = nav.base_center.y + float(edge["height_m"])
	return make(face_key, center + n * 0.2, n, top, nav.compute_crossing_landing(center + n * 0.5, edge, side), nav.cell_size_m)


func height() -> float:
	return top_y - ground_y


## Punto del borde superior del muro, en el lado de los atacantes, a `offset` m del centro de la cara.
func top_point(offset: float = 0.0) -> Vector3:
	return Vector3(foot.x, top_y, foot.z) + tangent * offset
