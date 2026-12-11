extends SceneTree
## Recorrido del juego real: nueva partida, mutados pasivos, teletransporte a una calle de cada tema, mide frames
## (llegada = construcción de chunks; estable = después) y captura la pantalla.
## Con ventana (no headless): godot --path . --script res://tools/world_gen/world_gen_tour.gd -- <carpeta_salida>
## Imprime líneas "TOUR ..." con FPS y tirones por zona y guarda una captura de juego y otra aérea por tema.

var out: String
var sandbox: Node
var frame_ms: Array[float] = []
var recording: bool = false
var last_us: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	var now: int = Time.get_ticks_usec()
	if recording and last_us > 0:
		frame_ms.append(float(now - last_us) / 1000.0)
	last_us = now
	return false


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _measure(s: float) -> Dictionary:
	frame_ms.clear()
	recording = true
	await _wait(s)
	recording = false
	var total: float = 0.0
	var worst: float = 0.0
	var over33: int = 0
	for f: float in frame_ms:
		total += f
		worst = maxf(worst, f)
		if f > 33.3:
			over33 += 1
	var n: int = maxi(1, frame_ms.size())
	var sorted: Array[float] = frame_ms.duplicate()
	sorted.sort()
	var p95: float = sorted[int(float(sorted.size() - 1) * 0.95)] if not sorted.is_empty() else 0.0
	return {"fps": 1000.0 * float(n) / maxf(1.0, total), "worst_ms": worst, "p95_ms": p95, "hitches": over33, "frames": frame_ms.size()}


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _aerial(p: Vector3, name: String) -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.far = 1500.0
	cam.global_position = p + Vector3(0.0, 85.0, 60.0)
	cam.look_at(p, Vector3.UP)
	var prev_cam: Camera3D = root.get_viewport().get_camera_3d()
	cam.current = true
	await _wait(0.5)
	await _shot(name)
	cam.current = false
	if prev_cam != null:
		prev_cam.current = true
	cam.queue_free()


func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.get_window().size = Vector2i(1600, 900)
	sandbox = (load("res://scenes/game_sandbox.tscn") as PackedScene).instantiate()
	root.add_child(sandbox)
	await _wait(1.5)
	var stats: Dictionary = (load("res://features/progression/logic/stat_upgrade_logic.gd") as GDScript).call("roll_all_stats") if ResourceLoader.exists("res://features/progression/logic/stat_upgrade_logic.gd") else {}
	sandbox.call("_on_main_character_confirmed", "Tester", &"survivor_01", stats)
	var mutants: Node = sandbox.get("_mutants")
	if mutants != null:
		mutants.call("set_hostility_enabled", false)
	var chunks: Node = sandbox.get("_world_chunks")
	var player: Node3D = sandbox.get_node("Player")
	var cfg: Resource = chunks.get("config")
	print("TOUR semilla ", cfg.get("world_seed"))
	var m0: Dictionary = await _measure(4.0)
	print("TOUR inicio ciudad fps %.0f peor %.0f ms p95 %.1f ms tirones %d" % [m0["fps"], m0["worst_ms"], m0["p95_ms"], m0["hitches"]])
	await _shot("00_inicio_ciudad")

	var logic: RefCounted = chunks.get("content_logic")
	logic.call("ensure_loaded")
	var wanted: Array[StringName] = [&"downtown", &"commercial", &"residential", &"industrial", &"farmland", &"forest", &"wasteland"]
	var spots: Dictionary = {}
	var r: int = 1
	while r < 30 and spots.size() < wanted.size():
		for x: int in range(-r, r + 1):
			for z: int in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				var info: Dictionary = WorldRegionLogic.evaluate_chunk(Vector2i(x, z), cfg)
				var zid: StringName = info["terrain_zone_id"]
				if not wanted.has(zid) or spots.has(zid):
					continue
				var content: Dictionary = logic.call("build", Vector2i(x, z))
				for rd: Variant in content["roads"] as Array:
					var item: Dictionary = rd as Dictionary
					var rect: Rect2 = item["rect"]
					if (item["kind"] == &"asphalt" or item["kind"] == &"dirt") and rect.get_area() > 200.0:
						var c: Vector2 = rect.get_center()
						spots[zid] = Vector3(c.x, 0.3, c.y)
						break
				if not spots.has(zid) and zid in [&"forest", &"farmland", &"wasteland"]:
					var o: Vector3 = content["origin"]
					spots[zid] = o + Vector3(32.0, 0.3, 32.0)
		r += 1
	var idx: int = 1
	for zid: StringName in wanted:
		if not spots.has(zid):
			print("TOUR sin sitio para ", zid)
			continue
		var p: Vector3 = spots[zid]
		player.global_position = p
		player.set("velocity", Vector3.ZERO)
		var arrive: Dictionary = await _measure(3.0)
		var steady: Dictionary = await _measure(3.0)
		print("TOUR %-12s en %s  llegada: fps %.0f peor %.0f ms tirones %d | estable: fps %.0f p95 %.1f ms peor %.0f ms" % [
			zid, str(Vector2i(int(p.x), int(p.z))), arrive["fps"], arrive["worst_ms"], arrive["hitches"], steady["fps"], steady["p95_ms"], steady["worst_ms"]])
		await _shot("%02d_%s" % [idx, zid])
		await _aerial(p, "%02d_%s_aerea" % [idx, zid])
		idx += 1
	# Caminata realista: 8 m/s durante 25 s en línea recta (cruza 3 chunks) para medir la carga continua.
	var start: Vector3 = spots.get(&"residential", Vector3(400, 0.3, 0))
	player.global_position = start
	await _wait(3.0)
	frame_ms.clear()
	recording = true
	var t_end: int = Time.get_ticks_msec() + 25000
	var prev: int = Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end:
		await process_frame
		var now: int = Time.get_ticks_usec()
		player.global_position += Vector3(8.0 * float(now - prev) / 1000000.0, 0.0, 0.0)
		prev = now
	recording = false
	var worst: float = 0.0
	var hitches: int = 0
	for f: float in frame_ms:
		worst = maxf(worst, f)
		if f > 33.3:
			hitches += 1
	print("TOUR caminata 200 m a 8 m/s: frames %d peor %.0f ms tirones>33ms %d" % [frame_ms.size(), worst, hitches])
	quit()
