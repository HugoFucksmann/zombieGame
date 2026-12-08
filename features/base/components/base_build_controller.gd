class_name BaseBuildController
extends Node

## Controlador interactivo de modo construcción en 3D:
## - Gestiona estado activo (`[B]`), selección de pieza (`1..8`), rotación/borde (`[R]`),
##   colocación (`Click izq.`) y reparación canalizada / rescate de escombros / demolición (`[X]` / `Shift+X`).
## - Proyecta raycast desde la cámara sobre capas sólidas y Rejas (`1 | 16`), valida
##   solapamiento y materiales duales (`mat_scrap` + `mat_alloy`), y actualiza `BaseGhostPreview3D`.

signal build_mode_changed(active: bool)
signal build_state_updated(snapshot: Dictionary)
signal action_feedback(message: String, is_error: bool)

const PIECE_ORDER: Array[StringName] = [
	&"base_half_wall",
	&"base_wall",
	&"base_door",
	&"base_fence",
	&"base_spikes",
	&"base_pit",
	&"base_high_wall",
	&"base_fire_trap",
]
const SLOT_ACTIONS: Array[StringName] = [
	InputActions.WEAPON_SLOT_1,
	InputActions.WEAPON_SLOT_2,
	InputActions.WEAPON_SLOT_3,
	InputActions.WEAPON_SLOT_4,
	InputActions.WEAPON_SLOT_5,
	InputActions.WEAPON_SLOT_6,
	InputActions.WEAPON_SLOT_7,
	InputActions.WEAPON_SLOT_8,
]
const MAX_AIM_DISTANCE: float = 12.0
const MIN_AIM_DISTANCE: float = 1.2

var active: bool = false
var selected_index: int = 0
var rot_steps: int = 0
var unlocked_blueprints: Array[StringName] = []

var active_actor_id_provider: Callable = Callable()
var scrap_count_provider: Callable = Callable()
var alloy_count_provider: Callable = Callable()

var _base_service: BaseService
var _player_node: Node3D
var _cached_scrap: int = 0
var _cached_alloy: int = 0
var _last_aim_result: Dictionary = {}
var _last_snapshot_sig: String = ""
var _bound_events: Array[Array] = []


func _ready() -> void:
	_bound_events = SignalBinder.bind([
		[EventBus.supply_counts_changed, _on_supply_counts_changed],
		[EventBus.character_loadout_updated, _on_character_loadout_updated],
		[EventBus.world_state_reset, _on_world_state_reset],
	])


func _exit_tree() -> void:
	_unbind_base_service()
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_services(p_base_service: BaseService, p_player_node: Node3D = null) -> void:
	_unbind_base_service()
	_base_service = p_base_service
	_player_node = p_player_node
	if _base_service != null and not _base_service.repair_channel_completed.is_connected(_on_repair_channel_completed):
		_base_service.repair_channel_completed.connect(_on_repair_channel_completed)
	_refresh_material_cache()
	_sync_ghost_preview()


