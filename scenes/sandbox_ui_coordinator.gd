class_name SandboxUiCoordinator
extends Node

## Coordinador de composición de UI de GameSandbox (`scenes/`).
## Orquesta el enrutamiento de entrada en partida, `MenuRouter`, el HUD (`SandboxHudOverlay`),
## los paneles de juego (`SandboxPanelsBridge`) y delega los modales de sistema a `SandboxSystemMenus`.

signal main_character_confirmed(display_name: String, skin_id: StringName, rolled_stats: Dictionary)

const SAFE_ZOMBIE_ALERT_RADIUS: float = 18.0

var _community: CommunityService
var _progression: ProgressionService
var _save: SaveService
var _zombies: ZombieService
var _player: Node3D
var _reticle_hud: WeaponReticleHud
var _base_stash_chest: BaseStashChest3D

var _base: BaseService
var _build_controller: BaseBuildController
var _world_terrain: WorldChunkTerrainService

var _hud_overlay: SandboxHudOverlay
var _build_hud: BaseBuildHud
var _panels_bridge: SandboxPanelsBridge = SandboxPanelsBridge.new()
var _system_menus: SandboxSystemMenus
var _menu_router: MenuRouter

var _stash_in_range: bool = false
var _stash_focused: bool = false
var _game_started: bool = false

