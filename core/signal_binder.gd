class_name SignalBinder
extends RefCounted

## Utilidad compartida para conectar y desconectar lotes de señales (`[Signal, Callable]`)
## sin repetir comprobaciones `is_connected` / `disconnect` ni filtrar instancias liberadas.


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
