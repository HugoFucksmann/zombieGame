class_name MenuBackdrop3D
extends Control

## Escena 3D atmosférica de fondo para menús principales y opciones:
## perímetro nocturno del refugio con niebla volumétrica baja intensificada,
## barril con brasas en el tercio derecho y cámara con respiración/paralaje sutil.
## Aislada en `features/menus/`: solo depende de `res://core/`.

const BASE_CAM_POS: Vector3 = Vector3(-0.38, 1.30, 4.75)
const BASE_CAM_TARGET: Vector3 = Vector3(0.42, 0.94, -1.80)

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _fire_light: OmniLight3D
var _fire_glow: MeshInstance3D
var _fog_overlay: ColorRect
var _time_acc: float = 0.0
var _parallax_offset: Vector2 = Vector2.ZERO


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_build_scene()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time_acc += delta

	if _fire_light != null:
		var flicker: float = 1.0 + 0.14 * sin(_time_acc * 6.4) + 0.08 * cos(_time_acc * 12.1)
		_fire_light.light_energy = 2.65 * flicker
		_fire_light.position.x = 1.78 + sin(_time_acc * 4.3) * 0.025
		_fire_light.position.z = -0.35 + cos(_time_acc * 3.8) * 0.025
	if _fire_glow != null:
		var s: float = 0.95 + 0.09 * sin(_time_acc * 7.2)
		_fire_glow.scale = Vector3(s, 1.0, s)

	if _camera != null:
		var vp: Viewport = get_viewport()
		var target_px := Vector2.ZERO
		if vp != null:
			var vrect: Rect2 = vp.get_visible_rect()
			if vrect.size.x > 1.0 and vrect.size.y > 1.0:
				var mpos: Vector2 = vp.get_mouse_position()
				target_px = ((mpos / vrect.size) - Vector2(0.5, 0.5)) * 2.0
				target_px.x = clampf(target_px.x, -1.0, 1.0)
				target_px.y = clampf(target_px.y, -1.0, 1.0)
		var damp: float = 1.0 - exp(-2.8 * delta)
		_parallax_offset = _parallax_offset.lerp(target_px, damp)

		var sway_x: float = sin(_time_acc * 0.24) * 0.07 + _parallax_offset.x * 0.10
		var sway_y: float = cos(_time_acc * 0.19) * 0.03 - _parallax_offset.y * 0.05
		var cam_pos: Vector3 = BASE_CAM_POS + Vector3(sway_x, sway_y, sin(_time_acc * 0.15) * 0.08)
		_camera.look_at_from_position(cam_pos, BASE_CAM_TARGET + Vector3(_parallax_offset.x * 0.05, 0.0, 0.0), Vector3.UP)


func set_fog_profile(fog_intensity: float, base_veil_alpha: float, crimson_tint: float = 0.0) -> void:
	if _fog_overlay == null:
		return
	var mat := _fog_overlay.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("fog_intensity", fog_intensity)
		mat.set_shader_parameter("base_veil_alpha", base_veil_alpha)
		mat.set_shader_parameter("crimson_tint", crimson_tint)


func _build_scene() -> void:
	var base_fill := ColorRect.new()
	base_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	base_fill.color = Color(0.015, 0.018, 0.024, 1.0)
	base_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_fill)

	if DisplayServer.get_name() != "headless":
		_viewport_container = SubViewportContainer.new()
		_viewport_container.stretch = true
		_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
		_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_viewport_container)

		_viewport = SubViewport.new()
		_viewport.own_world_3d = true
		_viewport.transparent_bg = false
		_viewport.msaa_3d = Viewport.MSAA_4X
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		_viewport_container.add_child(_viewport)

		_setup_world_3d()

	_fog_overlay = UiChrome.make_menu_fog_layer(1.10, UiPalette.FOG_MIST_TINT, 0.72, 0.0, 0.34)
	add_child(_fog_overlay)


