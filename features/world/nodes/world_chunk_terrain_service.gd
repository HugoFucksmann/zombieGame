class_name WorldChunkTerrainService
extends Node3D

## Constructor en escena de terreno, obstáculos y cajas de botín por chunk (`features/world/`).
## - Escucha `world_chunk_loaded`, `world_chunk_unloaded` y `world_state_reset` vía `EventBus`.
## - Consulta y persiste deltas de botín/obstáculos en `WorldChunkService` si está enlazado.

signal survivor_rescue_requested(chunk_coord: Vector2i, encounter_key: StringName, survivor_profile: Dictionary)
signal crate_open_requested(crate: WorldLootCrate3D)

const CRATE_WAKE_INTERVAL_SEC: float = 0.20
const CRATE_WAKE_RADIUS_M: float = 12.0

var interact_suppressed: bool = false
var can_recruit_provider: Callable = Callable():
	set(v):
		can_recruit_provider = v
		for arr_var: Variant in _chunk_encounters.values():
			for enc: WorldSurvivorEncounter3D in (arr_var as Array):
				if is_instance_valid(enc):
					enc.can_recruit_provider = can_recruit_provider

var _chunk_service: WorldChunkService
var _base_placed: bool = false
var _base_center: Vector3 = Vector3.ZERO
var _safe_camp_radius_m: float = 36.0
var _initial_spawn_clear_center: Vector3 = Vector3.ZERO
var _initial_spawn_clear_radius_m: float = 0.0
var _chunk_nodes: Dictionary = {} # String ("cx,cz") -> Node3D
var _chunk_crates: Dictionary = {} # String ("cx,cz") -> Array[WorldLootCrate3D]
var _chunk_encounters: Dictionary = {} # String ("cx,cz") -> Array[WorldSurvivorEncounter3D]
var _chunk_origins: Dictionary = {} # String ("cx,cz") -> Vector3
var _chunk_sizes: Dictionary = {} # String ("cx,cz") -> float
var _nearby_crates: Array[WorldLootCrate3D] = []
var _nearby_encounters: Array[WorldSurvivorEncounter3D] = []
var _crate_wake_accum: float = 0.0
var _bound_events: Array[Array] = []

var _ground_mat: StandardMaterial3D
var _concrete_mat: StandardMaterial3D
var _rust_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _fence_rail_mat: StandardMaterial3D
var _ground_meshes: Dictionary = {} # float (chunk_size_m) -> PlaneMesh
var _ground_shapes: Dictionary = {} # float (chunk_size_m) -> BoxShape3D
var _city: WorldCityBuilder = WorldCityBuilder.new()
var _town: WorldTownBuilder = WorldTownBuilder.new()
var _city_checked: bool = false


func bind_chunk_service(p_service: WorldChunkService) -> void:
	_chunk_service = p_service
	if _chunk_service != null:
		_base_placed = _chunk_service.base_placed
		_base_center = _chunk_service.base_center
		if _chunk_service.config != null:
			_safe_camp_radius_m = _chunk_service.config.safe_camp_radius_m


func set_initial_spawn_clear_zone(p_center: Vector3, p_radius_m: float) -> void:
	_initial_spawn_clear_center = p_center
	_initial_spawn_clear_radius_m = maxf(0.0, p_radius_m)


func clear_initial_spawn_clear_zone() -> void:
	_initial_spawn_clear_center = Vector3.ZERO
	_initial_spawn_clear_radius_m = 0.0


func get_loaded_chunk_node_count() -> int:
	return _chunk_nodes.size()


func has_chunk_node(coord: Vector2i) -> bool:
	return _chunk_nodes.has(WorldChunkGridLogic.chunk_key(coord))


func set_interact_suppressed(suppressed: bool) -> void:
	if interact_suppressed == suppressed:
		return
	interact_suppressed = suppressed
	_sync_interact_focus(_resolve_player_node())


