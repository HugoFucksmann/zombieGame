class_name GroundFogLayer3D
extends MeshInstance3D

## Capa rasante de niebla en el suelo (2 triángulos + shader procedural FBM con depth fade).
## Se centra alrededor del jugador/cámara pero usa coordenadas XZ del mundo para no deslizarse.

const GROUND_FOG_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 fog_color : source_color = vec3(0.11, 0.13, 0.155);
uniform float fog_opacity : hint_range(0.0, 1.0) = 0.34;
uniform float wind_speed = 0.022;
uniform float radius_m = 68.0;
uniform float soft_fade_m = 0.36;
uniform vec2 center_xz = vec2(0.0, 0.0);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.54 * vnoise(p);
	p = p * 2.07 + vec2(11.3, 7.9);
	v += 0.28 * vnoise(p);
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Descartar píxeles fuera del radio o demasiado cercanos antes de evaluar ruido/profundidad
	float dist_edge = length(v_world_pos.xz - center_xz);
	float edge_fade = 1.0 - smoothstep(radius_m * 0.48, radius_m * 0.96, dist_edge);
	float cam_dist = -VERTEX.z;
	float near_fade = smoothstep(1.2, 4.8, cam_dist);
	float mask_fade = edge_fade * near_fade;
	if (mask_fade <= 0.004) {
		discard;
	}

	vec2 uv_w = v_world_pos.xz * 0.052;
	float t = TIME * wind_speed;
	float n1 = fbm(uv_w + vec2(t * 1.1, t * 0.45));
	float n2 = fbm(uv_w * 1.65 - vec2(t * 0.65, -t * 0.85));
	float wisps = smoothstep(0.24, 0.76, n1 * 0.62 + n2 * 0.38);

	// Soft-intersection contra muros, vehículos y piernas usando profundidad de escena
	float depth_raw = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float w_safe = abs(view_pos.w) < 0.0001 ? 0.0001 : view_pos.w;
	view_pos.xyz /= w_safe;
	float depth_diff = max(0.0, (-view_pos.z) - cam_dist);
	float soft_intersect = smoothstep(0.0, max(0.08, soft_fade_m), depth_diff);

	float alpha = fog_opacity * wisps * mask_fade * soft_intersect;
	ALBEDO = fog_color;
	ALPHA = clamp(alpha, 0.0, 0.72);
}
"""

var _shader_mat: ShaderMaterial
var _radius_m: float = 68.0
var _height_y: float = 0.28
var _soft_fade_m: float = 0.36


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebuild_mesh_and_material()


func configure(p_radius_m: float, p_height_y: float, p_soft_fade_m: float) -> void:
	_radius_m = maxf(16.0, p_radius_m)
	_height_y = p_height_y
	_soft_fade_m = maxf(0.08, p_soft_fade_m)
	_rebuild_mesh_and_material()


func _rebuild_mesh_and_material() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(_radius_m * 2.0, _radius_m * 2.0)
	plane.subdivide_width = 0
	plane.subdivide_depth = 0
	mesh = plane

	if _shader_mat == null:
		var sh := Shader.new()
		sh.code = GROUND_FOG_SHADER_CODE
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = sh
		material_override = _shader_mat

	_shader_mat.set_shader_parameter("radius_m", _radius_m)
	_shader_mat.set_shader_parameter("soft_fade_m", _soft_fade_m)


func update_position(center_world_pos: Vector3) -> void:
	if not visible:
		return
	global_position = Vector3(center_world_pos.x, center_world_pos.y + _height_y, center_world_pos.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("center_xz", Vector2(center_world_pos.x, center_world_pos.z))


func update_atmosphere(
	center_world_pos: Vector3,
	fog_color: Color,
	opacity: float,
	wind_speed: float,
	layer_enabled: bool
) -> void:
	visible = layer_enabled and opacity > 0.005
	if not visible:
		return
	global_position = Vector3(center_world_pos.x, center_world_pos.y + _height_y, center_world_pos.z)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("fog_color", fog_color)
		_shader_mat.set_shader_parameter("fog_opacity", clampf(opacity, 0.0, 0.85))
		_shader_mat.set_shader_parameter("wind_speed", wind_speed)
		_shader_mat.set_shader_parameter("center_xz", Vector2(center_world_pos.x, center_world_pos.z))
