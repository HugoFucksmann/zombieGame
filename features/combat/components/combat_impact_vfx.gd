class_name CombatImpactVfx
extends Node3D

## Efectos breves de combate, pensados para leerse desde la cámara alta:
## - Fogonazo: destello en billboard + cono corto en la dirección del disparo y una luz pequeña y breve.
## - Impacto: chorro de gotas de sangre (o polvo y chispas en objetos) con partículas suaves en billboard.
## - Mancha de sangre en el suelo (`Decal`) que se desvanece; hay un tope de manchas vivas.
## - Polvo del esquive.
## Los materiales y texturas se crean una sola vez y se comparten.

const MAX_GROUND_SPLATS: int = 48
const SPLAT_VARIANTS: int = 4

static var _soft_tex: Texture2D
static var _flash_tex: Texture2D
static var _splat_texes: Array[Texture2D] = []
static var _blood_mat: StandardMaterial3D
static var _dust_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D
static var _splats: Array[Decal] = []

var _life: float = 0.0
var _max_life: float = 0.25
var _light: OmniLight3D
var _light_energy: float = 0.0
var _flash_nodes: Array[MeshInstance3D] = []
var _decal: Decal
var _decal_fade_from: float = 0.0


func _ready() -> void:
	add_to_group(EntityTags.GROUP_TRANSIENT_FX)


static func spawn_muzzle_flash(parent: Node, origin: Vector3, direction: Vector3) -> void:
	if parent == null:
		return
	var vfx := CombatImpactVfx.new()
	parent.add_child(vfx)
	vfx._setup_muzzle(origin, direction)


static func spawn_hit_burst(parent: Node, pos: Vector3, is_flesh: bool, heavy_splatter: bool = false) -> void:
	if parent == null:
		return
	var vfx := CombatImpactVfx.new()
	parent.add_child(vfx)
	vfx._setup_burst(pos, is_flesh, heavy_splatter)


static func spawn_dust_puff(parent: Node, pos: Vector3, puff_scale: float = 1.0) -> void:
	if parent == null:
		return
	var vfx := CombatImpactVfx.new()
	parent.add_child(vfx)
	vfx._setup_dust(pos, puff_scale)


## Mancha de sangre en el suelo bajo `pos` (busca el suelo con un rayo; sin suelo no hay mancha).
static func spawn_ground_splat(parent: Node, pos: Vector3, radius: float, life_sec: float) -> void:
	var world_parent := parent as Node3D
	if world_parent == null or not world_parent.is_inside_tree():
		return
	var space: PhysicsDirectSpaceState3D = world_parent.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return
	var vfx := CombatImpactVfx.new()
	parent.add_child(vfx)
	vfx._setup_splat(hit["position"] as Vector3, radius, life_sec)


func _setup_muzzle(origin: Vector3, direction: Vector3) -> void:
	_ensure_shared()
	global_position = origin
	if direction.length_squared() > 0.01:
		var up: Vector3 = Vector3.RIGHT if absf(direction.normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP
		look_at(origin + direction.normalized(), up)
	_max_life = 0.07
	_life = _max_life

	# Destello frontal en billboard (lo que se lee desde arriba) y un cono alargado hacia delante.
	var star := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	star.mesh = quad
	star.material_override = _flash_mat
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star.position = Vector3(0.0, 0.0, -0.12)
	add_child(star)
	_flash_nodes.append(star)

	var cone := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0
	cyl.bottom_radius = 0.09
	cyl.height = 0.55
	cyl.radial_segments = 6
	cyl.rings = 1
	cone.mesh = cyl
	cone.material_override = _flash_mat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	cone.position = Vector3(0.0, 0.0, -0.3)
	add_child(cone)
	_flash_nodes.append(cone)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.72, 0.38)
	_light_energy = 1.4
	_light.light_energy = _light_energy
	_light.omni_range = 2.4
	_light.omni_attenuation = 1.6
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, 0.0, -0.25)
	add_child(_light)


func _setup_burst(pos: Vector3, is_flesh: bool, heavy_splatter: bool) -> void:
	_ensure_shared()
	global_position = pos
	_max_life = 1.1
	_life = _max_life
	if is_flesh:
		add_child(_make_particles(_blood_mat, 26 if heavy_splatter else 14, 0.55, Vector2(2.2, 4.6), 70.0, 9.8,
			Vector2(0.08, 0.17), Color(0.34, 0.015, 0.015), Color(0.2, 0.0, 0.0, 0.0)))
		if heavy_splatter:
			# Neblina roja breve alrededor del golpe fuerte
			add_child(_make_particles(_dust_mat, 6, 0.35, Vector2(0.4, 1.1), 180.0, 0.0,
				Vector2(0.3, 0.5), Color(0.32, 0.02, 0.02, 0.35), Color(0.3, 0.0, 0.0, 0.0)))
		CombatImpactVfx.spawn_ground_splat(get_parent(), pos, randf_range(0.55, 0.85) if heavy_splatter else randf_range(0.28, 0.42), 14.0 if heavy_splatter else 7.0)
	else:
		add_child(_make_particles(_dust_mat, 7, 0.45, Vector2(0.8, 1.8), 80.0, 1.2,
			Vector2(0.16, 0.3), Color(0.62, 0.6, 0.55, 0.7), Color(0.5, 0.5, 0.48, 0.0)))
		add_child(_make_particles(_spark_mat, 9, 0.22, Vector2(3.0, 6.0), 60.0, 9.8,
			Vector2(0.04, 0.07), Color(1.0, 0.85, 0.5), Color(1.0, 0.4, 0.1, 0.0)))


