class_name WorldChunkService
extends Node

## Servicio de escena desacoplado para streaming de mundo abierto por chunks (`features/world/`).
## - Orquesta `WorldChunkGridLogic`, `WorldRegionLogic` y `WorldChunkStateLogic`.
## - No conoce otros módulos (`combat`, `mutants`, `community`, `save`); publica ciclos
##   de vida por `EventBus` y expone `export_state`/`import_state` para guardado por deltas.

const DEFAULT_CONFIG_PATH: String = "res://data/world_stream_config.tres"

var config: WorldStreamConfigData
var grid_logic: WorldChunkGridLogic
## Contenido determinista de cada chunk (piezas, calles, obstáculos, cajas, zonas ocupadas); ver `get_chunk_content`.
var content_logic: WorldChunkContentLogic
var state_logic: WorldChunkStateLogic = WorldChunkStateLogic.new()
var follow_target: Node3D
var base_placed: bool = false
var base_center: Vector3 = Vector3.ZERO
var streaming_enabled: bool = true

var _total_world_hours: float = 0.0
var _last_region_chunk: Vector2i = Vector2i.ZERO
var _has_region_chunk: bool = false
var _region_dirty: bool = true
var _last_emitted_zone_id: StringName = &""
var _last_emitted_danger_tier: int = -1
var _bound_events: Array[Array] = []
var _content_cache: Dictionary = {} # Vector2i -> Dictionary (solo chunks cargados)
## Semilla de la configuración: la de las partidas guardadas sin semilla propia.
var _default_seed: int = 0


func _init(p_config: WorldStreamConfigData = null) -> void:
	if p_config != null:
		config = p_config
	elif ResourceLoader.exists(DEFAULT_CONFIG_PATH):
		var loaded_cfg: Resource = load(DEFAULT_CONFIG_PATH)
		# Copia propia: la semilla cambia por partida y el recurso cargado es compartido.
		config = (loaded_cfg as WorldStreamConfigData).duplicate() as WorldStreamConfigData if loaded_cfg is WorldStreamConfigData else WorldStreamConfigData.new()
	else:
		config = WorldStreamConfigData.new()
	_default_seed = config.world_seed
	grid_logic = WorldChunkGridLogic.new(config)
	content_logic = WorldChunkContentLogic.new(config)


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


func _process(_delta: float) -> void:
	if streaming_enabled:
		step_streaming_now(false)
		_sync_current_region(false)


func step_streaming_now(force_full_step: bool = false) -> Dictionary:
	if grid_logic == null:
		return {}
	var anchor_pos: Vector3 = _resolve_anchor_position()
	var diff: Dictionary = grid_logic.step_streaming(anchor_pos, force_full_step)

	for coord: Vector2i in diff.get("unloaded", []):
		_content_cache.erase(coord)
		EventBus.world_chunk_unloaded.emit(coord)

	for ch_var: Variant in diff.get("tier_changed", []):
		var ch := ch_var as Dictionary
		EventBus.world_chunk_lod_changed.emit(ch["coord"] as Vector2i, int(ch["tier"]))

	for ld_var: Variant in diff.get("loaded", []):
		var ld := ld_var as Dictionary
		var coord: Vector2i = ld["coord"] as Vector2i
		var info: Dictionary = WorldRegionLogic.evaluate_chunk(coord, config, base_center, base_placed)
		var is_first_visit: bool = state_logic.mark_chunk_visited(coord, _total_world_hours)
		var content: Dictionary = get_chunk_content(coord)
		EventBus.world_chunk_profile_published.emit(coord, content["blockers"] as PackedVector3Array, float(content.get("population_mult", 1.0)))
		EventBus.world_chunk_loaded.emit(
			coord,
			info["origin"] as Vector3,
			float(info["chunk_size_m"]),
			info["zone_id"] as StringName,
			int(info["danger_tier"]),
			int(info["chunk_seed"]),
			is_first_visit
		)

	_sync_current_region(force_full_step)
	return diff


func _sync_current_region(force_emit: bool = false) -> void:
	if config == null:
		return
	var cur_coord: Vector2i = get_chunk_coord_at(_resolve_anchor_position())
	if not force_emit and not _region_dirty and _has_region_chunk and cur_coord == _last_region_chunk:
		return
	_last_region_chunk = cur_coord
	_has_region_chunk = true
	_region_dirty = false
	var info: Dictionary = WorldRegionLogic.evaluate_chunk(cur_coord, config, base_center, base_placed)
	var next_zone: StringName = info["zone_id"] as StringName
	var next_tier: int = int(info["danger_tier"])
	if force_emit or next_zone != _last_emitted_zone_id or next_tier != _last_emitted_danger_tier:
		_last_emitted_zone_id = next_zone
		_last_emitted_danger_tier = next_tier
		EventBus.world_region_changed.emit(next_zone, next_tier)


