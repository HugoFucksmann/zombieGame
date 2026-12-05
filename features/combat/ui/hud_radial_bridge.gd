class_name HudRadialBridge
extends RefCounted

## Puerta de integración UI entre `WeaponReticleHud`, `HudRadialWheel`, `PlayerCombatController`
## y `HudRadialMenuLogic`. Administra contexto táctico, iconos de armas, captura de ratón y despacho.

signal system_action_requested(action_id: StringName, payload: Variant)

var _owner_hud: CanvasLayer
var _wheel: HudRadialWheel
var _bound_player: PlayerCombatController

var _companions: Array[Dictionary] = []
var _active_order: StringName = EntityTags.ORDER_FOLLOW
var _stash_in_range: bool = false
var _mouse_prev: int = Input.MOUSE_MODE_CAPTURED

var cached_medkits: int = 0
var cached_flashlight: bool = true
var cached_crouching: bool = false


func setup(owner_hud: CanvasLayer, wheel: HudRadialWheel) -> void:
	_owner_hud = owner_hud
	_wheel = wheel
	if _wheel != null:
		_wheel.action_triggered.connect(_on_action_triggered)
		_wheel.open_state_changed.connect(_on_open_state_changed)


func bind_player(player: PlayerCombatController) -> void:
	_bound_player = player


func is_open() -> bool:
	return _wheel != null and _wheel.is_open()


func close() -> void:
	if _wheel != null and _wheel.is_open():
		_wheel.close_wheel(false)


func set_context(
	companions: Array[Dictionary],
	active_order: StringName,
	stash_in_range: bool
) -> void:
	_companions = companions.duplicate(true)
	_active_order = active_order
	_stash_in_range = stash_in_range
	if is_open():
		refresh()


func set_active_order(order_id: StringName) -> void:
	_active_order = order_id


func reset() -> void:
	close()
	_companions.clear()
	_active_order = EntityTags.ORDER_FOLLOW
	_stash_in_range = false


func handle_input(event: InputEvent) -> bool:
	if _wheel == null:
		return false
	if not _wheel.is_open() and event.is_action_pressed(InputActions.RADIAL_WHEEL):
		refresh()
	return _wheel.handle_radial_input(event)


func refresh() -> void:
	if _wheel == null:
		return
	var arsenal: Dictionary = _bound_player.get_radial_arsenal_snapshot() if _bound_player != null else {}
	var categories: Array[Dictionary] = HudRadialMenuLogic.build_categories(
		arsenal,
		_companions,
		_active_order,
		_stash_in_range,
		cached_medkits,
		cached_flashlight,
		cached_crouching
	)
	for cat: Dictionary in categories:
		var items: Array = cat.get("items", []) as Array
		for item_v: Variant in items:
			var item: Dictionary = item_v as Dictionary
			if item.has("weapon_id"):
				var wid := StringName(str(item["weapon_id"]))
				item["icon"] = DarkThemeFactory.get_weapon_icon(wid)
				item.erase("weapon_id")
	_wheel.set_categories_data(categories)


func _on_open_state_changed(open_now: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if open_now:
		_mouse_prev = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _bound_player != null:
			_bound_player.suppress_combat_input_ms(100)
	else:
		if _bound_player != null:
			_bound_player.suppress_combat_input_ms(110)
		call_deferred("_restore_mouse_capture_deferred")


func _restore_mouse_capture_deferred() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var hud_visible: bool = _owner_hud != null and _owner_hud.visible
	if hud_visible and not is_open() and _mouse_prev == Input.MOUSE_MODE_CAPTURED and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_action_triggered(action_id: StringName, payload: Variant) -> void:
	var player_cmd: StringName = HudRadialMenuLogic.map_player_command(action_id)
	if player_cmd != &"":
		if _bound_player != null:
			if player_cmd == &"ranged_slot":
				_bound_player.queue_radial_command(player_cmd, int(payload))
			else:
				_bound_player.queue_radial_command(player_cmd)
		return
	system_action_requested.emit(action_id, payload)
