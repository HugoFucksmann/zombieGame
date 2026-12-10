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
	player.global_position = Vector3(18.0, 0.1, 8.0)
	sandbox.call("_on_weapon_table_equip_requested", weapon, false)
	await _wait(1.0)
	Input.action_press(InputActions.AIM)
	await _wait(1.0)
	await _shot(out, "1_aim")
	var vr: HumanoidActorVisual3D = player.get("_visual_rig")
	var rh := vr._weapon_meshes["ranged_hand"] as Node3D
	var cam: Camera3D = get_viewport().get_camera_3d()
	var wf: Vector3 = rh.global_transform.basis * Vector3(0, 0, -1)
	var cf: Vector3 = -cam.global_transform.basis.z
	print("AIMCHK weapon_pitch_deg=", snappedf(rad_to_deg(asin(wf.y)), 0.1), " cam_pitch_deg=", snappedf(rad_to_deg(asin(cf.y)), 0.1), " weapon_yaw_vs_cam_deg=", snappedf(rad_to_deg(wf.signed_angle_to(cf, Vector3.UP)), 0.1))
	Input.action_press(InputActions.PRIMARY_ATTACK)
	await _wait(0.07)
	await _shot(out, "2_fire_a")
	await _wait(0.12)
	await _shot(out, "3_fire_b")
	Input.action_release(InputActions.PRIMARY_ATTACK)
	await _wait(0.4)
	Input.action_release(InputActions.AIM)
	await _wait(0.3)
	Input.action_press(InputActions.RELOAD)
	await _wait(0.1)
	Input.action_release(InputActions.RELOAD)
	await _wait(0.6)
	await _shot(out, "4_reload_a")
	await _wait(0.7)
	await _shot(out, "5_reload_b")
	get_tree().quit()
