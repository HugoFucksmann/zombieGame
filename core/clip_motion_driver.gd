class_name ClipMotionDriver
extends RefCounted

## Animación por clips (librerías Mixamo retargeteadas, ver `assets/animations/README.md`) sobre un modelo con
## `Skeleton3D` humanoide. Usa un `AnimationTree` con mezcla de tren superior (`upper_blend`) para poder caminar/correr
## mientras recarga o dispara, y conserva `player` para `pose_reference` y compatibilidad.

const LIB_DIR := "res://assets/animations/libs/"
const LIB_SUBDIRS: Dictionary = {
	"basic_shooter": "survivors",
	"pistol": "survivors",
	"pro_longbow": "survivors",
	"pro_rifle": "survivors",
	"pro_melee": "survivors",
	"scary_zombie": "zombies",
	"creature": "zombies",
	"loose": "shared",
}
const BLEND := 0.18
## Inclinación máxima del torso (grados hacia adelante) al desplazarse; los clips de carrera de Mixamo (sobre todo los de
## arco/desarmado) van mucho más encorvados y se ven "agachados" en este rig.
const MAX_TORSO_LEAN_DEG := 12.0
const STEPS_PER_CYCLE := 2.0  # pasos por ciclo de locomoción
const UPPER_BONES: Array[String] = [
	"Spine", "Chest", "UpperChest", "LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"Neck", "Head", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
]

var shot_recoil: float = 0.0
var hurt_stagger: float = 0.0
var footstep_triggered: bool = false

var player: AnimationPlayer
var tree: AnimationTree
var _loco_a: AnimationNodeAnimation
var _loco_b: AnimationNodeAnimation
var _loco_slot: int = 0
var _upper_anim: AnimationNodeAnimation
var _upper_blend_val: float = 0.0

var _current: StringName = &""
var _once_until: float = 0.0
var _clock: float = 0.0
var _prev_cycle: float = 0.0
var _melee_active: bool = false
## Capa superior de un solo uso (golpe con arma, reacción a un golpe): hasta cuándo manda sobre la locomoción.
var _upper_once_until: float = 0.0
var _upper_once_blend_speed: float = 10.0
var _grab_clip_active: bool = false
var _melee_swing_id: int = -1
var _was_dodging: bool = false
var _fire_pulse_until: float = 0.0
var _death_clip: StringName = &""
var lean_correction_active: bool = false


static var _lib_cache: Dictionary = {} # lib_name -> AnimationLibrary


static func resolve_library_path(lib_name: String) -> String:
	var subdir: String = String(LIB_SUBDIRS.get(lib_name, ""))
	if not subdir.is_empty():
		return "%s%s/%s.res" % [LIB_DIR, subdir, lib_name]
	return "%s%s.res" % [LIB_DIR, lib_name]


static func load_library(lib_name: String) -> AnimationLibrary:
	if _lib_cache.has(lib_name):
		return _lib_cache[lib_name] as AnimationLibrary
	var path: String = resolve_library_path(lib_name)
	if not ResourceLoader.exists(path):
		return null
	var lib := load(path) as AnimationLibrary
	if lib != null:
		_lib_cache[lib_name] = lib
	return lib


## `libs`: nombres de librería (archivos en LIB_DIR/<dominio>/ sin extensión). Cada una se registra con ese nombre, p. ej. `pro_rifle/idle`.
func _init(model: Node3D, libs: Array[String]) -> void:
	player = AnimationPlayer.new()
	player.name = "ClipPlayer"
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(player)
	player.root_node = player.get_path_to(model)
	for lib in libs:
		var res := load_library(lib)
		if res != null:
			player.add_animation_library(lib, res)
	_build_tree(model)