func _setup_world_3d() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.014, 0.018, 0.025, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.11, 0.15, 0.21, 1.0)
	env.ambient_light_energy = 0.28
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.115, 0.148, 0.184, 1.0)
	env.fog_density = 0.095
	env.fog_height = 1.95
	env.fog_height_density = 0.80
	env.glow_enabled = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.18
	env_node.environment = env
	_viewport.add_child(env_node)

	var moon_light := DirectionalLight3D.new()
	moon_light.rotation_degrees = Vector3(-18.0, 142.0, 0.0)
	moon_light.light_color = Color(0.44, 0.58, 0.76, 1.0)
	moon_light.light_energy = 1.05
	_viewport.add_child(moon_light)

	var rim_fill := DirectionalLight3D.new()
	rim_fill.rotation_degrees = Vector3(-14.0, -32.0, 0.0)
	rim_fill.light_color = Color(0.24, 0.30, 0.38, 1.0)
	rim_fill.light_energy = 0.22
	_viewport.add_child(rim_fill)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.look_at_from_position(BASE_CAM_POS, BASE_CAM_TARGET, Vector3.UP)
	_viewport.add_child(_camera)

	_build_environment_props()
	_build_ground_mist_layers()


func _build_environment_props() -> void:
	# Suelo húmedo oscuro
	var ground_mat := StandardMaterial3D.new()
	var asphalt_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	if asphalt_tex != null:
		ground_mat.albedo_texture = asphalt_tex
		ground_mat.uv1_scale = Vector3(12.0, 12.0, 1.0)
	ground_mat.albedo_color = Color(0.18, 0.19, 0.22, 1.0)
	ground_mat.roughness = 0.62

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(36.0, 36.0)
	ground.mesh = plane
	ground.material_override = ground_mat
	_viewport.add_child(ground)

	# Barril metálico con brasas en el tercio derecho (deja la izquierda despejada para el menú)
	var barrel_pos := Vector3(1.78, 0.0, -0.35)
	var barrel_mat := StandardMaterial3D.new()
	var rust_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	if rust_tex != null:
		barrel_mat.albedo_texture = rust_tex
	barrel_mat.albedo_color = Color(0.32, 0.24, 0.20, 1.0)
	barrel_mat.metallic = 0.58
	barrel_mat.roughness = 0.78

	var barrel := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.26
	b_cyl.bottom_radius = 0.28
	b_cyl.height = 0.76
	barrel.mesh = b_cyl
	barrel.position = barrel_pos + Vector3(0.0, 0.38, 0.0)
	barrel.material_override = barrel_mat
	_viewport.add_child(barrel)

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.42, 0.10, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.35, 0.06, 1.0)
	ember_mat.emission_energy_multiplier = 3.8

	_fire_glow = MeshInstance3D.new()
	var glow_cyl := CylinderMesh.new()
	glow_cyl.top_radius = 0.21
	glow_cyl.bottom_radius = 0.16
	glow_cyl.height = 0.12
	_fire_glow.mesh = glow_cyl
	_fire_glow.position = barrel_pos + Vector3(0.0, 0.74, 0.0)
	_fire_glow.material_override = ember_mat
	_viewport.add_child(_fire_glow)

	_fire_light = OmniLight3D.new()
	_fire_light.position = barrel_pos + Vector3(0.0, 0.98, 0.0)
	_fire_light.light_color = Color(1.0, 0.48, 0.18, 1.0)
	_fire_light.light_energy = 2.65
	_fire_light.omni_range = 8.5
	_fire_light.omni_attenuation = 1.30
	_fire_light.shadow_enabled = true
	_viewport.add_child(_fire_light)

	var embers := CPUParticles3D.new()
	embers.position = barrel_pos + Vector3(0.0, 0.80, 0.0)
	embers.amount = 28
	embers.lifetime = 3.2
	embers.direction = Vector3(-0.08, 1.0, 0.04)
	embers.spread = 26.0
	embers.initial_velocity_min = 0.35
	embers.initial_velocity_max = 1.05
	embers.gravity = Vector3(0.0, 0.06, 0.0)

	var p_mesh := QuadMesh.new()
	p_mesh.size = Vector2(0.028, 0.028)
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.albedo_color = Color(1.0, 0.50, 0.16, 0.85)
	p_mesh.material = p_mat
	embers.mesh = p_mesh
	_viewport.add_child(embers)

	# Barricadas de hormigón y cajas en la penumbra
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.16, 0.17, 0.19, 1.0)
	concrete_mat.roughness = 0.94
	_add_box(Vector3(0.25, 0.42, -3.10), Vector3(2.2, 0.84, 0.44), 0.18, concrete_mat)
	_add_box(Vector3(3.15, 0.42, -2.55), Vector3(2.0, 0.84, 0.44), -0.34, concrete_mat)

	var crate_mat := StandardMaterial3D.new()
	var crate_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	if crate_tex != null:
		crate_mat.albedo_texture = crate_tex
	crate_mat.albedo_color = Color(0.26, 0.23, 0.20, 1.0)
	crate_mat.roughness = 0.88
	_add_box(Vector3(2.65, 0.32, -0.95), Vector3(0.72, 0.64, 0.62), 0.42, crate_mat)

	# Siluetas de árboles y postes entre la niebla
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.05, 0.045, 0.04, 1.0)
	trunk_mat.roughness = 0.96
	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.albedo_color = Color(0.04, 0.055, 0.055, 1.0)
	foliage_mat.roughness = 0.96

	var tree_positions: Array[Vector3] = [
		Vector3(-2.6, 0.0, -4.4),
		Vector3(-0.4, 0.0, -5.8),
		Vector3(1.8, 0.0, -5.2),
		Vector3(4.0, 0.0, -4.1),
		Vector3(-1.8, 0.0, -7.6),
		Vector3(2.9, 0.0, -7.4),
	]
	for idx: int in tree_positions.size():
		var tp: Vector3 = tree_positions[idx]
		var sc: float = 0.92 + float(idx % 3) * 0.22
		_add_pine_silhouette(tp, sc, trunk_mat, foliage_mat)