func _ready() -> void:
	_ensure_materials()
	_bound_events = SignalBinder.bind([
		[EventBus.world_chunk_loaded, _on_world_chunk_loaded],
		[EventBus.world_chunk_unloaded, _on_world_chunk_unloaded],
		[EventBus.base_zone_changed, _on_base_zone_changed],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _ensure_materials() -> void:
	if _ground_mat != null:
		return
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	_ground_mat.albedo_color = Color(0.56, 0.57, 0.55, 1.0)
	_ground_mat.uv1_scale = Vector3(7.2, 7.2, 1.0)
	_ground_mat.roughness = 0.94

	_concrete_mat = StandardMaterial3D.new()
	_concrete_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	_concrete_mat.albedo_color = Color(0.56, 0.56, 0.54, 1.0)
	_concrete_mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	_concrete_mat.roughness = 0.92

	_rust_mat = StandardMaterial3D.new()
	_rust_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	_rust_mat.albedo_color = Color(0.58, 0.36, 0.28, 1.0)
	_rust_mat.roughness = 0.82
	_rust_mat.metallic = 0.42

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	_wood_mat.albedo_color = Color(0.52, 0.45, 0.34, 1.0)
	_wood_mat.roughness = 0.88

	_fence_rail_mat = StandardMaterial3D.new()
	_fence_rail_mat.albedo_color = Color(0.46, 0.48, 0.50, 1.0)
	_fence_rail_mat.metallic = 0.65
	_fence_rail_mat.roughness = 0.55


func _on_world_chunk_loaded(
	chunk_coord: Vector2i,
	world_origin: Vector3,
	chunk_size_m: float,
	zone_id: StringName,
	danger_tier: int,
	chunk_seed: int,
	_is_first_visit: bool
) -> void:
	var key: String = WorldChunkGridLogic.chunk_key(chunk_coord)
	if _chunk_nodes.has(key):
		var old_node: Node = _chunk_nodes[key] as Node
		_chunk_nodes.erase(key)
		_dispose_chunk_node(old_node)

	_ensure_materials()
	if not _city_checked:
		_city_checked = true
		if _chunk_service != null and _chunk_service.config != null:
			_city.setup(_chunk_service.config.city, chunk_size_m)
			_town.setup(_chunk_service.config.town, _city)
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]
	add_child(chunk_root)
	_chunk_nodes[key] = chunk_root

	_build_ground(chunk_root, world_origin, chunk_size_m)

	var in_city: bool = _city.covers_chunk(chunk_coord)
	var reserved: Array[Dictionary] = []
	var links: Array[TraversalLink] = []
	if in_city:
		links = _city.build_pieces(chunk_root, chunk_coord)
		reserved = _city.reserved_footprints(chunk_coord)
	elif _town.is_active():
		var generated: Dictionary = _town.generate(chunk_coord, world_origin, chunk_size_m, zone_id, _chunk_service.config.world_seed)
		links = _town.build_chunk(chunk_root, generated)
		reserved.assign(generated["footprints"] as Array)
		in_city = not reserved.is_empty()

	if not links.is_empty():
		EventBus.traversal_links_changed.emit(chunk_coord, links)

	var active_safe_radius: float = _safe_camp_radius_m if _base_placed else 0.0
	var layout: Dictionary = WorldChunkLayoutLogic.build_chunk_layout(
		chunk_coord,
		world_origin,
		chunk_size_m,
		zone_id,
		danger_tier,
		chunk_seed,
		_base_center,
		active_safe_radius,
		_initial_spawn_clear_center,
		_initial_spawn_clear_radius_m,
		reserved,
		in_city
	)

	for obs_var: Variant in layout.get("obstacles", []):
		var obs: Dictionary = obs_var as Dictionary
		var obs_id: StringName = obs["id"] as StringName
		if _chunk_service != null and _chunk_service.is_obstacle_destroyed(chunk_coord, obs_id):
			continue
		_build_obstacle(chunk_root, obs)

	var crates_in_chunk: Array[WorldLootCrate3D] = []
	for spot_var: Variant in layout.get("loot_spots", []):
		var spot: Dictionary = spot_var as Dictionary
		var loot_key: StringName = spot["loot_key"] as StringName
		var taken: bool = _chunk_service != null and _chunk_service.is_loot_taken(chunk_coord, loot_key)
		var crate := WorldLootCrate3D.new()
		crate.name = String(loot_key)
		crate.position = spot["pos"] as Vector3
		crate.rotation.y = float(spot["yaw"])
		var bundle: Array[Dictionary] = []
		var already_searched: bool = false
		if not taken and _chunk_service != null:
			var rem_state: Dictionary = _chunk_service.get_loot_remainder(chunk_coord, loot_key)
			if bool(rem_state.get("has_remainder", false)):
				bundle = rem_state["items"] as Array[Dictionary]
				already_searched = true
		if not taken and not already_searched:
			bundle = WorldChunkLayoutLogic.roll_loot_bundle(
				chunk_seed, loot_key, int(spot["tier"])
			)
		crate.configure(chunk_coord, loot_key, bundle, taken, already_searched)
		crate.loot_searched.connect(_on_crate_loot_searched.bind(crate))
		crate.loot_remainder_changed.connect(_on_crate_loot_remainder_changed)
		crate.loot_emptied.connect(_on_crate_loot_emptied)
		crate.loot_open_requested.connect(_on_crate_loot_open_requested)
		chunk_root.add_child(crate)
		crate.set_process(false)
		crates_in_chunk.append(crate)

	_chunk_crates[key] = crates_in_chunk

	var encounters_in_chunk: Array[WorldSurvivorEncounter3D] = []
	for enc_var: Variant in layout.get("survivor_spots", []):
		var spot: Dictionary = enc_var as Dictionary
		var enc_key: StringName = spot["encounter_key"] as StringName
		if _chunk_service != null and _chunk_service.is_encounter_resolved(chunk_coord, enc_key):
			continue
		var enc := WorldSurvivorEncounter3D.new()
		enc.name = String(enc_key)
		enc.position = spot["pos"] as Vector3
		enc.rotation.y = float(spot["yaw"])
		enc.can_recruit_provider = can_recruit_provider
		enc.configure(chunk_coord, enc_key, spot["profile"] as Dictionary, false)
		enc.rescue_completed.connect(_on_encounter_rescue_completed)
		chunk_root.add_child(enc)
		enc.set_process(false)
		encounters_in_chunk.append(enc)

	_chunk_encounters[key] = encounters_in_chunk
	_chunk_origins[key] = world_origin
	_chunk_sizes[key] = chunk_size_m


func _process(delta: float) -> void:
	if _chunk_crates.is_empty() and _chunk_encounters.is_empty():
		_nearby_crates.clear()
		_nearby_encounters.clear()
		return
	var player_node: Node3D = _resolve_player_node()
	_crate_wake_accum += delta
	if _crate_wake_accum >= CRATE_WAKE_INTERVAL_SEC:
		_crate_wake_accum = 0.0
		if player_node == null or not is_instance_valid(player_node):
			for old_c: WorldLootCrate3D in _nearby_crates:
				if is_instance_valid(old_c):
					old_c.interact_allowed = false
					old_c.set_process(false)
			for old_e: WorldSurvivorEncounter3D in _nearby_encounters:
				if is_instance_valid(old_e):
					old_e.interact_allowed = false
					old_e.set_process(false)
			_nearby_crates.clear()
			_nearby_encounters.clear()
			return
		var p_pos: Vector3 = player_node.global_position
		var wake_sq: float = CRATE_WAKE_RADIUS_M * CRATE_WAKE_RADIUS_M
		var margin: float = CRATE_WAKE_RADIUS_M + 2.0

		var next_nearby_crates: Array[WorldLootCrate3D] = []
		for key_var: Variant in _chunk_crates.keys():
			var key: String = str(key_var)
			var crates: Array[WorldLootCrate3D] = _chunk_crates[key]
			if crates.is_empty():
				continue
			var chunk_near: bool = _is_chunk_near_point(key, p_pos, margin)
			for crate: WorldLootCrate3D in crates:
				if not is_instance_valid(crate):
					continue
				var want_active: bool = chunk_near and (SimLod.flat_distance_sq(crate.global_position, p_pos) <= wake_sq)
				if want_active:
					next_nearby_crates.append(crate)
				elif crate.interact_allowed:
					crate.interact_allowed = false
				if crate.is_processing() != want_active:
					crate.set_process(want_active)
		_nearby_crates = next_nearby_crates

		var next_nearby_encounters: Array[WorldSurvivorEncounter3D] = []
		for key_var: Variant in _chunk_encounters.keys():
			var key: String = str(key_var)
			var encounters: Array[WorldSurvivorEncounter3D] = _chunk_encounters[key]
			if encounters.is_empty():
				continue
			var chunk_near: bool = _is_chunk_near_point(key, p_pos, margin)
			for enc: WorldSurvivorEncounter3D in encounters:
				if not is_instance_valid(enc) or enc.encounter_logic.is_resolved:
					continue
				var want_active: bool = chunk_near and (SimLod.flat_distance_sq(enc.global_position, p_pos) <= wake_sq)
				if want_active:
					next_nearby_encounters.append(enc)
				elif enc.interact_allowed:
					enc.interact_allowed = false
				if enc.is_processing() != want_active:
					enc.set_process(want_active)
		_nearby_encounters = next_nearby_encounters
	_sync_interact_focus(player_node)


func _is_chunk_near_point(key: String, point: Vector3, margin: float) -> bool:
	var origin: Vector3 = _chunk_origins.get(key, Vector3.ZERO) as Vector3
	var sz: float = float(_chunk_sizes.get(key, 64.0))
	return (
		point.x >= origin.x - margin
		and point.x <= origin.x + sz + margin
		and point.z >= origin.z - margin
		and point.z <= origin.z + sz + margin
	)


func _sync_interact_focus(player_node: Node3D) -> void:
	if _nearby_crates.is_empty() and _nearby_encounters.is_empty():
		return
	var winner: Node3D = null
	if not interact_suppressed and player_node != null and is_instance_valid(player_node) and not EntityTags.is_actor_dead(player_node):
		winner = _elect_winning_interactable(player_node)
	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate):
			continue
		var allowed: bool = (crate == winner)
		if crate.interact_allowed != allowed:
			crate.interact_allowed = allowed
	for enc: WorldSurvivorEncounter3D in _nearby_encounters:
		if not is_instance_valid(enc):
			continue
		var allowed: bool = (enc == winner)
		if enc.interact_allowed != allowed:
			enc.interact_allowed = allowed


