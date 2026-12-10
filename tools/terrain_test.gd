extends Node
## Prueba de Terrain3D: relieve por ruido + texturas mezcladas por pendiente + vegetación instanciada.
## godot --path . res://tools/terrain_test.tscn -- <carpeta_salida>
var terrain: Terrain3D

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _tex(name: String, a: Color, b: Color, freq: float, uv: float) -> Terrain3DTextureAsset:
	var fnl := FastNoiseLite.new()
	fnl.frequency = freq
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	var n := NoiseTexture2D.new()
	n.width = 512; n.height = 512; n.seamless = true; n.noise = fnl; n.color_ramp = g
	await n.changed
	var img: Image = n.get_image()
	for x in img.get_width():
		for y in img.get_height():
			var c: Color = img.get_pixel(x, y)
			c.a = c.v
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var nn := NoiseTexture2D.new()
	nn.width = 512; nn.height = 512; nn.seamless = true; nn.as_normal_map = true; nn.noise = fnl
	await nn.changed
	var nimg: Image = nn.get_image()
	for x in nimg.get_width():
		for y in nimg.get_height():
			var c: Color = nimg.get_pixel(x, y)
			c.a = 0.85
			nimg.set_pixel(x, y, c)
	nimg.generate_mipmaps()
	var ta := Terrain3DTextureAsset.new()
	ta.name = name
	ta.albedo_texture = ImageTexture.create_from_image(img)
	ta.normal_texture = ImageTexture.create_from_image(nimg)
	ta.uv_scale = uv
	return ta

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.62, 0.66, 0.7)
	env.environment.fog_density = 0.0016
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var grass: Terrain3DTextureAsset = await _tex("Pasto", Color.from_hsv(0.26, 0.45, 0.28), Color.from_hsv(0.22, 0.45, 0.40), 0.006, 0.03)
	var dirt: Terrain3DTextureAsset = await _tex("Tierra", Color.from_hsv(0.08, 0.35, 0.30), Color.from_hsv(0.09, 0.30, 0.42), 0.01, 0.04)
	var rock: Terrain3DTextureAsset = await _tex("Roca", Color(0.30, 0.30, 0.31), Color(0.46, 0.45, 0.44), 0.02, 0.05)

	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.free_editor_textures = false
	add_child(terrain, true)
	terrain.material.world_background = Terrain3DMaterial.NONE
	terrain.material.auto_shader_enabled = true
	terrain.material.set_shader_param("auto_slope", 6.0)
	terrain.material.set_shader_param("blend_sharpness", 0.9)
	terrain.assets.set_texture_asset(0, grass)
	terrain.assets.set_texture_asset(1, dirt)
	terrain.assets.set_texture_asset(2, rock)
	terrain.region_size = Terrain3D.SIZE_512

	var noise := FastNoiseLite.new()
	noise.frequency = 0.0035
	noise.fractal_octaves = 5
	var hills := FastNoiseLite.new()
	hills.frequency = 0.0009
	var size: int = 1024
	var img: Image = Image.create_empty(size, size, false, Image.FORMAT_RF)
	for x in size:
		for y in size:
			var h: float = noise.get_noise_2d(x, y) * 0.35 + hills.get_noise_2d(x, y) * 0.9
			img.set_pixel(x, y, Color(h, 0.0, 0.0, 1.0))
	terrain.data.import_images([img, null, null], Vector3(-512, 0, -512), 0.0, 60.0)

	terrain.collision.mode = Terrain3DCollision.FULL_GAME
	await _wait(0.5)
	# ProtonScatter: bosque aleatorio proyectado sobre el terreno con su colisión.
	var scatter := ProtonScatter.new()
	scatter.name = "Bosque"
	scatter.modifier_stack = ProtonScatterModifierStack.new()
	var M := "res://addons/proton_scatter/src/modifiers/"
	var create = load(M + "create_inside_random.gd").new()
	create.amount = 400
	var rnd = load(M + "randomize_transforms.gd").new()
	rnd.scale = Vector3(0.6, 0.8, 0.6)
	var proj = load(M + "project_on_geometry.gd").new()
	proj.ray_length = 200.0
	proj.ray_offset = 100.0
	proj.max_slope = 30.0
	scatter.modifier_stack.stack = [create, rnd, proj]
	var item := ProtonScatterItem.new()
	item.source = 1
	item.path = "res://tools/tree_placeholder.tscn"
	scatter.add_child(item)
	var shape := ProtonScatterShape.new()
	var box := ProtonScatterBoxShape.new()
	box.size = Vector3(400, 10, 400)
	shape.shape = box
	scatter.add_child(shape)
	add_child(scatter)
	await _wait(2.0)

	var cam := Camera3D.new()
	cam.fov = 65
	add_child(cam)
	cam.current = true
	var h0: float = terrain.data.get_height(Vector3(0, 0, 0))
	await _wait(2.0)
	cam.global_position = Vector3(0, h0 + 6.0, 0)
	cam.look_at(Vector3(120, h0 + 2.0, -90))
	await _wait(1.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/terrain_a.png")
	cam.global_position = Vector3(-300, 120, 300)
	cam.look_at(Vector3(0, 10, 0))
	await _wait(1.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/terrain_b.png")
	print("TERRAIN OK h0=", h0, " size=", terrain.data.get_region_count(), " regions")
	get_tree().quit()
