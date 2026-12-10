extends Node
## Sandbox real: apunta, dispara en ráfaga y recarga, con capturas por instante. godot --path . res://tools/shot_fire.tscn -- <carpeta> [weapon_id]
func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(out: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	var weapon: StringName = StringName(args[1]) if args.size() > 1 else &"assault_rifle"
	DirAccess.make_dir_recursive_absolute(out)
	var sandbox := (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await _wait(1.0)
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", StatUpgradeLogic.roll_all_stats())
	await _wait(2.0)
	var player: Node3D = sandbox.get_node("Player")
	var spots: Array[Vector3] = [Vector3(120, 0.1, 60), Vector3(330, 0.1, 40)]
	for i in spots.size():
		player.global_position = spots[i]
		await _wait(3.0)
		await _shot(out, "world_%d" % i)
	get_tree().quit()
