class_name MenuBackdrop3D
extends Control

## Escena 3D nocturna atmosférica de fondo para menús principales y opciones:
## - Superviviente armado vigilando junto a un barril con brasas en el tercio derecho.
## - Siluetas infectadas acechando entre la niebla profunda detrás del perímetro.
## - Poste eléctrico, barricada táctica, árboles desnudos y bruma volumétrica baja en movimiento.
## Aislada en `features/menus/`: solo depende de `res://core/` y recursos en `res://assets/`.

const BASE_CAM_POS: Vector3 = Vector3(-0.32, 1.34, 4.45)
const BASE_CAM_TARGET: Vector3 = Vector3(0.56, 1.06, -1.35)

const SURVIVOR_MODEL_PATH: String = "res://assets/models_v3/characters/man_rigged.glb"
const ZOMBIE_MODEL_A_PATH: String = "res://assets/models_v3/zombies/mutant_derm_ghoul.glb"
const ZOMBIE_MODEL_B_PATH: String = "res://assets/models_v3/zombies/mutant_v2_host.glb"

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _fire_light: OmniLight3D
var _fire_bounce_light: OmniLight3D
var _fire_glow: MeshInstance3D
var _fog_overlay: ColorRect
var _survivor_visual: HumanoidActorVisual3D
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

	if _survivor_visual != null:
		_survivor_visual.step_motion(delta, Vector3.ZERO, false, false, false, false, false, 0.0, "rifle", false)

	if _fire_light != null:
		var flicker: float = 1.0 + 0.16 * sin(_time_acc * 6.8) + 0.09 * cos(_time_acc * 13.4)
		_fire_light.light_energy = 3.25 * flicker
		_fire_light.position.x = 1.98 + sin(_time_acc * 4.5) * 0.022
		_fire_light.position.z = -0.10 + cos(_time_acc * 3.9) * 0.022
	if _fire_bounce_light != null:
		_fire_bounce_light.light_energy = 0.92 + 0.14 * sin(_time_acc * 5.3)
	if _fire_glow != null:
		var s: float = 0.94 + 0.08 * sin(_time_acc * 7.6)
		_fire_glow.scale = Vector3(s, 0.95 + 0.10 * cos(_time_acc * 9.1), s)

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
		var damp: float = 1.0 - exp(-2.6 * delta)
		_parallax_offset = _parallax_offset.lerp(target_px, damp)

		var sway_x: float = sin(_time_acc * 0.22) * 0.065 + _parallax_offset.x * 0.11
		var sway_y: float = cos(_time_acc * 0.17) * 0.028 - _parallax_offset.y * 0.045
		var cam_pos: Vector3 = BASE_CAM_POS + Vector3(sway_x, sway_y, sin(_time_acc * 0.14) * 0.07)
		_camera.look_at_from_position(
			cam_pos,
			BASE_CAM_TARGET + Vector3(_parallax_offset.x * 0.055, -_parallax_offset.y * 0.02, 0.0),
			Vector3.UP
		)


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
	base_fill.color = Color(0.010, 0.012, 0.016, 1.0)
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
		_viewport.msaa_3d = GameSettings.get_backdrop_msaa_mode()
		_viewport.add_to_group(&"quality_scaled_viewport")
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		_viewport_container.add_child(_viewport)

		_setup_world_3d()

	_fog_overlay = UiChrome.make_menu_fog_layer(1.18, UiPalette.FOG_MIST_TINT, 0.68, 0.0, 0.14)
	add_child(_fog_overlay)


