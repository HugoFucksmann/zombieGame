class_name CombatEventBinder
extends RefCounted

## Utilidad interna de features/combat/ para registrar y desconectar señales de EventBus
## sin repetir bloques is_connected/disconnect en cada nodo de servicio o UI.


static func bind(bindings: Array[Array]) -> Array[Array]:
	var bound: Array[Array] = []
	for pair: Array in bindings:
		if pair.size() < 2:
			continue
		var sig: Signal = pair[0] as Signal
		var cb: Callable = pair[1] as Callable
		var target_obj: Object = sig.get_object()
		if target_obj == null or not is_instance_valid(target_obj) or not cb.is_valid():
			continue
		if not sig.is_connected(cb):
			sig.connect(cb)
		bound.append([sig, cb])
	return bound


static func unbind(bound_bindings: Array[Array]) -> void:
	for pair: Array in bound_bindings:
		if pair.size() < 2:
			continue
		var sig: Signal = pair[0] as Signal
		var cb: Callable = pair[1] as Callable
		var target_obj: Object = sig.get_object()
		if target_obj != null and is_instance_valid(target_obj) and sig.is_connected(cb):
			sig.disconnect(cb)
