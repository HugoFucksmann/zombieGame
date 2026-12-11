class_name MutantActor3D
extends CharacterBody3D

## Representación física pooled (nivel SimLod.Tier.NEAR) de un mutado.
## Soporta variantes visuales, desmembramiento (arrastrarse lento), derribo y levantarse.

var mutant_id: StringName = &""
var is_pooled_active: bool = false

var _collision_shape: CollisionShape3D
var _capsule_shape: CapsuleShape3D

var _visual_pivot: Node3D
var _body_root: Node3D
var _head_mesh: MeshInstance3D
var _torso_mesh: MeshInstance3D
var _left_arm: MeshInstance3D
var _right_arm: MeshInstance3D
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _acc_backpack: MeshInstance3D
var _acc_cap: MeshInstance3D
var _acc_vest: MeshInstance3D
var _acc_shoulders: Node3D
var _wound_patch: MeshInstance3D

var _skin_mat: StandardMaterial3D
var _torso_mat: StandardMaterial3D
var _pants_mat: StandardMaterial3D
var _acc_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D

var _base_skin: Color = Color(0.5, 0.56, 0.44, 1.0)
var _base_torso: Color = Color(0.32, 0.36, 0.42, 1.0)
var _anim_phase: float = 0.0
var _head_tilt: float = 0.0
var _gravity_strength: float = 24.0
## Mundo, aliados, otros mutados y rejas: con lo que choca al caminar.
const MOVE_MASK: int = EntityTags.LAYER_WORLD_SOLID | EntityTags.LAYER_ALLY | EntityTags.LAYER_MUTANT | EntityTags.LAYER_BALLISTIC_TRANSPARENT
## Altura del apoyo bajo el cadáver (se mide una vez al morir); NAN = aún sin medir.
var _dead_floor_y: float = NAN
var _current_record: MutantRecord
var _current_arch: MutantArchetypeData
var _current_variant: MutantVariantData
var _was_vaulting: bool = false
var _was_pit_trapped: bool = false
var _locomotion_vel: Vector2 = Vector2.ZERO
var _applied_dismembered: bool = false

## Modelo esquelético por variante (se instancia al primer uso y se reutiliza). Vacío = cuerpo de cajas.
static var _scene_cache: Dictionary = {} # model_path -> PackedScene

var _skel_models: Dictionary = {}  # model_path -> {"model": Node3D, "clips": MutantClipDriver, "meshes": Array[MeshInstance3D]}
var _skel: Dictionary = {}
var _skel_active: bool = false
var _desync: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = MOVE_MASK
	visible = false

	_collision_shape = CollisionShape3D.new()
	_capsule_shape = CapsuleShape3D.new()
	_capsule_shape.radius = 0.36
	_capsule_shape.height = 1.75
	_collision_shape.shape = _capsule_shape
	_collision_shape.position = Vector3(0.0, 0.88, 0.0)
	add_child(_collision_shape)

	_build_visual_rig()