func _setup_world_3d() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.010, 0.014, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.13, 0.18, 1.0)
	env.ambient_light_energy = 0.24
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.055, 0.068, 0.088, 1.0)
	env.fog_density = 0.088
	env.fog_height = 1.75
	env.fog_height_density = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.22
	env_node.environment = env
	_viewport.add_child(env_node)

	# Contraluz lunar fría desde atrás-derecha para recortar siluetas en la niebla
	var moon_rim := DirectionalLight3D.new()
	moon_rim.rotation_degrees = Vector3(-16.0, 148.0, 0.0)
	moon_rim.light_color = Color(0.46, 0.62, 0.84, 1.0)
	moon_rim.light_energy = 1.25
	moon_rim.shadow_enabled = GameSettings.get_quality_index() >= 1
	_viewport.add_child(moon_rim)

	# Relleno tenue frontal frío
	var cool_fill := DirectionalLight3D.new()
	cool_fill.rotation_degrees = Vector3(-18.0, -38.0, 0.0)
	cool_fill.light_color = Color(0.24, 0.30, 0.38, 1.0)
	cool_fill.light_energy = 0.20
	_viewport.add_child(cool_fill)

	_camera = Camera3D.new()
	_camera.fov = 36.0
	_camera.look_at_from_position(BASE_CAM_POS, BASE_CAM_TARGET, Vector3.UP)
	_viewport.add_child(_camera)

	_build_environment_props()
	_build_characters_in_fog()
	_build_ground_mist_layers()


