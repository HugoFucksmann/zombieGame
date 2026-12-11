class_name MeleeWeaponTrail
extends MeshInstance3D

## Estela del arma cuerpo a cuerpo: una cinta entre la base y la punta del arma que sigue al golpe real
## (muestrea el segmento del arma cada frame durante el tramo rápido del golpe) y se desvanece enseguida.
## `sampler` devuelve `[base, punta]` en espacio global, o un array vacío si no hay arma visible.

const SAMPLE_LIFE: float = 0.08
## Ancho de la cinta como fracción del arma, medida desde la punta (estela fina en el filo, no un abanico).
const BAND_FRACTION: float = 0.4
const MAX_SAMPLES: int = 24

static var _material: StandardMaterial3D

var _sampler: Callable
var _delay: float = 0.0
var _active: float = 0.0
var _samples: Array[Dictionary] = [] # {"base": Vector3, "tip": Vector3, "age": float}
var _imesh: ImmediateMesh
var _tint: Color = Color(1.0, 0.97, 0.9, 0.38)


## Empieza a muestrear tras `delay` segundos y durante `active_sec`. `heavy` = remate (estela más marcada).
static func spawn(parent: Node, sampler: Callable, delay: float, active_sec: float, heavy: bool = false) -> MeleeWeaponTrail:
	if parent == null or not sampler.is_valid():
		return null
	var trail := MeleeWeaponTrail.new()
	trail._sampler = sampler
	trail._delay = maxf(0.0, delay)
	trail._active = maxf(0.02, active_sec)
	if heavy:
		trail._tint = Color(1.0, 0.92, 0.8, 0.5)
	parent.add_child(trail)
	return trail


func _ready() -> void:
	add_to_group(EntityTags.GROUP_TRANSIENT_FX)
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_imesh = ImmediateMesh.new()
	mesh = _imesh
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.vertex_color_use_as_albedo = true
	material_override = _material


func _process(delta: float) -> void:
	for s: Dictionary in _samples:
		s["age"] = float(s["age"]) + delta
	while not _samples.is_empty() and float(_samples[0]["age"]) > SAMPLE_LIFE:
		_samples.pop_front()
	if _delay > 0.0:
		_delay -= delta
	elif _active > 0.0:
		_active -= delta
		_sample()
	elif _samples.is_empty():
		queue_free()
		return
	_rebuild()


func _sample() -> void:
	var seg: Variant = _sampler.call()
	if not (seg is Array) or (seg as Array).size() < 2:
		return
	var tip: Vector3 = (seg as Array)[1]
	var base: Vector3 = tip.lerp((seg as Array)[0] as Vector3, BAND_FRACTION)
	if not _samples.is_empty() and (_samples[-1]["tip"] as Vector3).distance_squared_to(tip) < 0.0004:
		return
	_samples.append({"base": base, "tip": tip, "age": 0.0})
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


func _rebuild() -> void:
	_imesh.clear_surfaces()
	if _samples.size() < 2:
		return
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s: Dictionary in _samples:
		var fade: float = 1.0 - clampf(float(s["age"]) / SAMPLE_LIFE, 0.0, 1.0)
		var c_tip: Color = _tint
		c_tip.a *= fade
		var c_base: Color = _tint
		c_base.a = 0.0
		_imesh.surface_set_color(c_base)
		_imesh.surface_add_vertex(s["base"] as Vector3)
		_imesh.surface_set_color(c_tip)
		_imesh.surface_add_vertex(s["tip"] as Vector3)
	_imesh.surface_end()
