extends SceneTree
## Recorrido de combate en el juego real (con ventana): nueva partida, mutados delante del jugador, golpes cuerpo a
## cuerpo, disparos y dejarse morder, con capturas fotograma a fotograma.
## godot --path . --script res://tools/combat/combat_tour.gd -- <carpeta_salida>

const ARENA: Vector3 = Vector3(6000.0, 0.0, 6000.0)
var out: String = ""
var sandbox: Node
var player: CharacterBody3D
var rig: Node3D


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "user://combat_tour"
	DirAccess.make_dir_recursive_absolute(out)
	_run()


var aim_point: Variant = null


func _wait(s: float) -> void:
	var t_end: int = Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t_end:
		if aim_point != null and rig != null:
			var cam: Camera3D = root.get_viewport().get_camera_3d()
			rig.set("cursor_pos", cam.unproject_position(aim_point as Vector3))
		await process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])


func _aim_at(world_pos: Vector3) -> void:
	aim_point = world_pos


func _spawn_in_front(arch: StringName, dist: float, side: float = 0.0) -> StringName:
	var mutants: Node = sandbox.get_node("MutantService")
	var p: Vector3 = player.global_position + Vector3(side, 0.0, -dist)
	return mutants.call("spawn_mutant", arch, p, "") as StringName


func _run() -> void:
	sandbox = (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	root.add_child(sandbox)
	current_scene = sandbox
	await _wait(1.0)
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", (load("res://features/progression/logic/stat_upgrade_logic.gd") as GDScript).call("roll_all_stats"))
	await _wait(3.0)
	player = sandbox.get_node("Player") as CharacterBody3D
	rig = player.get("_camera_rig") as Node3D
	var mode: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "all"
	# Arena plana lejos del mundo generado: sin streaming, una losa propia y el jugador en el centro.
	(sandbox.get_node("WorldChunkService")).set("streaming_enabled", false)
	var plate := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	plate.add_child(col)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200.0, 200.0)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.31, 0.28)
	mi.material_override = mat
	plate.add_child(mi)
	root.add_child(plate)
	plate.global_position = ARENA
	player.global_position = ARENA + Vector3(0.0, 0.1, 0.0)
	await _wait(1.0)

	if mode == "all" or mode == "melee":
		sandbox.call("debug_give_weapon", &"machete", true)
		await _wait(0.4)
		var m1: StringName = _spawn_in_front(&"common", 2.0)
		var m2: StringName = _spawn_in_front(&"common", 2.4, 1.0)
		await _wait(0.4)
		_aim_at(player.global_position + Vector3(0.0, 0.0, -2.0))
		# Combo de 3: clics espaciados (el 2º y 3º se guardan y encadenan).
		var clicks: Array[float] = [0.0, 0.45, 0.95]
		var t: float = 0.0
		var f: int = 0
		while t < 2.6:
			for c: float in clicks:
				if absf(t - c) < 0.001:
					Input.action_press(&"primary_attack")
			await _wait(0.04)
			Input.action_release(&"primary_attack")
			await _wait(0.04)
			t = snappedf(t + 0.05, 0.05)
			if f % 2 == 0:
				await _shot("melee_%02d" % (f / 2))
			f += 1
		var ms: Node = sandbox.get_node("MutantService")
		var sim: Object = ms.get("sim")
		for id: StringName in [m1, m2]:
			var rec: Object = (sim.get("records") as Dictionary).get(id, null)
			print("COMBAT time_scale=", Engine.time_scale)
			print("COMBAT melee ", id, " hp=", rec.get("hp") if rec != null else "muerto", " state=", rec.get("ai_state") if rec != null else -1)
		player.global_position = player.global_position + Vector3(14.0, 0.0, 0.0)

	if mode == "all" or mode == "bite":
		var bus: Node = root.get_node("/root/EventBus")
		bus.connect("mutant_grab_started", func(m: StringName, t: StringName, _p: Vector3) -> void: print("COMBAT grab_started ", m, " -> ", t))
		bus.connect("mutant_grab_ended", func(m: StringName, t: StringName, b: bool) -> void: print("COMBAT grab_ended ", m, " -> ", t, " broken=", b))
		bus.connect("grab_break_requested", func(t: StringName, _d: Vector3) -> void: print("COMBAT break_requested ", t))
		var common_arch: Object = (sandbox.get_node("MutantService").get("sim") as Object).call("get_archetype", &"common")
		common_arch.set("grab_chance", 1.0)
		# Sin acompañantes: si no, matan al mordedor antes de ver la mordida.
		for c: Node in get_nodes_in_group(&"companion_actor"):
			c.process_mode = Node.PROCESS_MODE_DISABLED
			(c as Node3D).global_position += Vector3(0.0, 0.0, 60.0)
		sandbox.call("debug_give_weapon", &"pistol", false)
		player.global_position = player.global_position + Vector3(14.0, 0.0, 0.0)
		await _wait(0.5)
		_spawn_in_front(&"common", 2.0)
		for i: int in 10:
			await _wait(0.25)
			await _shot("bite_%02d" % i)
			print("COMBAT t=%.2f hp=%.1f grabbed=%s" % [i * 0.25, float(player.get("current_hp")), str((player.get("_grab") as Object).call("is_grabbed"))])
		# Forcejeo: empujones/clics seguidos hasta zafarse.
		for i: int in 14:
			Input.action_press(&"shove" if i % 2 == 0 else &"primary_attack")
			await _wait(0.05)
			Input.action_release(&"shove")
			Input.action_release(&"primary_attack")
			await _wait(0.1)
			if i % 2 == 0:
				await _shot("struggle_%02d" % i)
			print("COMBAT forcejeo i=%d hp=%.1f grabbed=%s" % [i, float(player.get("current_hp")), str((player.get("_grab") as Object).call("is_grabbed"))])
		for i: int in 6:
			await _wait(0.15)
			await _shot("free_%02d" % i)

	if mode == "all" or mode == "shoot":
		player.global_position = player.global_position + Vector3(14.0, 0.0, 0.0)
		sandbox.call("debug_give_weapon", &"assault_rifle", false)
		await _wait(0.5)
		_spawn_in_front(&"common", 9.0)
		_spawn_in_front(&"common", 11.0, 2.0)
		await _wait(0.3)
		_aim_at(player.global_position + Vector3(0.0, 1.0, -9.0))
		Input.action_press(&"aim")
		await _wait(0.6)
		Input.action_press(&"primary_attack")
		for f: int in 10:
			await _wait(0.05)
			await _shot("shoot_%02d" % f)
		Input.action_release(&"primary_attack")
		Input.action_release(&"aim")
	quit()
