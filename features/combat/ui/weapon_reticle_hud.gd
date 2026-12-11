class_name WeaponReticleHud
extends CanvasLayer

## Orquestador minimalista del HUD PC y de la rueda radial táctica:
## - Superior centro: `HudCompassBar` + `HudWorldClockLabel`.
## - Inferior izquierda: `SquadPortraitRow` + barra segmentada de stamina.
## - Inferior derecha: `HudLoadoutPanel`.
## - Centro: `HudReticleCanvas`, `HudBannerOverlay` y `HudRadialWheel` (vía `HudRadialBridge`).
## - Estado de feedback de impacto/viñeta delegado en `HudFeedbackLogic`.

signal radial_system_action_requested(action_id: StringName, payload: Variant)

var _vignette_rect: ColorRect
var _reticle_canvas: HudReticleCanvas
var _compass_bar: HudCompassBar
var _world_clock: HudWorldClockLabel
var _squad_row: SquadPortraitRow
var _stamina_bar: UiSegmentedStatBar
var _loadout_panel: HudLoadoutPanel
var _banner_overlay: HudBannerOverlay
var _radial_wheel: HudRadialWheel

var _radial_bridge: HudRadialBridge = HudRadialBridge.new()
var _feedback: HudFeedbackLogic = HudFeedbackLogic.new()
var _bound_events: Array[Array] = []
var _weapon_name_to_id: Dictionary = {} # String -> StringName
var _player_node: Node3D
var _base_placed: bool = false
var _base_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	layer = 10
	_index_weapon_names()
	_build_hud_layers()
	_bound_events = SignalBinder.bind(_get_event_bindings())
	visibility_changed.connect(_on_visibility_changed)
	sync_settings()


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func sync_settings() -> void:
	if _loadout_panel != null:
		_loadout_panel.set_hints_visible(GameSettings.should_show_hud_hints())


func is_radial_open() -> bool:
	return _radial_bridge.is_open()


func close_radial_wheel() -> void:
	_radial_bridge.close()


func set_radial_context(
	companions: Array[Dictionary],
	active_order: StringName,
	stash_in_range: bool,
	_in_base: bool
) -> void:
	_radial_bridge.set_context(companions, active_order, stash_in_range)


func bind_player(player: PlayerCombatController) -> void:
	if player == null:
		return
	_player_node = player
	_radial_bridge.bind_player(player)
	if not player.hud_updated.is_connected(_on_combat_hud_updated):
		player.hud_updated.connect(_on_combat_hud_updated)
	if not player.stance_updated.is_connected(_on_player_stance_updated):
		player.stance_updated.connect(_on_player_stance_updated)
	player.emit_hud_now()


func _on_visibility_changed() -> void:
	if not visible:
		close_radial_wheel()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _radial_bridge.handle_input(event):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _index_weapon_names() -> void:
	for rw: RangedWeaponData in GameDataCatalog.load_ranged_weapons():
		if not rw.display_name.is_empty():
			_weapon_name_to_id[rw.display_name] = rw.weapon_id
	for mw: MeleeWeaponData in GameDataCatalog.load_melee_weapons():
		if not mw.display_name.is_empty():
			_weapon_name_to_id[mw.display_name] = mw.weapon_id


