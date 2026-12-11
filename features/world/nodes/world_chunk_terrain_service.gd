class_name WorldChunkTerrainService
extends Node3D

## Constructor en escena de terreno, obstáculos y cajas de botín por chunk (`features/world/`).
## - Escucha `world_chunk_loaded`, `world_chunk_unloaded` y `world_state_reset` vía `EventBus`.
## - Consulta y persiste deltas de botín/obstáculos en `WorldChunkService` si está enlazado.

signal survivor_rescue_requested(chunk_coord: Vector2i, encounter_key: StringName, survivor_profile: Dictionary)
signal crate_open_requested(crate: WorldLootCrate3D)

const CRATE_WAKE_INTERVAL_SEC: float = 0.20
const CRATE_WAKE_RADIUS_M: float = 12.0
## Construcción repartida de las piezas de ciudad y pueblo: tiempo por frame (ms) y anillo de chunks alrededor del
## jugador que se construye entero al cargarse (aparición, teletransporte, sin jugador en tests).
const PIECE_BUILD_BUDGET_MS: float = 4.0
const IMMEDIATE_BUILD_RING: int = 1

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
var _dirt_mat: StandardMaterial3D
## Suelo teñido por tema de distrito: "tipo|color" -> StandardMaterial3D.
var _ground_tints: Dictionary = {}
var _concrete_mat: StandardMaterial3D
var _rust_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _fence_rail_mat: StandardMaterial3D
var _ground_meshes: Dictionary = {} # float (chunk_size_m) -> PlaneMesh
var _ground_shapes: Dictionary = {} # float (chunk_size_m) -> BoxShape3D
var _city: WorldCityBuilder = WorldCityBuilder.new()
var _roads: WorldRoadBuilder = WorldRoadBuilder.new()
var _city_checked: bool = false
## Chunks con piezas por construir: clave -> {coord, root, pieces, next, links, surfaces}. Ver `_step_build_jobs`.
var _build_jobs: Dictionary = {}
## Modelos de obstáculos (coches, vallas...) leídos una vez y en segundo plano lejos del jugador.
var _props: WorldPropModelCache = WorldPropModelCache.new()
## Obstáculos cuyo modelo aún se lee del disco: [{body, path, size, kind, mat}]. Ver `_step_pending_props`.
var _pending_props: Array[Dictionary] = []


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
	_pending_props.clear()
	_props.release()


func _ensure_materials() -> void:
	if _ground_mat != null:
		return
	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ASPHALT_GROUND)
	_ground_mat.albedo_color = Color(0.56, 0.57, 0.55, 1.0)
	_ground_mat.uv1_scale = Vector3(7.2, 7.2, 1.0)
	_ground_mat.roughness = 0.94

	# Tierra y hierba: sin la textura del asfalto (oscurece el tinte y le pone grietas); ruido suave en coordenadas
	# de mundo (triplanar), así los cuadrantes de suelo empalman sin costura.
	_dirt_mat = StandardMaterial3D.new()
	_dirt_mat.albedo_texture = _natural_ground_texture()
	_dirt_mat.albedo_color = Color(0.40, 0.37, 0.27, 1.0)
	_dirt_mat.uv1_triplanar = true
	_dirt_mat.uv1_world_triplanar = true
	_dirt_mat.uv1_scale = Vector3(0.06, 0.06, 0.06)
	_dirt_mat.roughness = 1.0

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
	_build_jobs.erase(key)

	_ensure_materials()
	if not _city_checked:
		_city_checked = true
		if _chunk_service != null and _chunk_service.config != null:
			_chunk_service.content_logic.ensure_loaded()
			_city.setup(_chunk_service.config.city, chunk_size_m, _chunk_service.content_logic.city_layout)
			_roads.setup(_chunk_service.config.generation)
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]
	add_child(chunk_root)
	_chunk_nodes[key] = chunk_root

	# Con servicio de chunks el contenido sale de su lógica (no depende de la base); sin él (tests aislados) solo
	# se generan obstáculos y cajas con los datos del evento.
	var layout: Dictionary
	if _chunk_service != null:
		layout = _chunk_service.get_chunk_content(chunk_coord)
		chunk_seed = int(layout["chunk_seed"])
		_roads.build_roads(chunk_root, layout)
		_start_build_job(key, chunk_coord, chunk_root, layout["pieces"] as Array, chunk_size_m)
	else:
		layout = WorldChunkLayoutLogic.build_chunk_layout(chunk_coord, world_origin, chunk_size_m, zone_id, danger_tier, chunk_seed)
	_build_ground(
		chunk_root, world_origin, chunk_size_m,
		StringName(layout.get("ground", WorldChunkContentLogic.GROUND_ASPHALT)),
		layout.get("ground_color", Color(0.0, 0.0, 0.0, 0.0)) as Color,
		layout.get("ground_tiles", []) as Array
	)

	var immediate_props: bool = _is_immediate_chunk(chunk_coord, chunk_size_m)
	for obs_var: Variant in layout.get("obstacles", []):
		var obs: Dictionary = obs_var as Dictionary
		var obs_id: StringName = obs["id"] as StringName
		if _chunk_service != null and _chunk_service.is_obstacle_destroyed(chunk_coord, obs_id):
			continue
		if _is_cleared(obs["pos"] as Vector3, float(obs["footprint_r"])):
			continue
		_build_obstacle(chunk_root, obs, immediate_props)

	var crates_in_chunk: Array[WorldLootCrate3D] = []
	for spot_var: Variant in layout.get("loot_spots", []):
		var spot: Dictionary = spot_var as Dictionary
		if _is_cleared(spot["pos"] as Vector3, 2.5):
			continue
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
		if _is_cleared(spot["pos"] as Vector3, 3.0):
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


