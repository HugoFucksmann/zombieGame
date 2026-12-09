class_name AudioService
extends Node

## Servicio de audio desacoplado en escena (`features/audio/nodes/`):
## - Escucha `EventBus` vía `SignalBinder` (desconexión limpia en `_exit_tree`).
## - Aplica cues 2D (`UI`/`SFX`) y 3D espaciales (`SFX`) usando pools acotados sobre los buses de `GameSettings`.
## - Mantiene mezcla ambiental/musical vía `AudioMixLogic`.
## - Cuando aún no hay recursos `.wav`/`.ogg` asignados en `stream_catalog`, actualiza lógica y enfriamientos sin errores.

const MAX_2D_SFX_PLAYERS: int = 4
const MAX_2D_UI_PLAYERS: int = 4
const MAX_3D_SFX_PLAYERS: int = 12
const MAX_RECENT_CUES: int = 24

var cue_logic: AudioCueLogic = AudioCueLogic.new()
var mix_logic: AudioMixLogic = AudioMixLogic.new()
var stream_catalog: Dictionary = {} # cue_id (StringName) -> AudioStream

var _sfx_2d_pool: Array[AudioStreamPlayer] = []
var _ui_2d_pool: Array[AudioStreamPlayer] = []
var _sfx_3d_pool: Array[AudioStreamPlayer3D] = []
var _sfx_2d_cursor: int = 0
var _ui_2d_cursor: int = 0
var _sfx_3d_cursor: int = 0

var _music_player: AudioStreamPlayer
var _ambient_wind_player: AudioStreamPlayer
var _ambient_night_player: AudioStreamPlayer
var _ambient_horde_player: AudioStreamPlayer

