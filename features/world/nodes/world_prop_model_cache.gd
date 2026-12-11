class_name WorldPropModelCache
extends RefCounted

## Caché de modelos de obstáculos del mundo (coches, vallas, barreras): cada `.glb` se lee del disco una sola vez,
## en segundo plano si hace falta, y se guarda junto a su caja (AABB) para ajustarlo sin recorrer el modelo cada vez.
## Mantiene la referencia al `PackedScene`, así descargar todos los chunks que lo usan no obliga a releerlo.

enum State { LOADING, READY, FAILED }

var _entries: Dictionary = {} # String (ruta) -> {"scene": PackedScene, "bounds": AABB}
var _pending: Dictionary = {} # String (ruta) -> true
var _failed: Dictionary = {} # String (ruta) -> true


## Pide el modelo en segundo plano si aún no está cargado ni pedido.
func request(path: String) -> void:
	if path == "" or _entries.has(path) or _pending.has(path) or _failed.has(path):
		return
	if not ResourceLoader.exists(path):
		_failed[path] = true
		return
	if ResourceLoader.load_threaded_request(path, "PackedScene", true) == OK:
		_pending[path] = true
	else:
		_failed[path] = true


## Estado del modelo; recoge la carga en segundo plano si ya terminó.
func poll(path: String) -> State:
	if _entries.has(path):
		return State.READY
	if _failed.has(path) or path == "":
		return State.FAILED
	if not _pending.has(path):
		return State.LOADING
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return State.LOADING
	_pending.erase(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_store(path, ResourceLoader.load_threaded_get(path) as PackedScene)
	else:
		_failed[path] = true
	return State.READY if _entries.has(path) else State.FAILED


## Carga ya (bloqueando) un modelo; para chunks junto al jugador o sin jugador. false si no existe o falla.
func load_now(path: String) -> bool:
	if _entries.has(path):
		return true
	if path == "" or _failed.has(path):
		return false
	if _pending.has(path):
		_pending.erase(path)
		_store(path, ResourceLoader.load_threaded_get(path) as PackedScene)
	elif ResourceLoader.exists(path):
		_store(path, load(path) as PackedScene)
	if not _entries.has(path):
		_failed[path] = true
	return _entries.has(path)


## Instancia de un modelo ya listo y su caja local; {} si no está en caché.
func instantiate(path: String) -> Dictionary:
	if not _entries.has(path):
		return {}
	var entry: Dictionary = _entries[path] as Dictionary
	var inst: Node3D = (entry["scene"] as PackedScene).instantiate() as Node3D
	if inst == null:
		return {}
	return {"node": inst, "bounds": entry["bounds"] as AABB}


## Recoge las cargas pendientes (espera a que terminen) y vacía la caché: una carga en segundo plano sin recoger
## queda viva en el cargador de recursos al cerrar la escena.
func release() -> void:
	for path_var: Variant in _pending.keys():
		ResourceLoader.load_threaded_get(String(path_var))
	_pending.clear()
	_entries.clear()
	_failed.clear()


func _store(path: String, packed: PackedScene) -> void:
	if packed == null:
		return
	var probe: Node3D = packed.instantiate() as Node3D
	if probe == null:
		return
	_entries[path] = {"scene": packed, "bounds": model_bounds(probe)}
	probe.free()


## Caja que envuelve todas las mallas del modelo, en el espacio de su raíz.
static func model_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var rel: Transform3D = WorldMeshCollisionBuilder.relative_transform(mi, root)
			var box: AABB = rel * mi.get_aabb()
			result = box if first else result.merge(box)
			first = false
		for c: Node in n.get_children():
			stack.append(c)
	return result
