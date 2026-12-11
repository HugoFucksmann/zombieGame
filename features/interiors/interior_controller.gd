class_name InteriorController
extends Node3D

## Genera y gestiona UN interior activo a demanda.
## Entrada: `enter(spec)` o `EventBus.interior_enter_requested.emit(spec)` (lo dispara quien abre la puerta).
## Salida: el jugador cruza la puerta de entrada hacia afuera (se detecta por geometría, sin capas de física)
## o `exit_to_world()`.
## El interior se arma muy por debajo del mundo (`InteriorConfig.space_y`) con el mismo x/z que la puerta, así el
## streaming de chunks no se entera. Al salir se libera todo; con la misma spec el interior vuelve idéntico.

signal crate_open_requested(crate: WorldLootCrate3D)

const BUILD_BUDGET_MS: float = 4.0
const CRATE_WAKE_INTERVAL_SEC: float = 0.20
const CRATE_WAKE_RADIUS_M: float = 12.0
const LAYOUT_CACHE_MAX: int = 16
const REENTER_COOLDOWN_SEC: float = 0.75

@export var config: InteriorConfig
@export var catalog: InteriorCatalog
## Mientras es true no se permite interactuar con el botín (inventario abierto, etc.).
var interact_suppressed: bool = false

var _chunk_service: WorldChunkService
var _active_spec: InteriorSpec
var _layout: InteriorLayout
var _root: Node3D
var _builder: InteriorBuilder
var _crates: Array[WorldLootCrate3D] = []
var _layout_cache: Dictionary = {}
var _cache_order: Array[StringName] = []
var _bound_events: Array[Array] = []
var _wake_accum: float = 0.0
var _cooldown: float = 0.0