func _build_ground_mist_layers() -> void:
	var mist_shader := Shader.new()
	mist_shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform vec4 mist_color : source_color = vec4(0.20, 0.26, 0.32, 0.22);
uniform float speed = 0.032;
uniform float scale_uv = 2.8;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	float n1 = noise2(UV * scale_uv + vec2(TIME * speed, TIME * speed * 0.35));
	float n2 = noise2(UV * (scale_uv * 1.9) - vec2(TIME * speed * 0.7, 0.0));
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y);
	float alpha = smoothstep(0.28, 0.85, mix(n1, n2, 0.5)) * edge * mist_color.a;
	ALBEDO = mist_color.rgb;
	ALPHA = alpha;
}
"""
	var layer_specs: Array[Dictionary] = [
		{"y": 0.24, "z": 0.6, "speed": 0.024, "alpha": 0.22},
		{"y": 0.52, "z": -1.4, "speed": -0.018, "alpha": 0.26},
		{"y": 0.88, "z": -3.2, "speed": 0.014, "alpha": 0.24},
	]
	for spec: Dictionary in layer_specs:
		var mat := ShaderMaterial.new()
		mat.shader = mist_shader
		mat.set_shader_parameter("mist_color", Color(0.22, 0.27, 0.32, float(spec["alpha"])))
		mat.set_shader_parameter("speed", float(spec["speed"]))
		mat.set_shader_parameter("scale_uv", 2.6)

		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(18.0, 12.0)
		mi.mesh = pm
		mi.position = Vector3(0.3, float(spec["y"]), float(spec["z"]))
		mi.material_override = mat
		_viewport.add_child(mi)


func _add_box(pos: Vector3, bsize: Vector3, yaw: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bsize
	mi.mesh = bm
	mi.position = pos
	mi.rotation.y = yaw
	mi.material_override = mat
	_viewport.add_child(mi)


func _add_pine_silhouette(pos: Vector3, scale_f: float, trunk_mat: Material, foliage_mat: Material) -> void:
	var tree := Node3D.new()
	tree.position = pos
	_viewport.add_child(tree)

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.11 * scale_f
	tm.bottom_radius = 0.16 * scale_f
	tm.height = 2.6 * scale_f
	trunk.mesh = tm
	trunk.position = Vector3(0.0, 1.3 * scale_f, 0.0)
	trunk.material_override = trunk_mat
	tree.add_child(trunk)

	for tier: int in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04 * scale_f
		cm.bottom_radius = (1.15 - float(tier) * 0.24) * scale_f
		cm.height = (1.65 - float(tier) * 0.18) * scale_f
		cone.mesh = cm
		cone.position = Vector3(0.0, (2.2 + float(tier) * 0.95) * scale_f, 0.0)
		cone.material_override = foliage_mat
		tree.add_child(cone)
