extends Node
## Arranca el sandbox real, camina hasta la mesa de armas, equipa un arma de cada tipo con la tecla E y guarda capturas.
## godot --path . res://tools/shot_weapon_table.tscn -- <carpeta>
var _out: String = ""

func _ready() -> void:
	_out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(_out)
	_run()

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, n])

func _find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix):
		return node as Button
	for c: Node in node.get_children():
		var f: Button = _find_button(c, prefix)
		if f != null:
			return f
	return null

func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.1)
	ev = InputEventAction.new()
	ev.action = action
	ev.pressed = false
	Input.parse_input_event(ev)

func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await _wait(0.1)
	ev = InputEventKey.new()
	ev.keycode = code
	ev.pressed = false
	Input.parse_input_event(ev)

func _run() -> void:
	var sandbox := (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await _wait(1.0)
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", StatUpgradeLogic.roll_all_stats())
	await _wait(2.0)
	var table: SandboxWeaponTable = sandbox.get_node("WeaponTable")
	print("TABLE entries=", table.get_entry_count())
	var player: Node3D = sandbox.get_node("Player")
	player.global_position = Vector3(-1.6, 0.1, -2.6)
	await _wait(0.8)
	await _shot("1_table")
	await _press(InputActions.INTERACT)
	await _wait(0.6)
	var cs: CommunityService = sandbox.get("_community")
	var inv: CharacterInventoryLogic = cs.get_inventory(cs.roster.active_char_id)
	print("EQUIP ranged=", inv.get_equipped_ranged_id(), " melee=", inv.get_equipped_melee_id())
	await _key(KEY_PERIOD)
	await _press(InputActions.INTERACT)
	await _wait(0.8)
	print("EQUIP ranged=", inv.get_equipped_ranged_id(), " melee=", inv.get_equipped_melee_id())
	await _shot("2_equipped")
	player.global_position = Vector3(1.6, 0.1, -2.6)
	await _wait(0.6)
	await _press(InputActions.INTERACT)
	await _wait(0.8)
	print("EQUIP ranged=", inv.get_equipped_ranged_id(), " melee=", inv.get_equipped_melee_id())
	await _shot("3_melee")
	get_tree().quit()
