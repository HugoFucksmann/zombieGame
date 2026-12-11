class_name HumanoidActorVisual3D
extends Node3D

## Presentación 3D compartida para actores humanoides (jugador y acompañantes):
## - Intenta cargar un `.glb` con `Skeleton3D` y librerías Mixamo (`ClipMotionDriver`);
##   si no está disponible, cae al rig procedural de bloques (`HumanoidRigBuilder` + `HumanoidMotionDriver`).
## - Gestiona anclajes de armas (mano, espalda, boca de fuego) propagando el flag `skeletal`,
##   armadura procedural, tinción, rotación suave, retroceso, tambaleo y eventos de pisada.

const CLIP_LIBS: Array[String] = ["pro_rifle", "pro_longbow", "basic_shooter", "pistol", "loose", "pro_melee"]

var _model_path: String = ""
var _built_model_path: String = ""
var _base_tint: Color = Color(0.24, 0.33, 0.42, 1.0)
var _built: bool = false

var _rig: Dictionary = {}
var _skeletal: SkeletalCharacterRig
var _clip_driver: ClipMotionDriver
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _motion_state: Dictionary = {}

var _hand_mount: Node3D
var _back_mount: Node3D
var _hip_mount: Node3D
var _aim_pitch: float = 0.0  # suavizado
var _aim_pitch_target: float = 0.0
var _muzzle_marker: Marker3D
var _weapon_meshes: Dictionary = {}
var _rig_children: Array[Node] = []


func _ready() -> void:
	ensure_built()


func configure_model(model_path: String, fallback_tint: Color = Color(0.24, 0.33, 0.42, 1.0)) -> bool:
	_base_tint = fallback_tint
	if not is_inside_tree() and not _built:
		# El AnimationMixer necesita estar en el árbol para calibrar: se construye en `_ready`.
		_model_path = model_path
		return true
	if _built and _built_model_path == model_path and (model_path.is_empty() or _skeletal != null):
		apply_tint(fallback_tint)
		return false
	_model_path = model_path
	if _built:
		_clear_rig()
	ensure_built()
	return true


func ensure_built() -> void:
	if _built:
		return
	_built = true
	_built_model_path = _model_path

	if not _model_path.is_empty() and not ResourceLoader.exists(_model_path):
		push_warning("HumanoidActorVisual3D: modelo no encontrado '%s', uso el modelo por defecto." % _model_path)
		_model_path = GameDataCatalog.DEFAULT_CHARACTER_MODEL_PATH
	if not _model_path.is_empty():
		var before_count: int = get_child_count()
		_skeletal = SkeletalCharacterRig.try_build(self, _model_path)
		if _skeletal != null:
			_clip_driver = _skeletal.create_clip_driver(CLIP_LIBS)
			if _clip_driver != null:
				_track_new_children(before_count)
				_hand_mount = _skeletal.hand_mount
				_back_mount = _skeletal.back_mount
				_hip_mount = _skeletal.hip_mount
				_muzzle_marker = _skeletal.muzzle
				_motion_driver.set_base_tint(_base_tint)
				_on_rig_rebuilt()
				return
			_skeletal = null
			for i: int in range(get_child_count() - 1, before_count - 1, -1):
				var orphan: Node = get_child(i)
				remove_child(orphan)
				orphan.queue_free()

	var proc_before: int = get_child_count()
	_rig = HumanoidRigBuilder.build_survivor_rig(self, _base_tint)
	_track_new_children(proc_before)
	_hand_mount = _rig["hand_mount"] as Node3D
	_back_mount = _rig["back_mount"] as Node3D
	_hip_mount = _rig["hip_mount"] as Node3D
	_muzzle_marker = _rig["muzzle"] as Marker3D
	_motion_driver.set_base_tint(_base_tint)
	_on_rig_rebuilt()


func _on_rig_rebuilt() -> void:
	pass


func _track_new_children(from_index: int) -> void:
	for i: int in range(from_index, get_child_count()):
		_rig_children.append(get_child(i))