func set_enabled(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	_last_snapshot_sig = ""
	if not active:
		if _base_service != null:
			_base_service.cancel_repair_channel(_resolve_actor_id(), "Modo construcción cerrado")
		_last_aim_result = {}
		if _base_service != null and _base_service.ghost_preview != null:
			_base_service.ghost_preview.update_preview(false, null, _base_service.grid.config, Vector3.ZERO, 0, false)
	else:
		_refresh_material_cache()
		refresh_aim()
	build_mode_changed.emit(active)
	_emit_state_snapshot(true)


func toggle() -> bool:
	set_enabled(not active)
	return active


func select_slot(idx: int) -> void:
	if idx < 0 or idx >= PIECE_ORDER.size():
		return
	if selected_index == idx:
		return
	selected_index = idx
	if active:
		refresh_aim()
	_emit_state_snapshot(true)


func rotate_cw() -> void:
	rot_steps = BasePlacementRulesLogic.normalize_rot_steps(rot_steps + 1)
	if active:
		refresh_aim()
	_emit_state_snapshot(true)


func get_selected_piece_id() -> StringName:
	var idx: int = clampi(selected_index, 0, PIECE_ORDER.size() - 1)
	return PIECE_ORDER[idx]


func get_available_scrap() -> int:
	if scrap_count_provider.is_valid():
		_cached_scrap = maxi(0, int(scrap_count_provider.call()))
	return _cached_scrap


func get_available_alloy() -> int:
	if alloy_count_provider.is_valid():
		_cached_alloy = maxi(0, int(alloy_count_provider.call()))
	return _cached_alloy


func _physics_process(_delta: float) -> void:
	if not active:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if _base_service != null and _base_service.ghost_preview != null:
			_base_service.ghost_preview.update_preview(false, null, _base_service.grid.config, Vector3.ZERO, 0, false)
		return
	refresh_aim()


func _unhandled_input(event: InputEvent) -> void:
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	for i: int in mini(SLOT_ACTIONS.size(), PIECE_ORDER.size()):
		if event.is_action_pressed(SLOT_ACTIONS[i], false):
			select_slot(i)
			_mark_input_handled()
			return
	if event.is_action_pressed(InputActions.BUILD_ROTATE, false):
		rotate_cw()
		_mark_input_handled()
		return
	if event.is_action_pressed(InputActions.BUILD_DEMOLISH, false):
		var force_demolish: bool = Input.is_key_pressed(KEY_SHIFT)
		try_repair_or_demolish(force_demolish, true)
		_mark_input_handled()
		return
	if event.is_action_pressed(InputActions.PRIMARY_ATTACK, false):
		try_place_current()
		_mark_input_handled()


func refresh_aim() -> Dictionary:
	if _base_service == null:
		return {}
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return {}

	var center: Vector2 = vp.get_visible_rect().size * 0.5
	var ray_origin: Vector3 = cam.project_ray_origin(center)
	var ray_dir: Vector3 = cam.project_ray_normal(center)

	var has_hit: bool = false
	var hit_pos: Vector3 = Vector3.ZERO
	var hit_normal: Vector3 = Vector3.UP
	var hit_collider: Object = null

	var world_3d: World3D = cam.get_world_3d()
	if world_3d != null:
		var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				ray_origin,
				ray_origin + ray_dir * MAX_AIM_DISTANCE,
				EntityTags.MASK_ACTOR_MOVE_ENV
			)
			var res: Dictionary = space_state.intersect_ray(query)
			if not res.is_empty():
				var raw_pos: Vector3 = res["position"] as Vector3
				if ray_origin.distance_to(raw_pos) >= MIN_AIM_DISTANCE:
					has_hit = true
					hit_pos = raw_pos
					hit_normal = res.get("normal", Vector3.UP) as Vector3
					hit_collider = res.get("collider", null)

	var selected_id: StringName = get_selected_piece_id()
	var actor_positions: Array[Vector3] = _collect_blocking_actor_positions(selected_id)

	_last_aim_result = evaluate_aim_hit(
		has_hit,
		hit_pos,
		hit_normal,
		hit_collider,
		ray_origin,
		ray_dir,
		_base_service.grid,
		selected_id,
		actor_positions,
		get_available_scrap(),
		unlocked_blueprints,
		MAX_AIM_DISTANCE,
		rot_steps,
		get_available_alloy()
	)
	_sync_ghost_preview()
	_emit_state_snapshot(false)
	return _last_aim_result