func _build_tree(model: Node3D) -> void:
	var root := AnimationNodeBlendTree.new()

	_loco_a = AnimationNodeAnimation.new()
	_loco_b = AnimationNodeAnimation.new()
	root.add_node(&"loco_a", _loco_a)
	root.add_node(&"loco_b", _loco_b)

	var xfade := AnimationNodeTransition.new()
	xfade.xfade_time = BLEND
	xfade.input_count = 2
	root.add_node(&"loco_xfade", xfade)
	root.connect_node(&"loco_xfade", 0, &"loco_a")
	root.connect_node(&"loco_xfade", 1, &"loco_b")

	var loco_spd := AnimationNodeTimeScale.new()
	root.add_node(&"loco_speed", loco_spd)
	root.connect_node(&"loco_speed", 0, &"loco_xfade")

	_upper_anim = AnimationNodeAnimation.new()
	_upper_anim.animation = &"basic_shooter/reloading" if player.has_animation(&"basic_shooter/reloading") else &""
	root.add_node(&"upper_anim", _upper_anim)

	var upper_seek := AnimationNodeTimeSeek.new()
	root.add_node(&"upper_seek", upper_seek)
	root.connect_node(&"upper_seek", 0, &"upper_anim")

	var upper_spd := AnimationNodeTimeScale.new()
	root.add_node(&"upper_speed", upper_spd)
	root.connect_node(&"upper_speed", 0, &"upper_seek")

	var upper_blend := AnimationNodeBlend2.new()
	upper_blend.filter_enabled = true
	for bone_name: String in UPPER_BONES:
		upper_blend.set_filter_path(NodePath("%GeneralSkeleton:" + bone_name), true)
	root.add_node(&"upper_blend", upper_blend)
	root.connect_node(&"upper_blend", 0, &"loco_speed")
	root.connect_node(&"upper_blend", 1, &"upper_speed")
	root.connect_node(&"output", 0, &"upper_blend")

	tree = AnimationTree.new()
	tree.name = "ClipTree"
	tree.tree_root = root
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(model)
	tree.set(&"parameters/loco_xfade/transition_request", "state_0")
	tree.set(&"parameters/loco_speed/scale", 1.0)
	tree.set(&"parameters/upper_speed/scale", 1.0)
	tree.set(&"parameters/upper_blend/blend_amount", 0.0)
	tree.active = true


## Deja el esqueleto en el primer frame de `clip` (pose de referencia para calibrar anclajes de armas).
func pose_reference(clip: StringName) -> void:
	if not player.has_animation(clip):
		return
	var was_active: bool = tree != null and tree.active
	if tree != null:
		tree.active = false
	player.play(clip)
	player.seek(0.0, true)
	player.advance(0.0)
	_current = &""
	if tree != null:
		_loco_a.animation = clip
		_loco_b.animation = clip
		tree.active = was_active


func trigger_shot_recoil(strength: float = 1.0) -> void:
	shot_recoil = clampf(shot_recoil + 0.35 * strength, 0.0, 1.0)
	if strength >= 0.35:
		_fire_pulse_until = _clock + 0.22


func trigger_stagger(strength: float = 1.0) -> void:
	hurt_stagger = clampf(maxf(hurt_stagger, 0.75 * strength), 0.0, 1.2)
	if strength < 0.5 or _grab_clip_active or _clock < _upper_once_until:
		return
	# Reacción en el tren superior (no corta la carrera): clip grande del pack melee si está, si no el corto.
	var big: StringName = &"pro_melee/react_gut"
	if player.has_animation(big):
		_play_upper_once(big, 0.12, 0.72, 1.5, 14.0)
	else:
		var react_clip: StringName = &"basic_shooter/hit_reaction" if player.has_animation(&"basic_shooter/hit_reaction") else &"pro_longbow/standing_react_small_from_front"
		_play_once(react_clip, 1.25)