func _build_visual_rig() -> void:
	_visual_pivot = Node3D.new()
	add_child(_visual_pivot)

	_body_root = Node3D.new()
	_visual_pivot.add_child(_body_root)

	_skin_mat = StandardMaterial3D.new()
	_skin_mat.roughness = 0.92
	_torso_mat = StandardMaterial3D.new()
	_torso_mat.roughness = 0.90
	_pants_mat = StandardMaterial3D.new()
	_pants_mat.roughness = 0.94
	_acc_mat = StandardMaterial3D.new()
	_acc_mat.roughness = 0.80

	var blood_mat := StandardMaterial3D.new()
	blood_mat.albedo_color = Color(0.24, 0.03, 0.03, 1.0)
	blood_mat.roughness = 0.55

	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.75, 0.62, 0.32, 1.0)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(0.55, 0.38, 0.14, 1.0)
	_eye_mat.emission_energy_multiplier = 0.7

	_left_leg = _make_box(Vector3(0.17, 0.72, 0.19), Vector3(-0.14, 0.36, 0.0), _pants_mat)
	_right_leg = _make_box(Vector3(0.17, 0.72, 0.19), Vector3(0.14, 0.36, 0.0), _pants_mat)
	_torso_mesh = _make_box(Vector3(0.46, 0.68, 0.27), Vector3(0.0, 1.06, 0.0), _torso_mat)
	_wound_patch = _make_box(Vector3(0.24, 0.28, 0.29), Vector3(-0.06, 1.08, -0.01), blood_mat)
	_head_mesh = _make_box(Vector3(0.29, 0.32, 0.29), Vector3(0.0, 1.56, -0.05), _skin_mat)
	# Cuencas oculares oscuras y ojos infectados tenues
	_make_box(Vector3(0.07, 0.035, 0.03), Vector3(-0.07, 1.59, -0.20), _eye_mat)
	_make_box(Vector3(0.07, 0.035, 0.03), Vector3(0.07, 1.59, -0.20), _eye_mat)

	_left_arm = _make_box(Vector3(0.13, 0.58, 0.13), Vector3(-0.32, 1.12, -0.18), _skin_mat)
	_right_arm = _make_box(Vector3(0.13, 0.58, 0.13), Vector3(0.32, 1.12, -0.18), _skin_mat)

	_acc_backpack = _make_box(Vector3(0.35, 0.44, 0.20), Vector3(0.0, 1.08, 0.22), _acc_mat)
	_acc_cap = _make_box(Vector3(0.32, 0.10, 0.38), Vector3(0.0, 1.74, -0.07), _acc_mat)
	_acc_vest = _make_box(Vector3(0.50, 0.54, 0.31), Vector3(0.0, 1.08, 0.0), _acc_mat)

	_acc_shoulders = Node3D.new()
	_body_root.add_child(_acc_shoulders)
	var sh_l := MeshInstance3D.new()
	var sh_box := BoxMesh.new()
	sh_box.size = Vector3(0.24, 0.24, 0.32)
	sh_l.mesh = sh_box
	sh_l.position = Vector3(-0.35, 1.34, 0.0)
	sh_l.material_override = _acc_mat
	_acc_shoulders.add_child(sh_l)
	var sh_r := MeshInstance3D.new()
	sh_r.mesh = sh_box
	sh_r.position = Vector3(0.35, 1.34, 0.0)
	sh_r.material_override = _acc_mat
	_acc_shoulders.add_child(sh_r)


func _make_box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	_body_root.add_child(mi)
	return mi


func activate(rec: MutantRecord, arch: MutantArchetypeData, variant: MutantVariantData) -> void:
	_current_record = rec
	_current_arch = arch
	_current_variant = variant
	mutant_id = rec.mutant_id
	is_pooled_active = true

	global_position = rec.position
	velocity = Vector3.ZERO
	_locomotion_vel = Vector2.ZERO
	_dead_floor_y = NAN
	_anim_phase = randf() * TAU
	_head_tilt = randf_range(-0.22, 0.22)
	_was_vaulting = MutantStateMachine.is_in_air_crossing(rec.ai_state) or MutantStateMachine.is_held(rec.ai_state)
	_was_pit_trapped = (rec.ai_state == MutantStateMachine.AiState.PIT_TRAPPED)

	_visual_pivot.position = Vector3.ZERO
	_visual_pivot.rotation = Vector3(0.0, rec.yaw, 0.0)
	_head_mesh.rotation.z = _head_tilt
	_left_arm.rotation = Vector3.ZERO
	_right_arm.rotation = Vector3.ZERO
	_left_leg.rotation = Vector3.ZERO
	_right_leg.rotation = Vector3.ZERO

	collision_layer = EntityTags.LAYER_MUTANT
	collision_mask = MOVE_MASK
	visible = true
	add_to_group(EntityTags.GROUP_MUTANT)
	set_meta(EntityTags.META_ENTITY_ID, mutant_id)
	set_meta(EntityTags.META_ALERTED, rec.is_alerted())
	set_meta(EntityTags.META_ATTACKING, rec.is_attacking())

	_apply_appearance(arch, variant, rec.is_dismembered)
	_applied_dismembered = rec.is_dismembered
	_attach_skeletal(arch, variant)