func _setup_dust(pos: Vector3, puff_scale: float) -> void:
	_ensure_shared()
	global_position = pos + Vector3(0.0, 0.08, 0.0)
	_max_life = 0.9
	_life = _max_life
	var p: CPUParticles3D = _make_particles(_dust_mat, 8 if puff_scale > 1.1 else 5, 0.6, Vector2(0.6, 1.4) * puff_scale, 90.0, -0.4,
		Vector2(0.22, 0.4) * puff_scale, Color(0.55, 0.53, 0.5, 0.45), Color(0.5, 0.5, 0.48, 0.0))
	p.direction = Vector3.UP
	p.spread = 85.0
	add_child(p)


func _setup_splat(ground_pos: Vector3, radius: float, life_sec: float) -> void:
	_ensure_shared()
	global_position = ground_pos
	_max_life = life_sec
	_life = life_sec
	_decal_fade_from = minf(3.0, life_sec * 0.4)
	_decal = Decal.new()
	_decal.texture_albedo = _splat_texes[randi() % _splat_texes.size()]
	_decal.size = Vector3(radius * 2.0, 0.5, radius * 2.0)
	_decal.rotation.y = randf() * TAU
	_decal.modulate = Color(0.55, 0.05, 0.04)
	_decal.albedo_mix = 0.92
	_decal.upper_fade = 0.6
	_decal.lower_fade = 0.6
	add_child(_decal)
	_splats.append(_decal)
	while _splats.size() > MAX_GROUND_SPLATS:
		var old: Decal = _splats.pop_front()
		if is_instance_valid(old):
			old.get_parent().queue_free()


func _exit_tree() -> void:
	if _decal != null:
		_splats.erase(_decal)


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	var t: float = clampf(_life / _max_life, 0.0, 1.0)
	if _light != null:
		_light.light_energy = _light_energy * t
	for n: MeshInstance3D in _flash_nodes:
		n.transparency = 1.0 - t
	if _decal != null and _life < _decal_fade_from:
		_decal.modulate.a = _life / _decal_fade_from


static func _make_particles(
	mat: StandardMaterial3D,
	amount: int,
	lifetime: float,
	speed: Vector2,
	spread_deg: float,
	gravity: float,
	size_range: Vector2,
	color_start: Color,
	color_end: Color
) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	# El tamaño va en la malla (la escala por partícula solo da la variación): así el billboard no depende de cómo
	# aplique el renderizador la escala de cada instancia.
	var quad := QuadMesh.new()
	quad.size = Vector2(size_range.y, size_range.y)
	quad.material = mat
	p.mesh = quad
	p.amount = maxi(1, amount)
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 1.0
	p.randomness = 0.4
	p.local_coords = false
	p.direction = Vector3(0.0, 0.55, 0.0)
	p.spread = spread_deg
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3(0.0, -gravity, 0.0)
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.scale_amount_min = clampf(size_range.x / maxf(size_range.y, 0.001), 0.05, 1.0)
	p.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, color_start)
	ramp.set_color(1, color_end)
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = true
	return p


static func _ensure_shared() -> void:
	if _soft_tex != null:
		return
	_soft_tex = _radial_texture(64, Color(1, 1, 1, 1), Color(1, 1, 1, 0), 0.0)
	_flash_tex = _radial_texture(64, Color(1.0, 0.95, 0.8, 1.0), Color(1.0, 0.55, 0.15, 0.0), 0.12)
	_blood_mat = _particle_material(_soft_tex, BaseMaterial3D.BLEND_MODE_MIX)
	_dust_mat = _particle_material(_soft_tex, BaseMaterial3D.BLEND_MODE_MIX)
	_spark_mat = _particle_material(_soft_tex, BaseMaterial3D.BLEND_MODE_ADD)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mat.albedo_texture = _flash_tex
	_flash_mat.albedo_color = Color(1.6, 1.25, 0.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331
	for i: int in SPLAT_VARIANTS:
		_splat_texes.append(_splat_texture(64, rng))


static func _particle_material(tex: Texture2D, blend: BaseMaterial3D.BlendMode) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = blend
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _radial_texture(size: int, inner: Color, outer: Color, core: float) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	if core > 0.0:
		g.add_point(core, inner)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = size
	tex.height = size
	return tex


## Mancha irregular: charco central de borde ruidoso y gotas alrededor, borde suave (alfa), blanca para teñir con
## `modulate`.
static func _splat_texture(size: int, rng: RandomNumberGenerator) -> Texture2D:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.09
	var drops: Array[Vector3] = []
	for i: int in 10:
		var a: float = rng.randf() * TAU
		var d: float = rng.randf_range(0.27, 0.45)
		drops.append(Vector3(0.5 + cos(a) * d, 0.5 + sin(a) * d, rng.randf_range(0.015, 0.045)))
	for y: int in size:
		for x: int in size:
			var u := Vector2((x + 0.5) / size, (y + 0.5) / size)
			var r: float = u.distance_to(Vector2(0.5, 0.5))
			var edge: float = 0.22 + noise.get_noise_2d(x, y) * 0.09 + noise.get_noise_2d(x * 3.1, y * 3.1) * 0.03
			var alpha: float = clampf((edge - r) * 40.0, 0.0, 1.0)
			for b: Vector3 in drops:
				alpha = maxf(alpha, clampf((1.0 - u.distance_to(Vector2(b.x, b.y)) / b.z) * 3.0, 0.0, 1.0))
			if alpha > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, alpha * 0.95))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
