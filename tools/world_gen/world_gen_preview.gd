extends SceneTree

## Vista cenital del generador del mundo en un PNG: suelo por tema de distrito, calles, piezas por categoría y
## borde de las zonas fijas. Sirve para ajustar los temas sin abrir el juego.
## Uso (headless):
##   godot --headless --path . --script res://tools/world_gen/world_gen_preview.gd -- out=C:/ruta/mapa.png
##     radius=14 (chunks alrededor de center) center=0,0 (chunk) px_per_m=0.5 seed=202607

const CATEGORY_COLORS: Dictionary = {
	&"buildings": Color(0.80, 0.42, 0.30),
	&"houses": Color(0.92, 0.72, 0.45),
	&"shops": Color(0.95, 0.55, 0.65),
	&"industrial": Color(0.55, 0.50, 0.62),
	&"farm": Color(0.72, 0.52, 0.30),
	&"vehicles": Color(0.20, 0.45, 0.85),
	&"props": Color(0.95, 0.90, 0.30),
	&"roads": Color(0.38, 0.38, 0.40),
	&"nature": Color(0.30, 0.55, 0.25),
}
const TREE_COLOR: Color = Color(0.10, 0.36, 0.12)
const ROAD_COLORS: Dictionary = {
	&"asphalt": Color(0.22, 0.22, 0.23),
	&"dirt": Color(0.50, 0.42, 0.30),
	&"sidewalk": Color(0.62, 0.62, 0.60),
	&"line": Color(0.95, 0.92, 0.75),
}
const ROAD_ORDER: Array[StringName] = [&"dirt", &"asphalt", &"sidewalk", &"line"]


func _init() -> void:
	var args: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var out_path: String = String(args.get("out", "user://world_gen_preview.png"))
	var radius: int = int(args.get("radius", "14"))
	var px_per_m: float = float(args.get("px_per_m", "0.5"))
	var center_parts: PackedStringArray = String(args.get("center", "0,0")).split(",")
	var center := Vector2i(int(center_parts[0]), int(center_parts[1]))

	var cfg: WorldStreamConfigData = (load("res://data/world_stream_config.tres") as WorldStreamConfigData).duplicate() as WorldStreamConfigData
	if args.has("seed"):
		cfg.world_seed = int(args["seed"])
	var logic := WorldChunkContentLogic.new(cfg)
	logic.ensure_loaded()
	var size_m: float = cfg.chunk_size_m
	var min_c: Vector2i = center - Vector2i(radius, radius)
	var world0 := Vector2(float(min_c.x) * size_m, float(min_c.y) * size_m)
	var span_m: float = float(radius * 2 + 1) * size_m
	var px: int = int(ceilf(span_m * px_per_m))
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.1))

	var stats: Dictionary = {}
	var piece_count: int = 0
	var t0: int = Time.get_ticks_msec()
	var contents: Array[Dictionary] = []
	for cx: int in range(min_c.x, min_c.x + radius * 2 + 1):
		for cz: int in range(min_c.y, min_c.y + radius * 2 + 1):
			var content: Dictionary = logic.build(Vector2i(cx, cz))
			contents.append(content)
			for tile: Variant in content["ground_tiles"] as Array:
				var t: Dictionary = tile as Dictionary
				_fill_rect(img, t["rect"] as Rect2, world0, px_per_m, (t["color"] as Color).darkened(0.15))
			var zid: String = String(content["zone_id"])
			stats[zid] = int(stats.get(zid, 0)) + 1
	var build_ms: int = Time.get_ticks_msec() - t0
	for kind: StringName in ROAD_ORDER:
		for content: Dictionary in contents:
			for item: Variant in content["roads"] as Array:
				var it: Dictionary = item as Dictionary
				if it["kind"] == kind:
					_fill_rect(img, it["rect"] as Rect2, world0, px_per_m, ROAD_COLORS[kind] as Color)
	for content: Dictionary in contents:
		for p: Variant in content["pieces"] as Array:
			var piece: Dictionary = p as Dictionary
			piece_count += 1
			var cat: StringName = StringName(piece["category"])
			if cat == &"ground":
				continue
			var r: Rect2 = WorldBlockLayoutLogic.piece_rect(piece)
			var col: Color = CATEGORY_COLORS.get(cat, Color.MAGENTA) as Color
			if StringName(piece["collision"]) == WorldCityLayoutLogic.COLLISION_TRUNK:
				var pos: Vector3 = piece["pos"] as Vector3
				_fill_rect(img, Rect2(pos.x - 1.6, pos.z - 1.6, 3.2, 3.2), world0, px_per_m, TREE_COLOR)
				continue
			_fill_rect(img, r, world0, px_per_m, col)
			_outline_rect(img, r, world0, px_per_m, col.darkened(0.5))
		for o: Variant in content["obstacles"] as Array:
			var op: Vector3 = (o as Dictionary)["pos"] as Vector3
			_fill_rect(img, Rect2(op.x - 1.5, op.z - 1.5, 3.0, 3.0), world0, px_per_m, Color(0.9, 0.1, 0.1))
		for l: Variant in content["loot_spots"] as Array:
			var lp: Vector3 = (l as Dictionary)["pos"] as Vector3
			_fill_rect(img, Rect2(lp.x - 1.2, lp.z - 1.2, 2.4, 2.4), world0, px_per_m, Color(0.1, 0.95, 0.95))
	if logic.districts != null:
		for fr: Rect2 in logic.districts.fixed_rects:
			_outline_rect(img, fr, world0, px_per_m, Color(1, 1, 1))
	img.save_png(out_path)
	print("preview: %s  %dx%d px  %d chunks en %d ms  %d piezas" % [out_path, px, px, contents.size(), build_ms, piece_count])
	var keys: Array = stats.keys()
	keys.sort()
	for k: Variant in keys:
		print("  zona %-12s %d chunks" % [String(k), int(stats[k])])
	quit()


static func _to_px(p: Vector2, world0: Vector2, s: float) -> Vector2i:
	return Vector2i(int(floorf((p.x - world0.x) * s)), int(floorf((p.y - world0.y) * s)))


static func _fill_rect(img: Image, r: Rect2, world0: Vector2, s: float, col: Color) -> void:
	var a: Vector2i = _to_px(r.position, world0, s)
	var b: Vector2i = _to_px(r.end, world0, s)
	var x0: int = clampi(mini(a.x, b.x), 0, img.get_width())
	var y0: int = clampi(mini(a.y, b.y), 0, img.get_height())
	var x1: int = clampi(maxi(maxi(a.x, b.x), x0 + 1), 0, img.get_width())
	var y1: int = clampi(maxi(maxi(a.y, b.y), y0 + 1), 0, img.get_height())
	if x1 > x0 and y1 > y0:
		img.fill_rect(Rect2i(x0, y0, x1 - x0, y1 - y0), col)


static func _outline_rect(img: Image, r: Rect2, world0: Vector2, s: float, col: Color) -> void:
	var w: float = 1.0 / s
	_fill_rect(img, Rect2(r.position.x, r.position.y, r.size.x, w), world0, s, col)
	_fill_rect(img, Rect2(r.position.x, r.end.y - w, r.size.x, w), world0, s, col)
	_fill_rect(img, Rect2(r.position.x, r.position.y, w, r.size.y), world0, s, col)
	_fill_rect(img, Rect2(r.end.x - w, r.position.y, w, r.size.y), world0, s, col)