## ¿El punto cae en la zona despejada de la base (si hay) o del punto de aparición inicial? `extra_r` es el
## margen propio de lo que se coloca (huella del obstáculo, caja, superviviente).
func _is_cleared(pos: Vector3, extra_r: float) -> bool:
	if _base_placed and _safe_camp_radius_m > 0.0:
		var base_r: float = _safe_camp_radius_m + 3.0 + extra_r
		if SimLod.flat_distance_sq(pos, _base_center) < base_r * base_r:
			return true
	if _initial_spawn_clear_radius_m > 0.0:
		var spawn_r: float = _initial_spawn_clear_radius_m + extra_r
		if SimLod.flat_distance_sq(pos, _initial_spawn_clear_center) < spawn_r * spawn_r:
			return true
	return false


## Construye las piezas del chunk ahora (cerca del jugador o sin jugador) o las encola para `_step_build_jobs`,
## pidiendo ya sus modelos al disco en segundo plano. Los enlaces y superficies se publican al terminar.
func _start_build_job(key: String, coord: Vector2i, chunk_root: Node3D, pieces: Array, chunk_size_m: float) -> void:
	if pieces.is_empty():
		return
	var job: Dictionary = {
		"coord": coord, "root": chunk_root, "pieces": pieces, "next": 0,
		"links": [] as Array[TraversalLink], "surfaces": [] as Array[TraversalSurface],
	}
	if _is_immediate_chunk(coord, chunk_size_m):
		while int(job["next"]) < pieces.size():
			_build_next_piece(job)
		_finish_build_job(job)
		return
	_city.request_models(pieces)
	_build_jobs[key] = job


## Chunk que se construye entero al cargarse: junto al jugador (aparición, teletransporte) o sin jugador (tests).
func _is_immediate_chunk(coord: Vector2i, chunk_size_m: float) -> bool:
	var player_node: Node3D = _resolve_player_node()
	if player_node == null or not is_inside_tree():
		return true
	var pc: Vector2i = WorldChunkGridLogic.world_pos_to_chunk(player_node.global_position, chunk_size_m)
	return absi(pc.x - coord.x) <= IMMEDIATE_BUILD_RING and absi(pc.y - coord.y) <= IMMEDIATE_BUILD_RING


func _build_next_piece(job: Dictionary) -> void:
	var piece: Dictionary = (job["pieces"] as Array)[int(job["next"])] as Dictionary
	job["next"] = int(job["next"]) + 1
	_city.build_piece(job["root"] as Node3D, piece, job["links"] as Array[TraversalLink], job["surfaces"] as Array[TraversalSurface])


func _finish_build_job(job: Dictionary) -> void:
	var links: Array[TraversalLink] = job["links"] as Array[TraversalLink]
	var surfaces: Array[TraversalSurface] = job["surfaces"] as Array[TraversalSurface]
	if not links.is_empty() or not surfaces.is_empty():
		EventBus.traversal_changed.emit(job["coord"] as Vector2i, links, surfaces)


