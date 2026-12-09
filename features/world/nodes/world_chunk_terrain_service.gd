class_name WorldChunkTerrainService
extends Node3D

## Constructor en escena de terreno, obstáculos y cajas de botín por chunk (`features/world/`).
## - Escucha `world_chunk_loaded`, `world_chunk_unloaded` y `world_state_reset` vía `EventBus`.
## - Consulta y persiste deltas de botín/obstáculos en `WorldChunkService` si está enlazado.

const CRATE_WAKE_INTERVAL_SEC: float = 0.20
const CRATE_WAKE_RADIUS_M: float = 12.0

var interact_suppressed: bool = false

var _chunk_service: WorldChunkService
var _base_placed: bool = false
var _base_center: Vector3 = Vector3.ZERO
var _safe_camp_radius_m: float = 36.0
var _initial_spawn_clear_center: Vector3 = Vector3.ZERO
var _initial_spawn_clear_radius_m: float = 0.0
var _chunk_nodes: Dictionary = {} # String ("cx,cz") -> Node3D
var _chunk_crates: Dictionary = {} # String ("cx,cz") -> Array[WorldLootCrate3D]
var _chunk_origins: Dictionary = {} # String ("cx,cz") -> Vector3
var _chunk_sizes: Dictionary = {} # String ("cx,cz") -> float
var _nearby_crates: Array[WorldLootCrate3D] = []
var _crate_wake_accum: float = 0.0
var _bound_events: Array[Array] = []

var _ground_mat: StandardMaterial3D
var _concrete_mat: StandardMaterial3D
var _rust_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _fence_rail_mat: StandardMaterial3D
var _ground_meshes: Dictionary = {} # float (chunk_size_m) -> PlaneMesh
var _ground_shapes: Dictionary = {} # float (chunk_size_m) -> BoxShape3D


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
	_sync_crate_interact_focus(_resolve_player_node())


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
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]
	add_child(chunk_root)
	_chunk_nodes[key] = chunk_root

	_build_ground(chunk_root, world_origin, chunk_size_m)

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
		_initial_spawn_clear_radius_m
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
		var bundle: Array[Dictionary] = WorldChunkLayoutLogic.roll_loot_bundle(
			chunk_seed, loot_key, int(spot["tier"])
		)
		crate.configure(chunk_coord, loot_key, bundle, taken)
		crate.loot_searched.connect(_on_crate_loot_searched)
		crate.loot_emptied.connect(_on_crate_loot_emptied)
		chunk_root.add_child(crate)
		crate.set_process(false)
		crates_in_chunk.append(crate)

	_chunk_crates[key] = crates_in_chunk
	_chunk_origins[key] = world_origin
	_chunk_sizes[key] = chunk_size_m


func _process(delta: float) -> void:
	if _chunk_crates.is_empty():
		_nearby_crates.clear()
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
			_nearby_crates.clear()
			return
		var p_pos: Vector3 = player_node.global_position
		var wake_sq: float = CRATE_WAKE_RADIUS_M * CRATE_WAKE_RADIUS_M
		var next_nearby: Array[WorldLootCrate3D] = []
		for key_var: Variant in _chunk_crates.keys():
			var key: String = str(key_var)
			var crates: Array[WorldLootCrate3D] = _chunk_crates[key]
			if crates.is_empty():
				continue
			var origin: Vector3 = _chunk_origins.get(key, Vector3.ZERO) as Vector3
			var sz: float = float(_chunk_sizes.get(key, 64.0))
			var margin: float = CRATE_WAKE_RADIUS_M + 2.0
			var chunk_near: bool = (
				p_pos.x >= origin.x - margin
				and p_pos.x <= origin.x + sz + margin
				and p_pos.z >= origin.z - margin
				and p_pos.z <= origin.z + sz + margin
			)
			for crate: WorldLootCrate3D in crates:
				if not is_instance_valid(crate):
					continue
				var want_active: bool = chunk_near and (SimLod.flat_distance_sq(crate.global_position, p_pos) <= wake_sq)
				if want_active:
					next_nearby.append(crate)
				elif crate.interact_allowed:
					crate.interact_allowed = false
				if crate.is_processing() != want_active:
					crate.set_process(want_active)
		_nearby_crates = next_nearby
	_sync_crate_interact_focus(player_node)


func _sync_crate_interact_focus(player_node: Node3D) -> void:
	if _nearby_crates.is_empty():
		return
	var winner: WorldLootCrate3D = null
	if not interact_suppressed and player_node != null and is_instance_valid(player_node) and not EntityTags.is_actor_dead(player_node):
		winner = _elect_winning_crate(player_node)
	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate):
			continue
		var allowed: bool = (crate == winner)
		if crate.interact_allowed != allowed:
			crate.interact_allowed = allowed


func _elect_winning_crate(player_node: Node3D) -> WorldLootCrate3D:
	var p_pos: Vector3 = player_node.global_position
	var r_sq: float = WorldLootCrate3D.INTERACT_RADIUS * WorldLootCrate3D.INTERACT_RADIUS

	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate) or not crate.is_inside_tree():
			continue
		if crate.search_logic.search_active and SimLod.flat_distance_sq(crate.global_position, p_pos) <= r_sq:
			return crate

	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var has_cam: bool = cam != null
	var cam_origin: Vector3 = Vector3.ZERO
	var cam_dir: Vector3 = Vector3.FORWARD
	if has_cam:
		var center: Vector2 = vp.get_visible_rect().size * 0.5
		cam_origin = cam.project_ray_origin(center)
		cam_dir = cam.project_ray_normal(center).normalized()

	var best_crate: WorldLootCrate3D = null
	var best_score: float = -INF
	for crate: WorldLootCrate3D in _nearby_crates:
		if not is_instance_valid(crate):
			continue
		var c_pos: Vector3 = crate.global_position if crate.is_inside_tree() else crate.position
		var d_sq: float = SimLod.flat_distance_sq(c_pos, p_pos)
		if d_sq > r_sq:
			continue
		var non_empty_bonus: float = 0.0 if (crate.search_logic.is_empty() and crate.search_logic.is_searched) else 10.0
		var score: float = non_empty_bonus - d_sq
		if has_cam:
			var aim_pt: Vector3 = c_pos + Vector3(0.0, 0.30, 0.0)
			var to_c: Vector3 = (aim_pt - cam_origin).normalized()
			score = non_empty_bonus + cam_dir.dot(to_c) * 2.5 - d_sq * 0.15
		if score > best_score:
			best_score = score
			best_crate = crate
	return best_crate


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


func _on_world_state_reset() -> void:
	for key_var: Variant in _chunk_nodes.keys():
		var node: Node = _chunk_nodes[key_var] as Node
		_dispose_chunk_node(node)
	_chunk_nodes.clear()
	_chunk_crates.clear()
	_chunk_origins.clear()
	_chunk_sizes.clear()
	_nearby_crates.clear()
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


func _on_crate_loot_searched(coord: Vector2i, loot_key: StringName) -> void:
	if _chunk_service != null:
		_chunk_service.mark_loot_taken(coord, loot_key)


func _on_crate_loot_emptied(coord: Vector2i, loot_key: StringName) -> void:
	if _chunk_service != null:
		_chunk_service.mark_loot_taken(coord, loot_key)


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

	if kind == EntityTags.OBSTACLE_KIND_FENCE:
		_build_fence_visuals(body, size_vec, mat)
	else:
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size_vec
		mesh.mesh = bm
		mesh.material_override = mat
		body.add_child(mesh)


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