static func evaluate_aim_hit(
	p_has_hit: bool,
	p_hit_pos: Vector3,
	p_hit_normal: Vector3,
	p_collider: Object,
	ray_origin: Vector3,
	ray_dir: Vector3,
	grid: BaseGridLogic,
	piece_id: StringName,
	actor_positions: Array[Vector3] = [],
	available_scrap: int = 0,
	p_unlocked_blueprints: Array = [],
	max_distance: float = MAX_AIM_DISTANCE,
	rot_steps_hint: int = -1,
	available_alloy: int = 0
) -> Dictionary:
	if grid == null:
		return {"has_target": false}

	var has_hit: bool = p_has_hit
	var hit_pos: Vector3 = p_hit_pos
	var hit_normal: Vector3 = p_hit_normal
	var collider: Object = p_collider

	if not has_hit and ray_dir.y < -0.02:
		var t: float = (grid.base_center.y - ray_origin.y) / ray_dir.y
		if t >= MIN_AIM_DISTANCE and t <= max_distance:
			has_hit = true
			hit_pos = ray_origin + ray_dir * t
			hit_normal = Vector3.UP
			collider = null

	if not has_hit:
		return {
			"has_target": false,
			"can_build": false,
			"reason": "Apunta al suelo o a una estructura dentro de la base",
			"cell": Vector2i.ZERO,
			"level": 0,
			"rot_steps": maxi(0, rot_steps_hint),
			"world_pos": Vector3.ZERO,
			"target_structure_id": &"",
			"target_record": {},
			"target_debris_id": &"",
			"target_debris_record": {},
		}

	var target_sid: StringName = _resolve_target_structure_id(collider, hit_pos, grid)
	var target_rec: Dictionary = grid.get_structure(target_sid) if target_sid != &"" else {}
	var target_deb_id: StringName = &""
	var target_deb_rec: Dictionary = {}
	if target_sid == &"":
		var probe_lvl: int = BasePlacementRulesLogic.world_y_to_level(hit_pos.y + 0.05, grid.base_center, grid.config)
		target_deb_rec = grid.find_nearest_debris(hit_pos, probe_lvl, 1.15)
		target_deb_id = target_deb_rec.get("id", &"") as StringName

	var piece: BasePieceData = grid.get_piece(piece_id)
	var is_edge: bool = piece != null and piece.is_edge_piece()
	var cell: Vector2i
	var level: int
	var eff_rot: int
	var world_pos: Vector3

	if is_edge:
		var push_dist: float = (
			grid.config.cell_size_m * 0.5
			if (absf(hit_normal.y) < 0.5 and target_sid != &"" and int(target_rec.get("edge_axis", -1)) >= 0)
			else 0.12
		)
		var eff_rot_hint: int = rot_steps_hint
		if eff_rot_hint < 0 and absf(hit_normal.y) >= 0.5 and target_sid != &"" and int(target_rec.get("edge_axis", -1)) >= 0:
			eff_rot_hint = int(target_rec.get("rot_steps", -1))
		var place_point: Vector3 = hit_pos + hit_normal * push_dist
		var edge_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_edge(
			place_point, grid.base_center, grid.config, eff_rot_hint
		)
		cell = edge_snap["cell"] as Vector2i
		level = int(edge_snap["level"])
		eff_rot = int(edge_snap["rot_steps"])
		world_pos = edge_snap["world_pos"] as Vector3
	else:
		var place_point: Vector3 = hit_pos + hit_normal * 0.12
		var cell_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(
			place_point, grid.base_center, grid.config
		)
		cell = cell_snap["cell"] as Vector2i
		level = int(cell_snap["level"])
		eff_rot = BasePlacementRulesLogic.normalize_rot_steps(maxi(0, rot_steps_hint))
		world_pos = cell_snap["world_pos"] as Vector3

	var check: Dictionary = grid.can_place(piece_id, cell, level, p_unlocked_blueprints, eff_rot)
	var can_build: bool = bool(check["ok"])
	var reason: String = str(check["reason"])

	if can_build and BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, grid.base_center, grid.config, 0.45, eff_rot):
		can_build = false
		reason = "Bloqueado por un personaje o zombi"
	if can_build and piece != null and piece.scrap_cost > 0 and available_scrap < piece.scrap_cost:
		can_build = false
		reason = "Chatarra insuficiente (%d/%d)" % [available_scrap, piece.scrap_cost]
	if can_build and piece != null and piece.advanced_cost > 0 and available_alloy < piece.advanced_cost:
		can_build = false
		reason = "Aleación insuficiente (%d/%d)" % [available_alloy, piece.advanced_cost]

	return {
		"has_target": true,
		"can_build": can_build,
		"reason": reason,
		"cell": cell,
		"level": level,
		"rot_steps": eff_rot,
		"world_pos": world_pos,
		"target_structure_id": target_sid,
		"target_record": target_rec,
		"target_debris_id": target_deb_id,
		"target_debris_record": target_deb_rec,
	}