var _inventory_panel: InventoryOverlayPanel
var _community_panel: CommunityPanel
var _progression_panel: ProgressionPanel
var _pause_panel: PauseMenuPanel


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(
	p_community: CommunityService,
	p_progression: ProgressionService,
	p_save: SaveService,
	p_zombies: ZombieService,
	p_player: Node3D,
	p_reticle_hud: WeaponReticleHud,
	p_base_stash_chest: BaseStashChest3D,
	p_base: BaseService = null,
	p_build_controller: BaseBuildController = null,
	p_world_terrain: WorldChunkTerrainService = null
) -> void:
	_community = p_community
	_progression = p_progression
	_save = p_save
	_zombies = p_zombies
	_player = p_player
	_reticle_hud = p_reticle_hud
	_base_stash_chest = p_base_stash_chest
	_base = p_base
	_build_controller = p_build_controller
	_world_terrain = p_world_terrain

	_build_layers_and_panels()
	_wire_signals()
	var loaded_cfg: Dictionary = GameSettings.load_and_apply(get_tree())
	if _system_menus != null:
		_system_menus.set_initial_settings(loaded_cfg)
		_system_menus.update_main_menu_continue_state()
	if _hud_overlay != null:
		_hud_overlay.sync_settings()
	_sync_interact_suppression()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		GameSettings.set_application_focused(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		GameSettings.set_application_focused(true)


func is_game_over_visible() -> bool:
	return _system_menus != null and _system_menus.is_game_over_visible()


func _process(_delta: float) -> void:
	var build_active: bool = _build_controller != null and _build_controller.active
	var blocked: bool = (
		not _game_started
		or build_active
		or (_menu_router != null and _menu_router.has_open_window())
		or (_reticle_hud != null and _reticle_hud.is_radial_open())
	)
	if blocked:
		if _stash_focused:
			_stash_focused = false
			_sync_hud_visibility()
		else:
			_sync_interact_suppression()
		if _game_started and _menu_router != null and _menu_router.is_open(&"inventory") and _inventory_panel != null:
			if _inventory_panel.get_container_mode() == InventoryOverlayPanel.CONTAINER_WORLD_CRATE:
				var active_crate: WorldLootCrate3D = _panels_bridge.get_active_crate()
				var max_r_sq: float = pow(WorldLootCrate3D.INTERACT_RADIUS + 0.6, 2.0)
				var still_valid: bool = (
					active_crate != null
					and is_instance_valid(active_crate)
					and active_crate.is_inside_tree()
					and _player != null
					and SimLod.flat_distance_sq(_player.global_position, active_crate.global_position) <= max_r_sq
				)
				if not still_valid:
					_menu_router.close_window(&"inventory")
		return
	var next_focus: bool = _is_looking_at_stash()
	if next_focus != _stash_focused:
		_stash_focused = next_focus
		_sync_hud_visibility()
	else:
		_sync_interact_suppression()


func _unhandled_input(event: InputEvent) -> void:
	if _system_menus != null and _system_menus.is_blocking_input():
		return

	if _save != null and event.is_action_pressed(InputActions.QUICK_LOAD):
		if _system_menus != null and _system_menus.is_game_over_visible():
			_system_menus.load_latest_save()
			get_viewport().set_input_as_handled()
			return
		if _game_started:
			_save.load_game(SaveAutosaveLogic.SLOT_QUICKSAVE)
			get_viewport().set_input_as_handled()
			return

	if not _game_started:
		if _system_menus != null and _system_menus.handle_pre_game_input(event):
			get_viewport().set_input_as_handled()
		return

	if _system_menus != null and _system_menus.is_game_over_visible():
		return

	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		if _reticle_hud != null and _reticle_hud.is_radial_open():
			_reticle_hud.close_radial_wheel()
			get_viewport().set_input_as_handled()
			return
		if _menu_router.has_open_window():
			_menu_router.close_active()
		else:
			_menu_router.open_window(&"pause")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(InputActions.TOGGLE_INVENTORY):
		if _reticle_hud != null:
			_reticle_hud.close_radial_wheel()
		if _menu_router.is_open(&"inventory"):
			_menu_router.close_active()
		elif not _menu_router.is_open(&"pause"):
			_inventory_panel.set_container_mode(false)
			_menu_router.open_window(&"inventory")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(InputActions.INTERACT):
		if _reticle_hud != null and _reticle_hud.is_radial_open():
			return
		var build_active: bool = _build_controller != null and _build_controller.active
		if build_active:
			return
		if _menu_router.is_open(&"inventory") and _inventory_panel.is_container_mode():
			_menu_router.close_active()
			get_viewport().set_input_as_handled()
			return
		if not _menu_router.has_open_window() and (_stash_focused or _is_looking_at_stash()):
			_inventory_panel.set_container_mode(true)
			_menu_router.open_window(&"inventory")
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed(InputActions.TOGGLE_COMMUNITY_UI):
		if _reticle_hud != null:
			_reticle_hud.close_radial_wheel()
		if _menu_router.is_open(&"community"):
			_menu_router.close_active()
		elif not _menu_router.is_open(&"pause"):
			_menu_router.open_window(&"community")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed(InputActions.TOGGLE_BUILD_MODE, false):
		if _build_controller != null and not _menu_router.has_open_window() and not (_reticle_hud != null and _reticle_hud.is_radial_open()):
			_build_controller.toggle()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed(InputActions.RADIAL_WHEEL, false) and _build_controller != null and _build_controller.active:
		_build_controller.set_enabled(false)

	if _menu_router.has_open_window():
		return

	if _reticle_hud != null and _reticle_hud.is_radial_open():
		return

	if _save != null and event.is_action_pressed(InputActions.QUICK_SAVE):
		_save.save_game("quicksave")
	elif event.is_action_pressed(InputActions.SWITCH_COMPANION):
		_community.quick_switch_companion()
	elif event.is_action_pressed(InputActions.COMPANION_ORDER_CYCLE):
		_community.cycle_squad_order()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_game_started() -> void:
	if _system_menus != null:
		_system_menus.hide_all_modals()
	_game_started = true
	_menu_router.gameplay_active = true
	_sync_hud_visibility()
	refresh_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _push_hud_status() -> void:
	if _hud_overlay == null or _community == null or _progression == null:
		return
	var active_id: StringName = _community.roster.active_char_id
	var active_rec: Dictionary = _community.roster.members.get(active_id, {})
	var active_name: String = str(active_rec.get("name", ""))
	var active_prog: CharacterProgressionLogic = _progression.get_profile(active_id)
	var active_lvl: int = active_prog.level if active_prog != null else 1
	var xp_cur: int = active_prog.xp if active_prog != null else 0
	var xp_next: int = active_prog.xp_to_next if active_prog != null else 100
	var unspent_sk: int = active_prog.available_skill_points if active_prog != null else 0
	var unspent_st: int = active_prog.available_stat_points if active_prog != null else 0
	var is_max: bool = active_prog != null and active_prog.level >= active_prog.get_max_level()
	var in_base: bool = _community.is_player_in_base()
	_hud_overlay.update_status(active_name, active_lvl, in_base, xp_cur, xp_next, unspent_sk, unspent_st, is_max)


func refresh_all() -> void:
	if not _game_started:
		return

	var active_prog: CharacterProgressionLogic = _progression.get_profile(_community.roster.active_char_id)
	var active_lvl: int = active_prog.level if active_prog != null else 1
	var in_base: bool = _community.is_player_in_base()

	_push_hud_status()
	if _hud_overlay != null:
		_hud_overlay.set_radial_context(
			_build_radial_companions(),
			_get_active_squad_order(),
			_stash_in_range,
			in_base
		)
	_panels_bridge.refresh(_community, _progression, active_lvl)
	if _build_controller != null and _build_hud != null:
		_build_hud.apply_snapshot(_build_controller.build_hud_snapshot())
	_sync_hud_visibility()


func _build_layers_and_panels() -> void:
	_hud_overlay = SandboxHudOverlay.new()
	add_child(_hud_overlay)
	_hud_overlay.setup(_reticle_hud)

	_build_hud = BaseBuildHud.new()
	add_child(_build_hud)

	_menu_router = MenuRouter.new()
	_menu_router.layer = 24
	add_child(_menu_router)

	_inventory_panel = InventoryOverlayPanel.new()
	_community_panel = CommunityPanel.new()
	_pause_panel = PauseMenuPanel.new()

	_menu_router.register_window(
		&"inventory",
		_inventory_panel,
		MenuRouter.WindowKind.LIVE_OVERLAY,
		Callable(),
		Callable(self, "_on_menu_opened"),
		Callable(self, "_on_menu_closed")
	)
	_menu_router.register_window(
		&"community",
		_community_panel,
		MenuRouter.WindowKind.FULLSCREEN_SAFE,
		Callable(self, "_can_open_strategic_menu"),
		Callable(self, "_on_menu_opened"),
		Callable(self, "_on_menu_closed")
	)
	_menu_router.register_window(
		&"pause",
		_pause_panel,
		MenuRouter.WindowKind.PAUSE_MODAL,
		Callable(),
		Callable(self, "_on_pause_opened"),
		Callable(self, "_on_menu_closed")
	)

	_progression_panel = ProgressionPanel.new()
	_progression_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_community_panel.get_progression_slot().add_child(_progression_panel)
	_progression_panel.set_view_mode(ProgressionPanel.ViewMode.SKILL_TREE)

	_system_menus = SandboxSystemMenus.new()
	add_child(_system_menus)
	_system_menus.setup(_save, _menu_router, _pause_panel, _hud_overlay)


func _wire_signals() -> void:
	_menu_router.access_denied.connect(func(wid: StringName) -> void:
		if wid == &"community" and _hud_overlay != null:
			_hud_overlay.show_alert("Zona insegura")
	)

	if _base_stash_chest != null:
		_base_stash_chest.player_proximity_changed.connect(func(in_range: bool) -> void:
			_stash_in_range = in_range
			if not in_range:
				_stash_focused = false
			_sync_hud_visibility()
			if _hud_overlay != null and _community != null:
				_hud_overlay.set_radial_context(
					_build_radial_companions(),
					_get_active_squad_order(),
					_stash_in_range,
					_community.is_player_in_base()
				)
			if not in_range and _menu_router.is_open(&"inventory") and _inventory_panel.is_container_mode():
				_inventory_panel.set_container_mode(false)
		)

	if _world_terrain != null:
		_world_terrain.crate_open_requested.connect(_on_world_crate_open_requested)

	if _reticle_hud != null:
		_reticle_hud.radial_system_action_requested.connect(_on_radial_system_action)

	_panels_bridge.bind(
		_community,
		_progression,
		_menu_router,
		_inventory_panel,
		_community_panel,
		_progression_panel,
		Callable(self, "refresh_all")
	)

	_system_menus.main_character_confirmed.connect(func(display_name: String, skin_id: StringName, rolled_stats: Dictionary) -> void:
		main_character_confirmed.emit(display_name, skin_id, rolled_stats)
	)
	_system_menus.load_succeeded.connect(_on_load_succeeded)
	_system_menus.settings_changed.connect(func() -> void:
		if _hud_overlay != null:
			_hud_overlay.sync_settings()
	)

	_community.roster_changed.connect(refresh_all)
	if _build_controller != null:
		_build_controller.build_mode_changed.connect(_on_build_mode_changed)
		_build_controller.build_state_updated.connect(_on_build_state_updated)
		_build_controller.action_feedback.connect(_on_build_action_feedback)
	EventBus.character_progressed.connect(_on_live_data_event_3)
	EventBus.character_effective_stats_updated.connect(_on_live_data_event_2)
	EventBus.character_loadout_updated.connect(_on_live_data_event_2)
	EventBus.character_vitals_updated.connect(_on_live_vitals_event)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.load_game_completed.connect(_on_load_game_completed)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.character_progressed.is_connected(_on_live_data_event_3):
		EventBus.character_progressed.disconnect(_on_live_data_event_3)
	if EventBus.character_effective_stats_updated.is_connected(_on_live_data_event_2):
		EventBus.character_effective_stats_updated.disconnect(_on_live_data_event_2)
	if EventBus.character_loadout_updated.is_connected(_on_live_data_event_2):
		EventBus.character_loadout_updated.disconnect(_on_live_data_event_2)
	if EventBus.character_vitals_updated.is_connected(_on_live_vitals_event):
		EventBus.character_vitals_updated.disconnect(_on_live_vitals_event)
	if EventBus.character_died_permanently.is_connected(_on_character_died_permanently):
		EventBus.character_died_permanently.disconnect(_on_character_died_permanently)
	if EventBus.load_game_completed.is_connected(_on_load_game_completed):
		EventBus.load_game_completed.disconnect(_on_load_game_completed)


func _can_open_strategic_menu() -> bool:
	if _community != null and _community.is_player_in_base():
		return true
	if _player == null:
		return true
	var tree: SceneTree = get_tree()
	if tree == null:
		return true
	var p_pos: Vector3 = _player.global_position
	var r_sq: float = SAFE_ZOMBIE_ALERT_RADIUS * SAFE_ZOMBIE_ALERT_RADIUS
	for node: Node in tree.get_nodes_in_group(EntityTags.GROUP_ZOMBIE):
		var z3 := node as Node3D
		if z3 == null or not z3.visible:
			continue
		if not bool(z3.get_meta(EntityTags.META_ALERTED, false)):
			continue
		if SimLod.flat_distance_sq(z3.global_position, p_pos) <= r_sq:
			return false
	return true


func _on_menu_opened() -> void:
	if _build_controller != null and _build_controller.active:
		_build_controller.set_enabled(false)
	_sync_hud_visibility()
	refresh_all()


func _on_pause_opened() -> void:
	if _build_controller != null and _build_controller.active:
		_build_controller.set_enabled(false)
	_sync_hud_visibility()
	if _system_menus != null:
		_system_menus.refresh_pause_load_state()


func _on_world_crate_open_requested(crate: WorldLootCrate3D) -> void:
	if not _game_started or crate == null or not is_instance_valid(crate):
		return
	if _build_controller != null and _build_controller.active:
		return
	if _menu_router.has_open_window():
		return
	if _reticle_hud != null and _reticle_hud.is_radial_open():
		return
	if _panels_bridge.open_world_crate(crate, _community):
		_menu_router.open_window(&"inventory")


func _on_menu_closed() -> void:
	if _inventory_panel != null and not _menu_router.is_open(&"inventory"):
		if _inventory_panel.is_container_mode():
			_inventory_panel.set_container_mode(false)
		_panels_bridge.close_world_crate()
	_sync_hud_visibility()
	refresh_all()


func _sync_hud_visibility() -> void:
	var in_live_play: bool = _game_started and (_system_menus == null or not _system_menus.is_game_over_visible())
	var menu_open: bool = _menu_router != null and _menu_router.has_open_window()
	var build_active: bool = _build_controller != null and _build_controller.active
	var show_stash_prompt: bool = _stash_focused and (_base == null or not _base.has_active_interact_target())
	if _hud_overlay != null:
		_hud_overlay.sync_visibility(in_live_play, menu_open, show_stash_prompt, build_active)
	if _build_hud != null:
		_build_hud.set_gameplay_visible(in_live_play, menu_open, build_active)
	_sync_interact_suppression()


func _sync_interact_suppression() -> void:
	var menu_open: bool = _menu_router != null and _menu_router.has_open_window()
	var radial_open: bool = _reticle_hud != null and _reticle_hud.is_radial_open()
	var build_active: bool = _build_controller != null and _build_controller.active
	var global_blocked: bool = not _game_started or menu_open or radial_open or build_active
	var base_has_target: bool = _base != null and _base.has_active_interact_target()
	if _base != null:
		_base.interact_suppressed = global_blocked or _stash_focused
	if _base_stash_chest != null:
		_base_stash_chest.set_prompt_suppressed(global_blocked or (base_has_target and not _stash_focused))
	if _world_terrain != null:
		_world_terrain.set_interact_suppressed(global_blocked or _stash_focused or base_has_target)


func _is_looking_at_stash() -> bool:
	if not _game_started or _base_stash_chest == null or not _base_stash_chest.is_player_in_range():
		return false
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return _base == null or not _base.has_active_interact_target()
	var center: Vector2 = vp.get_visible_rect().size * 0.5
	var origin: Vector3 = cam.project_ray_origin(center)
	var dir: Vector3 = cam.project_ray_normal(center)
	var world_3d: World3D = cam.get_world_3d()
	if world_3d != null:
		var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
		if space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				origin,
				origin + dir * 4.2,
				EntityTags.MASK_ACTOR_MOVE_ENV
			)
			query.collide_with_areas = true
			var res: Dictionary = space_state.intersect_ray(query)
			if not res.is_empty():
				var collider: Variant = res.get("collider", null)
				if collider == _base_stash_chest:
					return true
				if collider is Node and _base != null and _base.has_active_interact_target():
					var cnode := collider as Node
					if cnode.has_meta(EntityTags.META_ENTITY_ID) or cnode.has_meta(EntityTags.META_STRUCTURE_REF):
						return false
	if _base != null and _base.has_active_interact_target():
		return false
	var chest_center: Vector3 = _base_stash_chest.global_position + Vector3(0.0, 0.35, 0.0)
	var to_chest: Vector3 = (chest_center - origin).normalized()
	return dir.normalized().dot(to_chest) >= 0.72


