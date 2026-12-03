class_name ZombieClipDriver
extends RefCounted

## Selecciona y mezcla clips Mixamo (librerías `scary_zombie`, `creature`, `loose`) según el estado de IA de un zombi.
## Presentación pura: lee un `ZombieRecord`, no modifica la simulación.

const LIBS: Array[String] = ["scary_zombie", "creature", "loose"]
const BLEND := 0.2

const COMMON := {
	"idle": &"scary_zombie/zombie_idle",
	"walk": &"scary_zombie/zombie_walk",
	"run": &"scary_zombie/zombie_run",
	"attack": &"scary_zombie/zombie_attack",
	"press": &"scary_zombie/zombie_scream",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"scary_zombie/zombie_dying",
	"death": &"scary_zombie/zombie_death",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
}
const TANK := {
	"idle": &"creature/mutant_breathing_idle",
	"walk": &"creature/mutant_walking",
	"run": &"creature/mutant_run",
	"attack": &"creature/mutant_punch",
	"press": &"creature/mutant_roaring",
	"crawl": &"scary_zombie/zombie_crawl",
	"down": &"creature/mutant_dying",
	"death": &"creature/mutant_dying",
	"getup": &"loose/push_up_to_idle",
	"tumble": &"loose/zombie_reaction_hit",
}
## Clips que deben repetirse aunque su nombre no lo indique.
const FORCE_LOOP: Array[StringName] = [&"scary_zombie/zombie_attack", &"creature/mutant_punch", &"scary_zombie/zombie_scream", &"creature/mutant_roaring", &"loose/zombie_reaction_hit"]
const FORCE_ONCE: Array[StringName] = [&"loose/push_up_to_idle", &"scary_zombie/zombie_dying", &"creature/mutant_dying", &"scary_zombie/zombie_death"]

var player: AnimationPlayer
var _set: Dictionary = COMMON
var _current: StringName = &""


func _init(model: Node3D, is_tank: bool) -> void:
	_set = TANK if is_tank else COMMON
	player = AnimationPlayer.new()
	player.name = "ClipPlayer"
	model.add_child(player)
	player.root_node = player.get_path_to(model)
	for lib in LIBS:
		var res := load(ClipMotionDriver.LIB_DIR + lib + ".res") as AnimationLibrary
		if res != null:
			player.add_animation_library(lib, res)
	for c in FORCE_LOOP:
		if player.has_animation(c):
			player.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	for c in FORCE_ONCE:
		if player.has_animation(c):
			player.get_animation(c).loop_mode = Animation.LOOP_NONE


## Fuerza la próxima llamada a `update` a reiniciar el clip (al reutilizar el nodo para otro zombi).
func reset() -> void:
	_current = &""


## Detiene la reproducción activa y limpia el clip actual al liberar el nodo al pool.
func stop() -> void:
	if player != null:
		player.stop()
	_current = &""


func update(rec: ZombieRecord, speed: float, desync: float) -> void:
	var key: String = ZombieClipLogic.clip_key(rec, speed)
	var clip: StringName = _set[key]
	if not player.has_animation(clip):
		return
	var scale: float = 1.0
	if key == "run" or key == "walk":
		var travel: float = float(player.get_animation(clip).get_meta("travel_speed", 0.0))
		if travel > 0.1:
			scale = clampf(speed / travel, 0.6, 2.0)
	elif key == "crawl":
		scale = 1.0 if speed > 0.05 else 0.0
	if clip != _current:
		player.play(clip, BLEND)
		if key == "idle" or key == "walk" or key == "run" or key == "crawl":
			player.seek(desync * player.get_animation(clip).length, false)
		_current = clip
	player.speed_scale = scale
