class_name HitStop
extends RefCounted

## Pausa de impacto: congela casi el juego unos milisegundos al conectar un golpe para que se sienta el peso.
## Usa `Engine.time_scale` (solo partida local; con multijugador habrá que hacerlo por cliente/visual).
## Una pausa nueva durante otra la alarga, nunca la acorta.

const SLOW_SCALE: float = 0.06

static var _until_ms: int = 0
static var _active: bool = false
static var _tree: SceneTree


static func trigger(tree: SceneTree, duration_sec: float) -> void:
	if tree == null or duration_sec <= 0.0:
		return
	var until: int = Time.get_ticks_msec() + int(duration_sec * 1000.0)
	if _active and until <= _until_ms:
		return
	_until_ms = until
	_tree = tree
	if not _active:
		_active = true
		Engine.time_scale = SLOW_SCALE
		_schedule(duration_sec)


## Temporizador en tiempo real (ignora la escala de tiempo); si una pausa posterior alargó el final, se reprograma
## para el resto en vez de depender de que otro temporizador llegue justo a tiempo.
static func _schedule(sec: float) -> void:
	if _tree == null:
		cancel()
		return
	_tree.create_timer(maxf(0.001, sec), true, false, true).timeout.connect(_on_timeout, CONNECT_ONE_SHOT)


static func _on_timeout() -> void:
	if not _active:
		return
	var remaining_ms: int = _until_ms - Time.get_ticks_msec()
	if remaining_ms > 1:
		_schedule(float(remaining_ms) / 1000.0)
		return
	cancel()


static func is_active() -> bool:
	return _active


## Restaura la escala de tiempo (al salir de la partida o cambiar de escena).
static func cancel() -> void:
	_active = false
	_until_ms = 0
	Engine.time_scale = 1.0