func _build_hud_layers() -> void:
	_vignette_rect = ColorRect.new()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.material = UiShaders.make_damage_vignette_material()
	add_child(_vignette_rect)

	_reticle_canvas = HudReticleCanvas.new()
	_reticle_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle_canvas)

	_compass_bar = HudCompassBar.new()
	_compass_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass_bar.offset_left = -165
	_compass_bar.offset_top = 10
	_compass_bar.offset_right = 165
	_compass_bar.offset_bottom = 38
	_compass_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_compass_bar)

	_world_clock = HudWorldClockLabel.new()
	_world_clock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_world_clock.offset_left = -230
	_world_clock.offset_top = 40
	_world_clock.offset_right = 230
	_world_clock.offset_bottom = 58
	add_child(_world_clock)

	var bottom_left := VBoxContainer.new()
	bottom_left.theme = DarkThemeFactory.get_survival_theme()
	bottom_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.offset_left = 24
	bottom_left.offset_top = -132
	bottom_left.offset_right = 420
	bottom_left.offset_bottom = -20
	bottom_left.alignment = BoxContainer.ALIGNMENT_END
	bottom_left.add_theme_constant_override("separation", 6)
	bottom_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_left)

	_squad_row = SquadPortraitRow.new()
	bottom_left.add_child(_squad_row)

	var stam_row := HBoxContainer.new()
	stam_row.add_theme_constant_override("separation", 6)
	stam_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_left.add_child(stam_row)

	stam_row.add_child(CombatHudFactory.make_icon_rect(
		Vector2(11.0, 11.0), UiIcons.get_icon(&"stat_stamina", 24), UiPalette.STAMINA_BAR_FILL
	))

	_stamina_bar = UiSegmentedStatBar.new(0.0, 100.0, 100.0, UiPalette.STAMINA_BAR_FILL, 5)
	_stamina_bar.custom_minimum_size = Vector2(148.0, 6.0)
	_stamina_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stam_row.add_child(_stamina_bar)

	var bottom_right := Control.new()
	bottom_right.theme = DarkThemeFactory.get_survival_theme()
	bottom_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom_right.offset_left = -360
	bottom_right.offset_top = -116
	bottom_right.offset_right = -24
	bottom_right.offset_bottom = -20
	bottom_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_right)

	_loadout_panel = HudLoadoutPanel.new()
	_loadout_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_loadout_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_loadout_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_right.add_child(_loadout_panel)

	_banner_overlay = HudBannerOverlay.new()
	add_child(_banner_overlay)

	_radial_wheel = HudRadialWheel.new()
	add_child(_radial_wheel)
	_radial_bridge.setup(self, _radial_wheel)
	_radial_bridge.system_action_requested.connect(func(action_id: StringName, payload: Variant) -> void:
		radial_system_action_requested.emit(action_id, payload)
	)


func _get_event_bindings() -> Array[Array]:
	return [
		[EventBus.aim_state_changed, _on_aim_state_changed],
		[EventBus.aim_cursor_moved, _on_aim_cursor_moved],
		[EventBus.shot_fired, _on_shot_fired],
		[EventBus.damage_requested, _on_damage_requested],
		[EventBus.mid_shot_hit, _on_mid_shot_hit],
		[EventBus.hit_confirmed, _on_hit_confirmed],
		[EventBus.headshot_confirmed, _on_headshot_confirmed],
		[EventBus.melee_outcome_confirmed, _on_melee_outcome_confirmed],
		[EventBus.system_notification, _on_system_notification],
		[EventBus.character_recruited, _on_character_recruited],
		[EventBus.character_switched, _on_character_switched],
		[EventBus.expedition_squad_changed, _on_expedition_squad_changed],
		[EventBus.companion_order_changed, _on_companion_order_changed],
		[EventBus.character_vitals_updated, _on_character_vitals_updated],
		[EventBus.character_weapons_sync, _on_character_weapons_sync],
		[EventBus.character_loadout_updated, _on_character_loadout_updated],
		[EventBus.character_died_permanently, _on_character_died_permanently],
		[EventBus.world_time_updated, _on_world_time_updated],
		[EventBus.weather_changed, _on_weather_changed],
		[EventBus.world_region_changed, _on_world_region_changed],
		[EventBus.base_zone_changed, _on_base_zone_changed],
		[EventBus.base_structure_damaged, _on_base_structure_damaged],
		[EventBus.base_structure_destroyed, _on_base_structure_destroyed],
		[EventBus.horde_proximity_updated, _on_horde_proximity_updated],
		[EventBus.world_state_reset, _on_world_state_reset],
	]


var _last_compass_yaw: float = -999.0
var _last_vig_hit: float = -1.0
var _last_vig_hp: float = -1.0
var _last_vig_horde: float = -1.0


func _process(delta: float) -> void:
	if not visible:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if _compass_bar != null:
		if cam != null:
			var fwd: Vector3 = -cam.global_basis.z
			fwd.y = 0.0
			if fwd.length_squared() > 0.001:
				var next_yaw: float = fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
				if absf(next_yaw - _last_compass_yaw) > 0.12:
					_last_compass_yaw = next_yaw
					_compass_bar.yaw_deg = next_yaw
					_compass_bar.queue_redraw()
		_sync_compass_base_beacon(cam)

	var is_reloading: bool = _reticle_canvas != null and _reticle_canvas.is_reloading
	var reticle_dirty: bool = _feedback.step(delta, is_reloading)
	_sync_vignette_shader()
	if reticle_dirty:
		_sync_reticle_feedback()


