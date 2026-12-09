class_name MutantSurfaceSetup
extends RefCounted

## Acabado de superficies de los mutados (GLB generados con `tools/blender/build_mutant_pustule.py`).
## El glTF solo trae albedo/normal/roughness horneados; aquí se añade lo que Blender no exporta:
## subsurface scattering y capa húmeda en la piel, color por vértice en granos/ojos/dientes y brillo clearcoat.

const SKIN_SSS_STRENGTH: float = 0.45
const SKIN_CLEARCOAT: float = 0.22
const SKIN_CLEARCOAT_ROUGHNESS: float = 0.28
const PUSTULE_CLEARCOAT: float = 0.8
const CLOTH_ROUGHNESS_MIN: float = 0.8
const PUSTULE_DETAIL_SCALE: float = 14.0
const GLOW_EYE_COLOR: Color = Color(1.0, 0.42, 0.1)
const GLOW_EYE_ENERGY: float = 2.5

static var _detail_normal: NoiseTexture2D


## Ajusta los materiales de todos los `MeshInstance3D` del modelo según el nombre de la malla.
## `with_sss` = false en LOD lejano / bajas calidades (el subsurface es la parte más cara).
static func apply(meshes: Array[MeshInstance3D], with_sss: bool = true) -> void:
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null:
			continue
		var mat := src.duplicate() as StandardMaterial3D
		var n: String = String(mi.name)
		if n.begins_with("MutantBody"):
			mat.subsurf_scatter_enabled = with_sss
			mat.subsurf_scatter_strength = SKIN_SSS_STRENGTH
			mat.subsurf_scatter_skin_mode = true
			mat.clearcoat_enabled = true
			mat.clearcoat = SKIN_CLEARCOAT
			mat.clearcoat_roughness = SKIN_CLEARCOAT_ROUGHNESS
			mat.rim_enabled = true
			mat.rim = 0.25
			mat.rim_tint = 0.6
		elif n.begins_with("MutantPustules"):
			mat.vertex_color_use_as_albedo = true
			mat.normal_enabled = true                       # relieve fino (poros / irregularidades) sin UVs: triplanar
			mat.normal_texture = _get_detail_normal()
			mat.normal_scale = 0.7
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3.ONE * PUSTULE_DETAIL_SCALE
			mat.clearcoat_enabled = true
			mat.clearcoat = PUSTULE_CLEARCOAT
			mat.clearcoat_roughness = 0.12
			mat.subsurf_scatter_enabled = with_sss
			mat.subsurf_scatter_strength = 0.6
		elif n.begins_with("MutantEyesGlow"):
			# ojos incandescentes (necrófago): el color por vértice da el iris, la emisión el brillo en la oscuridad
			mat.vertex_color_use_as_albedo = true
			mat.emission_enabled = true
			mat.emission = GLOW_EYE_COLOR
			mat.emission_energy_multiplier = GLOW_EYE_ENERGY
		elif n.begins_with("MutantEyes") or n.begins_with("MutantMouth") or n.begins_with("MutantTeeth"):
			mat.vertex_color_use_as_albedo = true
		elif n.begins_with("MutantPants") or n.begins_with("MutantShirt"):
			mat.roughness = maxf(mat.roughness, CLOTH_ROUGHNESS_MIN)
		else:
			continue
		mi.set_surface_override_material(0, mat)


static func _get_detail_normal() -> NoiseTexture2D:
	if _detail_normal == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.045
		noise.fractal_octaves = 4
		_detail_normal = NoiseTexture2D.new()
		_detail_normal.noise = noise
		_detail_normal.width = 256
		_detail_normal.height = 256
		_detail_normal.seamless = true
		_detail_normal.as_normal_map = true
		_detail_normal.bump_strength = 6.0
	return _detail_normal