func _on_build_mode_changed(_is_active: bool) -> void:
	_sync_hud_visibility()
	if _build_hud != null and _build_controller != null:
		_build_hud.apply_snapshot(_build_controller.build_hud_snapshot())


func _on_build_state_updated(snapshot: Dictionary) -> void:
	if _build_hud != null:
		_build_hud.apply_snapshot(snapshot)


func _on_build_action_feedback(message: String, is_error: bool) -> void:
	if is_error and _hud_overlay != null:
		_hud_overlay.show_alert(message)


func _on_live_data_event_3(char_id: StringName, _b: int, _c: int, _d: int) -> void:
	if _game_started and _community != null and char_id == _community.roster.active_char_id:
		_push_hud_status()
	if _menu_router.has_open_window():
		refresh_all()


func _on_live_data_event_2(_a: StringName, _b: Dictionary) -> void:
	if _menu_router.has_open_window():
		refresh_all()


func _on_live_vitals_event(_a: StringName, _b: float, _c: float) -> void:
	if _menu_router.has_open_window():
		refresh_all()


func _on_character_died_permanently(_dead_id: StringName, _community_id: StringName) -> void:
	if _community.roster.get_alive_count() <= 0:
		if _build_controller != null and _build_controller.active:
			_build_controller.set_enabled(false)
		if _zombies != null:
			_zombies.set_hostility_enabled(false)
		if _save != null:
			_save.tracking_playtime = false
		_menu_router.gameplay_active = false
		_menu_router.close_all()
		if _system_menus != null:
			_system_menus.show_game_over()
		_sync_hud_visibility()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		refresh_all()


