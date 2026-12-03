class_name ClipMotionDriver
extends RefCounted

## Animación por clips (librerías Mixamo retargeteadas, ver `assets/animations/README.md`) sobre un modelo con
## `Skeleton3D` humanoide. Misma API que `SkeletalMotionDriver` (step / recoil / stagger / footstep) para el jugador.
## El AnimationPlayer se avanza a mano (`advance`) para poder actualizar los anclajes de armas en el mismo frame.

const LIB_DIR := "res://assets/animations/libs/"
const BLEND := 0.18
const STEPS_PER_CYCLE := 2.0  # pasos por ciclo de locomoción

var shot_recoil: float = 0.0
var hurt_stagger: float = 0.0
var footstep_triggered: bool = false

var player: AnimationPlayer
var _current: StringName = &""
var _once_until: float = 0.0
var _clock: float = 0.0
var _prev_cycle: float = 0.0
var _melee_active: bool = false
var _was_dodging: bool = false
var _was_reloading: bool = false


## `libs`: nombres de librería (archivos en LIB_DIR sin extensión). Cada una se registra con ese nombre, p. ej. `pro_rifle/idle`.
func _init(model: Node3D, libs: Array[String]) -> void:
	player = AnimationPlayer.new()
	player.name = "ClipPlayer"
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	model.add_child(player)
	player.root_node = player.get_path_to(model)
	for lib in libs:
		var res := load(LIB_DIR + lib + ".res") as AnimationLibrary
		if res != null:
			player.add_animation_library(lib, res)


## Deja el esqueleto en el primer frame de `clip` (pose de referencia para calibrar anclajes de armas).
func pose_reference(clip: StringName) -> void:
	if not player.has_animation(clip):
		return
	player.play(clip)
	player.seek(0.0, true)
	player.advance(0.0)
	_current = &""


func trigger_shot_recoil(strength: float = 1.0) -> void:
	shot_recoil = clampf(shot_recoil + 0.35 * strength, 0.0, 1.0)


func trigger_stagger(strength: float = 1.0) -> void:
	hurt_stagger = clampf(maxf(hurt_stagger, 0.75 * strength), 0.0, 1.2)
	if strength >= 0.5:
		_play_once(&"pro_longbow/standing_react_small_from_front", 1.0)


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

	var clip: StringName = &""
	var speed_scale: float = 1.0

	if dodging:
		if not _was_dodging:
			_play_once(ClipSelectionLogic.dodge_clip(vx, vz), 1.4)
	elif melee_t > 0.0:
		if not _melee_active:
			_play_once(&"pro_longbow/standing_melee_punch", 1.6)
		_melee_active = true
	elif reloading:
		if not _was_reloading:
			_play_once(&"basic_shooter/reloading", 1.0)
	if melee_t <= 0.0:
		_melee_active = false
	_was_dodging = dodging
	_was_reloading = reloading

	if _clock < _once_until:
		_advance(delta)
		return

	if speed < 0.25:
		clip = ClipSelectionLogic.idle_clip(crouching, aiming)
	else:
		var gait: String = ClipSelectionLogic.gait_name(speed, crouching, sprinting, aiming)
		clip = StringName("%s/%s_%s" % [ClipSelectionLogic.PACK, gait, ClipSelectionLogic.direction_suffix(vx, vz)])
		if not player.has_animation(clip):
			clip = StringName("%s/%s_forward" % [ClipSelectionLogic.PACK, gait])
		var travel: float = 0.0
		if player.has_animation(clip):
			travel = float(player.get_animation(clip).get_meta("travel_speed", 0.0))
		if travel > 0.1:
			speed_scale = clampf(speed / travel, 0.5, 1.8)

	_set_clip(clip, speed_scale)
	_advance(delta)
	if speed >= 0.9 and _current != &"":
		var cyc: float = player.current_animation_position / maxf(player.current_animation_length, 0.01)
		var half: float = fposmod(cyc * STEPS_PER_CYCLE, 1.0)
		if half < _prev_cycle:
			footstep_triggered = true
		_prev_cycle = half


func _advance(delta: float) -> void:
	player.advance(delta)


func _set_clip(clip: StringName, speed_scale: float) -> void:
	if clip == &"" or not player.has_animation(clip):
		return
	if clip != _current or not player.is_playing():
		var keep_pos: float = 0.0
		var both_locomotion: bool = _is_locomotion(_current) and _is_locomotion(clip)
		if both_locomotion and player.has_animation(_current) and player.current_animation_length > 0.0:
			keep_pos = player.current_animation_position / player.current_animation_length  # mantiene la fase del paso
		player.play(clip, BLEND)
		if keep_pos > 0.0:
			player.seek(keep_pos * player.get_animation(clip).length, false)
		_current = clip
	player.speed_scale = speed_scale


func _play_once(clip: StringName, speed: float) -> void:
	if not player.has_animation(clip):
		return
	player.play(clip, 0.1, speed)
	_current = clip
	_once_until = _clock + player.get_animation(clip).length / maxf(speed, 0.1) - 0.05


## Clips de marcha/carrera (comparten fase de paso al cambiar de dirección o de ritmo).
static func _is_locomotion(clip: StringName) -> bool:
	var s: String = String(clip)
	return s.contains("/walk_") or s.contains("/run_") or s.contains("/sprint_")
