extends Node
## Dev: compara distancias de cámara. godot --path . res://tools/shot_cam.tscn -- <carpeta> <weapon> <aim_dist> <aim_fov> <aim_lat> <aim_h> <explore_dist> <explore_h> [pitch_deg] [explore_fov]
func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(out: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _ready() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = a[0]
	var weapon: StringName = StringName(a[1])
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
	var set_cam := func() -> void:
		rig.min_pitch_deg = -85.0
		if a.size() > 8:
			rig.pitch = deg_to_rad(float(a[8]))
		if a.size() > 9:
			rig.logic.explore_fov = float(a[9])
		rig.logic.aim_distance = float(a[2])
		rig.logic.aim_fov = float(a[3])
		rig.logic.aim_lateral_offset = float(a[4])
		rig.logic.aim_height_offset = float(a[5])
		rig.logic.explore_distance = float(a[6])
		rig.logic.explore_height_offset = float(a[7])
		rig.logic._current_aim_distance = float(a[2])
		rig.logic._current_aim_fov = float(a[3])
		rig.logic._current_aim_lateral = float(a[4])
		rig.logic._current_aim_height = float(a[5])
	set_cam.call()
	await _wait(1.0)
	await _shot(out, "1_explore")
	Input.action_press(InputActions.AIM)
	for i in 8:
		set_cam.call()
		await _wait(0.15)
	await _shot(out, "2_aim")
	Input.action_press(InputActions.PRIMARY_ATTACK)
	await _wait(0.07)
	await _shot(out, "3_fire")
	Input.action_release(InputActions.PRIMARY_ATTACK)
	get_tree().quit()