func _sync_vignette_shader() -> void:
	if _vignette_rect == null:
		return
	var vig_mat := _vignette_rect.material as ShaderMaterial
	if vig_mat == null:
		return
	if absf(_feedback.hit_vignette_alpha - _last_vig_hit) > 0.002:
		_last_vig_hit = _feedback.hit_vignette_alpha
		vig_mat.set_shader_parameter("hit_intensity", _last_vig_hit)
	if absf(_feedback.low_hp_intensity - _last_vig_hp) > 0.002:
		_last_vig_hp = _feedback.low_hp_intensity
		vig_mat.set_shader_parameter("low_hp_intensity", _last_vig_hp)
	if absf(_feedback.horde_intensity - _last_vig_horde) > 0.002:
		_last_vig_horde = _feedback.horde_intensity
		vig_mat.set_shader_parameter("horde_intensity", _last_vig_horde)


func _sync_reticle_feedback() -> void:
	if _reticle_canvas == null:
		return
	_reticle_canvas.hit_flash = _feedback.hit_flash
	_reticle_canvas.hit_killed = _feedback.hit_killed
	_reticle_canvas.hit_headshot = _feedback.hit_headshot
	_reticle_canvas.shot_bloom = _feedback.shot_bloom
	_reticle_canvas.reload_spin = _feedback.reload_spin
	_reticle_canvas.queue_redraw()


func _sync_compass_base_beacon(cam: Camera3D) -> void:
	if _compass_bar == null:
		return
	if not _base_placed:
		_compass_bar.set_base_beacon(false)
		return
	var ref_pos: Vector3 = Vector3.ZERO
	if _player_node != null and is_instance_valid(_player_node):
		ref_pos = _player_node.global_position
	elif cam != null:
		ref_pos = cam.global_position
	var dx: float = _base_pos.x - ref_pos.x
	var dz: float = _base_pos.z - ref_pos.z
	var dist_sq: float = dx * dx + dz * dz
	var dist: float = sqrt(dist_sq)
	var bearing: float = fposmod(rad_to_deg(atan2(dx, -dz)), 360.0) if dist_sq > 0.01 else _compass_bar.yaw_deg
	_compass_bar.set_base_beacon(true, bearing, dist)


func _on_world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int) -> void:
	if _world_clock != null:
		_world_clock.update_time(time_of_day_hours, phase_id, day_count)


func _on_weather_changed(weather_id: StringName, _visibility_factor: float) -> void:
	if _world_clock != null:
		_world_clock.update_weather(weather_id)


func _on_world_region_changed(zone_id: StringName, danger_tier: int) -> void:
	if _world_clock != null:
		_world_clock.update_region(zone_id, danger_tier)


func _on_base_zone_changed(placed: bool, p_base_pos: Vector3, _safe_radius_m: float) -> void:
	_base_placed = placed
	_base_pos = p_base_pos if placed else Vector3.ZERO
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	_sync_compass_base_beacon(cam)


func _on_base_structure_damaged(_structure_id: StringName, _current_hp: float, _max_hp: float, source_id: StringName = &"") -> void:
	var msg: String = _feedback.evaluate_base_damage_alert(source_id, Time.get_ticks_msec())
	if not msg.is_empty() and _banner_overlay != null:
		_banner_overlay.show_notification(msg)


func _on_base_structure_destroyed(_structure_id: StringName, piece_id: StringName, _cell: Vector2i, _level: int, source_id: StringName = &"") -> void:
	var msg: String = _feedback.evaluate_base_destroyed_alert(piece_id, source_id, Time.get_ticks_msec())
	if not msg.is_empty() and _banner_overlay != null:
		_banner_overlay.show_notification(msg)


func _on_horde_proximity_updated(intensity: float) -> void:
	_feedback.record_horde_proximity(intensity)


func _on_character_recruited(char_id: StringName, _community_id: StringName, skin_id: StringName) -> void:
	_squad_row.register_skin(char_id, skin_id)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_squad_row.set_active(new_active_id)


func _on_expedition_squad_changed(_community_id: StringName, active_id: StringName, companion_ids: Array[StringName]) -> void:
	_squad_row.set_squad(active_id, companion_ids)


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	_squad_row.set_order(char_id, order_id)
	_radial_bridge.set_active_order(order_id)


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	_squad_row.set_vitals(char_id, current_hp, max_hp)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, _ranged_slot_idx: int = -1) -> void:
	if _is_active_or_unset(char_id):
		_loadout_panel.update_weapon_icons(ranged_id, melee_id, true)


func _on_character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary) -> void:
	if _is_active_or_unset(char_id):
		var r_id: StringName = StringName(str(loadout_snapshot.get("equipped_ranged_id", &"")))
		var m_id: StringName = StringName(str(loadout_snapshot.get("equipped_melee_id", &"")))
		_loadout_panel.update_weapon_icons(r_id, m_id, true)
		if is_radial_open():
			_radial_bridge.refresh()


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_squad_row.remove_character(dead_id)