static func preload_variant_scene(path: String) -> PackedScene:
	if path.is_empty():
		return null
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene != null:
		_scene_cache[path] = scene
	return scene


func has_skeletal_variant(path: String) -> bool:
	return _skel_models.has(path)


func has_any_skeletal() -> bool:
	return not _skel_models.is_empty()


func prewarm_skeletal_variant(path: String, clip_profile: StringName = &"common") -> bool:
	if path.is_empty() or _visual_pivot == null:
		return false
	if _skel_models.has(path):
		return true
	var scene: PackedScene = preload_variant_scene(path)
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	if model == null:
		return false
	model.rotation.y = PI  # el glTF mira a +Z; el juego usa -Z como frente
	model.visible = false
	_visual_pivot.add_child(model)
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	MutantSurfaceSetup.apply(meshes)
	var clips := MutantClipDriver.new(model, clip_profile)
	var idle_clip: StringName = MutantClipDriver.get_clip_set(clip_profile)["idle"]
	var ground_low: float = 0.0
	if clips.player.has_animation(idle_clip):
		clips.player.play(idle_clip)
		clips.player.advance(0.3)
		ground_low = SkinnedBounds.lowest_y(model)
	clips.stop()
	_skel_models[path] = {"model": model, "clips": clips, "meshes": meshes, "ground_low": ground_low}
	return true


## Muestra el modelo esquelético de la variante (si existe) en lugar del cuerpo de cajas.
func _attach_skeletal(arch: MutantArchetypeData, variant: MutantVariantData) -> void:
	for entry: Dictionary in _skel_models.values():
		(entry["model"] as Node3D).visible = false
	_skel_active = false
	_skel = {}
	var path: String = variant.model_path
	if path.is_empty() or not prewarm_skeletal_variant(path, arch.clip_profile):
		_body_root.visible = true
		return
	_skel = _skel_models[path]
	var m := _skel["model"] as Node3D
	m.visible = true
	var base_scale: float = arch.visual_scale if arch.visual_scale > 0.0 else (arch.body_height / 1.8)
	var s: float = base_scale * variant.scale_height
	m.scale = Vector3(s, s, s)
	m.position.y = -float(_skel.get("ground_low", 0.0)) * s  # pies sobre el suelo con la pose de idle
	_body_root.visible = false
	_skel_active = true
	_desync = randf()
	(_skel["clips"] as MutantClipDriver).reset()


static func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c: Node in n.get_children():
		_collect_meshes(c, out)


func _update_skeletal_pose(delta: float) -> void:
	_visual_pivot.rotation.y = MathUtils.damp_angle(_visual_pivot.rotation.y, _current_record.yaw, 10.0, delta)
	_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, 0.0, 12.0, delta)
	var target_pivot_y: float = -0.78 if _current_record.ai_state == MutantStateMachine.AiState.PIT_TRAPPED else 0.0
	_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, target_pivot_y, 12.0, delta)
	var profile: StringName = _current_arch.clip_profile if _current_arch != null else &"common"
	(_skel["clips"] as MutantClipDriver).update(_current_record, Vector2(velocity.x, velocity.z).length(), _desync, profile)