static func _resolve_target_structure_id(collider: Object, hit_pos: Vector3, grid: BaseGridLogic) -> StringName:
	if collider is Node:
		var col_node := collider as Node
		if col_node.has_meta(EntityTags.META_ENTITY_ID):
			var meta_id := col_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if meta_id != &"" and grid.structures.has(meta_id):
				return meta_id
		if col_node.has_meta(EntityTags.META_STRUCTURE_REF):
			var ref_id := col_node.get_meta(EntityTags.META_STRUCTURE_REF, &"") as StringName
			if ref_id != &"" and grid.structures.has(ref_id):
				return ref_id

	var probe_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(
		hit_pos + Vector3(0.0, 0.05, 0.0), grid.base_center, grid.config
	)
	var probe_lvl: int = int(probe_snap["level"])
	var probe_rec: Dictionary = grid.get_structure_at(probe_snap["cell"] as Vector2i, probe_lvl)
	if not probe_rec.is_empty():
		return probe_rec.get("id", &"") as StringName
	var edge_rec: Dictionary = grid.find_nearest_edge_structure(hit_pos, probe_lvl, 0.45)
	if not edge_rec.is_empty():
		return edge_rec.get("id", &"") as StringName
	return &""


func try_place_current() -> Dictionary:
	if not active or _base_service == null:
		return {"ok": false, "reason": "Modo construcción inactivo"}
	if _last_aim_result.is_empty():
		refresh_aim()
	if not bool(_last_aim_result.get("has_target", false)):
		var no_target_msg: String = str(_last_aim_result.get("reason", "Sin punto de colocación válido"))
		action_feedback.emit(no_target_msg, true)
		return {"ok": false, "reason": no_target_msg}

	var cell: Vector2i = _last_aim_result["cell"] as Vector2i
	var level: int = int(_last_aim_result["level"])
	var eff_rot: int = int(_last_aim_result.get("rot_steps", rot_steps))
	var piece_id: StringName = get_selected_piece_id()
	var actor_positions: Array[Vector3] = _collect_blocking_actor_positions(piece_id)
	var actor_id: StringName = _resolve_actor_id()
	var res: Dictionary = _base_service.build_structure(
		piece_id,
		cell,
		level,
		eff_rot,
		actor_id,
		actor_positions,
		false,
		unlocked_blueprints
	)
	_refresh_material_cache()
	if bool(res["ok"]):
		var piece: BasePieceData = _base_service.grid.get_piece(piece_id)
		var pname: String = piece.display_name if piece != null else String(piece_id)
		action_feedback.emit("%s colocado" % pname, false)
	else:
		action_feedback.emit(str(res.get("reason", "No se pudo construir")), true)
	refresh_aim()
	return res