func _clear_rig() -> void:
	for child: Node in _rig_children:
		if is_instance_valid(child):
			if child.get_parent() == self:
				remove_child(child)
			child.queue_free()
	_rig_children.clear()
	_weapon_meshes.clear()
	_rig.clear()
	_skeletal = null
	_clip_driver = null
	_hand_mount = null
	_back_mount = null
	_hip_mount = null
	_muzzle_marker = null
	_built = false


func is_skeletal() -> bool:
	ensure_built()
	return _skeletal != null


func get_rig_dict() -> Dictionary:
	ensure_built()
	return _rig


func get_hand_mount() -> Node3D:
	ensure_built()
	return _hand_mount


func get_hip_mount() -> Node3D:
	ensure_built()
	return _hip_mount


func get_back_mount() -> Node3D:
	ensure_built()
	return _back_mount


func get_muzzle_marker() -> Marker3D:
	ensure_built()
	return _muzzle_marker


func get_flashlight_mount() -> Node3D:
	ensure_built()
	if _skeletal != null:
		return _skeletal.flashlight_mount
	return _rig.get("torso", null) as Node3D


func get_forward_dir() -> Vector3:
	return -global_basis.z


func get_yaw() -> float:
	return rotation.y


func set_yaw(yaw_rad: float) -> void:
	rotation.y = yaw_rad


func damp_yaw(target_yaw: float, speed: float, delta: float) -> void:
	rotation.y = MathUtils.damp_angle(rotation.y, target_yaw, speed, delta)


func apply_armor(equipped_armor_ids: Dictionary) -> void:
	ensure_built()
	if not _rig.is_empty():
		HumanoidRigBuilder.apply_equipped_armor(_rig, equipped_armor_ids)


func apply_tint(tint_col: Color) -> void:
	ensure_built()
	_base_tint = tint_col
	_motion_driver.set_base_tint(tint_col)
	if not _rig.is_empty():
		HumanoidRigBuilder.set_rig_tint(_rig, tint_col)


func rebuild_weapons(
	ranged_id: StringName,
	melee_id: StringName,
	active_mods: Dictionary,
	holding_ranged: bool
) -> void:
	ensure_built()
	_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
		_hand_mount,
		_back_mount,
		_muzzle_marker,
		ranged_id,
		melee_id,
		_weapon_meshes,
		active_mods,
		_skeletal != null,
		_hip_mount
	)
	sync_weapon_visibility(holding_ranged)


func sync_weapon_visibility(holding_ranged: bool) -> void:
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, holding_ranged)


func trigger_shot_recoil(amount: float) -> void:
	_motion_driver.trigger_shot_recoil(amount)
	if _clip_driver != null:
		_clip_driver.trigger_shot_recoil(amount)


func trigger_stagger(amount: float) -> void:
	_motion_driver.trigger_stagger(amount)
	if _clip_driver != null:
		_clip_driver.trigger_stagger(amount)


## Altura de la mira (rad, + = arriba) a la que debe apuntar el arma; 0 deja la pose de la animación.
func set_aim_pitch(pitch_rad: float) -> void:
	_aim_pitch_target = clampf(pitch_rad, deg_to_rad(-50.0), deg_to_rad(50.0))


## Golpe cuerpo a cuerpo en curso: `swing` es una clave de `MeleeSwingClips` y `duration` lo que dura el golpe
## (se lee al empezar un golpe nuevo, cuando `melee_swing_t` pasa a ser > 0).
func set_melee_swing(swing: StringName, duration: float) -> void:
	_motion_state["melee_swing"] = swing
	_motion_state["melee_swing_sec"] = duration
	# Contador para que un golpe encadenado (sin pausa entre medias) también reinicie el clip.
	_motion_state["melee_swing_id"] = int(_motion_state.get("melee_swing_id", 0)) + 1


## Agarrado por un mutado: pose de forcejeo en todo el cuerpo hasta soltarse.
func set_grabbed(grabbed: bool) -> void:
	_motion_state["is_grabbed"] = grabbed