## Construye piezas pendientes hasta agotar el presupuesto del frame, primero el chunk más cercano al jugador.
## Una pieza cuyo modelo aún se lee del disco deja ese chunk en espera y se sigue con otro.
func _step_build_jobs() -> void:
	if _build_jobs.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	var budget_us: int = int(PIECE_BUILD_BUDGET_MS * 1000.0)
	var player_node: Node3D = _resolve_player_node()
	var anchor: Vector3 = player_node.global_position if player_node != null else Vector3.ZERO
	var order: Array = _build_jobs.keys()
	order.sort_custom(func(a: Variant, b: Variant) -> bool:
		return _job_dist_sq(_build_jobs[a] as Dictionary, anchor) < _job_dist_sq(_build_jobs[b] as Dictionary, anchor))
	for key_var: Variant in order:
		var job: Dictionary = _build_jobs[key_var] as Dictionary
		var root: Node3D = job["root"] as Node3D
		if not is_instance_valid(root) or root.is_queued_for_deletion() or not root.is_inside_tree():
			_build_jobs.erase(key_var) # el chunk se descartó (descarga, base, reinicio)
			continue
		var pieces: Array = job["pieces"] as Array
		while int(job["next"]) < pieces.size():
			if Time.get_ticks_usec() - t0 >= budget_us:
				return
			if not _city.is_model_ready(pieces[int(job["next"])] as Dictionary):
				break # su modelo aún se carga: otro chunk mientras tanto
			_build_next_piece(job)
		if int(job["next"]) >= pieces.size():
			_build_jobs.erase(key_var)
			_finish_build_job(job)


func _job_dist_sq(job: Dictionary, anchor: Vector3) -> float:
	var root: Node3D = job["root"] as Node3D
	if not is_instance_valid(root):
		return INF
	var pieces: Array = job["pieces"] as Array
	var p: Vector3 = (pieces[mini(int(job["next"]), pieces.size() - 1)] as Dictionary)["pos"] as Vector3
	return Vector2(p.x - anchor.x, p.z - anchor.z).length_squared()


func _process(delta: float) -> void:
	_step_build_jobs()
	_step_pending_props()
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
	_build_jobs.erase(key)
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
	_build_jobs.clear()
	_pending_props.clear()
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


func _build_ground(
	parent: Node3D, world_origin: Vector3, chunk_size_m: float,
	ground_kind: StringName = WorldChunkContentLogic.GROUND_ASPHALT, ground_color: Color = Color(0.0, 0.0, 0.0, 0.0),
	tiles: Array = []
) -> void:
	var half: float = chunk_size_m * 0.5
	var center := Vector3(world_origin.x + half, 0.0, world_origin.z + half)

	var ground := StaticBody3D.new()
	ground.collision_layer = EntityTags.LAYER_WORLD_SOLID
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

	# Cuadrantes con suelo distinto (una manzana por cuadrante): un plano por cuadrante; si no, uno solo.
	var mixed: bool = false
	for tile_var: Variant in tiles:
		var tile: Dictionary = tile_var as Dictionary
		if tile["kind"] != ground_kind or not (tile["color"] as Color).is_equal_approx(ground_color):
			mixed = true
			break
	if not mixed:
		ground.add_child(_ground_plane(chunk_size_m, Vector3.ZERO, _ground_material(ground_kind, ground_color)))
		return
	for tile_var: Variant in tiles:
		var tile: Dictionary = tile_var as Dictionary
		var r: Rect2 = tile["rect"] as Rect2
		var c: Vector2 = r.get_center()
		ground.add_child(_ground_plane(
			r.size.x, Vector3(c.x - center.x, 0.0, c.y - center.z),
			_ground_material(tile["kind"] as StringName, tile["color"] as Color, r.size.x / chunk_size_m)
		))


func _ground_plane(size_m: float, offset: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var plane: PlaneMesh = _ground_meshes.get(size_m, null) as PlaneMesh
	if plane == null:
		plane = PlaneMesh.new()
		plane.size = Vector2(size_m, size_m)
		_ground_meshes[size_m] = plane
	mesh.mesh = plane
	mesh.position = offset
	mesh.material_override = mat
	return mesh


## Textura en escala de grises (78-100 %) para suelo natural: da variación sin oscurecer el color del tema.
static func _natural_ground_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.78, 0.78, 0.78))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	return tex


