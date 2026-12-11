class_name TraversalLinkFeed
extends RefCounted

## Mantiene un `TraversalRegistry` al día escuchando `EventBus` (enlaces y superficies publicados por chunk y descarga de chunks).
## Cada consumidor (mutados, jugador, compañeros) crea el suyo y lo enlaza a su registro; no se conocen entre sí.

var _registry: TraversalRegistry = null
var _bound: Array[Array] = []
## Si es false, descarta los enlaces `survivors_only` (los mutados nunca los usan y no deben pagar por recorrerlos:
## la ciudad publica miles, uno por lado de cada coche o caja).
var _include_survivor_only: bool = true


func bind(registry: TraversalRegistry, include_survivor_only: bool = true) -> void:
	unbind()
	_registry = registry
	_include_survivor_only = include_survivor_only
	_bound = SignalBinder.bind([
		[EventBus.traversal_changed, _on_changed],
		[EventBus.world_chunk_unloaded, _on_chunk_unloaded],
		[EventBus.world_state_reset, _on_state_reset],
	])


func unbind() -> void:
	SignalBinder.unbind(_bound)
	_bound.clear()


func _on_changed(coord: Vector2i, links: Array, surfaces: Array) -> void:
	if _registry == null:
		return
	if _include_survivor_only:
		_registry.set_chunk(coord, links, surfaces)
		return
	var kept: Array = []
	for link: TraversalLink in links:
		if not link.survivors_only:
			kept.append(link)
	_registry.set_chunk(coord, kept, surfaces)


func _on_chunk_unloaded(coord: Vector2i) -> void:
	if _registry != null:
		_registry.clear_chunk(coord)


func _on_state_reset() -> void:
	if _registry != null:
		_registry.clear()