func try_repair_or_demolish(force_demolish: bool = false, channeled: bool = false) -> Dictionary:
	if not active or _base_service == null:
		return {"ok": false, "reason": "Modo construcción inactivo"}
	if _last_aim_result.is_empty():
		refresh_aim()
	var actor_id: StringName = _resolve_actor_id()
	var sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	var did: StringName = _last_aim_result.get("target_debris_id", &"") as StringName

	if sid == &"" or not _base_service.grid.structures.has(sid):
		if did != &"" and _base_service.grid.debris.has(did):
			var deb_res: Dictionary = _base_service.salvage_debris(did, actor_id)
			_refresh_material_cache()
			if bool(deb_res.get("ok", false)):
				var deb_ref: Dictionary = deb_res.get("refunds", {}) as Dictionary
				var deb_scrap: int = int(deb_ref.get("scrap", deb_res.get("refund", 0)))
				var deb_alloy: int = int(deb_ref.get("alloy", 0))
				action_feedback.emit("Escombros recogidos (+%s)" % BaseGridLogic.format_material_pair(deb_scrap, deb_alloy), false)
			else:
				action_feedback.emit("No se pudo recoger escombro", true)
			refresh_aim()
			return deb_res
		var msg: String = "Apunta a una estructura o escombro para reparar, recoger o demoler"
		action_feedback.emit(msg, true)
		return {"ok": false, "reason": msg}

	var repair_costs: Dictionary = _base_service.grid.compute_repair_costs(sid)
	var need_rep: bool = int(repair_costs["scrap"]) > 0 or int(repair_costs["alloy"]) > 0
	if need_rep and not force_demolish:
		if channeled:
			var ch_res: Dictionary = _base_service.start_repair_channel(actor_id, sid, false)
			if bool(ch_res.get("ok", false)):
				action_feedback.emit("Reparando estructura...", false)
			else:
				action_feedback.emit(str(ch_res.get("reason", "No se pudo iniciar reparación")), true)
			_emit_state_snapshot(true)
			return ch_res

		var rep_res: Dictionary = _base_service.repair_structure(sid, actor_id, false)
		_refresh_material_cache()
		if bool(rep_res["ok"]):
			action_feedback.emit("Reparado (-%s)" % BaseGridLogic.format_material_pair(int(repair_costs["scrap"]), int(repair_costs["alloy"])), false)
		else:
			action_feedback.emit(str(rep_res.get("reason", "No se pudo reparar")), true)
		refresh_aim()
		return rep_res

	var dem_res: Dictionary = _base_service.demolish_structure(sid, actor_id, true)
	_refresh_material_cache()
	if bool(dem_res["ok"]):
		var dem_ref: Dictionary = dem_res.get("refunds", {}) as Dictionary
		var dem_scrap: int = int(dem_ref.get("scrap", dem_res.get("refund", 0)))
		var dem_alloy: int = int(dem_ref.get("alloy", 0))
		action_feedback.emit("Demolido (+%s)" % BaseGridLogic.format_material_pair(dem_scrap, dem_alloy), false)
	else:
		action_feedback.emit("No se pudo demoler", true)
	refresh_aim()
	return dem_res


func build_hud_snapshot() -> Dictionary:
	var pieces_list: Array[Dictionary] = []
	var grid: BaseGridLogic = _base_service.grid if _base_service != null else null
	var scrap: int = get_available_scrap()
	var alloy: int = get_available_alloy()
	for i: int in PIECE_ORDER.size():
		var pid: StringName = PIECE_ORDER[i]
		var piece: BasePieceData = grid.get_piece(pid) if grid != null else null
		var p_name: String = piece.display_name if piece != null else String(pid)
		var p_cost: int = piece.scrap_cost if piece != null else 0
		var p_adv: int = piece.advanced_cost if piece != null else 0
		pieces_list.append({
			"index": i,
			"key": str(i + 1),
			"piece_id": pid,
			"name": p_name,
			"cost": p_cost,
			"alloy_cost": p_adv,
			"affordable": scrap >= p_cost and alloy >= p_adv,
			"selected": i == selected_index,
		})

	var target_info: Dictionary = {}
	var target_sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	if grid != null and target_sid != &"" and grid.structures.has(target_sid):
		var rec: Dictionary = grid.get_structure(target_sid)
		var t_piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
		var rep_costs: Dictionary = grid.compute_repair_costs(target_sid)
		var dem_refunds: Dictionary = grid.compute_demolish_refunds(target_sid)
		target_info = {
			"id": target_sid,
			"name": t_piece.display_name if t_piece != null else "Estructura",
			"hp": float(rec.get("hp", 0.0)),
			"max_hp": float(rec.get("max_hp", 1.0)),
			"repair_cost": int(rep_costs.get("scrap", 0)),
			"repair_costs": rep_costs,
			"refund": int(dem_refunds.get("scrap", 0)),
			"refunds": dem_refunds,
			"pit_falls": int(rec.get("pit_falls", 0)),
			"pit_max_falls": int(rec.get("pit_max_falls", 0)),
		}

	var debris_info: Dictionary = {}
	var target_did: StringName = _last_aim_result.get("target_debris_id", &"") as StringName
	if grid != null and target_did != &"" and grid.debris.has(target_did):
		var drec: Dictionary = grid.get_debris(target_did)
		debris_info = {
			"id": target_did,
			"refund": int(drec.get("refund_scrap", 0)),
			"alloy_refund": int(drec.get("refund_alloy", 0)),
		}

	var channel_info: Dictionary = (
		_base_service.get_channel_snapshot(_resolve_actor_id())
		if _base_service != null
		else {"active": false, "structure_id": &"", "progress": 0.0}
	)

	return {
		"active": active,
		"selected_index": selected_index,
		"rot_steps": int(_last_aim_result.get("rot_steps", rot_steps)),
		"scrap_count": scrap,
		"alloy_count": alloy,
		"pieces": pieces_list,
		"has_target": bool(_last_aim_result.get("has_target", false)),
		"can_build": bool(_last_aim_result.get("can_build", false)),
		"reason": str(_last_aim_result.get("reason", "")),
		"level": int(_last_aim_result.get("level", 0)),
		"target_structure": target_info,
		"target_debris": debris_info,
		"channel": channel_info,
	}


