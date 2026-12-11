class_name MutantClipDriver
extends RefCounted

## Selecciona y mezcla clips Mixamo (librerías `scary_zombie`, `creature`, `loose`) según el estado de IA de un mutado.
## Presentación pura: lee un `MutantRecord`, no modifica la simulación.

const LIBS: Array[String] = ["scary_zombie", "creature", "loose", "pro_rifle"]
const BLEND := 0.2

const COMMON := {
	"idle": &"scary_zombie/zombie_idle",
	"walk": &"scary_zombie/zombie_walk",
	"run": &"scary_zombie/zombie_run",
	"attack": &"scary_zombie/zombie_attack",
	"bite": &"scary_zombie/zombie_neck_bite",
	"press": &"scary_zombie/zombie_scream",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"pro_rifle/death_from_right",
	"death": &"scary_zombie/zombie_death",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
	"vault": &"creature/mutant_jump_wall",
	"mantle": &"creature/mutant_jump_wall2",
	"ladder": &"loose/climbing_ladder",
	"drop": &"creature/zombie_fall_land",
	"pile": &"scary_zombie/zombie_crawl",
	"brace": &"loose/climbing_ladder",
}
const TANK := {
	"idle": &"creature/mutant_breathing_idle",
	"walk": &"creature/mutant_walking",
	"run": &"creature/mutant_run",
	"attack": &"creature/mutant_punch",
	"bite": &"creature/mutant_punch",
	"press": &"creature/mutant_roaring",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"pro_rifle/death_from_right",
	"death": &"creature/mutant_dying",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
	"vault": &"creature/mutant_jump_wall",
	"mantle": &"creature/mutant_jump_wall2",
	"ladder": &"loose/climbing_ladder",
	"drop": &"creature/zombie_fall_land",
	"pile": &"scary_zombie/zombie_crawl",
	"brace": &"loose/climbing_ladder",
}
const CRAWLER := {
	"idle": &"scary_zombie/zombie_crawl",
	"walk": &"scary_zombie/zombie_crawl",
	"run": &"scary_zombie/zombie_crawl",
	"attack": &"scary_zombie/zombie_attack",
	"bite": &"scary_zombie/zombie_biting",
	"press": &"scary_zombie/zombie_scream",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"pro_rifle/death_from_right",
	"death": &"scary_zombie/zombie_death",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
	"vault": &"creature/mutant_jump_wall",
	"mantle": &"creature/mutant_jump_wall2",
	"ladder": &"loose/climbing_ladder",
	"drop": &"creature/zombie_fall_land",
	"pile": &"scary_zombie/zombie_crawl",
	"brace": &"loose/climbing_ladder",
}
const LONG := {
	"idle": &"scary_zombie/zombie_idle",
	"walk": &"scary_zombie/zombie_walk",
	"run": &"scary_zombie/zombie_run",
	"attack": &"scary_zombie/zombie_attack",
	"bite": &"scary_zombie/zombie_neck_bite",
	"press": &"scary_zombie/zombie_scream",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"pro_rifle/death_from_right",
	"death": &"scary_zombie/zombie_death",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
	"vault": &"creature/mutant_jump_wall",
	"mantle": &"creature/mutant_jump_wall2",
	"ladder": &"loose/climbing_ladder",
	"drop": &"creature/zombie_fall_land",
	"pile": &"scary_zombie/zombie_crawl",
	"brace": &"loose/climbing_ladder",
}
const CRAWLER_RUN_ALT: StringName = &"scary_zombie/running_crawl"

## Clips que deben repetirse aunque su nombre no lo indique.
const FORCE_LOOP: Array[StringName] = [&"scary_zombie/zombie_attack", &"scary_zombie/zombie_neck_bite", &"scary_zombie/zombie_biting", &"creature/mutant_punch", &"scary_zombie/zombie_scream", &"creature/mutant_roaring", &"loose/zombie_reaction_hit", &"scary_zombie/running_crawl", &"loose/climbing_ladder"]
const FORCE_ONCE: Array[StringName] = [&"loose/push_up_to_idle", &"pro_rifle/death_from_right", &"scary_zombie/zombie_dying", &"creature/mutant_dying", &"scary_zombie/zombie_death"]

static var _libs_configured: bool = false
static var _clip_travel_cache: Dictionary = {} # StringName -> float
static var _clip_length_cache: Dictionary = {} # StringName -> float

var player: AnimationPlayer
var _set: Dictionary = COMMON
var _current: StringName = &""
var _oneshot_scale: float = 1.0
var _hit_react_until: int = 0


static func get_clip_set(clip_profile: StringName) -> Dictionary:
	match clip_profile:
		&"tank":
			return TANK
		&"crawler":
			return CRAWLER
		&"long":
			return LONG
		_:
			return COMMON


static func preload_shared_libraries() -> void:
	for lib: String in LIBS:
		ClipMotionDriver.load_library(lib)


func _init(model: Node3D, clip_profile: StringName = &"common") -> void:
	_set = get_clip_set(clip_profile)
	player = AnimationPlayer.new()
	player.name = "ClipPlayer"
	model.add_child(player)
	player.root_node = player.get_path_to(model)
	for lib in LIBS:
		var res := ClipMotionDriver.load_library(lib)
		if res != null:
			player.add_animation_library(lib, res)
	if not _libs_configured:
		for c in FORCE_LOOP:
			if player.has_animation(c):
				player.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		for c in FORCE_ONCE:
			if player.has_animation(c):
				player.get_animation(c).loop_mode = Animation.LOOP_NONE
		_libs_configured = true


