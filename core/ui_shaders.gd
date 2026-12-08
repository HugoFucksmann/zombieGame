class_name UiShaders
extends RefCounted

## Fábrica cacheada de shaders nativos 2D (`canvas_item`) para la estética horror AA:
## - Paneles ahumados con disolución orgánica en humo hacia la escena 3D.
## - Atmósfera horror (viñeta, niebla en movimiento, grano sutil).
## - Vida sutil sobre capturas/fondos del menú principal.

static var _smoky_panel_shader: Shader
static var _atmosphere_shader: Shader
static var _backdrop_motion_shader: Shader
static var _damage_vignette_shader: Shader
static var _menu_fog_shader: Shader


static func make_smoky_panel_material(
	base_color: Color = Color(0.048, 0.064, 0.078, 0.92),
	fade_start: float = 0.54,
	fade_end: float = 0.96,
	smoke_strength: float = 0.14,
	edge_tint: Color = Color(0.11, 0.16, 0.20, 1.0)
) -> ShaderMaterial:
	if _smoky_panel_shader == null:
		_smoky_panel_shader = Shader.new()
		_smoky_panel_shader.code = """
shader_type canvas_item;

uniform vec4 base_color : source_color = vec4(0.048, 0.064, 0.078, 0.92);
uniform vec4 edge_tint : source_color = vec4(0.11, 0.16, 0.20, 1.0);
uniform float fade_start = 0.54;
uniform float fade_end = 0.96;
uniform float smoke_strength = 0.14;
uniform float vertical_soft = 0.06;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * noise2(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 smoke_uv = vec2(UV.x * 3.4 - TIME * 0.018, UV.y * 4.6 + TIME * 0.012);
	float n = fbm(smoke_uv);
	float n2 = fbm(smoke_uv * 1.9 + vec2(4.2, -TIME * 0.025));
	float mist = mix(n, n2, 0.45) - 0.5;

	float x_shifted = UV.x + mist * smoke_strength;
	float h_mask = 1.0 - smoothstep(fade_start, fade_end, x_shifted);
	float v_top = smoothstep(0.0, vertical_soft, UV.y);
	float v_bot = smoothstep(0.0, vertical_soft, 1.0 - UV.y);
	float v_mask = mix(0.86, 1.0, v_top * v_bot);

	float rim = smoothstep(fade_start - 0.16, fade_end - 0.08, x_shifted) * (1.0 - smoothstep(fade_end - 0.08, fade_end + 0.04, x_shifted));
	vec3 col = mix(base_color.rgb, edge_tint.rgb, clamp(rim * 0.65 + (n - 0.35) * 0.25, 0.0, 1.0));
	float alpha = clamp(base_color.a * h_mask * v_mask, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _smoky_panel_shader
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("edge_tint", edge_tint)
	mat.set_shader_parameter("fade_start", fade_start)
	mat.set_shader_parameter("fade_end", fade_end)
	mat.set_shader_parameter("smoke_strength", smoke_strength)
	return mat


static func make_horror_atmosphere_material(
	vignette_strength: float = 0.62,
	fog_tint: Color = Color(0.14, 0.20, 0.24, 0.12),
	grain_strength: float = 0.026,
	crimson_tint: float = 0.0
) -> ShaderMaterial:
	if _atmosphere_shader == null:
		_atmosphere_shader = Shader.new()
		_atmosphere_shader.code = """
shader_type canvas_item;