func _sync_ghost_preview() -> void:
	if _base_service == null or _base_service.ghost_preview == null:
		return
	if not active or _last_aim_result.is_empty() or not bool(_last_aim_result.get("has_target", false)):
		_base_service.ghost_preview.update_preview(false, null, _base_service.grid.config, Vector3.ZERO, 0, false)
		return
	var piece: BasePieceData = _base_service.grid.get_piece(get_selected_piece_id())
	_base_service.ghost_preview.update_preview(
		true,
		piece,
		_base_service.grid.config,
		_last_aim_result["world_pos"] as Vector3,
		int(_last_aim_result.get("rot_steps", rot_steps)),
		bool(_last_aim_result.get("can_build", false))
	)


func _emit_state_snapshot(force: bool) -> void:
	var grid: BaseGridLogic = _base_service.grid if _base_service != null else null
	var scrap: int = get_available_scrap()
	var alloy: int = get_available_alloy()
	var eff_rot: int = int(_last_aim_result.get("rot_steps", rot_steps))
	var has_target: bool = bool(_last_aim_result.get("has_target", false))
	var can_build: bool = bool(_last_aim_result.get("can_build", false))
	var reason: String = str(_last_aim_result.get("reason", ""))
	var level: int = int(_last_aim_result.get("level", 0))

	var target_sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	var t_hp: int = -1
	var t_rep_scrap: int = -1
	var t_rep_alloy: int = 0
	var t_dem_scrap: int = -1
	var t_dem_alloy: int = 0
	var t_pit_falls: int = -1
	var valid_sid_str: String = ""
	if grid != null and target_sid != &"" and grid.structures.has(target_sid):
		valid_sid_str = String(target_sid)
		var rec: Dictionary = grid.get_structure(target_sid)
		var rep_costs: Dictionary = grid.compute_repair_costs(target_sid)
		var dem_refs: Dictionary = grid.compute_demolish_refunds(target_sid)
		t_hp = int(roundf(float(rec.get("hp", 0.0))))
		t_rep_scrap = int(rep_costs.get("scrap", 0))
		t_rep_alloy = int(rep_costs.get("alloy", 0))
		t_dem_scrap = int(dem_refs.get("scrap", 0))
		t_dem_alloy = int(dem_refs.get("alloy", 0))
		t_pit_falls = int(rec.get("pit_falls", 0))

	var target_did: StringName = _last_aim_result.get("target_debris_id", &"") as StringName
	var valid_did_str: String = ""
	var d_alloy: int = 0
	if grid != null and target_did != &"" and grid.debris.has(target_did):
		valid_did_str = String(target_did)
		var drec: Dictionary = grid.get_debris(target_did)
		d_alloy = int(drec.get("refund_alloy", 0))

	var ch_info: Dictionary = (
		_base_service.get_channel_snapshot(_resolve_actor_id())
		if _base_service != null
		else {"active": false, "progress": 0.0}
	)
	var sig: String = "%s|%d|%d|%d|%d|%s|%s|%d|%s|%s|%d|%d|%d|%d|%d|%d|%s|%d|%s|%.2f" % [
		str(active),
		selected_index,
		eff_rot,
		scrap,
		alloy,
		str(has_target),
		str(can_build),
		level,
		reason,
		valid_sid_str,
		t_hp,
		t_rep_scrap,
		t_rep_alloy,
		t_dem_scrap,
		t_dem_alloy,
		t_pit_falls,
		valid_did_str,
		d_alloy,
		str(ch_info.get("active", false)),
		snappedf(float(ch_info.get("progress", 0.0)), 0.05),
	]
	if force or sig != _last_snapshot_sig:
		_last_snapshot_sig = sig
		build_state_updated.emit(build_hud_snapshot())