func _build_environment_props() -> void:
	# Suelo húmedo oscuro
	var ground_mat := StandardMaterial3D.new()
	var asphalt_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	if asphalt_tex != null:
		ground_mat.albedo_texture = asphalt_tex
		ground_mat.uv1_scale = Vector3(14.0, 14.0, 1.0)
	ground_mat.albedo_color = Color(0.16, 0.17, 0.20, 1.0)
	ground_mat.roughness = 0.56

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	ground.material_override = ground_mat
	_viewport.add_child(ground)

	# Barril metálico con aros y brasas en el tercio derecho
	var barrel_pos := Vector3(1.98, 0.0, -0.10)
	var barrel_mat := StandardMaterial3D.new()
	var rust_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	if rust_tex != null:
		barrel_mat.albedo_texture = rust_tex
	barrel_mat.albedo_color = Color(0.28, 0.22, 0.19, 1.0)
	barrel_mat.metallic = 0.62
	barrel_mat.roughness = 0.72

	var barrel := MeshInstance3D.new()
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 0.25
	b_cyl.bottom_radius = 0.26
	b_cyl.height = 0.78
	b_cyl.radial_segments = 24
	barrel.mesh = b_cyl
	barrel.position = barrel_pos + Vector3(0.0, 0.39, 0.0)
	barrel.material_override = barrel_mat
	_viewport.add_child(barrel)

	var hoop_mat := StandardMaterial3D.new()
	hoop_mat.albedo_color = Color(0.14, 0.13, 0.13, 1.0)
	hoop_mat.metallic = 0.75
	hoop_mat.roughness = 0.60
	for hy: float in [0.18, 0.50, 0.77]:
		var hoop := MeshInstance3D.new()
		var h_cyl := CylinderMesh.new()
		h_cyl.top_radius = 0.264
		h_cyl.bottom_radius = 0.264
		h_cyl.height = 0.032
		h_cyl.radial_segments = 24
		hoop.mesh = h_cyl
		hoop.position = barrel_pos + Vector3(0.0, hy, 0.0)
		hoop.material_override = hoop_mat
		_viewport.add_child(hoop)

	var ash_mat := StandardMaterial3D.new()
	ash_mat.albedo_color = Color(0.04, 0.035, 0.032, 1.0)
	ash_mat.roughness = 0.98
	var ash_disk := MeshInstance3D.new()
	var ash_cyl := CylinderMesh.new()
	ash_cyl.top_radius = 0.23
	ash_cyl.bottom_radius = 0.23
	ash_cyl.height = 0.04
	ash_disk.mesh = ash_cyl
	ash_disk.position = barrel_pos + Vector3(0.0, 0.73, 0.0)
	ash_disk.material_override = ash_mat
	_viewport.add_child(ash_disk)

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.44, 0.10, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.34, 0.05, 1.0)
	ember_mat.emission_energy_multiplier = 4.2

	_fire_glow = MeshInstance3D.new()
	var glow_mesh := SphereMesh.new()
	glow_mesh.radius = 0.19
	glow_mesh.height = 0.16
	_fire_glow.mesh = glow_mesh
	_fire_glow.position = barrel_pos + Vector3(0.0, 0.77, 0.0)
	_fire_glow.material_override = ember_mat
	_viewport.add_child(_fire_glow)

	_fire_light = OmniLight3D.new()
	_fire_light.position = barrel_pos + Vector3(0.0, 1.08, 0.0)
	_fire_light.light_color = Color(1.0, 0.48, 0.16, 1.0)
	_fire_light.light_energy = 3.25
	_fire_light.omni_range = 8.0
	_fire_light.omni_attenuation = 1.25
	_fire_light.shadow_enabled = false
	_viewport.add_child(_fire_light)

	_fire_bounce_light = OmniLight3D.new()
	_fire_bounce_light.position = barrel_pos + Vector3(-0.35, 0.45, 0.38)
	_fire_bounce_light.light_color = Color(1.0, 0.42, 0.14, 1.0)
	_fire_bounce_light.light_energy = 0.92
	_fire_bounce_light.omni_range = 4.2
	_viewport.add_child(_fire_bounce_light)

	var embers := CPUParticles3D.new()
	embers.position = barrel_pos + Vector3(0.0, 0.82, 0.0)
	embers.amount = 34
	embers.lifetime = 3.4
	embers.direction = Vector3(-0.10, 1.0, 0.05)
	embers.spread = 24.0
	embers.initial_velocity_min = 0.35
	embers.initial_velocity_max = 1.15
	embers.gravity = Vector3(0.0, 0.08, 0.0)

	var p_mesh := QuadMesh.new()
	p_mesh.size = Vector2(0.024, 0.024)
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.albedo_color = Color(1.0, 0.54, 0.18, 0.90)
	p_mesh.material = p_mat
	embers.mesh = p_mesh
	_viewport.add_child(embers)

	# Barricada perimetral + cajas de suministros
	var crate_mat := StandardMaterial3D.new()
	var crate_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	if crate_tex != null:
		crate_mat.albedo_texture = crate_tex
	crate_mat.albedo_color = Color(0.24, 0.21, 0.18, 1.0)
	crate_mat.roughness = 0.88
	_add_box(Vector3(2.72, 0.31, -0.78), Vector3(0.70, 0.62, 0.60), 0.44, crate_mat)
	_add_box(Vector3(2.92, 0.21, -0.05), Vector3(0.46, 0.42, 0.46), -0.18, crate_mat)

	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color(0.14, 0.15, 0.17, 1.0)
	concrete_mat.roughness = 0.94
	_add_box(Vector3(0.15, 0.38, -2.75), Vector3(2.15, 0.76, 0.38), 0.22, concrete_mat)
	_add_box(Vector3(2.85, 0.38, -2.45), Vector3(1.90, 0.76, 0.38), -0.28, concrete_mat)

	# Valla metálica / postes y tablones de perímetro
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.09, 0.10, 0.11, 1.0)
	iron_mat.metallic = 0.72
	iron_mat.roughness = 0.68
	for px: float in [-0.75, 0.95, 2.55, 3.85]:
		_add_cylinder_prop(Vector3(px, 1.05, -3.45), 0.045, 2.10, iron_mat)
	_add_box(Vector3(1.55, 1.38, -3.45), Vector3(4.80, 0.06, 0.05), 0.0, crate_mat)
	_add_box(Vector3(1.55, 0.74, -3.45), Vector3(4.80, 0.08, 0.05), 0.0, crate_mat)

	# Poste eléctrico inclinado con cruceta y cables rotos
	_build_utility_pole(Vector3(3.15, 0.0, -2.15), crate_mat, iron_mat)

	# Árboles desnudos y retorcidos en la niebla (sin conos geométricos)
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.038, 0.036, 0.034, 1.0)
	bark_mat.roughness = 0.98
	var tree_specs: Array[Dictionary] = [
		{"pos": Vector3(-1.95, 0.0, -4.6), "scale": 1.05, "yaw": 0.4},
		{"pos": Vector3(0.45, 0.0, -5.6), "scale": 1.22, "yaw": 1.8},
		{"pos": Vector3(2.45, 0.0, -5.0), "scale": 1.10, "yaw": -0.9},
		{"pos": Vector3(4.35, 0.0, -4.4), "scale": 0.95, "yaw": 2.3},
		{"pos": Vector3(-0.90, 0.0, -7.8), "scale": 1.30, "yaw": 0.9},
	]
	for spec: Dictionary in tree_specs:
		_add_dead_tree_silhouette(
			spec["pos"] as Vector3,
			float(spec["scale"]),
			float(spec["yaw"]),
			bark_mat
		)