func deactivate() -> void:
	is_pooled_active = false
	mutant_id = &""
	_current_record = null
	_current_arch = null
	_current_variant = null
	_was_vaulting = false
	_was_pit_trapped = false
	_locomotion_vel = Vector2.ZERO
	_applied_dismembered = false
	_dead_floor_y = NAN
	for entry: Dictionary in _skel_models.values():
		(entry["clips"] as MutantClipDriver).stop()
	_skel = {}
	_skel_active = false
	visible = false
	collision_layer = 0
	collision_mask = MOVE_MASK
	remove_from_group(EntityTags.GROUP_MUTANT)
	velocity = Vector3.ZERO
	if has_meta(EntityTags.META_ENTITY_ID):
		remove_meta(EntityTags.META_ENTITY_ID)
	if has_meta(EntityTags.META_ALERTED):
		remove_meta(EntityTags.META_ALERTED)
	if has_meta(EntityTags.META_ATTACKING):
		remove_meta(EntityTags.META_ATTACKING)


func _apply_appearance(arch: MutantArchetypeData, variant: MutantVariantData, dismembered: bool) -> void:
	var is_tank: bool = (arch.archetype_id == &"tank")
	var is_crawler: bool = (arch.clip_profile == &"crawler")
	var width_mult: float = 1.42 if is_tank else (0.94 if arch.archetype_id == &"long" else 1.0)
	var w_scale: float = variant.scale_width * width_mult
	var base_h: float = arch.visual_scale if is_crawler else (arch.body_height / 1.75)
	var h_scale: float = variant.scale_height * base_h

	_body_root.scale = Vector3(w_scale, h_scale, w_scale)

	_base_skin = variant.skin_color.darkened(0.22)
	_base_torso = variant.torso_color.darkened(0.24)
	_skin_mat.albedo_color = _base_skin
	_torso_mat.albedo_color = _base_torso
	_pants_mat.albedo_color = variant.pants_color.darkened(0.26)
	_acc_mat.albedo_color = Color(0.42, 0.18, 0.10, 1.0) if variant.accessory == MutantVariantData.AccessoryType.VEST else Color(0.18, 0.17, 0.16, 1.0)
	if _eye_mat != null:
		_eye_mat.emission = Color(0.75, 0.18, 0.12, 1.0) if is_tank else Color(0.55, 0.38, 0.14, 1.0)

	_acc_backpack.visible = (variant.accessory == MutantVariantData.AccessoryType.BACKPACK)
	_acc_cap.visible = (variant.accessory == MutantVariantData.AccessoryType.CAP)
	_acc_vest.visible = (variant.accessory == MutantVariantData.AccessoryType.VEST)
	_acc_shoulders.visible = is_tank or (variant.accessory == MutantVariantData.AccessoryType.SHOULDER_PLATES)

	_capsule_shape.radius = arch.body_radius
	_update_dismember_pose(dismembered)


func _update_dismember_pose(dismembered: bool) -> void:
	_right_arm.visible = not dismembered
	_left_leg.visible = not dismembered
	var arch_height: float = _current_arch.body_height if _current_arch != null else 1.75
	if dismembered:
		_capsule_shape.height = minf(0.90, arch_height)
		_collision_shape.position.y = _capsule_shape.height * 0.5
	else:
		_capsule_shape.height = arch_height
		_collision_shape.position.y = _capsule_shape.height * 0.5