## Contenido del chunk (ver `WorldChunkContentLogic.build`), calculado una vez mientras está cargado.
func get_chunk_content(coord: Vector2i) -> Dictionary:
	if not _content_cache.has(coord):
		_content_cache[coord] = content_logic.build(coord)
	return _content_cache[coord] as Dictionary


## Empieza un mundo nuevo: semilla dada, sorteada (`random_seed_per_game`) o la de la configuración.
## Descarta los chunks ya cargados para que se regeneren con la semilla nueva.
func begin_new_world(p_seed: int = -1) -> void:
	if p_seed >= 0:
		set_world_seed(p_seed)
	elif config.random_seed_per_game:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		set_world_seed(rng.randi() & 0x7fffffff)
	else:
		set_world_seed(_default_seed)


func set_world_seed(p_seed: int) -> void:
	if config.world_seed == p_seed:
		return
	config.world_seed = p_seed
	_content_cache.clear()
	for coord_var: Variant in grid_logic.active_chunks.keys():
		EventBus.world_chunk_unloaded.emit(coord_var as Vector2i)
	grid_logic.reset()
	_region_dirty = true


func get_chunk_coord_at(world_pos: Vector3) -> Vector2i:
	return WorldChunkGridLogic.world_pos_to_chunk(world_pos, config.chunk_size_m)


func mark_loot_taken(coord: Vector2i, loot_key: StringName) -> void:
	state_logic.mark_loot_taken(coord, loot_key, _total_world_hours)


func is_loot_taken(coord: Vector2i, loot_key: StringName) -> bool:
	return state_logic.is_loot_taken(coord, loot_key, _total_world_hours, config.loot_respawn_hours)


func set_loot_remainder(coord: Vector2i, loot_key: StringName, items: Array[Dictionary]) -> void:
	state_logic.set_loot_remainder(coord, loot_key, items, _total_world_hours)


func get_loot_remainder(coord: Vector2i, loot_key: StringName) -> Dictionary:
	return state_logic.get_loot_remainder(coord, loot_key, _total_world_hours, config.loot_respawn_hours)


func mark_spawner_cleared(coord: Vector2i, spawner_key: StringName) -> void:
	state_logic.mark_spawner_cleared(coord, spawner_key, _total_world_hours)


func is_spawner_cleared(coord: Vector2i, spawner_key: StringName) -> bool:
	return state_logic.is_spawner_cleared(coord, spawner_key, _total_world_hours, config.spawner_respawn_hours)


func mark_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> void:
	state_logic.mark_obstacle_destroyed(coord, obstacle_key)


func is_obstacle_destroyed(coord: Vector2i, obstacle_key: StringName) -> bool:
	return state_logic.is_obstacle_destroyed(coord, obstacle_key)


func mark_encounter_resolved(coord: Vector2i, encounter_key: StringName) -> void:
	state_logic.mark_encounter_resolved(coord, encounter_key, _total_world_hours)


func is_encounter_resolved(coord: Vector2i, encounter_key: StringName) -> bool:
	return state_logic.is_encounter_resolved(coord, encounter_key)


func export_state() -> Dictionary:
	var out: Dictionary = state_logic.to_dict()
	out["world_seed"] = config.world_seed
	return out


func import_state(data: Dictionary) -> void:
	# Las partidas anteriores a la semilla guardada usan la de la configuración.
	set_world_seed(int(data.get("world_seed", _default_seed)))
	_content_cache.clear()
	grid_logic.reset()
	state_logic.from_dict(data)
	_region_dirty = true
	if is_inside_tree() and streaming_enabled:
		step_streaming_now(true)


func _on_world_time_updated(time_of_day_hours: float, _phase_id: StringName, day_count: int) -> void:
	_total_world_hours = float(maxi(0, day_count - 1)) * 24.0 + fposmod(time_of_day_hours, 24.0)


func _on_base_zone_changed(placed: bool, p_base_center: Vector3, _safe_radius_m: float) -> void:
	base_placed = placed
	base_center = p_base_center if placed else Vector3.ZERO
	_region_dirty = true
	if is_inside_tree() and streaming_enabled:
		_sync_current_region(false)


func _on_world_state_reset() -> void:
	grid_logic.reset()
	state_logic.reset()
	_content_cache.clear()
	config.world_seed = _default_seed
	base_placed = false
	base_center = Vector3.ZERO
	_total_world_hours = 0.0
	_last_region_chunk = Vector2i.ZERO
	_has_region_chunk = false
	_region_dirty = true
	_last_emitted_zone_id = &""
	_last_emitted_danger_tier = -1


func _resolve_anchor_position() -> Vector3:
	if follow_target != null and is_instance_valid(follow_target):
		return follow_target.global_position
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null:
			return Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	return base_center