func _on_world_state_reset() -> void:
	_radial_bridge.reset()
	_squad_row.clear_all()
	_feedback.reset()
	_base_placed = false
	_base_pos = Vector3.ZERO
	if _compass_bar != null:
		_compass_bar.set_base_beacon(false)
	if _world_clock != null:
		_world_clock.reset()
	if _banner_overlay != null:
		_banner_overlay.reset()
	if _reticle_canvas != null:
		_reticle_canvas.is_aiming = false
		_reticle_canvas.is_reloading = false
		_reticle_canvas.reload_progress = 0.0
		_sync_reticle_feedback()
	_sync_vignette_shader()


func _is_active_or_unset(char_id: StringName) -> bool:
	var active: StringName = _squad_row.get_active_char_id()
	return active == &"" or char_id == active


func _on_system_notification(message: String) -> void:
	if _banner_overlay != null:
		_banner_overlay.show_notification(message)


func _on_aim_cursor_moved(pos: Vector2) -> void:
	_reticle_canvas.cursor_pos = pos
	_reticle_canvas.queue_redraw()


func _on_aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int) -> void:
	if not _feedback.is_player_entity(entity_id, _squad_row.get_active_char_id()):
		return
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()
	if weapon_id != &"" and _loadout_panel != null:
		_loadout_panel.update_weapon_icons(weapon_id, &"")


func _on_shot_fired(shooter_id: StringName, _origin: Vector3, _direction: Vector3, _weapon_id: StringName, _max_range: float, _damage: float, _remaining_hits: int = 1) -> void:
	if _feedback.record_shot(shooter_id, Time.get_ticks_msec(), _squad_row.get_active_char_id()):
		_sync_reticle_feedback()


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, _hit_pos: Vector3, _is_melee: bool, _weapon_id: StringName = &"") -> void:
	if _feedback.record_damage(target_id, amount, source_id, Time.get_ticks_msec(), _squad_row.get_active_char_id()):
		_sync_reticle_feedback()


func _on_mid_shot_hit(shooter_id: StringName, _hit_pos: Vector3) -> void:
	if _feedback.record_mid_hit(shooter_id, _squad_row.get_active_char_id()):
		_sync_reticle_feedback()


func _on_hit_confirmed(target_id: StringName, amount: float, killed: bool, _hit_pos: Vector3) -> void:
	if _feedback.record_kill_confirmed(target_id, amount, killed, Time.get_ticks_msec()):
		_sync_reticle_feedback()


func _on_headshot_confirmed(shooter_id: StringName, _target_id: StringName, _hit_pos: Vector3) -> void:
	if _feedback.record_headshot(shooter_id, Time.get_ticks_msec(), _squad_row.get_active_char_id()):
		_sync_reticle_feedback()


func _on_melee_outcome_confirmed(attacker_id: StringName, _target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, _hit_pos: Vector3) -> void:
	if attacker_id == &"" or not _feedback.is_player_entity(attacker_id, _squad_row.get_active_char_id()):
		return
	if _banner_overlay != null:
		_banner_overlay.show_melee_outcome(dismembered, knocked_down, instant_kill)


func _on_combat_hud_updated(
	p_entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String,
	reload_progress: float = 0.0,
	active_ranged_slot: int = 0
) -> void:
	_feedback.record_vitals(p_entity_id, hp, max_hp)
	_radial_bridge.cached_medkits = medkits

	_squad_row.update_from_hud(p_entity_id, hp, max_hp)
	if _stamina_bar != null:
		_stamina_bar.set_values(0.0, maxf(1.0, max_stamina), stamina, UiPalette.STAMINA_BAR_FILL, 5)

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reload_progress = reload_progress
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	var r_id: StringName = StringName(_weapon_name_to_id.get(ranged_name, &""))
	var m_id: StringName = StringName(_weapon_name_to_id.get(melee_name, &""))
	_loadout_panel.update_combat_readout(
		ammo,
		reserve_ammo,
		medkits,
		ranged_slot_count,
		reloading,
		r_id,
		m_id,
		max_ammo,
		reload_progress,
		active_ranged_slot
	)


func _on_player_stance_updated(_p_entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
	_radial_bridge.cached_crouching = is_crouching
	_radial_bridge.cached_flashlight = flashlight_on
	if _loadout_panel != null:
		_loadout_panel.update_stance(is_crouching, flashlight_on, dodge_ready_ratio)
