class_name BaseBuildController
extends Node

## Controlador interactivo de modo construcción en 3D:
## - Gestiona estado activo (`[B]`), selección de pieza (`1..4`), rotación (`[R]`),
##   colocación (`Click izq.`) y reparación/demolición (`[X]` / `Shift+X`).
## - Proyecta raycast desde la cámara hacia la grilla, valida solapamiento/chatarra y
##   actualiza `BaseGhostPreview3D` sin acoplarse a `combat/` ni `community/`.

signal build_mode_changed(active: bool)
signal build_state_updated(snapshot: Dictionary)
signal action_feedback(message: String, is_error: bool)

const PIECE_ORDER: Array[StringName] = [
	&"base_wall",
	&"base_door",
	&"base_spikes",
	&"base_ramp",
]
const MAX_AIM_DISTANCE: float = 12.0
const MIN_AIM_DISTANCE: float = 1.2

var active: bool = false
var selected_index: int = 0
var rot_steps: int = 0
var unlocked_blueprints: Array[StringName] = []

var active_actor_id_provider: Callable = Callable()
var scrap_count_provider: Callable = Callable()

var _base_service: BaseService
var _player_node: Node3D
var _cached_scrap: int = 0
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
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func bind_services(p_base_service: BaseService, p_player_node: Node3D = null) -> void:
	_base_service = p_base_service
	_player_node = p_player_node
	_refresh_scrap_cache()
	_sync_ghost_preview()


func set_enabled(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	_last_snapshot_sig = ""
	if not active:
		_last_aim_result = {}
		if _base_service != null and _base_service.ghost_preview != null:
			_base_service.ghost_preview.update_preview(false, null, _base_service.grid.config, Vector3.ZERO, 0, false)
	else:
		_refresh_scrap_cache()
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
		_sync_ghost_preview()
	_emit_state_snapshot(true)


func get_selected_piece_id() -> StringName:
	var idx: int = clampi(selected_index, 0, PIECE_ORDER.size() - 1)
	return PIECE_ORDER[idx]


func get_available_scrap() -> int:
	if scrap_count_provider.is_valid():
		_cached_scrap = maxi(0, int(scrap_count_provider.call()))
	return _cached_scrap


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
	var slot_actions: Array[StringName] = [
		InputActions.WEAPON_SLOT_1,
		InputActions.WEAPON_SLOT_2,
		InputActions.WEAPON_SLOT_3,
		InputActions.WEAPON_SLOT_4,
	]
	for i: int in slot_actions.size():
		if event.is_action_pressed(slot_actions[i], false):
			select_slot(i)
			_mark_input_handled()
			return
	if event.is_action_pressed(InputActions.BUILD_ROTATE, false):
		rotate_cw()
		_mark_input_handled()
		return
	if event.is_action_pressed(InputActions.BUILD_DEMOLISH, false):
		var force_demolish: bool = Input.is_key_pressed(KEY_SHIFT)
		try_repair_or_demolish(force_demolish)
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

	var world_3d: World3D = _base_service.get_world_3d()
	if world_3d != null:
		var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				ray_origin,
				ray_origin + ray_dir * MAX_AIM_DISTANCE,
				1
			)
			var res: Dictionary = space_state.intersect_ray(query)
			if not res.is_empty():
				var raw_pos: Vector3 = res["position"] as Vector3
				if ray_origin.distance_to(raw_pos) >= MIN_AIM_DISTANCE:
					has_hit = true
					hit_pos = raw_pos
					hit_normal = res.get("normal", Vector3.UP) as Vector3
					hit_collider = res.get("collider", null)

	_last_aim_result = evaluate_aim_hit(
		has_hit,
		hit_pos,
		hit_normal,
		hit_collider,
		ray_origin,
		ray_dir,
		_base_service.grid,
		get_selected_piece_id(),
		_collect_actor_positions(),
		get_available_scrap(),
		unlocked_blueprints,
		MAX_AIM_DISTANCE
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
	max_distance: float = MAX_AIM_DISTANCE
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
			"world_pos": Vector3.ZERO,
			"target_structure_id": &"",
			"target_record": {},
		}

	var place_point: Vector3 = hit_pos + hit_normal * 0.12
	var snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(place_point, grid.base_center, grid.config)
	var cell: Vector2i = snap["cell"] as Vector2i
	var level: int = int(snap["level"])
	var world_pos: Vector3 = snap["world_pos"] as Vector3

	var target_sid: StringName = _resolve_target_structure_id(collider, hit_pos, grid)
	var target_rec: Dictionary = grid.get_structure(target_sid) if target_sid != &"" else {}

	var piece: BasePieceData = grid.get_piece(piece_id)
	var check: Dictionary = grid.can_place(piece_id, cell, level, p_unlocked_blueprints)
	var can_build: bool = bool(check["ok"])
	var reason: String = str(check["reason"])

	if can_build and BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, grid.base_center, grid.config):
		can_build = false
		reason = "Bloqueado por un personaje o zombi"
	if can_build and piece != null and piece.scrap_cost > 0 and available_scrap < piece.scrap_cost:
		can_build = false
		reason = "Chatarra insuficiente (%d/%d)" % [available_scrap, piece.scrap_cost]

	return {
		"has_target": true,
		"can_build": can_build,
		"reason": reason,
		"cell": cell,
		"level": level,
		"world_pos": world_pos,
		"target_structure_id": target_sid,
		"target_record": target_rec,
	}


