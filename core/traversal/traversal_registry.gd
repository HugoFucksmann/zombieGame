class_name TraversalRegistry
extends RefCounted

## Enlaces de traversal cargados, agrupados por chunk (se añaden y quitan con el streaming del mundo).

## Clave de "chunk" para enlaces que no pertenecen a un chunk del mundo (la base portátil). Nunca se descarga.
const BASE_KEY: Vector2i = Vector2i(1073741823, 1073741823)

var _by_chunk: Dictionary = {} # Vector2i -> Array[TraversalLink]


func set_chunk_links(coord: Vector2i, links: Array) -> void:
	if links.is_empty():
		_by_chunk.erase(coord)
		return
	_by_chunk[coord] = links.duplicate()


func clear_chunk(coord: Vector2i) -> void:
	_by_chunk.erase(coord)


func clear() -> void:
	_by_chunk.clear()


func is_empty() -> bool:
	return _by_chunk.is_empty()


func link_count() -> int:
	var n: int = 0
	for links_var: Variant in _by_chunk.values():
		n += (links_var as Array).size()
	return n


## Todos los enlaces cargados (para que un planificador elija).
func all_links() -> Array[TraversalLink]:
	var out: Array[TraversalLink] = []
	for links_var: Variant in _by_chunk.values():
		for link_var: Variant in links_var as Array:
			out.append(link_var as TraversalLink)
	return out