func _build_characters_in_fog() -> void:
	# Superviviente armado vigilando junto al barril
	if ResourceLoader.exists(SURVIVOR_MODEL_PATH):
		_survivor_visual = HumanoidActorVisual3D.new()
		_survivor_visual.position = Vector3(1.18, 0.0, 0.58)
		_survivor_visual.rotation.y = -0.56
		_viewport.add_child(_survivor_visual)
		_survivor_visual.configure_model(SURVIVOR_MODEL_PATH, Color(0.24, 0.30, 0.38, 1.0))
		_survivor_visual.rebuild_weapons(&"assault_rifle", &"combat_knife", {}, true)

	# Siluetas de infectados acechando en la niebla profunda tras la barricada
	_spawn_fog_zombie_silhouette(ZOMBIE_MODEL_A_PATH, Vector3(2.82, 0.0, -5.15), 0.28, 0.0)
	_spawn_fog_zombie_silhouette(ZOMBIE_MODEL_B_PATH, Vector3(-0.30, 0.0, -6.55), -0.22, 1.45)


func _spawn_fog_zombie_silhouette(model_path: String, pos: Vector3, yaw: float, seek_sec: float) -> void:
	if not ResourceLoader.exists(model_path):
		return
	var z_root := Node3D.new()
	z_root.position = pos
	z_root.rotation.y = yaw
	_viewport.add_child(z_root)

	var rig: SkeletalCharacterRig = SkeletalCharacterRig.try_build(z_root, model_path)
	if rig == null or rig.model == null:
		z_root.queue_free()
		return

	var lib := ClipMotionDriver.load_library("scary_zombie")
	if lib == null:
		return

	var ap := AnimationPlayer.new()
	rig.model.add_child(ap)
	ap.root_node = ap.get_path_to(rig.model)
	ap.add_animation_library("scary_zombie", lib)
	if ap.has_animation(&"scary_zombie/zombie_idle"):
		ap.get_animation(&"scary_zombie/zombie_idle").loop_mode = Animation.LOOP_LINEAR
		ap.play(&"scary_zombie/zombie_idle")
		if seek_sec > 0.0:
			ap.seek(seek_sec, true)
		ap.advance(0.0)
		rig.model.position.y = -SkinnedBounds.lowest_y(rig.model) * rig.model.scale.y


func _build_ground_mist_layers() -> void:
	var mist_shader := Shader.new()
	mist_shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform vec4 mist_color : source_color = vec4(0.18, 0.22, 0.27, 0.20);
uniform float speed = 0.028;
uniform float scale_uv = 2.6;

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

float fbm2(vec2 p) {
	float v = 0.55 * noise2(p);
	p = p * 2.05 + vec2(17.1, 29.3);
	v += 0.28 * noise2(p);
	return v;
}