func _elect_winning_interactable(player_node: Node3D) -> Node3D:
	var p_pos: Vector3 = player_node.global_position
	var crate_r_sq: float = WorldLootCrate3D.INTERACT_RADIUS * WorldLootCrate3D.INTERACT_RADIUS
	var enc_r_sq: float = WorldSurvivorEncounter3D.INTERACT_RADIUS * WorldSurvivorEncounter3D.INTERACT_RADIUS

	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate) or not crate.is_inside_tree():
			continue
		if crate.search_logic.progress_sec > 0.0 and SimLod.flat_distance_sq(crate.global_position, p_pos) <= crate_r_sq:
			return crate

	for enc: WorldSurvivorEncounter3D in _nearby_encounters:
		if not is_instance_valid(enc) or not enc.is_inside_tree() or enc.encounter_logic.is_resolved:
			continue
		if enc.encounter_logic.progress_sec > 0.0 and SimLod.flat_distance_sq(enc.global_position, p_pos) <= enc_r_sq:
			return enc

	var ray_info: Dictionary = ObstacleProbeUtils.get_camera_center_ray(get_viewport() if is_inside_tree() else null)
	var has_cam: bool = bool(ray_info["ok"])
	var cam_origin: Vector3 = ray_info["origin"] as Vector3
	var cam_dir: Vector3 = ray_info["dir"] as Vector3

	var best_node: Node3D = null
	var best_score: float = -INF
	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate):
			continue
		var c_pos: Vector3 = crate.global_position if crate.is_inside_tree() else crate.position
		var d_sq: float = SimLod.flat_distance_sq(c_pos, p_pos)
		if d_sq > crate_r_sq:
			continue
		var non_empty_bonus: float = 0.0 if (crate.search_logic.is_empty() and crate.search_logic.is_searched) else 10.0
		var score: float = non_empty_bonus - d_sq
		if has_cam:
			var aim_pt: Vector3 = c_pos + Vector3(0.0, 0.30, 0.0)
			var to_c: Vector3 = (aim_pt - cam_origin).normalized()
			score = non_empty_bonus + cam_dir.dot(to_c) * 2.5 - d_sq * 0.15
		if score > best_score:
			best_score = score
			best_node = crate

	for enc: WorldSurvivorEncounter3D in _nearby_encounters:
		if not is_instance_valid(enc) or enc.encounter_logic.is_resolved:
			continue
		var e_pos: Vector3 = enc.global_position if enc.is_inside_tree() else enc.position
		var d_sq: float = SimLod.flat_distance_sq(e_pos, p_pos)
		if d_sq > enc_r_sq:
			continue
		var encounter_priority: float = 11.0
		var score: float = encounter_priority - d_sq
		if has_cam:
			var aim_pt: Vector3 = e_pos + Vector3(0.0, 1.0, 0.0)
			var to_e: Vector3 = (aim_pt - cam_origin).normalized()
			score = encounter_priority + cam_dir.dot(to_e) * 2.5 - d_sq * 0.15
		if score > best_score:
			best_score = score
			best_node = enc

	return best_node