func _on_load_game_completed(_slot_name: String, success: bool, message: String) -> void:
	if _system_menus != null:
		_system_menus.handle_load_game_completed(success, message)


func _on_load_succeeded() -> void:
	_game_started = true
	if _build_controller != null and _build_controller.active:
		_build_controller.set_enabled(false)
	_menu_router.gameplay_active = true
	_menu_router.close_all()
	_sync_hud_visibility()
	if _save != null:
		_save.tracking_playtime = true
	if _zombies != null:
		_zombies.set_hostility_enabled(true)
	refresh_all()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_radial_companions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _community == null:
		return out
	for cid: StringName in _community.roster.companion_ids:
		var rec: Dictionary = _community.roster.members.get(cid, {})
		if rec.is_empty():
			continue
		out.append({
			"id": cid,
			"name": str(rec.get("name", "Compañero")),
			"order": _community.get_companion_order(cid),
		})
	return out


func _get_active_squad_order() -> StringName:
	if _community == null or _community.roster.companion_ids.is_empty():
		return EntityTags.ORDER_FOLLOW
	return _community.get_companion_order(_community.roster.companion_ids[0])


func _on_radial_system_action(action_id: StringName, payload: Variant) -> void:
	if not _game_started or _menu_router.has_open_window():
		return
	match action_id:
		&"open_inventory":
			_inventory_panel.set_container_mode(false)
			_menu_router.open_window(&"inventory")
		&"open_community":
			_menu_router.open_window(&"community")
		&"interact_stash":
			if _base_stash_chest != null and _base_stash_chest.is_player_in_range():
				_inventory_panel.set_container_mode(true)
				_menu_router.open_window(&"inventory")
		&"quick_save":
			if _save != null:
				_save.save_game("quicksave")
		&"switch_companion":
			var target_id := StringName(str(payload)) if payload != null else &""
			if target_id != &"":
				_community.switch_to_character(target_id)
			else:
				_community.quick_switch_companion()
		&"set_companion_order":
			var order_id := StringName(str(payload))
			if _community.roster.companion_ids.is_empty():
				EventBus.system_notification.emit("No tenés acompañantes en expedición")
			else:
				_community.set_companion_order(&"", order_id, true)