## Reproduce la ventana `start`..`end` (segundos) de `clip` en el tren superior a `speed`, mezclando a `blend_speed`/s.
func _play_upper_once(clip: StringName, start: float, end: float, speed: float, blend_speed: float) -> void:
	if not player.has_animation(clip):
		return
	_upper_anim.animation = clip
	tree.set(&"parameters/upper_seek/seek_request", start)
	tree.set(&"parameters/upper_speed/scale", speed)
	_upper_once_until = _clock + (end - start) / maxf(speed, 0.05)
	_upper_once_blend_speed = blend_speed


func step(delta: float, state: Dictionary) -> void:
	footstep_triggered = false
	if delta <= 0.0:
		return
	_clock += delta
	shot_recoil = maxf(0.0, shot_recoil - 7.5 * delta)
	hurt_stagger = maxf(0.0, hurt_stagger - 5.2 * delta)

	var speed: float = float(state.get("flat_speed", 0.0))
	var vx: float = float(state.get("local_vel_x", 0.0))
	var vz: float = float(state.get("local_vel_z", 0.0))
	var aiming: bool = bool(state.get("is_aiming", false))
	var crouching: bool = bool(state.get("is_crouching", false))
	var sprinting: bool = bool(state.get("is_sprinting", false))
	var dodging: bool = bool(state.get("is_dodging", false))
	var reloading: bool = bool(state.get("is_reloading", false))
	var melee_t: float = float(state.get("melee_swing_t", 0.0))
	var melee_swing: StringName = state.get("melee_swing", &"") as StringName
	var melee_sec: float = float(state.get("melee_swing_sec", 0.5))
	var melee_id: int = int(state.get("melee_swing_id", 0))
	var stance: String = String(state.get("weapon_stance", "rifle"))
	var grabbed: bool = bool(state.get("is_grabbed", false))

	if bool(state.get("is_dead", false)):
		_upper_blend_val = 0.0
		tree.set(&"parameters/upper_blend/blend_amount", 0.0)
		if _death_clip == &"":
			_death_clip = ClipSelectionLogic.pick_death_clip(stance, randi())
			if not player.has_animation(_death_clip):
				_death_clip = &"pro_rifle/death_from_right"
		_set_clip(_death_clip, 1.8)
		_advance(delta)
		return
	_death_clip = &""

	# Cruce por enlace de traversal (escalera, izado, salto): un clip que dura lo que el cruce y gobierna todo el cuerpo
	var trav_clip: StringName = state.get("traversal_clip", &"") as StringName
	if trav_clip != &"" and player.has_animation(trav_clip):
		_upper_blend_val = 0.0
		tree.set(&"parameters/upper_blend/blend_amount", 0.0)
		lean_correction_active = false
		var anim: Animation = player.get_animation(trav_clip)
		var climb: float = float(anim.get_meta("climb_speed", 0.0))
		var t_scale: float = TraversalState.LADDER_SPEED_MPS / climb if climb > 0.05 else anim.length / maxf(0.2, float(state.get("traversal_duration", anim.length)))
		_set_clip(trav_clip, clampf(t_scale, 0.5, 3.0) * (-1.0 if bool(state.get("traversal_reverse", false)) else 1.0))
		_advance(delta)
		return

	# Agarrado por un mutado: todo el cuerpo en guardia/forcejeo, sin locomoción.
	if grabbed and player.has_animation(&"pro_melee/block_idle"):
		_grab_clip_active = true
		_upper_once_until = 0.0
		_upper_blend_val = 0.0
		tree.set(&"parameters/upper_blend/blend_amount", 0.0)
		lean_correction_active = false
		_set_clip(&"pro_melee/block_idle", 1.6)
		_advance(delta)
		return
	_grab_clip_active = false

	if dodging:
		if not _was_dodging:
			var d_clip: StringName = ClipSelectionLogic.dodge_clip(vx, vz)
			var d_spd: float = 4.2 if d_clip == &"pro_longbow/standing_dodge_backward" else 3.0
			_play_once(d_clip, d_spd)
	elif melee_t > 0.0:
		if not _melee_active or melee_id != _melee_swing_id:
			_start_melee(melee_swing, melee_sec, sprinting)
		_melee_active = true
		_melee_swing_id = melee_id
	if melee_t <= 0.0:
		_melee_active = false
	_was_dodging = dodging

	# Tren superior (recarga o disparo) superpuesto sobre locomoción de piernas
	var want_upper: float = 0.0
	var upper_blend_speed: float = 10.0
	if _clock < _upper_once_until:
		want_upper = 1.0
		upper_blend_speed = _upper_once_blend_speed
	elif _clock >= _once_until:
		var reload_anim: StringName = ClipSelectionLogic.reload_clip(stance)
		var fire_anim: StringName = ClipSelectionLogic.fire_clip(stance)
		if reloading and player.has_animation(reload_anim):
			if _upper_anim.animation != reload_anim:
				_upper_anim.animation = reload_anim
				tree.set(&"parameters/upper_seek/seek_request", 0.0)
			tree.set(&"parameters/upper_speed/scale", 1.7)
			want_upper = 1.0
		elif _clock < _fire_pulse_until and stance != "melee" and stance != "unarmed" and player.has_animation(fire_anim):
			if _upper_anim.animation != fire_anim:
				_upper_anim.animation = fire_anim
				tree.set(&"parameters/upper_seek/seek_request", 0.0)
			tree.set(&"parameters/upper_speed/scale", 1.35)
			want_upper = 1.0
	_upper_blend_val = move_toward(_upper_blend_val, want_upper, upper_blend_speed * delta)
	tree.set(&"parameters/upper_blend/blend_amount", _upper_blend_val)

	lean_correction_active = false
	if _clock < _once_until:
		_advance(delta)
		return
	lean_correction_active = speed >= 0.25 and not dodging

	var clip: StringName = &""
	var speed_scale: float = 1.0
	if speed < 0.25:
		clip = ClipSelectionLogic.idle_clip(crouching, aiming, stance)
		if not player.has_animation(clip):
			clip = ClipSelectionLogic.idle_clip(crouching, aiming, "rifle")
	else:
		clip = ClipSelectionLogic.locomotion_clip(speed, vx, vz, crouching, sprinting, aiming, stance)
		if not player.has_animation(clip):
			var gait: String = ClipSelectionLogic.gait_name(speed, crouching, sprinting, aiming)
			clip = StringName("%s/%s_forward" % [ClipSelectionLogic.PACK, gait])
		var travel: float = 0.0
		if player.has_animation(clip):
			travel = float(player.get_animation(clip).get_meta("travel_speed", 0.0))
		if travel > 0.1:
			speed_scale = clampf(speed / travel, 0.5, 1.8)

	_set_clip(clip, speed_scale)
	_advance(delta)
	if speed >= 0.9 and _current != &"" and player.has_animation(_current):
		var anim_len: float = maxf(player.get_animation(_current).length, 0.01)
		var cyc: float = fposmod(_clock * speed_scale / anim_len, 1.0)
		var half: float = fposmod(cyc * STEPS_PER_CYCLE, 1.0)
		if half < _prev_cycle:
			footstep_triggered = true
		_prev_cycle = half


