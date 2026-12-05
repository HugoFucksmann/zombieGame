class_name MenuRouter
extends CanvasLayer

## Orquestador agnóstico de ventanas de UI (`CLAUDE.md`: solo depende de `core/`).
## Gestiona apertura exclusiva, chequeo de seguridad, modo de ratón y pausa del árbol.

signal window_opened(window_id: StringName, kind: int)
signal window_closed(window_id: StringName, kind: int)
signal access_denied(window_id: StringName)

enum WindowKind {
	LIVE_OVERLAY = 0,
	FULLSCREEN_SAFE = 1,
	PAUSE_MODAL = 2,
}

var gameplay_active: bool = false

var _entries: Dictionary = {} # window_id -> Dictionary
var _active_id: StringName = &""


func _init() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS


func register_window(
	window_id: StringName,
	control: Control,
	kind: int,
	safety_check: Callable = Callable(),
	on_open: Callable = Callable(),
	on_close: Callable = Callable()
) -> void:
	if control == null:
		return
	control.visible = false
	if control.get_parent() == null:
		add_child(control)
	_entries[window_id] = {
		"id": window_id,
		"node": control,
		"kind": kind,
		"safety_check": safety_check,
		"on_open": on_open,
		"on_close": on_close,
	}


func open_window(window_id: StringName) -> bool:
	if not _entries.has(window_id):
		return false
	if _active_id == window_id:
		var entry_same: Dictionary = _entries[window_id] as Dictionary
		var on_open_same: Callable = entry_same["on_open"] as Callable
		if on_open_same.is_valid():
			on_open_same.call()
		return true

	var entry: Dictionary = _entries[window_id] as Dictionary
	var check: Callable = entry["safety_check"] as Callable
	if check.is_valid() and not bool(check.call()):
		access_denied.emit(window_id)
		return false

	if _active_id != &"":
		close_active()

	var ctrl: Control = entry["node"] as Control
	var kind: int = int(entry["kind"])
	ctrl.visible = true
	_active_id = window_id
	_sync_runtime_state()
	UiChrome.animate_panel_enter(ctrl, null, 0.14)

	var on_open: Callable = entry["on_open"] as Callable
	if on_open.is_valid():
		on_open.call()
	window_opened.emit(window_id, kind)
	return true


func close_window(window_id: StringName) -> void:
	if _active_id != window_id:
		return
	close_active()


func toggle_window(window_id: StringName) -> bool:
	if _active_id == window_id:
		close_active()
		return false
	return open_window(window_id)


func close_active() -> bool:
	if _active_id == &"" or not _entries.has(_active_id):
		return false
	var prev_id: StringName = _active_id
	var entry: Dictionary = _entries[prev_id] as Dictionary
	var ctrl: Control = entry["node"] as Control
	var kind: int = int(entry["kind"])
	if ctrl.has_meta(&"_ui_enter_tween"):
		var prev_tw: Variant = ctrl.get_meta(&"_ui_enter_tween")
		if prev_tw is Tween and is_instance_valid(prev_tw):
			(prev_tw as Tween).kill()
	ctrl.modulate.a = 1.0
	ctrl.visible = false
	_active_id = &""
	_sync_runtime_state()

	var on_close: Callable = entry["on_close"] as Callable
	if on_close.is_valid():
		on_close.call()
	window_closed.emit(prev_id, kind)
	return true


func close_all() -> void:
	if _active_id != &"":
		close_active()
	else:
		_sync_runtime_state()


func is_open(window_id: StringName) -> bool:
	return _active_id == window_id


func has_open_window() -> bool:
	return _active_id != &""


func get_active_window_id() -> StringName:
	return _active_id


func get_active_kind() -> int:
	if _active_id == &"" or not _entries.has(_active_id):
		return -1
	return int((_entries[_active_id] as Dictionary)["kind"])


func _sync_runtime_state() -> void:
	var tree: SceneTree = get_tree()
	if _active_id == &"":
		if tree != null:
			tree.paused = false
		if gameplay_active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	var kind: int = get_active_kind()
	if tree != null:
		tree.paused = (kind == WindowKind.PAUSE_MODAL)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