var _bound_events: Array[Array] = []
var _bound_player: Node
var _recent_cues: Array[Dictionary] = []
var _base_placed: bool = false
var _base_pos: Vector3 = Vector3.ZERO
var _base_radius: float = 0.0
var _player_ref: Node3D


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	GameSettings.ensure_audio_buses()
	cue_logic.load_weapon_categories()
	_build_player_pools()
	_bound_events = SignalBinder.bind([
		[EventBus.shot_fired, _on_shot_fired],
		[EventBus.melee_attack_performed, _on_melee_attack_performed],
		[EventBus.hit_confirmed, _on_hit_confirmed],
		[EventBus.melee_outcome_confirmed, _on_melee_outcome_confirmed],
		[EventBus.noise_emitted, _on_noise_emitted],
		[EventBus.entity_died, _on_entity_died],
		[EventBus.character_healed, _on_character_healed],
		[EventBus.character_switched, _on_character_switched],
		[EventBus.skill_unlocked, _on_skill_unlocked],
		[EventBus.stat_upgraded, _on_stat_upgraded],
		[EventBus.pit_trap_triggered, _on_pit_trap_triggered],
		[EventBus.base_structure_damaged, _on_base_structure_damaged],
		[EventBus.base_structure_destroyed, _on_base_structure_destroyed],
		[EventBus.base_zone_changed, _on_base_zone_changed],
		[EventBus.horde_proximity_updated, _on_horde_proximity_updated],
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.weather_changed, _on_weather_changed],
		[EventBus.save_game_completed, _on_save_game_completed],
		[EventBus.load_game_completed, _on_load_game_completed],
		[EventBus.system_notification, _on_system_notification],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	_unbind_player()
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _process(delta: float) -> void:
	var tree: SceneTree = get_tree()
	mix_logic.paused = (tree != null and tree.paused)
	if _base_placed and _player_ref != null and is_instance_valid(_player_ref) and _base_radius > 0.0:
		mix_logic.in_base = SimLod.flat_distance_sq(_player_ref.global_position, _base_pos) <= _base_radius * _base_radius
	elif not _base_placed:
		mix_logic.in_base = false
	var snap: Dictionary = mix_logic.step(delta)
	_apply_mix_to_players(snap)


func bind_player(player: Node) -> void:
	_unbind_player()
	_bound_player = player
	_player_ref = player as Node3D
	if player != null and is_instance_valid(player) and player.has_signal(&"dodge_performed"):
		player.connect(&"dodge_performed", _on_player_dodge_performed)


func _unbind_player() -> void:
	if _bound_player != null and is_instance_valid(_bound_player):
		if _bound_player.has_signal(&"dodge_performed") and _bound_player.is_connected(&"dodge_performed", _on_player_dodge_performed):
			_bound_player.disconnect(&"dodge_performed", _on_player_dodge_performed)
	_bound_player = null
	_player_ref = null


func set_gameplay_active(active: bool) -> void:
	mix_logic.gameplay_active = active


func notify_menu_opened(window_id: StringName, _kind: int = 0) -> void:
	_dispatch_cue(cue_logic.build_menu_window_cue(window_id, true))


func notify_menu_closed(window_id: StringName, _kind: int = 0) -> void:
	_dispatch_cue(cue_logic.build_menu_window_cue(window_id, false))


func register_stream(cue_id: StringName, stream: AudioStream) -> void:
	if cue_id == &"":
		return
	if stream == null:
		stream_catalog.erase(cue_id)
	else:
		stream_catalog[cue_id] = stream


func get_recent_cues() -> Array[Dictionary]:
	return _recent_cues.duplicate(true)


func clear_recent_cues() -> void:
	_recent_cues.clear()


func _build_player_pools() -> void:
	for i: int in MAX_2D_SFX_PLAYERS:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx2D_%d" % i
		p.bus = &"SFX"
		add_child(p)
		_sfx_2d_pool.append(p)

	for i: int in MAX_2D_UI_PLAYERS:
		var u := AudioStreamPlayer.new()
		u.name = "Ui2D_%d" % i
		u.bus = &"UI"
		add_child(u)
		_ui_2d_pool.append(u)

	for i: int in MAX_3D_SFX_PLAYERS:
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "Sfx3D_%d" % i
		p3.bus = &"SFX"
		p3.max_distance = 42.0
		add_child(p3)
		_sfx_3d_pool.append(p3)

	_music_player = _make_bus_player("MusicStem", &"Music")
	_ambient_wind_player = _make_bus_player("AmbientWindStem", &"Ambient")
	_ambient_night_player = _make_bus_player("AmbientNightStem", &"Ambient")
	_ambient_horde_player = _make_bus_player("AmbientHordeStem", &"Ambient")


func _make_bus_player(node_name: String, bus_name: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	add_child(p)
	return p


func _dispatch_cue(cue: Dictionary) -> void:
	if cue.is_empty():
		return
	_recent_cues.append(cue)
	while _recent_cues.size() > MAX_RECENT_CUES:
		_recent_cues.pop_front()

	var cue_id: StringName = cue.get("cue_id", &"") as StringName
	var stream: AudioStream = stream_catalog.get(cue_id, null) as AudioStream
	if stream == null:
		return

	var bus_name: StringName = cue.get("bus", &"SFX") as StringName
	var vol_db: float = float(cue.get("volume_db", 0.0))
	if bool(cue.get("spatial", false)) and not _sfx_3d_pool.is_empty():
		var p3: AudioStreamPlayer3D = _sfx_3d_pool[_sfx_3d_cursor % _sfx_3d_pool.size()]
		_sfx_3d_cursor = (_sfx_3d_cursor + 1) % _sfx_3d_pool.size()
		p3.bus = bus_name
		p3.global_position = cue.get("position", Vector3.ZERO) as Vector3
		p3.volume_db = vol_db
		p3.stream = stream
		p3.play()
		return

	if bus_name == &"UI" and not _ui_2d_pool.is_empty():
		var u: AudioStreamPlayer = _ui_2d_pool[_ui_2d_cursor % _ui_2d_pool.size()]
		_ui_2d_cursor = (_ui_2d_cursor + 1) % _ui_2d_pool.size()
		u.volume_db = vol_db
		u.stream = stream
		u.play()
	elif not _sfx_2d_pool.is_empty():
		var p2: AudioStreamPlayer = _sfx_2d_pool[_sfx_2d_cursor % _sfx_2d_pool.size()]
		_sfx_2d_cursor = (_sfx_2d_cursor + 1) % _sfx_2d_pool.size()
		p2.bus = bus_name
		p2.volume_db = vol_db
		p2.stream = stream
		p2.play()


func _apply_mix_to_players(snap: Dictionary) -> void:
	var track_id: StringName = snap.get("music_track", AudioMixLogic.MUSIC_MENU) as StringName
	var track_stream: AudioStream = stream_catalog.get(track_id, null) as AudioStream
	if _music_player != null:
		_music_player.volume_db = linear_to_db(maxf(0.001, float(snap.get("music_gain", 1.0))))
		if track_stream != null and _music_player.stream != track_stream:
			_music_player.stream = track_stream
			_music_player.play()
		elif track_stream == null and _music_player.playing:
			_music_player.stop()

	_sync_stem(_ambient_wind_player, &"amb_wind", float(snap.get("ambient_wind_gain", 0.0)))
	_sync_stem(_ambient_night_player, &"amb_night", float(snap.get("ambient_night_gain", 0.0)))
	_sync_stem(_ambient_horde_player, &"amb_horde", float(snap.get("horde_drone_gain", 0.0)))


func _sync_stem(player: AudioStreamPlayer, cue_id: StringName, gain: float) -> void:
	if player == null:
		return
	var stream: AudioStream = stream_catalog.get(cue_id, null) as AudioStream
	if stream == null:
		if player.playing:
			player.stop()
		return
	if player.stream != stream:
		player.stream = stream
	if gain <= 0.01:
		if player.playing:
			player.stop()
		return
	player.volume_db = linear_to_db(gain)
	if not player.playing:
		player.play()


func _now_ms() -> int:
	return Time.get_ticks_msec()


func _on_shot_fired(
	shooter_id: StringName,
	origin: Vector3,
	_direction: Vector3,
	weapon_id: StringName,
	_max_range: float,
	_damage: float,
	_remaining_hits: int
) -> void:
	_dispatch_cue(cue_logic.build_shot_cue(shooter_id, origin, weapon_id, _now_ms()))


func _on_melee_attack_performed(attacker_id: StringName, origin: Vector3, _direction: Vector3, _weapon_id: StringName) -> void:
	_dispatch_cue(cue_logic.build_melee_cue(attacker_id, origin, _now_ms()))


func _on_hit_confirmed(target_id: StringName, _amount: float, killed: bool, hit_position: Vector3) -> void:
	_dispatch_cue(cue_logic.build_hit_cue(target_id, killed, hit_position, _now_ms()))


func _on_melee_outcome_confirmed(
	_attacker_id: StringName,
	_target_id: StringName,
	dismembered: bool,
	knocked_down: bool,
	instant_kill: bool,
	hit_position: Vector3
) -> void:
	_dispatch_cue(cue_logic.build_melee_outcome_cue(dismembered, knocked_down, instant_kill, hit_position, _now_ms()))


func _on_noise_emitted(origin: Vector3, radius: float, source_id: StringName, noise_type: StringName) -> void:
	_dispatch_cue(cue_logic.build_noise_cue(origin, radius, source_id, noise_type, _now_ms()))


func _on_entity_died(_entity_id: StringName, entity_type: StringName, position: Vector3) -> void:
	_dispatch_cue(cue_logic.build_entity_death_cue(entity_type, position, _now_ms()))


func _on_player_dodge_performed(_entity_id: StringName, _direction: Vector3) -> void:
	var origin: Vector3 = _player_ref.global_position if _player_ref != null and is_instance_valid(_player_ref) else Vector3.ZERO
	_dispatch_cue(cue_logic.build_dodge_cue(origin, _now_ms()))


func _on_character_healed(_char_id: StringName, _heal_amount: float) -> void:
	_dispatch_cue(cue_logic.build_heal_cue())


func _on_character_switched(_new_active_id: StringName, previous_active_id: StringName) -> void:
	_dispatch_cue(cue_logic.build_character_switch_cue(previous_active_id))


func _on_skill_unlocked(_char_id: StringName, _skill_id: StringName, _new_rank: int) -> void:
	_dispatch_cue(cue_logic.build_skill_unlock_cue())


func _on_stat_upgraded(_char_id: StringName, _stat_id: StringName, _new_level: int) -> void:
	_dispatch_cue(cue_logic.build_stat_upgrade_cue())


func _on_pit_trap_triggered(
	_pit_id: StringName,
	_actor_id: StringName,
	pit_center: Vector3,
	_trap_sec: float,
	_tank_trap_sec: float,
	_player_damage: float
) -> void:
	_dispatch_cue(cue_logic.build_trap_cue(pit_center, _now_ms()))


func _on_base_structure_damaged(_structure_id: StringName, _current_hp: float, _max_hp: float, source_id: StringName) -> void:
	_dispatch_cue(cue_logic.build_base_damaged_cue(source_id, _now_ms()))


func _on_base_structure_destroyed(
	_structure_id: StringName,
	_piece_id: StringName,
	_cell: Vector2i,
	_level: int,
	source_id: StringName
) -> void:
	_dispatch_cue(cue_logic.build_base_destroyed_cue(source_id))


func _on_base_zone_changed(placed: bool, base_position: Vector3, safe_radius_m: float) -> void:
	_base_placed = placed
	_base_pos = base_position
	_base_radius = safe_radius_m
	if not placed:
		mix_logic.in_base = false


func _on_horde_proximity_updated(intensity: float) -> void:
	mix_logic.set_horde_intensity(intensity)


func _on_world_time_updated(_hours: float, phase_id: StringName, _day_count: int) -> void:
	mix_logic.set_world_time(phase_id)


func _on_weather_changed(weather_id: StringName, visibility_factor: float) -> void:
	mix_logic.set_weather(weather_id, visibility_factor)


func _on_save_game_completed(_slot_name: String, success: bool, _message: String) -> void:
	_dispatch_cue(cue_logic.build_save_load_cue(false, success))


func _on_load_game_completed(_slot_name: String, success: bool, _message: String) -> void:
	if success:
		mix_logic.gameplay_active = true
	_dispatch_cue(cue_logic.build_save_load_cue(true, success))


func _on_system_notification(_message: String) -> void:
	_dispatch_cue(cue_logic.build_notification_cue(_now_ms()))


func _on_world_state_reset() -> void:
	cue_logic.reset()
	mix_logic.reset()
	_base_placed = false
	_base_pos = Vector3.ZERO
	_base_radius = 0.0
	_recent_cues.clear()
