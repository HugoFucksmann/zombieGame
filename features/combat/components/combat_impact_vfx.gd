class_name CombatImpactVfx
extends Node3D

## Efectos breves de combate realista oscuro:
## - Fogonazo + destello OmniLight3D al disparar armas de fuego.
## - Estallido de sangre oscura o chispas/polvo al impactar.
## - Mancha de sangre temporal en el suelo tras muertes o desmembramientos.

var _life: float = 0.0
var _max_life: float = 0.25
var _particles: Array[Dictionary] = []
var _light: OmniLight3D
var _fade_mat: StandardMaterial3D
var _gravity_scale: float = 1.0


func _ready() -> void:
	add_to_group(CombatVfxService.TRANSIENT_FX_GROUP)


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


func _setup_muzzle(origin: Vector3, direction: Vector3) -> void:
	global_position = origin
	if direction.length_squared() > 0.01:
		look_at(origin + direction.normalized(), Vector3.UP)
	_max_life = 0.055
	_life = _max_life

	_fade_mat = StandardMaterial3D.new()
	_fade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade_mat.albedo_color = Color(1.0, 0.72, 0.32, 0.92)

	var core := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.075
	s.height = 0.14
	core.mesh = s
	core.scale = Vector3(1.0, 1.0, 2.2)
	core.position = Vector3(0.0, 0.0, -0.06)
	core.material_override = _fade_mat
	add_child(core)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.68, 0.30, 1.0)
	_light.light_energy = 2.6
	_light.omni_range = 6.5
	add_child(_light)


func _setup_burst(pos: Vector3, is_flesh: bool, heavy_splatter: bool) -> void:
	global_position = pos
	_max_life = 0.45 if heavy_splatter else 0.28
	_life = _max_life

	_fade_mat = StandardMaterial3D.new()
	_fade_mat.roughness = 0.65
	_fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade_mat.albedo_color = Color(0.28, 0.02, 0.02, 0.92) if is_flesh else Color(0.55, 0.52, 0.46, 0.85)

	var count: int = 10 if heavy_splatter else 5
	for _i: int in count:
		var droplet := MeshInstance3D.new()
		var b := BoxMesh.new()
		var sz: float = randf_range(0.03, 0.07)
		b.size = Vector3(sz, sz, sz)
		droplet.mesh = b
		droplet.material_override = _fade_mat
		add_child(droplet)
		var vel := Vector3(randf_range(-2.6, 2.6), randf_range(0.6, 3.2), randf_range(-2.6, 2.6))
		_particles.append({"node": droplet, "vel": vel})

	if is_flesh and heavy_splatter:
		var pool := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = randf_range(0.38, 0.62)
		cyl.bottom_radius = cyl.top_radius * 1.15
		cyl.height = 0.015
		pool.mesh = cyl
		pool.material_override = _fade_mat
		add_child(pool)
		pool.top_level = true
		pool.global_position = Vector3(pos.x, 0.02, pos.z)
		_max_life = 4.5
		_life = _max_life


func _setup_dust(pos: Vector3, puff_scale: float) -> void:
	global_position = pos + Vector3(0.0, 0.05, 0.0)
	_max_life = 0.30
	_life = _max_life
	_gravity_scale = 0.08

	_fade_mat = StandardMaterial3D.new()
	_fade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade_mat.albedo_color = Color(0.42, 0.42, 0.40, 0.48)

	var count: int = 5 if puff_scale > 1.1 else 3
	for _i: int in count:
		var mote := MeshInstance3D.new()
		var b := BoxMesh.new()
		var sz: float = randf_range(0.06, 0.11) * puff_scale
		b.size = Vector3(sz, sz * 0.75, sz)
		mote.mesh = b
		mote.material_override = _fade_mat
		add_child(mote)
		var vel := Vector3(randf_range(-1.1, 1.1), randf_range(0.25, 0.75), randf_range(-1.1, 1.1)) * puff_scale
		_particles.append({"node": mote, "vel": vel})


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return

	for p: Dictionary in _particles:
		var node := p["node"] as Node3D
		var vel: Vector3 = p["vel"]
		vel.y -= 9.8 * _gravity_scale * delta
		p["vel"] = vel
		node.position += vel * delta
		if node.global_position.y <= 0.03:
			node.global_position.y = 0.03
			p["vel"] = Vector3.ZERO

	var t: float = clampf(_life / _max_life, 0.0, 1.0)
	if _light != null:
		_light.light_energy = 2.6 * t
	if _fade_mat != null:
		_fade_mat.albedo_color.a = minf(0.92, t * 1.6)
