class_name BaseBuildController
extends Node

## Controlador interactivo de modo construcción en 3D:
## - Gestiona estado activo (`[B]`), selección de pieza (`1..9`), rotación/borde (`[R]`),
##   colocación (`Click izq.`) y reparación canalizada / rescate de escombros / demolición o recogida (`[X]` / `Shift+X`).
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
	&"base_stash_chest",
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
	InputActions.WEAPON_SLOT_9,
]

var active: bool = false
var selected_index: int = 0
var rot_steps: int = 0
var manual_rot_locked: bool = false
var unlocked_blueprints: Array[StringName] = []

var active_actor_id_provider: Callable = Callable()
var scrap_count_provider: Callable = Callable()
var alloy_count_provider: Callable = Callable()
var item_owned_provider: Callable = Callable() # func(item_id: StringName) -> bool
var custom_place_commit_handler: Callable = Callable() # func(piece_id: StringName, world_pos: Vector3, structure_id: StringName) -> bool
var custom_demolish_validator: Callable = Callable() # func(structure_id: StringName, piece_id: StringName) -> Dictionary
var custom_demolish_commit_handler: Callable = Callable() # func(structure_id: StringName, piece_id: StringName) -> Dictionary

var _base_service: BaseService
var _player_node: Node3D
var _cached_scrap: int = 0
var _cached_alloy: int = 0
var _last_aim_result: Dictionary = {}
var _last_snapshot_sig: String = ""
var _bound_events: Array[Array] = []
var demolish_hold: BaseDemolishHoldLogic = BaseDemolishHoldLogic.new()