## Endereza el torso si va inclinado hacia adelante más de `max_lean_deg` (ángulo de Hips→Head respecto de la vertical,
## frente = +Z del esqueleto glTF). Rota `Spine` en el plano sagital; llamar tras avanzar la animación y antes de leer poses.
static func straighten_torso(skeleton: Skeleton3D, max_lean_deg: float = MAX_TORSO_LEAN_DEG) -> float:
	var hips: int = skeleton.find_bone("Hips")
	var head: int = skeleton.find_bone("Head")
	var spine: int = skeleton.find_bone("Spine")
	if hips < 0 or head < 0 or spine < 0:
		return 0.0
	var v: Vector3 = skeleton.get_bone_global_pose(head).origin - skeleton.get_bone_global_pose(hips).origin
	var lean: float = rad_to_deg(atan2(v.z, v.y))
	var excess: float = lean - max_lean_deg
	if excess <= 0.0:
		return 0.0
	var g: Transform3D = skeleton.get_bone_global_pose(spine)
	var parent: int = skeleton.get_bone_parent(spine)
	var parent_g: Transform3D = skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var corrected := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-excess)) * g.basis, g.origin)
	var local: Transform3D = parent_g.affine_inverse() * corrected  # la pose de un hueso es su transformación local completa
	skeleton.set_bone_pose_rotation(spine, local.basis.get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()  # las poses globales de los anclajes (manos, espalda) deben ver la corrección
	return excess


## Inclina el tronco superior (Spine/Chest/UpperChest) para que arma y brazos sigan la altura de la mira.
## `pitch_rad` > 0 = mirando hacia arriba (misma convención que la cámara); el reparto entre huesos suma el ángulo total.
static func apply_aim_pitch(skeleton: Skeleton3D, pitch_rad: float) -> void:
	if absf(pitch_rad) < 0.003:
		return
	var chain: Array[int] = []
	for bone_name: String in ["Spine", "Chest", "UpperChest"]:
		var idx: int = skeleton.find_bone(bone_name)
		if idx >= 0:
			chain.append(idx)
	if chain.is_empty():
		return
	var per_bone: float = -pitch_rad / float(chain.size())  # +X del esqueleto glTF (frente +Z) inclina hacia abajo
	for idx: int in chain:
		var g: Transform3D = skeleton.get_bone_global_pose(idx)
		var parent: int = skeleton.get_bone_parent(idx)
		var parent_g: Transform3D = skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var rotated := Transform3D(Basis(Vector3.RIGHT, per_bone) * g.basis, g.origin)
		var local: Transform3D = parent_g.affine_inverse() * rotated
		skeleton.set_bone_pose_rotation(idx, local.basis.get_rotation_quaternion())
		skeleton.force_update_all_bone_transforms()


func _advance(delta: float) -> void:
	if tree != null:
		tree.advance(delta)


func _set_clip(clip: StringName, speed_scale: float) -> void:
	if clip == &"" or not player.has_animation(clip):
		return
	if clip != _current:
		_loco_slot = 1 - _loco_slot
		if _loco_slot == 0:
			_loco_a.animation = clip
			tree.set(&"parameters/loco_xfade/transition_request", "state_0")
		else:
			_loco_b.animation = clip
			tree.set(&"parameters/loco_xfade/transition_request", "state_1")
		_current = clip
	tree.set(&"parameters/loco_speed/scale", speed_scale)


## Golpe cuerpo a cuerpo: clip real del pack melee (ventana medida en `MeleeSwingClips`) en el tren superior para que
## las piernas sigan caminando; la patada (empujón) va en todo el cuerpo. Sin el pack cae al puñetazo de `pro_longbow`.
func _start_melee(swing: StringName, duration: float, sprinting: bool) -> void:
	var clip: StringName = MeleeSwingClips.clip_path(swing) if swing != &"" else &""
	if clip != &"" and player.has_animation(clip) and MeleeSwingClips.has_window(swing):
		var spd: float = MeleeSwingClips.playback_speed(swing, duration)
		if swing == MeleeSwingClips.SWING_KICK:
			_play_once(clip, spd)
			_once_until = _clock + duration
			return
		_play_upper_once(clip, MeleeSwingClips.window_start(swing), MeleeSwingClips.window_start(swing) + duration * spd, spd, 30.0)
		return
	var melee_clip: StringName = &"pro_longbow/standing_melee_kick" if sprinting else &"pro_longbow/standing_melee_punch"
	_play_once(melee_clip, 2.0 if sprinting else 1.85)


func _play_once(clip: StringName, speed: float) -> void:
	if not player.has_animation(clip):
		return
	_set_clip(clip, speed)
	_once_until = _clock + player.get_animation(clip).length / maxf(speed, 0.1) - 0.04