uniform float vignette_strength = 0.62;
uniform vec4 fog_tint : source_color = vec4(0.14, 0.20, 0.24, 0.12);
uniform float grain_strength = 0.026;
uniform float crimson_tint = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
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
	vec2 centered = (UV - vec2(0.5)) * vec2(1.15, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.32, 0.88, dist) * vignette_strength;

	float fog_a = noise2(vec2(UV.x * 3.2 - TIME * 0.022, UV.y * 2.4 + TIME * 0.008));
	float fog_b = noise2(vec2(UV.x * 5.8 + TIME * 0.015, UV.y * 4.1 - TIME * 0.010));
	float fog = smoothstep(0.42, 0.88, mix(fog_a, fog_b, 0.45)) * fog_tint.a;

	float grain = (hash21(UV * 620.0 + fract(TIME * 11.0)) - 0.5) * grain_strength;

	vec3 col = mix(vec3(0.01, 0.012, 0.016), fog_tint.rgb, clamp(fog * 3.2, 0.0, 1.0));
	col = mix(col, vec3(0.24, 0.03, 0.03), clamp(crimson_tint * vig, 0.0, 0.85));
	col += vec3(grain);

	float out_alpha = clamp(vig * 0.72 + fog + abs(grain) * 0.5, 0.0, 0.92);
	COLOR = vec4(col, out_alpha);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _atmosphere_shader
	mat.set_shader_parameter("vignette_strength", vignette_strength)
	mat.set_shader_parameter("fog_tint", fog_tint)
	mat.set_shader_parameter("grain_strength", grain_strength)
	mat.set_shader_parameter("crimson_tint", crimson_tint)
	return mat


static func make_horror_backdrop_material(
	ember_pos: Vector2 = Vector2(0.79, 0.77),
	ember_radius: float = 0.24
) -> ShaderMaterial:
	if _backdrop_motion_shader == null:
		_backdrop_motion_shader = Shader.new()
		_backdrop_motion_shader.code = """
shader_type canvas_item;

uniform vec2 ember_pos = vec2(0.79, 0.77);
uniform float ember_radius = 0.24;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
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
	vec2 drift_uv = UV + vec2(sin(TIME * 0.14) * 0.0018, cos(TIME * 0.11) * 0.0012);
	vec4 tex = texture(TEXTURE, clamp(drift_uv, vec2(0.0), vec2(1.0)));

	float mist = noise2(vec2(UV.x * 4.5 - TIME * 0.032, UV.y * 3.0 + TIME * 0.01));
	float mist_band = smoothstep(0.35, 0.85, mist) * smoothstep(0.15, 0.85, UV.x) * 0.07;

	float flicker = 0.90 + 0.10 * sin(TIME * 5.7) * cos(TIME * 3.1);
	float d_ember = length((UV - ember_pos) * vec2(1.55, 1.0));
	float ember = (1.0 - smoothstep(0.0, ember_radius, d_ember)) * 0.14 * flicker;

	vec3 col = tex.rgb;
	col += vec3(0.18, 0.26, 0.30) * mist_band;
	col += vec3(0.95, 0.42, 0.12) * ember;
	COLOR = vec4(col, tex.a);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _backdrop_motion_shader
	mat.set_shader_parameter("ember_pos", ember_pos)
	mat.set_shader_parameter("ember_radius", ember_radius)
	return mat


static func make_damage_vignette_material() -> ShaderMaterial:
	if _damage_vignette_shader == null:
		_damage_vignette_shader = Shader.new()
		_damage_vignette_shader.code = """
shader_type canvas_item;

uniform float hit_intensity = 0.0;
uniform float low_hp_intensity = 0.0;
uniform float horde_intensity = 0.0;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(1.18, 1.05);
	float dist = length(centered);
	float edge = smoothstep(0.36, 0.86, dist);
	float pulse = 0.72 + 0.28 * sin(TIME * 4.8);
	float horde_pulse = 0.50 + 0.50 * sin(TIME * 7.2);
	float low_part = clamp(low_hp_intensity, 0.0, 1.0) * 0.42 * pulse;
	float hit_part = clamp(hit_intensity, 0.0, 1.0) * 0.68;
	float horde_part = clamp(horde_intensity, 0.0, 1.0) * 0.44 * horde_pulse;
	float alpha = clamp(edge * (hit_part + low_part + horde_part), 0.0, 0.82);
	vec3 base_col = mix(vec3(0.42, 0.03, 0.03), vec3(0.66, 0.05, 0.04), clamp(hit_intensity, 0.0, 1.0));
	float horde_blend = clamp(horde_part / max(0.001, hit_part + low_part + horde_part), 0.0, 1.0);
	vec3 col = mix(base_col, vec3(0.74, 0.24, 0.05), horde_blend * 0.65);
	COLOR = vec4(col, alpha);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _damage_vignette_shader
	mat.set_shader_parameter("hit_intensity", 0.0)
	mat.set_shader_parameter("low_hp_intensity", 0.0)
	mat.set_shader_parameter("horde_intensity", 0.0)
	return mat