void fragment() {
	float edge = smoothstep(0.0, 0.24, UV.x) * smoothstep(1.0, 0.76, UV.x) * smoothstep(0.0, 0.24, UV.y) * smoothstep(1.0, 0.76, UV.y);
	if (edge <= 0.005) {
		discard;
	}
	float n1 = fbm2(UV * scale_uv + vec2(TIME * speed, TIME * speed * 0.35));
	float n2 = fbm2(UV * (scale_uv * 1.8) - vec2(TIME * speed * 0.7, 0.0));
	float alpha = smoothstep(0.28, 0.78, mix(n1, n2, 0.48)) * edge * mist_color.a;
	ALBEDO = mist_color.rgb;
	ALPHA = alpha;
}
"""
	var layer_specs: Array[Dictionary] = [
		{"y": 0.16, "z": 0.9, "speed": 0.024, "alpha": 0.22},
		{"y": 0.38, "z": -0.8, "speed": -0.018, "alpha": 0.25},
		{"y": 0.72, "z": -2.8, "speed": 0.014, "alpha": 0.22},
	]
	for spec: Dictionary in layer_specs:
		var mat := ShaderMaterial.new()
		mat.shader = mist_shader
		mat.set_shader_parameter("mist_color", Color(0.18, 0.22, 0.27, float(spec["alpha"])))
		mat.set_shader_parameter("speed", float(spec["speed"]))
		mat.set_shader_parameter("scale_uv", 2.5)

		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(18.0, 12.0)
		mi.mesh = pm
		mi.position = Vector3(0.4, float(spec["y"]), float(spec["z"]))
		mi.material_override = mat
		_viewport.add_child(mi)


func _build_utility_pole(pos: Vector3, wood_mat: Material, iron_mat: Material) -> void:
	var pole_root := Node3D.new()
	pole_root.position = pos
	pole_root.rotation.z = 0.045
	pole_root.rotation.y = -0.22
	_viewport.add_child(pole_root)

	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.085
	sm.bottom_radius = 0.12
	sm.height = 4.6
	shaft.mesh = sm
	shaft.position = Vector3(0.0, 2.3, 0.0)
	shaft.material_override = wood_mat
	pole_root.add_child(shaft)

	var crossarm := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.35, 0.09, 0.09)
	crossarm.mesh = cm
	crossarm.position = Vector3(0.0, 4.15, 0.0)
	crossarm.material_override = wood_mat
	pole_root.add_child(crossarm)

	for ix: float in [-0.52, 0.52]:
		var ins := MeshInstance3D.new()
		var im := CylinderMesh.new()
		im.top_radius = 0.025
		im.bottom_radius = 0.032
		im.height = 0.11
		ins.mesh = im
		ins.position = Vector3(ix, 4.24, 0.0)
		ins.material_override = iron_mat
		pole_root.add_child(ins)

	var wire := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.009
	wm.bottom_radius = 0.009
	wm.height = 2.6
	wire.mesh = wm
	wire.position = Vector3(-0.78, 3.12, 0.12)
	wire.rotation.z = -0.34
	wire.rotation.x = 0.18
	wire.material_override = iron_mat
	pole_root.add_child(wire)


func _add_dead_tree_silhouette(pos: Vector3, scale_f: float, yaw: float, bark_mat: Material) -> void:
	var tree := Node3D.new()
	tree.position = pos
	tree.rotation.y = yaw
	_viewport.add_child(tree)

	_add_branch(tree, Vector3(0.0, 1.55 * scale_f, 0.0), Vector3(0.03, 0.0, 0.05), 0.16 * scale_f, 0.09 * scale_f, 3.1 * scale_f, bark_mat)
	_add_branch(tree, Vector3(0.28 * scale_f, 2.45 * scale_f, 0.08 * scale_f), Vector3(0.18, 0.0, -0.72), 0.07 * scale_f, 0.025 * scale_f, 1.55 * scale_f, bark_mat)
	_add_branch(tree, Vector3(-0.32 * scale_f, 2.72 * scale_f, -0.10 * scale_f), Vector3(-0.22, 0.0, 0.68), 0.06 * scale_f, 0.02 * scale_f, 1.45 * scale_f, bark_mat)
	_add_branch(tree, Vector3(0.12 * scale_f, 3.25 * scale_f, -0.18 * scale_f), Vector3(-0.46, 0.0, -0.35), 0.045 * scale_f, 0.015 * scale_f, 1.15 * scale_f, bark_mat)


func _add_branch(
	parent: Node3D,
	pos: Vector3,
	rot_rad: Vector3,
	r_bottom: float,
	r_top: float,
	len_m: float,
	mat: Material
) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bottom
	cm.top_radius = r_top
	cm.height = len_m
	cm.radial_segments = 8
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot_rad
	mi.material_override = mat
	parent.add_child(mi)


func _add_cylinder_prop(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	mi.mesh = cm
	mi.position = pos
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