func _refresh_material_cache() -> void:
	if scrap_count_provider.is_valid():
		_cached_scrap = maxi(0, int(scrap_count_provider.call()))
	if alloy_count_provider.is_valid():
		_cached_alloy = maxi(0, int(alloy_count_provider.call()))


func _resolve_actor_id() -> StringName:
	if active_actor_id_provider.is_valid():
		var cid := active_actor_id_provider.call() as StringName
		if cid != &"":
			return cid
	if _player_node != null and _player_node.has_meta(EntityTags.META_ENTITY_ID):
		return _player_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
	return &""


func _collect_blocking_actor_positions(piece_id: StringName) -> Array[Vector3]:
	if _base_service == null:
		return []
	var piece_data: BasePieceData = _base_service.grid.get_piece(piece_id)
	if piece_data != null and piece_data.blocks_movement:
		return _collect_actor_positions()
	return []


func _collect_actor_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var tree: SceneTree = get_tree()
	if tree == null:
		if _player_node != null:
			out.append(_player_node.global_position)
		return out
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION, EntityTags.GROUP_ZOMBIE]:
		for node: Node in tree.get_nodes_in_group(grp):
			var n3 := node as Node3D
			if n3 == null or not n3.visible or EntityTags.is_actor_dead(n3):
				continue
			out.append(n3.global_position)
	return out


func _unbind_base_service() -> void:
	if _base_service != null and is_instance_valid(_base_service):
		if _base_service.repair_channel_completed.is_connected(_on_repair_channel_completed):
			_base_service.repair_channel_completed.disconnect(_on_repair_channel_completed)


func _on_repair_channel_completed(actor_id: StringName, _structure_id: StringName, ok: bool, message: String) -> void:
	if actor_id != _resolve_actor_id() and actor_id != &"":
		return
	_refresh_material_cache()
	action_feedback.emit(message, not ok)
	if active:
		refresh_aim()
	else:
		_emit_state_snapshot(true)


func _on_supply_counts_changed(_char_id: StringName, item_id: StringName, bp_count: int, stash_count: int) -> void:
	if item_id == &"mat_scrap":
		if scrap_count_provider.is_valid():
			_cached_scrap = maxi(0, int(scrap_count_provider.call()))
		else:
			_cached_scrap = bp_count + stash_count
	elif item_id == &"mat_alloy":
		if alloy_count_provider.is_valid():
			_cached_alloy = maxi(0, int(alloy_count_provider.call()))
		else:
			_cached_alloy = bp_count + stash_count
	else:
		return
	if active:
		refresh_aim()
	else:
		_emit_state_snapshot(true)


func _on_character_loadout_updated(_char_id: StringName, _loadout: Dictionary) -> void:
	_refresh_material_cache()
	if active:
		refresh_aim()


func _on_world_state_reset() -> void:
	set_enabled(false)
	_cached_scrap = 0
	_cached_alloy = 0
	_last_aim_result = {}
	_last_snapshot_sig = ""


func _mark_input_handled() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()