func _resolve_player_node() -> Node3D:
	if _chunk_service != null and is_instance_valid(_chunk_service.follow_target):
		return _chunk_service.follow_target
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(EntityTags.GROUP_PLAYER) as Node3D


func _on_world_chunk_unloaded(chunk_coord: Vector2i) -> void:
	var key: String = WorldChunkGridLogic.chunk_key(chunk_coord)
	if _chunk_crates.has(key):
		for crate: WorldLootCrate3D in (_chunk_crates[key] as Array):
			_nearby_crates.erase(crate)
	_chunk_crates.erase(key)
	if _chunk_encounters.has(key):
		for enc: WorldSurvivorEncounter3D in (_chunk_encounters[key] as Array):
			_nearby_encounters.erase(enc)
	_chunk_encounters.erase(key)
	_chunk_origins.erase(key)
	_chunk_sizes.erase(key)
	if not _chunk_nodes.has(key):
		return
	var node: Node = _chunk_nodes[key] as Node
	_chunk_nodes.erase(key)
	_dispose_chunk_node(node)


func _on_base_zone_changed(placed: bool, p_base_center: Vector3, safe_radius_m: float) -> void:
	_base_placed = placed
	_base_center = p_base_center if placed else Vector3.ZERO
	if _chunk_service == null and placed and safe_radius_m > 0.0:
		_safe_camp_radius_m = safe_radius_m
	if placed:
		_prune_loaded_chunks_for_base()


