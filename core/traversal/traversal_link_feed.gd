class_name TraversalLinkFeed
extends RefCounted

## Mantiene un `TraversalRegistry` al día escuchando `EventBus` (enlaces publicados por chunk y descarga de chunks).
## Cada consumidor (mutados, jugador, compañeros) crea el suyo y lo enlaza a su registro; no se conocen entre sí.

var _registry: TraversalRegistry = null
var _bound: Array[Array] = []


func bind(registry: TraversalRegistry) -> void:
	unbind()
	_registry = registry
	_bound = SignalBinder.bind([
		[EventBus.traversal_links_changed, _on_links_changed],
		[EventBus.world_chunk_unloaded, _on_chunk_unloaded],
		[EventBus.world_state_reset, _on_state_reset],
	])


func unbind() -> void:
	SignalBinder.unbind(_bound)
	_bound.clear()


func _on_links_changed(coord: Vector2i, links: Array) -> void:
	if _registry != null:
		_registry.set_chunk_links(coord, links)


func _on_chunk_unloaded(coord: Vector2i) -> void:
	if _registry != null:
		_registry.clear_chunk(coord)


func _on_state_reset() -> void:
	if _registry != null:
		_registry.clear()
