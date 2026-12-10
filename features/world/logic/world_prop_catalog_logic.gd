class_name WorldPropCatalogLogic
extends RefCounted

## Catálogo de piezas de mundo: a cada tipo de obstáculo le asigna uno o varios modelos 3D.
## Un tipo sin modelos (o con rutas que no existen) se dibuja con la forma de prueba (cajas) del servicio de terreno.
## Para reemplazar un marcador por el asset final basta con cambiar/añadir su ruta en `MODELS`.

const MODELS: Dictionary = {
	&"wall:concrete": [
		"res://assets/models_v4/barrera_cerca/concrete_barrier_hq_warning.glb",
		"res://assets/models_v4/barrera_cerca/street_barrier_-_5mb.glb",
		"res://assets/models_v4/barrera_cerca/brocken_pubg_barrier.glb",
	],
	&"wall:rust": [
		"res://assets/models_v4/prop/psx_shipping_container.glb",
	],
	&"fence": [
		"res://assets/models_v4/barrera_cerca/simple_chainlink_fence.glb",
		"res://assets/models_v4/barrera_cerca/damaged_chainlink_fence.glb",
	],
	&"barricade": [
		"res://assets/models_v4/barrera_cerca/free_barricade.glb",
	],
	&"vehicle": [
		"res://assets/models_v4/vehiculo/2017_volkswagen_polo_sedan.glb",
		"res://assets/models_v4/vehiculo/lexus_is300200.glb",
		"res://assets/models_v4/vehiculo_destruido/destroyed_car.glb",
	],
}


## Clave del catálogo para un obstáculo (los muros se distinguen por material).
static func prop_key(kind: StringName, material_kind: StringName) -> StringName:
	if kind == &"wall":
		return &"wall:rust" if material_kind == &"rust" else &"wall:concrete"
	return kind


## Rutas candidatas de una clave (vacío si no hay modelos: se usa el marcador).
static func model_paths(key: StringName) -> Array[String]:
	var out: Array[String] = []
	for p: Variant in MODELS.get(key, []):
		out.append(String(p))
	return out


## Elige una variante de forma determinista a partir del id de la pieza (no consume números aleatorios del chunk).
static func pick_model_path(key: StringName, piece_id: StringName) -> String:
	var paths: Array[String] = model_paths(key)
	if paths.is_empty():
		return ""
	return paths[absi(String(piece_id).hash()) % paths.size()]