func _prune_loaded_chunks_for_base() -> void:
	var active_safe_r: float = _safe_camp_radius_m
	if _chunk_service != null and _chunk_service.config != null:
		active_safe_r = _chunk_service.config.safe_camp_radius_m
	if active_safe_r <= 0.0:
		return
	var safe_clear_r: float = active_safe_r + 3.0
	var check_margin: float = safe_clear_r + 12.0
	for key_var: Variant in _chunk_nodes.keys():
		var key: String = str(key_var)
		var origin: Vector3 = _chunk_origins.get(key, Vector3.ZERO) as Vector3
		var sz: float = float(_chunk_sizes.get(key, 64.0))
		if (
			_base_center.x < origin.x - check_margin
			or _base_center.x > origin.x + sz + check_margin
			or _base_center.z < origin.z - check_margin
			or _base_center.z > origin.z + sz + check_margin
		):
			continue
		var chunk_root: Node3D = _chunk_nodes.get(key, null) as Node3D
		if chunk_root != null and is_instance_valid(chunk_root):
			for child: Node in chunk_root.get_children():
				if child.is_in_group(EntityTags.GROUP_HIGH_OBSTACLE) or child.is_in_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE):
					var c3 := child as Node3D
					if c3 == null:
						continue
					var fp_r: float = float(c3.get_meta(&"footprint_r", 2.5))
					var min_r: float = safe_clear_r + fp_r
					if SimLod.flat_distance_sq(c3.position, _base_center) < min_r * min_r:
						chunk_root.remove_child(c3)
						c3.queue_free()
		if _chunk_crates.has(key):
			var kept: Array[WorldLootCrate3D] = []
			var loot_min_r: float = safe_clear_r + 2.5
			var loot_min_sq: float = loot_min_r * loot_min_r
			for crate: WorldLootCrate3D in (_chunk_crates[key] as Array):
				if not is_instance_valid(crate):
					continue
				if not crate.search_logic.is_searched and SimLod.flat_distance_sq(crate.position, _base_center) < loot_min_sq:
					_nearby_crates.erase(crate)
					if crate.get_parent() != null:
						crate.get_parent().remove_child(crate)
					crate.queue_free()
				else:
					kept.append(crate)
			_chunk_crates[key] = kept
		if _chunk_encounters.has(key):
			var kept_enc: Array[WorldSurvivorEncounter3D] = []
			var enc_min_r: float = safe_clear_r + 3.0
			var enc_min_sq: float = enc_min_r * enc_min_r
			for enc: WorldSurvivorEncounter3D in (_chunk_encounters[key] as Array):
				if not is_instance_valid(enc):
					continue
				if not enc.encounter_logic.is_resolved and SimLod.flat_distance_sq(enc.position, _base_center) < enc_min_sq:
					_nearby_encounters.erase(enc)
					if enc.get_parent() != null:
						enc.get_parent().remove_child(enc)
					enc.queue_free()
				else:
					kept_enc.append(enc)
			_chunk_encounters[key] = kept_enc


