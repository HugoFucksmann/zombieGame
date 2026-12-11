extends SceneTree

func _init() -> void:
	var cfg := InteriorConfig.new()
	var fails: int = 0
	var kinds: Array[StringName] = [&"house", &"building", &"shop", &"industrial", &"farm"]
	var n: int = 0
	var multi: int = 0
	var base: int = 0
	for kind: StringName in kinds:
		for s: int in 120:
			for side: int in 4:
				if side > 0 and s % 4 != 0:
					continue
				var fp := Vector2(6.0 + float(s % 9) * 2.5, 6.0 + float((s * 7) % 8) * 2.5)
				var spec := InteriorSpec.make(StringName("t_%s_%d" % [kind, s]), Vector2i(1, 2), kind, fp, s * 977 + 13, s % 4, side)
				var lay := InteriorLayoutLogic.generate(spec, cfg)
				var lay2 := InteriorLayoutLogic.generate(spec, cfg)
				n += 1
				var err: String = _check(lay, lay2, cfg)
				if lay.level_max > 0 or lay.level_min < 0:
					multi += 1
				if lay.level_min < 0:
					base += 1
				if err != "":
					fails += 1
					if fails < 8:
						print("FAIL ", spec.interior_id, " ", err)
	print("layouts=", n, " multi=", multi, " basement=", base, " fails=", fails)
	# muestra
	var spec2 := InteriorSpec.make(&"demo", Vector2i.ZERO, &"building", Vector2(18, 15), 4242, 2, 0)
	var lay3 := InteriorLayoutLogic.generate(spec2, cfg)
	for lv: int in range(lay3.level_min, lay3.level_max + 1):
		print("--- nivel ", lv)
		print(lay3.debug_ascii(lv))
	quit(1 if fails > 0 else 0)


func _check(lay: InteriorLayout, lay2: InteriorLayout, cfg: InteriorConfig) -> String:
	if lay.entrance.is_empty():
		return "sin entrada"
	for lv: int in range(lay.level_min, lay.level_max + 1):
		var a: Dictionary = lay.level_data(lv)
		var b: Dictionary = lay2.level_data(lv)
		if str(a["doors"]) != str(b["doors"]) or str(a["furniture"]) != str(b["furniture"]) or str(a["mutant_spots"]) != str(b["mutant_spots"]):
			return "no determinista nivel %d" % lv
		# conectividad de cuartos por puertas
		var rooms: Array = a["rooms"]
		var parent: Array[int] = []
		for i: int in rooms.size():
			parent.append(i)
		for d: Dictionary in a["doors"]:
			if int(d["b"]) >= 0:
				var ra: int = _f(parent, int(d["a"]))
				var rb: int = _f(parent, int(d["b"]))
				parent[ra] = rb
		var root: int = _f(parent, 0)
		for i: int in rooms.size():
			if _f(parent, i) != root:
				return "cuartos desconectados nivel %d" % lv
		# muebles sin solaparse
		var occ: Dictionary = {}
		for fdata: Dictionary in a["furniture"]:
			var r: Rect2i = fdata["rect"]
			for y: int in range(r.position.y, r.end.y):
				for x: int in range(r.position.x, r.end.x):
					if occ.has(Vector2i(x, y)):
						return "mueble solapado"
					occ[Vector2i(x, y)] = true
		# muebles no sobre escaleras
		for st: Dictionary in lay.stairs:
			var sr: Rect2i = st["rect"]
			for k: Variant in occ.keys():
				if sr.has_point(k as Vector2i):
					return "mueble en escalera"
		# piso sin solapes con hueco
		for st2: Dictionary in lay.stairs:
			if int(st2["to_level"]) == lv:
				for fr: Rect2i in a["floor_rects"]:
					if fr.intersects(st2["hole"] as Rect2i):
						return "piso sobre hueco"
	# escaleras: cada rect dentro de un cuarto en todos los niveles
	for st3: Dictionary in lay.stairs:
		for lv2: int in range(lay.level_min, lay.level_max + 1):
			var rooms2: Array = lay.level_data(lv2)["rooms"]
			var inside: bool = false
			for room: Dictionary in rooms2:
				if (room["rect"] as Rect2i).encloses(st3["rect"] as Rect2i):
					inside = true
			if not inside:
				return "escalera cruza pared nivel %d" % lv2
		if absf((st3["high_pos"] as Vector3).y - (st3["low_pos"] as Vector3).y - cfg.floor_height_m) > 0.01:
			return "altura de escalera"
	return ""


func _f(p: Array[int], i: int) -> int:
	var r: int = i
	while p[r] != r:
		r = p[r]
	return r
