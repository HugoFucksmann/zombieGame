class_name WorldChunkService
extends Node

## Servicio de escena desacoplado para streaming de mundo abierto por chunks (`features/world/`).
## - Orquesta `WorldChunkGridLogic`, `WorldRegionLogic` y `WorldChunkStateLogic`.
## - No conoce otros módulos (`combat`, `zombies`, `community`, `save`); publica ciclos
##   de vida por `EventBus` y expone `export_state`/`import_state` para guardado por deltas.

const DEFAULT_CONFIG_PATH: String = "res://data/world_stream_config.tres"

var config: WorldStreamConfigData
var grid_logic: WorldChunkGridLogic
var state_logic: WorldChunkStateLogic = WorldChunkStateLogic.new()
var follow_target: Node3D
var base_placed: bool = false
var base_center: Vector3 = Vector3.ZERO
var streaming_enabled: bool = true

var _total_world_hours: float = 0.0
var _bound_events: Array[Array] = []


func _init(p_config: WorldStreamConfigData = null) -> void:
	if p_config != null:
		config = p_config
	elif ResourceLoader.exists(DEFAULT_CONFIG_PATH):
		var loaded_cfg: Resource = load(DEFAULT_CONFIG_PATH)
		config = loaded_cfg as WorldStreamConfigData if loaded_cfg is WorldStreamConfigData else WorldStreamConfigData.new()
	else:
		config = WorldStreamConfigData.new()
	grid_logic = WorldChunkGridLogic.new(config)


func _ready() -> void:
	_bound_events = SignalBinder.bind([
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.world_state_reset, _on_world_state_reset],
		[EventBus.base_zone_changed, _on_base_zone_changed],
	])
	if streaming_enabled:
		step_streaming_now(true)


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_follow_target(p_target: Node3D, restream_now: bool = true) -> void:
	follow_target = p_target
	if restream_now and is_inside_tree() and streaming_enabled:
		step_streaming_now(true)


func _process(_delta: float) -> void:
	if streaming_enabled:
		step_streaming_now(false)


func step_streaming_now(force_full_step: bool = false) -> Dictionary:
	if grid_logic == null:
		return {}
	var anchor_pos: Vector3 = _resolve_anchor_position()
	var diff: Dictionary = grid_logic.step_streaming(anchor_pos, force_full_step)

	for coord: Vector2i in diff.get("unloaded", []):
		EventBus.world_chunk_unloaded.emit(coord)

	for ch_var: Variant in diff.get("tier_changed", []):
		var ch := ch_var as Dictionary
		EventBus.world_chunk_lod_changed.emit(ch["coord"] as Vector2i, int(ch["tier"]))

	for ld_var: Variant in diff.get("loaded", []):
		var ld := ld_var as Dictionary
		var coord: Vector2i = ld["coord"] as Vector2i
		var info: Dictionary = WorldRegionLogic.evaluate_chunk(coord, config, base_center, base_placed)
		var is_first_visit: bool = state_logic.mark_chunk_visited(coord, _total_world_hours)
		EventBus.world_chunk_loaded.emit(
			coord,
			info["origin"] as Vector3,
			float(info["chunk_size_m"]),
			info["zone_id"] as StringName,
			int(info["danger_tier"]),
			int(info["chunk_seed"]),
			is_first_visit
		)

	return diff


func get_chunk_coord_at(world_pos: Vector3) -> Vector2i:
	return WorldChunkGridLogic.world_pos_to_chunk(world_pos, config.chunk_size_m)


func get_chunk_info(coord: Vector2i) -> Dictionary:
	return WorldRegionLogic.evaluate_chunk(coord, config, base_center, base_placed)


func mark_loot_taken(coord: Vector2i, loot_key: StringName) -> void:
	state_logic.mark_loot_taken(coord, loot_key, _total_world_hours)


func is_loot_taken(coord: Vector2i, loot_key: StringName) -> bool:
	return state_logic.is_loot_taken(coord, loot_key, _total_world_hours, config.loot_respawn_hours)


func mark_spawner_cleared(coord: Vector2i, spawner_key: StringName) -> void:
	state_logic.mark_spawner_cleared(coord, spawner_key, _total_world_hours)


func is_spawner_cleared(coord: Vector2i, spawner_key: StringName) -> bool:
	return state_logic.is_spawner_cleared(coord, spawner_key, _total_world_hours, config.spawner_respawn_hours)


func mark_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> void:
	state_logic.mark_obstacle_destroyed(coord, obstacle_key)


func is_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> bool:
	return state_logic.is_obstacle_destroyed(coord, obstacle_key)


func export_state() -> Dictionary:
	return state_logic.to_dict()


func import_state(data: Dictionary) -> void:
	grid_logic.reset()
	state_logic.from_dict(data)
	if is_inside_tree() and streaming_enabled:
		step_streaming_now(true)


func _on_world_time_updated(time_of_day_hours: float, _phase_id: StringName, day_count: int) -> void:
	_total_world_hours = float(maxi(0, day_count - 1)) * 24.0 + fposmod(time_of_day_hours, 24.0)


func _on_base_zone_changed(placed: bool, p_base_center: Vector3, _safe_radius_m: float) -> void:
	base_placed = placed
	base_center = p_base_center if placed else Vector3.ZERO


func _on_world_state_reset() -> void:
	grid_logic.reset()
	state_logic.reset()
	base_placed = false
	base_center = Vector3.ZERO
	_total_world_hours = 0.0


func _resolve_anchor_position() -> Vector3:
	if follow_target != null and is_instance_valid(follow_target):
		return follow_target.global_position
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null:
			return Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	return base_center