func step_physics(delta: float) -> void:
	if not is_pooled_active or _current_record == null:
		return

	set_meta(EntityTags.META_ALERTED, _current_record.is_alerted())
	set_meta(EntityTags.META_ATTACKING, _current_record.is_attacking())

	if _current_record.is_dead:
		if _was_vaulting or _was_pit_trapped:
			_was_vaulting = false
			_was_pit_trapped = false
			_locomotion_vel = Vector2.ZERO
			global_position = _current_record.position
		velocity = Vector3.ZERO
		collision_layer = 0
		collision_mask = EntityTags.LAYER_WORLD_SOLID
		if is_in_group(EntityTags.GROUP_MUTANT):
			remove_from_group(EntityTags.GROUP_MUTANT)
		# Si murió en pleno salto sobre una reja, deja caer el cuerpo hasta su apoyo (suelo, pasarela o azotea; no
		# siempre el suelo del mundo: un mutado muerto en una cubierta no debe hundirse a través de ella).
		if is_nan(_dead_floor_y):
			_dead_floor_y = _measure_floor_y(global_position)
		var rest_y: float = _dead_floor_y + 0.05
		if global_position.y > rest_y + 0.01:
			global_position.y = maxf(rest_y, MathUtils.damp_float(global_position.y, rest_y, 10.0, delta))
			_current_record.position.y = global_position.y
		if _skel_active:
			_update_skeletal_pose(delta)
			return
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -1.52, 14.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.22, 14.0, delta)
		return

	# Cruce cinemático o en una pila (cuerpo, escalón, ancla): la simulación manda la posición; sin chocar con nada.
	if MutantStateMachine.is_in_air_crossing(_current_record.ai_state) or MutantStateMachine.is_held(_current_record.ai_state):
		_was_vaulting = true
		_locomotion_vel = Vector2.ZERO
		collision_mask = 0
		velocity = Vector3.ZERO
		global_position = _current_record.position
		_update_visual_pose(delta)
		return

	# Atrapado en un foso o mordiendo pegado a su víctima: la simulación manda la posición; sigue siendo golpeable.
	if _current_record.ai_state == MutantStateMachine.AiState.PIT_TRAPPED or _current_record.ai_state == MutantStateMachine.AiState.BITING:
		_was_pit_trapped = true
		_locomotion_vel = Vector2.ZERO
		collision_layer = EntityTags.LAYER_MUTANT
		collision_mask = 0
		velocity = Vector3.ZERO
		global_position = _current_record.position
		_update_visual_pose(delta)
		return

	if _was_vaulting or _was_pit_trapped:
		_was_vaulting = false
		_was_pit_trapped = false
		_locomotion_vel = Vector2.ZERO
		global_position = _current_record.position
		velocity = Vector3.ZERO

	collision_mask = MOVE_MASK
	var kb: Vector3 = _current_record.knockback_velocity
	var target_vel: Vector3 = _current_record.desired_velocity
	if MutantStateMachine.can_move(_current_record.ai_state):
		_locomotion_vel.x = MathUtils.damp_float(_locomotion_vel.x, target_vel.x, 10.0, delta)
		_locomotion_vel.y = MathUtils.damp_float(_locomotion_vel.y, target_vel.z, 10.0, delta)
	else:
		_locomotion_vel.x = MathUtils.damp_float(_locomotion_vel.x, 0.0, 14.0, delta)
		_locomotion_vel.y = MathUtils.damp_float(_locomotion_vel.y, 0.0, 14.0, delta)
	velocity.x = _locomotion_vel.x + kb.x
	velocity.z = _locomotion_vel.y + kb.z

	if kb.length_squared() > 0.001:
		_current_record.knockback_velocity = kb.move_toward(Vector3.ZERO, 18.0 * delta)

	if not is_on_floor():
		velocity.y -= _gravity_strength * delta
	else:
		velocity.y = 0.0

	# Un nodo que no procesa (pausa, raíz deshabilitada en tests) sale del espacio físico: sin él no hay barrido.
	if can_process():
		move_and_slide()
	_current_record.position = global_position
	_current_record.wall_normal = _wall_contact_normal()
	_update_visual_pose(delta)