## Fuerza la próxima llamada a `update` a reiniciar el clip (al reutilizar el nodo para otro mutado).
func reset() -> void:
	_current = &""
	_hit_react_until = 0


## Detiene la reproducción activa y limpia el clip actual al liberar el nodo al pool.
func stop() -> void:
	if player != null:
		player.stop()
	_current = &""
	_hit_react_until = 0


func trigger_hit_reaction() -> void:
	if player == null or not player.has_animation(&"loose/zombie_reaction_hit"):
		return
	var cur_key_blocked: bool = (
		_current == _set["down"]
		or _current == _set["death"]
		or _current == _set["getup"]
		or _current == _set["crawl"]
	)
	if cur_key_blocked:
		return
	_hit_react_until = Time.get_ticks_msec() + 260
	player.play(&"loose/zombie_reaction_hit", 0.05)
	player.seek(0.15, true)
	player.speed_scale = 2.5
	_current = &"loose/zombie_reaction_hit"


func _get_travel_speed(clip: StringName) -> float:
	if _clip_travel_cache.has(clip):
		return float(_clip_travel_cache[clip])
	var travel: float = float(player.get_animation(clip).get_meta("travel_speed", 0.0))
	_clip_travel_cache[clip] = travel
	return travel


func _get_clip_length(clip: StringName) -> float:
	if _clip_length_cache.has(clip):
		return float(_clip_length_cache[clip])
	var anim_len: float = player.get_animation(clip).length
	_clip_length_cache[clip] = anim_len
	return anim_len


func update(rec: MutantRecord, speed: float, desync: float, clip_profile: StringName = &"common") -> void:
	_set = get_clip_set(clip_profile)
	var key: String = MutantClipLogic.clip_key(rec, speed, clip_profile)
	if Time.get_ticks_msec() < _hit_react_until and key != "down" and key != "death" and key != "getup" and key != "crawl":
		return
	if key == "death" and _current == _set["down"]:
		# Si ya cayó al suelo (knockdown), no volver a levantarlo para reproducir death
		return
	var clip: StringName = _set[key]
	if key == "crawl" and clip_profile == &"crawler" and not rec.is_dismembered and rec.ai_state == MutantStateMachine.AiState.CHASE and speed > 2.2 and player.has_animation(CRAWLER_RUN_ALT):
		clip = CRAWLER_RUN_ALT
	if clip != _current and not player.has_animation(clip):
		return
	var scale: float = 1.0
	if key == "run" or key == "walk":
		var travel: float = _get_travel_speed(clip)
		if travel > 0.1:
			scale = clampf(speed / travel, 0.6, 2.0)
	elif key == "crawl":
		if speed > 0.05:
			var crawl_travel: float = _get_travel_speed(clip)
			scale = clampf(speed / crawl_travel, 0.7, 2.2) if crawl_travel > 0.1 else (1.5 if speed > 2.2 else 1.0)
		else:
			scale = 0.0
	if clip != _current:
		var blend: float = 0.08 if (key == "down" or key == "death" or key == "tumble") else (0.25 if key == "getup" else BLEND)
		player.play(clip, blend)
		if key == "idle" or key == "walk" or key == "run" or key == "crawl":
			player.seek(desync * _get_clip_length(clip), false)
		elif key == "down":
			# Salta los 0.80s de pie iniciales de death_from_right para caer directo al suelo sin salto ni rebote
			player.seek(0.80, true)
			_oneshot_scale = 1.0
		elif key == "death":
			var skip_d: float = 1.40 if clip == &"creature/mutant_dying" else 0.35
			player.seek(skip_d, true)
			_oneshot_scale = 1.0
		elif key == "getup":
			var clip_len: float = _get_clip_length(clip)
			_oneshot_scale = clampf(clip_len / maxf(rec.state_timer, 0.35), 1.2, 3.5)
		else:
			_oneshot_scale = 1.0
		_current = clip
	if key == "vault" or key == "mantle" or key == "drop":
		# El clip dura lo que el cruce: se estira o comprime a la duración del traversal
		scale = clampf(_get_clip_length(clip) / maxf(rec.traversal.duration, 0.3), 0.5, 3.0)
	elif key == "ladder":
		var climb: float = float(player.get_animation(clip).get_meta("climb_speed", 0.0))
		scale = clampf(TraversalState.LADDER_SPEED_MPS / climb, 0.5, 3.0) if climb > 0.05 else 1.0
		if rec.traversal.end.y < rec.traversal.start.y:
			scale = -scale  # bajando: el ciclo de trepa se reproduce al revés
	elif key == "down":
		scale = 3.2
	elif key == "death":
		scale = 2.1
	elif key == "attack":
		scale = 1.65 if clip == &"scary_zombie/zombie_attack" else 1.0
	elif key == "bite":
		scale = 1.25
	elif key == "tumble":
		scale = 1.25
	elif key == "getup":
		scale = _oneshot_scale
	player.speed_scale = scale