## Material del suelo según el tipo (asfalto con grano fino; tierra o hierba con grano grueso) y el color del
## tema; color con alfa 0 = el de por defecto del tipo. `uv_mult` escala la textura en planos más pequeños que el
## chunk para que el grano tenga el mismo tamaño en todos.
func _ground_material(kind: StringName, color: Color, uv_mult: float = 1.0) -> StandardMaterial3D:
	var base: StandardMaterial3D = _ground_mat if kind == WorldChunkContentLogic.GROUND_ASPHALT else _dirt_mat
	if color.a <= 0.0 and is_equal_approx(uv_mult, 1.0):
		return base
	var key: String = "%s|%s|%.3f" % [kind, color.to_html(false), uv_mult]
	if not _ground_tints.has(key):
		var m: StandardMaterial3D = base.duplicate() as StandardMaterial3D
		if color.a > 0.0:
			m.albedo_color = Color(color.r, color.g, color.b, 1.0)
		if not base.uv1_world_triplanar:
			m.uv1_scale = Vector3(base.uv1_scale.x * uv_mult, base.uv1_scale.y * uv_mult, 1.0)
		_ground_tints[key] = m
	return _ground_tints[key] as StandardMaterial3D


func _build_obstacle(parent: Node3D, obs: Dictionary, immediate: bool = true) -> void:
	var size_vec: Vector3 = obs["size"] as Vector3
	var pos: Vector3 = obs["pos"] as Vector3
	var yaw: float = float(obs["yaw"])
	var kind: StringName = obs["kind"] as StringName
	var climbable: bool = bool(obs["climbable"])
	var mat: Material = _resolve_material(obs["material_kind"] as StringName)

	var body := StaticBody3D.new()
	body.name = String(obs["id"])
	body.collision_layer = EntityTags.LAYER_WORLD_SOLID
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
	var path: String = WorldPropCatalogLogic.pick_model_path(model_key, piece_id)
	if path == "":
		_build_marker_visuals(body, kind, size_vec, mat)
	elif immediate:
		if not _attach_model(body, path, size_vec):
			_build_marker_visuals(body, kind, size_vec, mat)
	else:
		# La colisión ya existe; el modelo llega cuando termine de leerse (sin tirones en el anillo lejano)
		_props.request(path)
		_pending_props.append({"body": body, "path": path, "size": size_vec, "kind": kind, "mat": mat})


## Coloca los modelos de obstáculos que ya terminaron de cargarse (o su marcador si la carga falló).
func _step_pending_props() -> void:
	if _pending_props.is_empty():
		return
	var still: Array[Dictionary] = []
	for job: Dictionary in _pending_props:
		var body: StaticBody3D = job["body"] as StaticBody3D
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			continue # chunk descargado, obstáculo retirado por la base o reinicio
		var path: String = job["path"] as String
		match _props.poll(path):
			WorldPropModelCache.State.LOADING:
				still.append(job)
			WorldPropModelCache.State.READY:
				if not _attach_model(body, path, job["size"] as Vector3):
					_build_marker_visuals(body, job["kind"] as StringName, job["size"] as Vector3, job["mat"] as Material)
			_:
				_build_marker_visuals(body, job["kind"] as StringName, job["size"] as Vector3, job["mat"] as Material)
	_pending_props = still


## Coloca el modelo 3D del catálogo ajustado a la caja del obstáculo; false si no se pudo cargar.
func _attach_model(body: StaticBody3D, path: String, size_vec: Vector3) -> bool:
	if not _props.load_now(path):
		return false
	var made: Dictionary = _props.instantiate(path)
	if made.is_empty():
		return false
	var fit: Dictionary = WorldPropFitLogic.fit(made["bounds"] as AABB, size_vec)
	var holder := Node3D.new()
	holder.rotation.y = float(fit["yaw"])
	holder.scale = Vector3.ONE * float(fit["scale"])
	holder.position = fit["offset"] as Vector3
	holder.add_child(made["node"] as Node3D)
	body.add_child(holder)
	return true


## Forma de prueba (cajas o valla de postes) para obstáculos sin modelo.
func _build_marker_visuals(body: StaticBody3D, kind: StringName, size_vec: Vector3, mat: Material) -> void:
	if kind == EntityTags.OBSTACLE_KIND_FENCE:
		_build_fence_visuals(body, size_vec, mat)
		return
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