## Altura del primer sólido del mundo bajo `pos` (o 0 si no hay espacio físico o nada debajo).
func _measure_floor_y(pos: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var hit: Dictionary = ObstacleProbeUtils.cast_ray(
		get_world_3d().direct_space_state, pos + Vector3(0.0, 0.3, 0.0), pos + Vector3(0.0, -60.0, 0.0), [get_rid()],
		EntityTags.LAYER_WORLD_SOLID
	)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0


## Normal en planta (media) de los muros estáticos que toca el cuerpo tras moverse; cero si no toca ninguno.
## Ignora suelos/rampas y otros cuerpos móviles (mutados, personajes): solo sirve para rodear obstáculos fijos.
func _wall_contact_normal() -> Vector3:
	var sum := Vector3.ZERO
	for i: int in get_slide_collision_count():
		var col: KinematicCollision3D = get_slide_collision(i)
		var n: Vector3 = col.get_normal()
		if absf(n.y) > 0.5 or col.get_collider() is CharacterBody3D:
			continue
		sum += Vector3(n.x, 0.0, n.z)
	return sum.normalized() if sum.length_squared() > 0.0001 else Vector3.ZERO


func _update_visual_pose(delta: float) -> void:
	if _current_record.is_dismembered != _applied_dismembered:
		_applied_dismembered = _current_record.is_dismembered
		_update_dismember_pose(_applied_dismembered)

	if _skel_active:
		_update_skeletal_pose(delta)
		return

	_visual_pivot.rotation.y = MathUtils.damp_angle(_visual_pivot.rotation.y, _current_record.yaw, 10.0, delta)

	var state: MutantStateMachine.AiState = _current_record.ai_state
	if MutantStateMachine.is_in_air_crossing(state):
		if _current_record.traversal.is_graceful():
			# Pesado: pasa por encima a zancadas, erguido y sin caerse
			var sp: float = _current_record.traversal.progress
			_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -0.22, 10.0, delta)
			_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.0, 12.0, delta)
			if _current_record.traversal.style == TraversalMotion.Style.LADDER:
				# Trepa: cuerpo erguido pegado a la pared, brazos arriba y piernas alternando por peldaño
				var rungs: float = maxf(1.0, absf(_current_record.traversal.end.y - _current_record.traversal.start.y) / TraversalMotion.LADDER_RUNG_M)
				var climb: float = sin(sp * rungs * PI)
				_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -0.05, 10.0, delta)
				_left_leg.rotation.x = -0.9 + climb * 0.8
				_right_leg.rotation.x = -0.9 - climb * 0.8
				_left_arm.rotation.x = -2.5 + climb * 0.35
				_right_arm.rotation.x = -2.5 - climb * 0.35
				return
			var stride: float = sin(sp * 16.0)
			_left_leg.rotation.x = stride * 0.9
			_right_leg.rotation.x = -stride * 0.9
			_left_arm.rotation.x = -1.2 + stride * 0.25
			_right_arm.rotation.x = -1.2 - stride * 0.25
			return
		# Vuelco: choque (rebote hacia atrás) -> remonte inclinándose sobre el borde -> cae de bruces
		var p: float = _current_record.traversal.progress
		var pitch: float
		var lift: float
		if p < TraversalMotion.TUMBLE_IMPACT_END:
			pitch = lerpf(-0.14, 0.20, p / TraversalMotion.TUMBLE_IMPACT_END)
			lift = 0.0
		elif p < TraversalMotion.TUMBLE_TOP_END:
			var u: float = (p - TraversalMotion.TUMBLE_IMPACT_END) / (TraversalMotion.TUMBLE_TOP_END - TraversalMotion.TUMBLE_IMPACT_END)
			pitch = lerpf(0.20, -1.15, u * u * (3.0 - 2.0 * u))
			lift = 0.10 * u
		else:
			var u2: float = (p - TraversalMotion.TUMBLE_TOP_END) / (1.0 - TraversalMotion.TUMBLE_TOP_END)
			pitch = lerpf(-1.15, -1.48, u2)
			lift = lerpf(0.10, 0.24, u2) # coincide con la pose de KNOCKED_DOWN
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, pitch, 18.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, lift, 18.0, delta)
		var flail: float = sin(p * 22.0) * 0.35
		_left_arm.rotation.x = -1.9 + flail
		_right_arm.rotation.x = -1.7 - flail
		_left_leg.rotation.x = 0.5 - flail * 0.5
		_right_leg.rotation.x = -0.4 + flail * 0.5
		return
	elif state == MutantStateMachine.AiState.KNOCKED_DOWN:
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -1.48, 14.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.24, 14.0, delta)
		return
	elif state == MutantStateMachine.AiState.GETTING_UP:
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -0.35, 6.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.12, 6.0, delta)
		return
	elif state == MutantStateMachine.AiState.PIT_TRAPPED:
		_anim_phase += delta * 9.0
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, 0.18, 12.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, -0.78, 12.0, delta)
		_left_arm.rotation.x = -2.1 + sin(_anim_phase) * 0.42
		_right_arm.rotation.x = -2.1 - sin(_anim_phase) * 0.42
		_left_leg.rotation.x = 0.0
		_right_leg.rotation.x = 0.0
		return

	# Presionando contra un obstáculo que va a superar: se abalanza con los brazos arriba arañando
	if state == MutantStateMachine.AiState.CHASE and _current_record.barrier_pressure_timer > 0.05 and not _current_record.is_dismembered:
		_anim_phase += delta * 14.0
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -0.55, 14.0, delta)
		# Pila: los que empujan desde atrás lo van subiendo contra el obstáculo (efecto visual; la lógica ya suma alcance)
		var pile_lift: float = float(mini(_current_record.last_crowd_behind, 3)) * 0.12
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, pile_lift, 8.0, delta)
		_left_arm.rotation.x = -2.2 + sin(_anim_phase) * 0.35
		_right_arm.rotation.x = -2.0 - sin(_anim_phase) * 0.35
		_left_leg.rotation.x = sin(_anim_phase * 0.6) * 0.35
		_right_leg.rotation.x = -sin(_anim_phase * 0.6) * 0.35
		return

	var is_crawler_profile: bool = (_current_arch != null and _current_arch.clip_profile == &"crawler")
	if _current_record.is_dismembered or (is_crawler_profile and state != MutantStateMachine.AiState.ATTACK):
		# Arrastrándose pegado al suelo (desmembrado o arquetipo rastrero)
		_anim_phase += delta * (6.0 if velocity.length_squared() > 0.05 else 1.2)
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -1.16, 10.0, delta)
		_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.30, 10.0, delta)
		_left_arm.rotation.x = -1.25 + sin(_anim_phase) * 0.45
		_right_arm.rotation.x = -1.25 - sin(_anim_phase) * 0.45
		_right_leg.rotation.x = cos(_anim_phase) * 0.22
		return

	_visual_pivot.position.y = MathUtils.damp_float(_visual_pivot.position.y, 0.0, 12.0, delta)
	var speed: float = Vector2(velocity.x, velocity.z).length()
	if state == MutantStateMachine.AiState.ATTACK:
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, -0.38, 16.0, delta)
		_left_arm.rotation.x = -1.45
		_right_arm.rotation.x = -1.45
	elif speed > 0.2:
		_anim_phase += delta * speed * 2.2
		var lean: float = -0.14 if state == MutantStateMachine.AiState.CHASE else -0.05
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, lean, 10.0, delta)
		_left_leg.rotation.x = sin(_anim_phase) * 0.55
		_right_leg.rotation.x = -sin(_anim_phase) * 0.55
		var arm_raise: float = -1.25 if state == MutantStateMachine.AiState.CHASE else -0.55
		_left_arm.rotation.x = arm_raise + cos(_anim_phase) * 0.18
		_right_arm.rotation.x = arm_raise - cos(_anim_phase) * 0.18
	else:
		_visual_pivot.rotation.x = MathUtils.damp_float(_visual_pivot.rotation.x, 0.0, 8.0, delta)
		_left_leg.rotation.x = 0.0
		_right_leg.rotation.x = 0.0
		_left_arm.rotation.x = -0.25
		_right_arm.rotation.x = -0.25


func trigger_hit_flash() -> void:
	if _skel_active and _skel.has("clips"):
		(_skel["clips"] as MutantClipDriver).trigger_hit_reaction()