## Punta del arma cuerpo a cuerpo en espacio global (para la estela del golpe); `Vector3.INF` si no hay arma visible.
func get_melee_weapon_segment() -> Array[Vector3]:
	var node := _weapon_meshes.get("melee_hand", null) as Node3D
	if node == null or not node.is_visible_in_tree():
		return []
	var tip_local: Vector3 = node.get_meta(&"tip_local", Vector3.INF) as Vector3
	if tip_local == Vector3.INF:
		tip_local = HumanoidRigBuilder.estimate_weapon_tip(node)
		node.set_meta(&"tip_local", tip_local)
	return [node.global_transform * (tip_local * 0.4), node.global_transform * tip_local]


## Reproduce `clip` (estirado a `duration` s) en todo el cuerpo mientras dure un cruce; `&""` vuelve a la locomoción.
func set_traversal_clip(clip: StringName, duration: float = 1.0, reverse: bool = false) -> void:
	_motion_state["traversal_clip"] = clip
	_motion_state["traversal_duration"] = duration
	_motion_state["traversal_reverse"] = reverse


func step_motion(
	delta: float,
	flat_velocity: Vector3,
	is_aiming: bool,
	is_crouching: bool,
	is_sprinting: bool,
	is_dodging: bool,
	is_reloading: bool,
	melee_swing_t: float,
	weapon_stance: String = "rifle",
	is_dead: bool = false
) -> bool:
	ensure_built()
	var local_vx: float = flat_velocity.dot(global_basis.x)
	var local_vz: float = flat_velocity.dot(global_basis.z)
	_motion_state["flat_speed"] = Vector2(flat_velocity.x, flat_velocity.z).length()
	_motion_state["local_vel_x"] = local_vx
	_motion_state["local_vel_z"] = local_vz
	_motion_state["is_aiming"] = is_aiming
	_motion_state["is_crouching"] = is_crouching
	_motion_state["is_sprinting"] = is_sprinting
	_motion_state["is_dodging"] = is_dodging
	_motion_state["is_reloading"] = is_reloading
	_motion_state["melee_swing_t"] = melee_swing_t
	_motion_state["weapon_stance"] = weapon_stance
	_motion_state["is_dead"] = is_dead
	if _clip_driver != null and _skeletal != null:
		_clip_driver.step(delta, _motion_state)
		if _clip_driver.lean_correction_active:
			ClipMotionDriver.straighten_torso(_skeletal.skeleton)
		_aim_pitch = MathUtils.damp_float(_aim_pitch, _aim_pitch_target if is_aiming else 0.0, 16.0, delta)
		ClipMotionDriver.apply_aim_pitch(_skeletal.skeleton, _aim_pitch)
		_skeletal.update_mounts()
		var ranged_hand := _weapon_meshes.get("ranged_hand", null) as Node3D
		var wants_offhand: bool = ranged_hand != null and ranged_hand.visible and not is_reloading and not is_dodging and not is_dead
		_skeletal.update_offhand(ranged_hand, wants_offhand, delta)
	else:
		_motion_driver.step(_rig, delta, _motion_state)
	# Con clips de golpe reales la mano ya hace el barrido; el giro procedural del arma es solo para el rig de cajas.
	var procedural_swing: float = melee_swing_t if _clip_driver == null or _skeletal == null else 0.0
	HumanoidRigBuilder.apply_melee_swing(_weapon_meshes.get("melee_hand", null) as Node3D, _skeletal != null, procedural_swing)
	return was_footstep_triggered()


func was_footstep_triggered() -> bool:
	if _clip_driver != null:
		return _clip_driver.footstep_triggered
	return _motion_driver.footstep_triggered


static func resolve_weapon_stance(holding_ranged: bool, ranged_weapon_id: StringName, has_melee: bool) -> String:
	if holding_ranged:
		if ranged_weapon_id == &"pistol":
			return "pistol"
		if ranged_weapon_id == &"sniper":
			return "sniper"
		return "rifle"
	if has_melee:
		return "melee"
	return "unarmed"