func _on_world_state_reset() -> void:
	for key_var: Variant in _chunk_nodes.keys():
		var node: Node = _chunk_nodes[key_var] as Node
		_dispose_chunk_node(node)
	_chunk_nodes.clear()
	_chunk_crates.clear()
	_chunk_encounters.clear()
	_chunk_origins.clear()
	_chunk_sizes.clear()
	_nearby_crates.clear()
	_nearby_encounters.clear()
	interact_suppressed = false
	_base_placed = false
	_base_center = Vector3.ZERO
	_initial_spawn_clear_center = Vector3.ZERO
	_initial_spawn_clear_radius_m = 0.0


func _dispose_chunk_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent_node: Node = node.get_parent()
	if parent_node != null:
		parent_node.remove_child(node)
	node.queue_free()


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


func _on_encounter_rescue_completed(coord: Vector2i, encounter_key: StringName, survivor_profile: Dictionary) -> void:
	var key: String = WorldChunkGridLogic.chunk_key(coord)
	if _chunk_encounters.has(key):
		var kept: Array[WorldSurvivorEncounter3D] = []
		for enc: WorldSurvivorEncounter3D in (_chunk_encounters[key] as Array):
			if is_instance_valid(enc) and enc.encounter_key == encounter_key:
				_nearby_encounters.erase(enc)
				if enc.get_parent() != null:
					enc.get_parent().remove_child(enc)
				enc.queue_free()
			elif is_instance_valid(enc):
				kept.append(enc)
		_chunk_encounters[key] = kept
	if _chunk_service != null:
		_chunk_service.mark_encounter_resolved(coord, encounter_key)
	survivor_rescue_requested.emit(coord, encounter_key, survivor_profile)


func _build_ground(parent: Node3D, world_origin: Vector3, chunk_size_m: float) -> void:
	var half: float = chunk_size_m * 0.5
	var center := Vector3(world_origin.x + half, 0.0, world_origin.z + half)

	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	ground.position = center
	parent.add_child(ground)

	var col := CollisionShape3D.new()
	var box: BoxShape3D = _ground_shapes.get(chunk_size_m, null) as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		box.size = Vector3(chunk_size_m, 1.0, chunk_size_m)
		_ground_shapes[chunk_size_m] = box
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)

	var mesh := MeshInstance3D.new()
	var plane: PlaneMesh = _ground_meshes.get(chunk_size_m, null) as PlaneMesh
	if plane == null:
		plane = PlaneMesh.new()
		plane.size = Vector2(chunk_size_m, chunk_size_m)
		_ground_meshes[chunk_size_m] = plane
	mesh.mesh = plane
	mesh.material_override = _ground_mat
	ground.add_child(mesh)


