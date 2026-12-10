extends Node
## Dev: comprueba que el cursor virtual mueve la puntería. godot --path . res://tools/shot_cursor.tscn -- <carpeta> [weapon_id]
func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(out: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = a[0]
	var weapon: StringName = StringName(a[1]) if a.size() > 1 else &"assault_rifle"
	DirAccess.make_dir_recursive_absolute(out)
	var sandbox := (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await _wait(1.0)
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", StatUpgradeLogic.roll_all_stats())
	await _wait(2.0)
	var player: Node3D = sandbox.get_node("Player")
	player.global_position = Vector3(18.0, 0.1, 8.0)
	sandbox.call("_on_weapon_table_equip_requested", weapon, false)
	await _wait(1.0)
	var rig: CombatCameraRig = player.get("_camera_rig")
	Input.action_press(InputActions.AIM)
	await _wait(0.6)
	var moves: Array[Vector2] = [Vector2.ZERO, Vector2(500, 0), Vector2(-1000, 0), Vector2(500, -330), Vector2(0, 600)]
	var i: int = 0
	for m: Vector2 in moves:
		rig.add_look_input(m)
		await _wait(0.5)
		var chest: Vector3 = player.global_position + Vector3.UP * 1.3
		var ray: Dictionary = rig.get_aim_ray(0.0, chest)
		var d: Vector3 = ray["direction"]
		print("CURSOR i=", i, " pos=", rig.cursor_pos, " aim_yaw_deg=", snappedf(rad_to_deg(atan2(-d.x, -d.z)), 0.1), " body_yaw_deg=", snappedf(rad_to_deg((player.get("_visual_rig") as HumanoidActorVisual3D).get_yaw()), 0.1))
		await _shot(out, "c%d" % i)
		i += 1
	get_tree().quit()
