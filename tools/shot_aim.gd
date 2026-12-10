extends Node
## Arranca el sandbox real, equipa un arma de fuego y captura la cámara al apuntar (y en exploración).
## godot --path . res://tools/shot_aim.tscn -- <carpeta> [weapon_id]
func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _shot(out: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://shots"
	var weapon: StringName = StringName(args[1]) if args.size() > 1 else &"assault_rifle"
	DirAccess.make_dir_recursive_absolute(out)
	var sandbox := (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await _wait(1.0)
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", StatUpgradeLogic.roll_all_stats())
	await _wait(2.0)
	sandbox.call("_on_weapon_table_equip_requested", weapon, false)
	await _wait(1.0)
	await _shot(out, "1_explore")
	Input.action_press(InputActions.AIM)
	await _wait(1.2)
	await _shot(out, "2_aim")
	var player: Node3D = sandbox.get_node("Player")
	var vr: HumanoidActorVisual3D = player.get("_visual_rig")
	var wm: Dictionary = vr._weapon_meshes
	var rh := wm["ranged_hand"] as Node3D
	print("AIMDBG vis=", rh.visible, " weapon_fwd=", rh.global_transform.basis * Vector3(0, 0, -1), " body_fwd=", vr.global_transform.basis * Vector3(0, 0, -1), " aiming=", vr._motion_state.get("is_aiming"), " stance=", vr._motion_state.get("weapon_stance"), " clip=", vr._clip_driver._current)
	Input.action_release(InputActions.AIM)
	await _wait(0.5)
	Input.action_press(InputActions.MOVE_FORWARD)
	Input.action_press(InputActions.SPRINT)
	await _wait(1.4)
	await _shot(out, "3_sprint")
	Input.action_release(InputActions.SPRINT)
	Input.action_release(InputActions.MOVE_FORWARD)
	await _wait(0.4)
	Input.action_press(InputActions.PRIMARY_ATTACK)
	await _wait(0.12)
	await _shot(out, "4_attack")
	Input.action_release(InputActions.PRIMARY_ATTACK)
	get_tree().quit()
