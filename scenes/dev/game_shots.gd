extends Node

## Escena de desarrollo: arranca el sandbox real, simula entradas y guarda capturas.
## Uso: godot --path . res://scenes/dev/game_shots.tscn -- --out=C:/carpeta

var _out_dir: String = ""


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	var sandbox := (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	_run_sequence()


func _run_sequence() -> void:
	await _wait(1.0)
	var confirm: Button = _find_button(self, "ENTRAR A LA ZONA")
	if confirm != null:
		confirm.pressed.emit()
	await _wait(2.0)
	await _shot("1_idle")
	Input.action_press(InputActions.MOVE_FORWARD)
	await _wait(1.0)
	await _shot("2_walk")
	Input.action_press(InputActions.SPRINT)
	await _wait(0.9)
	await _shot("3_sprint")
	Input.action_release(InputActions.SPRINT)
	Input.action_release(InputActions.MOVE_FORWARD)
	await _wait(0.5)
	Input.action_press(InputActions.AIM)
	await _wait(0.8)
	await _shot("4_aim")
	Input.action_release(InputActions.AIM)
	Input.action_press(InputActions.CROUCH)
	await _wait(0.15)
	Input.action_release(InputActions.CROUCH)
	await _wait(0.8)
	await _shot("5_crouch")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if not _out_dir.is_empty():
		img.save_png("%s/%s.png" % [_out_dir, shot_name])


func _find_button(root: Node, prefix: String) -> Button:
	if root is Button and (root as Button).text.begins_with(prefix):
		return root as Button
	for child: Node in root.get_children():
		var found: Button = _find_button(child, prefix)
		if found != null:
			return found
	return null