static func make_menu_fog_material(
	fog_intensity: float = 0.85,
	fog_tint: Color = Color(0.24, 0.27, 0.31, 1.0),
	vignette_strength: float = 0.68,
	crimson_tint: float = 0.0,
	base_veil_alpha: float = 0.18
) -> ShaderMaterial:
	if _menu_fog_shader == null:
		_menu_fog_shader = Shader.new()
		_menu_fog_shader.code = """
shader_type canvas_item;

uniform float fog_intensity = 0.85;
uniform vec4 fog_tint : source_color = vec4(0.24, 0.27, 0.31, 1.0);
uniform float vignette_strength = 0.68;
uniform float crimson_tint = 0.0;
uniform float base_veil_alpha = 0.18;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.37);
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

float fbm4(vec2 p) {
	float v = 0.0;
	float amp = 0.50;
	for (int i = 0; i < 4; i++) {
		v += amp * noise2(p);
		p = p * 2.04 + vec2(19.3, 37.1);
		amp *= 0.50;
	}
	return v;
}

void fragment() {
	vec2 centered = (UV - vec2(0.5, 0.44)) * vec2(1.16, 1.04);
	float dist = length(centered);
	float vig = smoothstep(0.32, 0.94, dist) * vignette_strength;

	// Warping orgánico de dos capas de humo concentrado en el tercio inferior
	vec2 warp = vec2(
		fbm4(vec2(UV.x * 2.2 - TIME * 0.015, UV.y * 1.8 + TIME * 0.008)),
		fbm4(vec2(UV.x * 2.5 + TIME * 0.012, UV.y * 2.1 - TIME * 0.009))
	) - vec2(0.5);

	float layer_a = fbm4(vec2(UV.x * 2.4 - TIME * 0.022, UV.y * 2.0 - TIME * 0.006) + warp * 0.55);
	float layer_b = fbm4(vec2(UV.x * 4.8 + TIME * 0.016, UV.y * 3.4 - TIME * 0.010) - warp * 0.35);
	float wisps = smoothstep(0.30, 0.88, mix(layer_a, layer_b, 0.44));

	// Zona superior limpia en negro profundo; niebla densa subiendo desde abajo
	float bottom_rise = smoothstep(0.46, 0.98, UV.y);
	float right_plume = smoothstep(0.12, 0.88, UV.x) * 0.28 + 0.72;
	float fog_mask = clamp(bottom_rise * right_plume * wisps * fog_intensity, 0.0, 0.88);

	float grain = (hash21(UV * 720.0 + fract(TIME * 7.0)) - 0.5) * 0.013;

	vec3 obsidian = vec3(0.010, 0.012, 0.016);
	vec3 mist_col = mix(fog_tint.rgb, vec3(0.24, 0.035, 0.035), clamp(crimson_tint, 0.0, 0.85));
	vec3 out_rgb = mix(obsidian, mist_col, clamp(fog_mask * 0.72, 0.0, 0.85));
	out_rgb += vec3(grain);

	// Mantener transparencia nítida arriba-centro para no lavar el contraste con gris
	float center_dark = clamp(base_veil_alpha * (0.28 + 0.72 * vig), 0.0, 0.75);
	float out_alpha = clamp(center_dark + vig * 0.42 + fog_mask * 0.42, 0.0, 0.94);
	COLOR = vec4(out_rgb, out_alpha);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _menu_fog_shader
	mat.set_shader_parameter("fog_intensity", fog_intensity)
	mat.set_shader_parameter("fog_tint", fog_tint)
	mat.set_shader_parameter("vignette_strength", vignette_strength)
	mat.set_shader_parameter("crimson_tint", crimson_tint)
	mat.set_shader_parameter("base_veil_alpha", base_veil_alpha)
	return mat