static func _resolve_target_structure_id(collider: Object, hit_pos: Vector3, grid: BaseGridLogic) -> StringName:
	if collider is Node:
		var col_node := collider as Node
		if col_node.is_in_group(EntityTags.GROUP_BASE_STRUCTURE) and col_node.has_meta(EntityTags.META_ENTITY_ID):
			var meta_id := col_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
			if meta_id != &"" and grid.structures.has(meta_id):
				return meta_id

	var probe_snap: Dictionary = BasePlacementRulesLogic.snap_aim_point_to_cell(
		hit_pos + Vector3(0.0, 0.05, 0.0), grid.base_center, grid.config
	)
	var probe_rec: Dictionary = grid.get_structure_at(probe_snap["cell"] as Vector2i, int(probe_snap["level"]))
	if not probe_rec.is_empty():
		return probe_rec.get("id", &"") as StringName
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
	var piece_id: StringName = get_selected_piece_id()
	var actor_id: StringName = _resolve_actor_id()
	var res: Dictionary = _base_service.build_structure(
		piece_id,
		cell,
		level,
		rot_steps,
		actor_id,
		_collect_actor_positions(),
		false,
		unlocked_blueprints
	)
	_refresh_scrap_cache()
	if bool(res["ok"]):
		var piece: BasePieceData = _base_service.grid.get_piece(piece_id)
		var pname: String = piece.display_name if piece != null else String(piece_id)
		action_feedback.emit("%s colocado" % pname, false)
	else:
		action_feedback.emit(str(res.get("reason", "No se pudo construir")), true)
	refresh_aim()
	return res


func try_repair_or_demolish(force_demolish: bool = false) -> Dictionary:
	if not active or _base_service == null:
		return {"ok": false, "reason": "Modo construcción inactivo"}
	if _last_aim_result.is_empty():
		refresh_aim()
	var sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	if sid == &"" or not _base_service.grid.structures.has(sid):
		var msg: String = "Apunta a una estructura para reparar o demoler"
		action_feedback.emit(msg, true)
		return {"ok": false, "reason": msg}

	var actor_id: StringName = _resolve_actor_id()
	var repair_cost: int = _base_service.grid.compute_repair_cost(sid)
	if repair_cost > 0 and not force_demolish:
		var rep_res: Dictionary = _base_service.repair_structure(sid, actor_id, false)
		_refresh_scrap_cache()
		if bool(rep_res["ok"]):
			action_feedback.emit("Reparado (-%d chatarra)" % repair_cost, false)
		else:
			action_feedback.emit(str(rep_res.get("reason", "No se pudo reparar")), true)
		refresh_aim()
		return rep_res

	var dem_res: Dictionary = _base_service.demolish_structure(sid, actor_id, true)
	_refresh_scrap_cache()
	if bool(dem_res["ok"]):
		var refund: int = int(dem_res.get("refund", 0))
		action_feedback.emit("Demolido (+%d chatarra)" % refund, false)
	else:
		action_feedback.emit("No se pudo demoler", true)
	refresh_aim()
	return dem_res