func _build_obstacle(parent: Node3D, obs: Dictionary) -> void:
	var size_vec: Vector3 = obs["size"] as Vector3
	var pos: Vector3 = obs["pos"] as Vector3
	var yaw: float = float(obs["yaw"])
	var kind: StringName = obs["kind"] as StringName
	var climbable: bool = bool(obs["climbable"])
	var mat: Material = _resolve_material(obs["material_kind"] as StringName)

	var body := StaticBody3D.new()
	body.name = String(obs["id"])
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos + Vector3(0.0, size_vec.y * 0.5, 0.0)
	body.rotation.y = yaw
	body.add_to_group(EntityTags.GROUP_CLIMBABLE_OBSTACLE if climbable else EntityTags.GROUP_HIGH_OBSTACLE)
	body.set_meta(&"footprint_r", float(obs.get("footprint_r", 2.5)))
	if kind != &"":
		body.set_meta(EntityTags.META_OBSTACLE_KIND, kind)
	parent.add_child(body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_vec
	col.shape = box
	body.add_child(col)

	var piece_id: StringName = StringName(String(obs["id"]))
	var model_key: StringName = WorldPropCatalogLogic.prop_key(kind, obs["material_kind"] as StringName)
	if _try_attach_model(body, model_key, piece_id, size_vec):
		return
	if kind == EntityTags.OBSTACLE_KIND_FENCE:
		_build_fence_visuals(body, size_vec, mat)
	else:
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size_vec
		mesh.mesh = bm
		mesh.material_override = mat
		body.add_child(mesh)


## Coloca el modelo 3D del catálogo ajustado a la caja del obstáculo; false si no hay modelo (se usa el marcador).
func _try_attach_model(body: StaticBody3D, key: StringName, piece_id: StringName, size_vec: Vector3) -> bool:
	var path: String = WorldPropCatalogLogic.pick_model_path(key, piece_id)
	if path == "" or not ResourceLoader.exists(path):
		return false
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return false
	var inst: Node3D = packed.instantiate() as Node3D
	if inst == null:
		return false
	var bounds: AABB = _model_bounds(inst)
	var fit: Dictionary = WorldPropFitLogic.fit(bounds, size_vec)
	var holder := Node3D.new()
	holder.rotation.y = float(fit["yaw"])
	holder.scale = Vector3.ONE * float(fit["scale"])
	holder.position = fit["offset"] as Vector3
	holder.add_child(inst)
	body.add_child(holder)
	return true


func _model_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var rel: Transform3D = WorldMeshCollisionBuilder.relative_transform(mi, root)
			var box: AABB = rel * mi.get_aabb()
			result = box if first else result.merge(box)
			first = false
		for c: Node in n.get_children():
			stack.append(c)
	return result


func _build_fence_visuals(body: StaticBody3D, size_vec: Vector3, post_mat: Material) -> void:
	for post_x: float in [-size_vec.x * 0.46, 0.0, size_vec.x * 0.46]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.14, size_vec.y, 0.14)
		post.mesh = pm
		post.position = Vector3(post_x, 0.0, 0.0)
		post.material_override = post_mat
		body.add_child(post)

	for bar_y: float in [-size_vec.y * 0.25, size_vec.y * 0.16, size_vec.y * 0.40]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size_vec.x, 0.09, 0.08)
		bar.mesh = bm
		bar.position = Vector3(0.0, bar_y, 0.0)
		bar.material_override = _fence_rail_mat
		body.add_child(bar)


func _resolve_material(mat_kind: StringName) -> Material:
	match mat_kind:
		WorldChunkLayoutLogic.MAT_RUST:
			return _rust_mat
		WorldChunkLayoutLogic.MAT_WOOD:
			return _wood_mat
		_:
			return _concrete_mat