func _ready() -> void:
	_ensure_resources()
	_bound_events = SignalBinder.bind([
		[EventBus.interior_enter_requested, _on_enter_requested],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_chunk_service(p_service: WorldChunkService) -> void:
	_chunk_service = p_service


func is_inside() -> bool:
	return _root != null


func active_interior_id() -> StringName:
	return _active_spec.interior_id if _active_spec != null else &""


func get_active_layout() -> InteriorLayout:
	return _layout


## Origen de mundo del interior para esta spec: x/z de la puerta exterior, y muy por debajo del mundo.
func space_origin_for(spec: InteriorSpec) -> Vector3:
	return Vector3(spec.return_position.x, config.space_y, spec.return_position.z)


func enter(spec: InteriorSpec) -> bool:
	_ensure_resources()
	if _root != null or _cooldown > 0.0 or spec == null:
		return false
	var player: Node3D = _resolve_player_node()
	if player == null:
		return false
	var layout: InteriorLayout = _get_layout(spec)
	_active_spec = spec
	_layout = layout
	_root = Node3D.new()
	_root.name = "Interior_%s" % String(spec.interior_id)
	_root.position = space_origin_for(spec)
	add_child(_root)

	_builder = InteriorBuilder.new(config, catalog)
	_builder.begin(layout, _root, 0)
	_builder.build_level_now(0)
	_spawn_crates(layout, spec)

	var origin: Vector3 = _root.position
	var links: Array = []
	for link: TraversalLink in layout.links:
		var shifted := TraversalLink.ramp(link.from_pos + origin, link.to_pos + origin)
		links.append(shifted)
	var surfaces: Array = []
	for surface: TraversalSurface in layout.surfaces:
		surfaces.append(TraversalSurface.make(surface.center + origin, surface.half_size * 2.0, surface.yaw))
	EventBus.interior_traversal_changed.emit(spec.interior_id, links, surfaces)

	var spawn: Vector3 = _root.to_global((layout.entrance["spawn_pos"] as Vector3) + Vector3(0.0, 0.1, 0.0))
	_teleport(player, spawn, float(layout.entrance["spawn_yaw"]))
	EventBus.interior_entered.emit(spec.interior_id, spec.chunk_coord, origin)
	_publish_mutants(layout, spec)
	return true


func exit_to_world() -> void:
	if _root == null:
		return
	var spec: InteriorSpec = _active_spec
	var player: Node3D = _resolve_player_node()
	if player != null:
		_teleport(player, spec.return_position, spec.return_yaw)
	EventBus.interior_mutants_released.emit(spec.interior_id)
	EventBus.interior_traversal_changed.emit(spec.interior_id, [], [])
	_dispose()
	_cooldown = REENTER_COOLDOWN_SEC
	EventBus.interior_exited.emit(spec.interior_id, spec.chunk_coord)


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _root == null:
		return
	if _builder != null and not _builder.is_done():
		_builder.step(BUILD_BUDGET_MS)
	var player: Node3D = _resolve_player_node()
	if player == null:
		return
	if _player_left_through_door(player):
		exit_to_world()
		return
	_wake_accum += delta
	if _wake_accum >= CRATE_WAKE_INTERVAL_SEC:
		_wake_accum = 0.0
		_update_crates(player)


func _ensure_resources() -> void:
	if config == null:
		config = InteriorConfig.new()
	if catalog == null:
		catalog = InteriorCatalog.new()


func _get_layout(spec: InteriorSpec) -> InteriorLayout:
	var id: StringName = spec.interior_id
	if _layout_cache.has(id):
		return _layout_cache[id] as InteriorLayout
	var layout: InteriorLayout = InteriorLayoutLogic.generate(spec, config, catalog.furniture_defs())
	_layout_cache[id] = layout
	_cache_order.append(id)
	while _cache_order.size() > LAYOUT_CACHE_MAX:
		_layout_cache.erase(_cache_order.pop_front())
	return layout


func _player_left_through_door(player: Node3D) -> bool:
	var door: Dictionary = _layout.entrance
	var rel: Vector3 = _root.to_local(player.global_position) - (door["center"] as Vector3)
	var outward: Vector3 = door["outward"] as Vector3
	var lateral: Vector3 = Vector3.UP.cross(outward)
	return (
		rel.dot(outward) > config.wall_thickness_m * 0.5 + 0.6
		and absf(rel.dot(lateral)) < config.cell_m * 1.5
		and rel.y > -1.0 and rel.y < 3.0
	)


func _resolve_player_node() -> Node3D:
	if _chunk_service != null and is_instance_valid(_chunk_service.follow_target):
		return _chunk_service.follow_target
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(EntityTags.GROUP_PLAYER) as Node3D


func _teleport(player: Node3D, pos: Vector3, yaw: float) -> void:
	player.global_position = pos
	player.rotation.y = yaw
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	if player.has_method("reset_physics_interpolation"):
		player.call("reset_physics_interpolation")


func _dispose() -> void:
	_crates.clear()
	_builder = null
	if _root != null and is_instance_valid(_root):
		if _root.get_parent() != null:
			_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	_active_spec = null
	_layout = null


# ---------------------------------------------------------------- botín

func _spawn_crates(layout: InteriorLayout, spec: InteriorSpec) -> void:
	_crates.clear()
	var coord: Vector2i = spec.chunk_coord
	for level: int in range(layout.level_min, layout.level_max + 1):
		var holder := Node3D.new()
		holder.name = "Loot_L%d" % level
		_root.add_child(holder)
		for spot_var: Variant in layout.level_data(level)["loot_spots"] as Array:
			var spot: Dictionary = spot_var as Dictionary
			var loot_key: StringName = spot["loot_key"] as StringName
			var taken: bool = _chunk_service != null and _chunk_service.is_loot_taken(coord, loot_key)
			var crate := WorldLootCrate3D.new()
			crate.name = String(loot_key)
			crate.position = spot["pos"] as Vector3
			crate.rotation.y = float(spot["yaw"])
			var bundle: Array[Dictionary] = []
			var already_searched: bool = false
			if not taken and _chunk_service != null:
				var rem_state: Dictionary = _chunk_service.get_loot_remainder(coord, loot_key)
				if bool(rem_state.get("has_remainder", false)):
					bundle = rem_state["items"] as Array[Dictionary]
					already_searched = true
			if not taken and not already_searched:
				bundle = WorldChunkLayoutLogic.roll_loot_bundle(spec.interior_seed, loot_key, int(spot["tier"]))
			crate.configure(coord, loot_key, bundle, taken, already_searched)
			crate.loot_searched.connect(_on_crate_loot_searched.bind(crate))
			crate.loot_remainder_changed.connect(_on_crate_loot_remainder_changed)
			crate.loot_emptied.connect(_on_crate_loot_emptied)
			crate.loot_open_requested.connect(_on_crate_loot_open_requested)
			holder.add_child(crate)
			crate.set_process(false)
			_crates.append(crate)


func _update_crates(player: Node3D) -> void:
	var p_pos: Vector3 = player.global_position
	var wake_sq: float = CRATE_WAKE_RADIUS_M * CRATE_WAKE_RADIUS_M
	var use_sq: float = WorldLootCrate3D.INTERACT_RADIUS * WorldLootCrate3D.INTERACT_RADIUS
	var winner: WorldLootCrate3D = null
	var best_sq: float = INF
	for crate: WorldLootCrate3D in _crates:
		if not is_instance_valid(crate) or not crate.is_inside_tree():
			continue
		var d_sq: float = p_pos.distance_squared_to(crate.global_position)
		crate.set_process(d_sq <= wake_sq)
		if interact_suppressed or d_sq > use_sq:
			continue
		if crate.search_logic.progress_sec > 0.0:
			winner = crate
			best_sq = -1.0
		elif d_sq < best_sq:
			winner = crate
			best_sq = d_sq
	for crate2: WorldLootCrate3D in _crates:
		if is_instance_valid(crate2):
			var allowed: bool = crate2 == winner
			if crate2.interact_allowed != allowed:
				crate2.interact_allowed = allowed


func _on_crate_loot_searched(coord: Vector2i, loot_key: StringName, crate: WorldLootCrate3D = null) -> void:
	if _chunk_service == null:
		return
	if crate != null and is_instance_valid(crate):
		_chunk_service.set_loot_remainder(coord, loot_key, crate.search_logic.get_remaining_items())
	else:
		_chunk_service.mark_loot_taken(coord, loot_key)


func _on_crate_loot_remainder_changed(coord: Vector2i, loot_key: StringName, remaining_items: Array[Dictionary]) -> void:
	if _chunk_service != null:
		_chunk_service.set_loot_remainder(coord, loot_key, remaining_items)


func _on_crate_loot_emptied(coord: Vector2i, loot_key: StringName) -> void:
	if _chunk_service != null:
		_chunk_service.mark_loot_taken(coord, loot_key)


func _on_crate_loot_open_requested(crate: WorldLootCrate3D) -> void:
	if crate != null and is_instance_valid(crate):
		crate_open_requested.emit(crate)


# ---------------------------------------------------------------- mutados

## Publica los puntos de aparición en coordenadas de MUNDO. Quien spawnea mutados los escucha por EventBus.
func _publish_mutants(layout: InteriorLayout, spec: InteriorSpec) -> void:
	var spots: Array[Dictionary] = []
	for level: int in range(layout.level_min, layout.level_max + 1):
		for m_var: Variant in layout.level_data(level)["mutant_spots"] as Array:
			var m: Dictionary = m_var as Dictionary
			spots.append({
				"key": m["key"], "pos": _root.to_global(m["pos"] as Vector3), "yaw": m["yaw"], "level": level,
				"danger_tier": spec.danger_tier,
			})
	EventBus.interior_mutants_requested.emit(spec.interior_id, spots)


func _on_enter_requested(spec: InteriorSpec) -> void:
	enter(spec)


func _on_world_state_reset() -> void:
	if _root != null:
		_dispose()
	_layout_cache.clear()
	_cache_order.clear()