func build_hud_snapshot() -> Dictionary:
	var pieces_list: Array[Dictionary] = []
	var grid: BaseGridLogic = _base_service.grid if _base_service != null else null
	var scrap: int = get_available_scrap()
	for i: int in PIECE_ORDER.size():
		var pid: StringName = PIECE_ORDER[i]
		var piece: BasePieceData = grid.get_piece(pid) if grid != null else null
		var p_name: String = piece.display_name if piece != null else String(pid)
		var p_cost: int = piece.scrap_cost if piece != null else 0
		pieces_list.append({
			"index": i,
			"key": str(i + 1),
			"piece_id": pid,
			"name": p_name,
			"cost": p_cost,
			"affordable": scrap >= p_cost,
			"selected": i == selected_index,
		})

	var target_info: Dictionary = {}
	var target_sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	if grid != null and target_sid != &"" and grid.structures.has(target_sid):
		var rec: Dictionary = grid.get_structure(target_sid)
		var t_piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
		target_info = {
			"id": target_sid,
			"name": t_piece.display_name if t_piece != null else "Estructura",
			"hp": float(rec.get("hp", 0.0)),
			"max_hp": float(rec.get("max_hp", 1.0)),
			"repair_cost": grid.compute_repair_cost(target_sid),
			"refund": grid.compute_demolish_refund(target_sid),
		}

	return {
		"active": active,
		"selected_index": selected_index,
		"rot_steps": rot_steps,
		"scrap_count": scrap,
		"pieces": pieces_list,
		"has_target": bool(_last_aim_result.get("has_target", false)),
		"can_build": bool(_last_aim_result.get("can_build", false)),
		"reason": str(_last_aim_result.get("reason", "")),
		"level": int(_last_aim_result.get("level", 0)),
		"target_structure": target_info,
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
		rot_steps,
		bool(_last_aim_result.get("can_build", false))
	)


func _emit_state_snapshot(force: bool) -> void:
	var snap: Dictionary = build_hud_snapshot()
	var t_info: Dictionary = snap["target_structure"] as Dictionary
	var sig: String = "%s|%d|%d|%d|%s|%s|%d|%s|%d|%d" % [
		str(snap["active"]),
		int(snap["selected_index"]),
		int(snap["rot_steps"]),
		int(snap["scrap_count"]),
		str(snap["has_target"]),
		str(snap["can_build"]),
		int(snap["level"]),
		str(snap["reason"]),
		int(t_info.get("repair_cost", -1)),
		int(t_info.get("refund", -1)),
	]
	if force or sig != _last_snapshot_sig:
		_last_snapshot_sig = sig
		build_state_updated.emit(snap)


func _refresh_scrap_cache() -> void:
	if scrap_count_provider.is_valid():
		_cached_scrap = maxi(0, int(scrap_count_provider.call()))


func _resolve_actor_id() -> StringName:
	if active_actor_id_provider.is_valid():
		var cid := active_actor_id_provider.call() as StringName
		if cid != &"":
			return cid
	if _player_node != null and _player_node.has_meta(EntityTags.META_ENTITY_ID):
		return _player_node.get_meta(EntityTags.META_ENTITY_ID, &"") as StringName
	return &""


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


func _on_supply_counts_changed(_char_id: StringName, item_id: StringName, bp_count: int, stash_count: int) -> void:
	if item_id != &"mat_scrap":
		return
	if scrap_count_provider.is_valid():
		_cached_scrap = maxi(0, int(scrap_count_provider.call()))
	else:
		_cached_scrap = bp_count + stash_count
	if active:
		refresh_aim()
	else:
		_emit_state_snapshot(true)


func _on_character_loadout_updated(_char_id: StringName, _loadout: Dictionary) -> void:
	_refresh_scrap_cache()
	if active:
		refresh_aim()


func _on_world_state_reset() -> void:
	set_enabled(false)
	_cached_scrap = 0
	_last_aim_result = {}


func _mark_input_handled() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()