func _ready() -> void:
	_bound_events = SignalBinder.bind([
		[EventBus.supply_counts_changed, _on_supply_counts_changed],
		[EventBus.character_loadout_updated, _on_character_loadout_updated],
		[EventBus.character_switched, _on_character_switched],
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
	_set_enabled_internal(enabled, true)


func _set_enabled_internal(enabled: bool, cancel_repair_channel: bool) -> void:
	if active == enabled:
		return
	active = enabled
	_last_snapshot_sig = ""
	if not active:
		_reset_demolish_hold_state()
		manual_rot_locked = false
		if cancel_repair_channel and _base_service != null:
			_base_service.cancel_repair_channel(_resolve_actor_id(), "Modo construcción cerrado")
		_last_aim_result = {}
		_sync_ghost_preview()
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
	_reset_demolish_hold_state()
	selected_index = idx
	if active:
		refresh_aim()
	_emit_state_snapshot(true)


func rotate_cw() -> void:
	var base_rot: int = (
		rot_steps
		if manual_rot_locked
		else int(_last_aim_result.get("rot_steps", rot_steps))
	)
	manual_rot_locked = true
	rot_steps = BasePlacementRulesLogic.normalize_rot_steps(base_rot + 1)
	if active:
		refresh_aim()
	_emit_state_snapshot(true)


func reset_auto_rotation() -> void:
	if not manual_rot_locked:
		return
	manual_rot_locked = false
	if active:
		refresh_aim()
	_emit_state_snapshot(true)


func set_unlocked_blueprints(p_blueprints: Array) -> void:
	var next_list: Array[StringName] = []
	for bp_var: Variant in p_blueprints:
		var bp_id := StringName(str(bp_var))
		if bp_id != &"" and not next_list.has(bp_id):
			next_list.append(bp_id)
	unlocked_blueprints = next_list
	if active:
		refresh_aim()
	else:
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


func _physics_process(delta: float) -> void:
	if not active:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_cancel_demolish_hold()
		if _base_service != null and _base_service.ghost_preview != null:
			_base_service.ghost_preview.update_preview(false, null, _base_service.grid.config, Vector3.ZERO, 0, false)
		return
	refresh_aim()
	if demolish_hold.active:
		step_demolish_hold(delta, Input.is_action_pressed(InputActions.BUILD_DEMOLISH))


func _unhandled_input(event: InputEvent) -> void:
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	for i: int in mini(SLOT_ACTIONS.size(), PIECE_ORDER.size()):
		if event.is_action_pressed(SLOT_ACTIONS[i], false):
			select_slot(i)
			_mark_input_handled()
			return
	if event.is_action_pressed(InputActions.BUILD_ROTATE, false):
		if Input.is_key_pressed(KEY_SHIFT):
			reset_auto_rotation()
		else:
			rotate_cw()
		_mark_input_handled()
		return
	if event.is_action_pressed(InputActions.BUILD_DEMOLISH, false):
		var force_demolish: bool = Input.is_key_pressed(KEY_SHIFT)
		try_repair_or_demolish(force_demolish, true)
		_mark_input_handled()
		return
	if event.is_action_released(InputActions.BUILD_DEMOLISH) and demolish_hold.active:
		_cancel_demolish_hold()
		_mark_input_handled()
		return
	if event.is_action_pressed(InputActions.PRIMARY_ATTACK, false):
		try_place_current()
		_mark_input_handled()


func refresh_aim() -> Dictionary:
	if _base_service == null:
		return {}
	var cast_res: Dictionary = ObstacleProbeUtils.cast_camera_center_ray(
		get_viewport(),
		BaseBuildAimLogic.MAX_AIM_DISTANCE,
		EntityTags.MASK_ACTOR_MOVE_ENV,
		[],
		true
	)
	var ray_info: Dictionary = cast_res["ray"] as Dictionary
	if not bool(ray_info["ok"]):
		_last_aim_result = {}
		_sync_ghost_preview()
		_emit_state_snapshot(false)
		return {}

	var ray_origin: Vector3 = ray_info["origin"] as Vector3
	var ray_dir: Vector3 = ray_info["dir"] as Vector3
	var space_state_ref: PhysicsDirectSpaceState3D = ray_info["space_state"] as PhysicsDirectSpaceState3D

	var has_hit: bool = false
	var hit_pos: Vector3 = Vector3.ZERO
	var hit_normal: Vector3 = Vector3.UP
	var hit_collider: Object = null

	var res: Dictionary = cast_res["hit"] as Dictionary
	if not res.is_empty():
		var raw_pos: Vector3 = res["position"] as Vector3
		if ray_origin.distance_to(raw_pos) >= BaseBuildAimLogic.MIN_AIM_DISTANCE:
			has_hit = true
			hit_pos = raw_pos
			hit_normal = res.get("normal", Vector3.UP) as Vector3
			hit_collider = res.get("collider", null)

	var selected_id: StringName = get_selected_piece_id()
	var sel_piece: BasePieceData = _base_service.grid.get_piece(selected_id)
	var has_req_item: bool = _has_required_item(sel_piece.requires_inventory_item_id if sel_piece != null else &"")
	var actor_positions: Array[Vector3] = _collect_blocking_actor_positions(selected_id)
	var hint_rot: int = rot_steps if manual_rot_locked else -1

	_last_aim_result = BaseBuildAimLogic.evaluate_aim_hit(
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
		BaseBuildAimLogic.MAX_AIM_DISTANCE,
		hint_rot,
		get_available_alloy(),
		manual_rot_locked,
		has_req_item,
		_base_service.grid.has_stash_anchor()
	)
	if (
		bool(_last_aim_result.get("has_target", false))
		and sel_piece != null
		and sel_piece.is_chest
		and space_state_ref != null
	):
		if bool(_last_aim_result.get("can_build", false)):
			var area_chk: Dictionary = BaseChestPlacementInspector.inspect_placement_area(
				space_state_ref,
				_last_aim_result["world_pos"] as Vector3,
				int(_last_aim_result.get("rot_steps", rot_steps)),
				sel_piece,
				_base_service.grid,
				_collect_chest_inspect_exclude_rids()
			)
			_last_aim_result["area_valid"] = bool(area_chk.get("ok", false))
			_last_aim_result["area_inspected"] = true
			if not bool(area_chk.get("ok", false)):
				_last_aim_result["can_build"] = false
				_last_aim_result["reason"] = str(area_chk.get("reason", "Zona no válida para el cofre"))
		else:
			_last_aim_result["area_valid"] = false
			_last_aim_result["area_inspected"] = false
	elif (
		bool(_last_aim_result.get("has_target", false))
		and bool(_last_aim_result.get("can_build", false))
		and sel_piece != null
		and space_state_ref != null
	):
		var obstruction: Dictionary = BaseObstructionInspector.inspect_placement_area(
			space_state_ref,
			_last_aim_result["world_pos"] as Vector3,
			int(_last_aim_result.get("rot_steps", rot_steps)),
			sel_piece,
			_base_service.grid,
			_collect_chest_inspect_exclude_rids()
		)
		if not bool(obstruction.get("ok", false)):
			_last_aim_result["can_build"] = false
			_last_aim_result["reason"] = str(obstruction.get("reason", BaseObstructionInspector.OBSTRUCTED_REASON))
	if not manual_rot_locked and bool(_last_aim_result.get("has_target", false)):
		rot_steps = int(_last_aim_result.get("rot_steps", rot_steps))
	_sync_ghost_preview()
	_emit_state_snapshot(false)
	return _last_aim_result



func try_place_current() -> Dictionary:
	if not active or _base_service == null:
		return {"ok": false, "reason": "Modo construcción inactivo"}
	if _is_action_channel_busy():
		var busy_msg: String = "Reparación o demolición en curso"
		action_feedback.emit(busy_msg, true)
		return {"ok": false, "reason": busy_msg}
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
	var piece: BasePieceData = _base_service.grid.get_piece(piece_id)
	if piece != null and not piece.is_chest:
		if not _base_service.grid.has_stash_anchor():
			action_feedback.emit(BaseBuildAimLogic.ANCHOR_REQUIRED_REASON, true)
			return {"ok": false, "reason": BaseBuildAimLogic.ANCHOR_REQUIRED_REASON}
		if (
			not bool(_last_aim_result.get("can_build", true))
			and str(_last_aim_result.get("reason", "")) == BaseObstructionInspector.OBSTRUCTED_REASON
		):
			action_feedback.emit(BaseObstructionInspector.OBSTRUCTED_REASON, true)
			return {"ok": false, "reason": BaseObstructionInspector.OBSTRUCTED_REASON}
	if piece != null and piece.requires_inventory_item_id != &"" and not _has_required_item(piece.requires_inventory_item_id):
		var missing_msg: String = "Necesitás llevar %s en la mochila" % piece.display_name
		action_feedback.emit(missing_msg, true)
		refresh_aim()
		return {"ok": false, "reason": missing_msg}
	if piece != null and piece.is_chest:
		if not bool(_last_aim_result.get("area_valid", true)):
			var area_msg: String = str(_last_aim_result.get("reason", "Zona no válida para el cofre"))
			action_feedback.emit(area_msg, true)
			refresh_aim()
			return {"ok": false, "reason": area_msg}
		if bool(_last_aim_result.get("area_inspected", false)):
			var ray_info: Dictionary = ObstacleProbeUtils.get_camera_center_ray(get_viewport())
			var space_state_ref: PhysicsDirectSpaceState3D = ray_info["space_state"] as PhysicsDirectSpaceState3D
			if space_state_ref != null:
				var world_target: Vector3 = _last_aim_result.get("world_pos", _base_service.grid.cell_to_world(cell, level)) as Vector3
				var live_area: Dictionary = BaseChestPlacementInspector.inspect_placement_area(
					space_state_ref,
					world_target,
					eff_rot,
					piece,
					_base_service.grid,
					_collect_chest_inspect_exclude_rids()
				)
				if not bool(live_area.get("ok", false)):
					var live_msg: String = str(live_area.get("reason", "Zona no válida para el cofre"))
					action_feedback.emit(live_msg, true)
					refresh_aim()
					return {"ok": false, "reason": live_msg}
	var actor_positions: Array[Vector3] = _collect_blocking_actor_positions(piece_id)
	var actor_id: StringName = _resolve_actor_id()
	var needs_custom_commit: bool = (
		custom_place_commit_handler.is_valid()
		and piece != null
		and (piece.requires_inventory_item_id != &"" or piece.is_chest)
	)
	var saved_debris: Array[Dictionary] = (
		_base_service.grid.get_debris_at_slot(cell, level, eff_rot, piece.is_edge_piece())
		if needs_custom_commit
		else ([] as Array[Dictionary])
	)
	var rebased_center: bool = false
	var prev_base_center: Vector3 = _base_service.grid.base_center
	if (
		piece != null
		and piece.is_chest
		and _base_service.grid.structures.is_empty()
		and _base_service.grid.debris.is_empty()
	):
		var anchor_pos: Vector3 = _last_aim_result.get("world_pos", _base_service.grid.cell_to_world(cell, level)) as Vector3
		_base_service.set_base_center(anchor_pos, false)
		cell = Vector2i.ZERO
		rebased_center = true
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
	if bool(res["ok"]):
		var rec: Dictionary = res.get("record", {}) as Dictionary
		var sid: StringName = rec.get("id", &"") as StringName
		if needs_custom_commit:
			var world_pos: Vector3 = _base_service.grid.get_structure_world_pos(rec)
			if not bool(custom_place_commit_handler.call(piece_id, world_pos, sid)):
				_base_service.demolish_structure(sid, actor_id, false)
				_base_service.restore_debris_records(saved_debris)
				if rebased_center and _base_service.grid.structures.is_empty() and _base_service.grid.debris.is_empty():
					_base_service.set_base_center(prev_base_center, true)
				_refresh_material_cache()
				var fail_item_msg: String = "No se pudo colocar %s desde la mochila" % piece.display_name
				action_feedback.emit(fail_item_msg, true)
				refresh_aim()
				return {"ok": false, "reason": fail_item_msg}
		_refresh_material_cache()
		var pname: String = piece.display_name if piece != null else String(piece_id)
		action_feedback.emit("%s colocado" % pname, false)
	else:
		if rebased_center and _base_service.grid.structures.is_empty() and _base_service.grid.debris.is_empty():
			_base_service.set_base_center(prev_base_center, false)
		_refresh_material_cache()
		action_feedback.emit(str(res.get("reason", "No se pudo construir")), true)
	refresh_aim()
	return res


func try_repair_or_demolish(force_demolish: bool = false, channeled: bool = false) -> Dictionary:
	if not active or _base_service == null:
		return {"ok": false, "reason": "Modo construcción inactivo"}
	if bool(_get_channel_snapshot().get("active", false)):
		var rep_busy_msg: String = "Reparación en curso"
		action_feedback.emit(rep_busy_msg, true)
		return {"ok": false, "reason": rep_busy_msg}
	if _last_aim_result.is_empty():
		refresh_aim()
	var actor_id: StringName = _resolve_actor_id()
	var sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	var did: StringName = _last_aim_result.get("target_debris_id", &"") as StringName

	if sid == &"" or not _base_service.grid.structures.has(sid):
		if demolish_hold.active:
			var dem_busy_msg: String = "Demolición en curso"
			action_feedback.emit(dem_busy_msg, true)
			return {"ok": false, "reason": dem_busy_msg}
		if did != &"" and _base_service.grid.debris.has(did):
			var deb_res: Dictionary = _base_service.salvage_debris(did, actor_id)
			_refresh_material_cache()
			if bool(deb_res.get("ok", false)):
				var deb_ref: Dictionary = deb_res.get("refunds", {}) as Dictionary
				var deb_scrap: int = int(deb_ref.get("scrap", deb_res.get("refund", 0)))
				var deb_alloy: int = int(deb_ref.get("alloy", 0))
				var deb_msg: String = (
					"Escombros recogidos (+%s)" % BaseGridLogic.format_material_pair(deb_scrap, deb_alloy)
					if (deb_scrap > 0 or deb_alloy > 0)
					else "Escombros limpiados"
				)
				action_feedback.emit(deb_msg, false)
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
		if demolish_hold.active:
			var dem_busy_msg: String = "Demolición en curso"
			action_feedback.emit(dem_busy_msg, true)
			return {"ok": false, "reason": dem_busy_msg}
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

	if demolish_hold.active and (not channeled or sid != demolish_hold.structure_id):
		var dem_busy_msg: String = "Demolición en curso"
		action_feedback.emit(dem_busy_msg, true)
		return {"ok": false, "reason": dem_busy_msg}

	var target_rec: Dictionary = _base_service.grid.get_structure(sid)
	var target_piece: BasePieceData = _base_service.grid.get_piece(target_rec.get("piece_id", &"") as StringName)
	if target_piece != null and target_piece.pickup_on_demolish and custom_demolish_validator.is_valid():
		var val_res: Dictionary = custom_demolish_validator.call(sid, target_piece.piece_id) as Dictionary
		if not bool(val_res.get("ok", val_res.get("allowed", true))):
			var err_msg: String = str(val_res.get("reason", "No se puede recoger"))
			action_feedback.emit(err_msg, true)
			return {"ok": false, "reason": err_msg}

	if channeled:
		return _start_demolish_hold(sid)
	return _execute_demolish(sid)


func step_demolish_hold(delta: float, is_held: bool) -> Dictionary:
	if not demolish_hold.active:
		return {"active": false, "completed": false, "cancelled": false}
	if not active or _base_service == null or not _base_service.grid.structures.has(demolish_hold.structure_id):
		_cancel_demolish_hold()
		return {"active": false, "completed": false, "cancelled": true}
	var aimed_sid: StringName = _last_aim_result.get("target_structure_id", &"") as StringName
	if aimed_sid != demolish_hold.structure_id or not is_held:
		_cancel_demolish_hold()
		return {"active": false, "completed": false, "cancelled": true}
	if demolish_hold.advance(delta):
		var target_sid: StringName = demolish_hold.structure_id
		_reset_demolish_hold_state()
		var dem_res: Dictionary = _execute_demolish(target_sid)
		return {"active": false, "completed": true, "cancelled": false, "result": dem_res}
	_emit_state_snapshot(false)
	return {
		"active": true,
		"completed": false,
		"cancelled": false,
		"progress": demolish_hold.progress(),
	}


func build_hud_snapshot() -> Dictionary:
	var grid: BaseGridLogic = _base_service.grid if _base_service != null else null
	return BaseBuildHudLogic.build_snapshot(
		active,
		selected_index,
		rot_steps,
		get_available_scrap(),
		get_available_alloy(),
		PIECE_ORDER,
		grid,
		_last_aim_result,
		_get_channel_snapshot(),
		manual_rot_locked,
		_get_demolish_hold_snapshot(),
		_collect_owned_item_states()
	)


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
	var ch_info: Dictionary = _get_channel_snapshot()
	var dem_hold_info: Dictionary = _get_demolish_hold_snapshot()
	var owned_items: Dictionary = _collect_owned_item_states()
	var sig: String = BaseBuildHudLogic.build_signature(
		active,
		selected_index,
		rot_steps,
		scrap,
		alloy,
		grid,
		_last_aim_result,
		ch_info,
		manual_rot_locked,
		dem_hold_info,
		owned_items
	)
	if force or sig != _last_snapshot_sig:
		_last_snapshot_sig = sig
		build_state_updated.emit(
			BaseBuildHudLogic.build_snapshot(
				active,
				selected_index,
				rot_steps,
				scrap,
				alloy,
				PIECE_ORDER,
				grid,
				_last_aim_result,
				ch_info,
				manual_rot_locked,
				dem_hold_info,
				owned_items
			)
		)


func _get_channel_snapshot() -> Dictionary:
	if _base_service == null:
		return {"active": false, "structure_id": &"", "progress": 0.0}
	return _base_service.get_channel_snapshot(_resolve_actor_id())


func _get_demolish_hold_snapshot() -> Dictionary:
	return demolish_hold.snapshot()


func _is_action_channel_busy() -> bool:
	if demolish_hold.active:
		return true
	var ch: Dictionary = _get_channel_snapshot()
	return bool(ch.get("active", false))


func _start_demolish_hold(sid: StringName) -> Dictionary:
	if demolish_hold.active and demolish_hold.structure_id == sid:
		return {"ok": true, "holding": true, "duration": BaseDemolishHoldLogic.DURATION}
	demolish_hold.start(sid)
	_emit_state_snapshot(true)
	return {"ok": true, "holding": true, "duration": BaseDemolishHoldLogic.DURATION}


func _cancel_demolish_hold() -> void:
	if not demolish_hold.active:
		return
	_reset_demolish_hold_state()
	_emit_state_snapshot(true)


func _reset_demolish_hold_state() -> void:
	demolish_hold.reset()


func _execute_demolish(sid: StringName) -> Dictionary:
	if _base_service == null:
		return {"ok": false, "reason": "Servicio de base no disponible"}
	var actor_id: StringName = _resolve_actor_id()
	var dem_val: Dictionary = _base_service.grid.validate_command({"action": &"demolish", "structure_id": sid})
	if not bool(dem_val.get("ok", false)):
		var missing_msg: String = str(dem_val.get("reason", "Estructura no encontrada"))
		action_feedback.emit(missing_msg, true)
		refresh_aim()
		return {"ok": false, "reason": missing_msg}
	var target_rec: Dictionary = _base_service.grid.get_structure(sid)
	var target_piece: BasePieceData = _base_service.grid.get_piece(target_rec.get("piece_id", &"") as StringName)
	if target_piece != null and target_piece.pickup_on_demolish:
		if custom_demolish_validator.is_valid():
			var val_res: Dictionary = custom_demolish_validator.call(sid, target_piece.piece_id) as Dictionary
			if not bool(val_res.get("ok", val_res.get("allowed", true))):
				var val_err_msg: String = str(val_res.get("reason", "No se puede recoger"))
				action_feedback.emit(val_err_msg, true)
				refresh_aim()
				return {"ok": false, "reason": val_err_msg}
		if custom_demolish_commit_handler.is_valid():
			var pick_res: Dictionary = custom_demolish_commit_handler.call(sid, target_piece.piece_id) as Dictionary
			if not bool(pick_res.get("ok", false)):
				var err_msg: String = str(pick_res.get("reason", "No se pudo recoger"))
				action_feedback.emit(err_msg, true)
				refresh_aim()
				return pick_res
		var pick_dem_res: Dictionary = _base_service.demolish_structure(sid, actor_id, false)
		_refresh_material_cache()
		if bool(pick_dem_res.get("ok", false)):
			action_feedback.emit("%s recogido en mochila" % target_piece.display_name, false)
		else:
			action_feedback.emit("No se pudo recoger", true)
		refresh_aim()
		return pick_dem_res

	var dem_res: Dictionary = _base_service.demolish_structure(sid, actor_id, true)
	_refresh_material_cache()
	if bool(dem_res["ok"]):
		var dem_ref: Dictionary = dem_res.get("refunds", {}) as Dictionary
		var dem_scrap: int = int(dem_ref.get("scrap", dem_res.get("refund", 0)))
		var dem_alloy: int = int(dem_ref.get("alloy", 0))
		var dem_msg: String = (
			"Demolido (+%s)" % BaseGridLogic.format_material_pair(dem_scrap, dem_alloy)
			if (dem_scrap > 0 or dem_alloy > 0)
			else "Estructura demolida"
		)
		action_feedback.emit(dem_msg, false)
	else:
		action_feedback.emit("No se pudo demoler", true)
	refresh_aim()
	return dem_res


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


func _collect_chest_inspect_exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if _player_node is CollisionObject3D:
		var prid: RID = (_player_node as CollisionObject3D).get_rid()
		if prid.is_valid():
			out.append(prid)
	return out


func _collect_actor_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var tree: SceneTree = get_tree()
	if tree == null:
		if _player_node != null:
			out.append(_player_node.global_position)
		return out
	for grp: StringName in [EntityTags.GROUP_PLAYER, EntityTags.GROUP_COMPANION, EntityTags.GROUP_MUTANT]:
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


func _has_required_item(item_id: StringName) -> bool:
	if item_id == &"" or not item_owned_provider.is_valid():
		return true
	return bool(item_owned_provider.call(item_id))


func _collect_owned_item_states() -> Dictionary:
	var out: Dictionary = {}
	if _base_service == null:
		return out
	for pid: StringName in PIECE_ORDER:
		var piece: BasePieceData = _base_service.grid.get_piece(pid)
		if piece != null and piece.requires_inventory_item_id != &"":
			out[piece.requires_inventory_item_id] = _has_required_item(piece.requires_inventory_item_id)
	return out


func _on_character_loadout_updated(_char_id: StringName, _loadout: Dictionary) -> void:
	_refresh_material_cache()
	if active:
		refresh_aim()
	else:
		_emit_state_snapshot(true)


func _on_character_switched(_new_char_id: StringName, _prev_char_id: StringName) -> void:
	_refresh_material_cache()
	if active:
		refresh_aim()
	else:
		_emit_state_snapshot(true)


func _on_world_state_reset() -> void:
	_reset_demolish_hold_state()
	manual_rot_locked = false
	_cached_scrap = 0
	_cached_alloy = 0
	_last_aim_result = {}
	_last_snapshot_sig = ""
	if active:
		_set_enabled_internal(false, false)


func _mark_input_handled() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()
