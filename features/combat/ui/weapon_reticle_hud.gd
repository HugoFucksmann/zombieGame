class_name WeaponReticleHud
extends CanvasLayer

## Orquestador del HUD minimalista PC y de la rueda radial táctica:
## - Superior centro: `HudCompassBar` + lectura compacta de día/hora/clima.
## - Inferior izquierda: `SquadPortraitRow` (retratos fijos) + barra segmentada de stamina.
## - Inferior derecha: `HudLoadoutPanel` (arma, munición, recarga y estado táctico compacto).
## - Centro: `HudReticleCanvas` (cero retícula hasta apuntar) + `HudRadialWheel` (`[Q]` / `Clic Med`).

signal radial_system_action_requested(action_id: StringName, payload: Variant)

var _vignette_rect: ColorRect
var _reticle_canvas: HudReticleCanvas
var _compass_bar: HudCompassBar
var _world_info_label: Label
var _squad_row: SquadPortraitRow
var _stamina_bar: UiSegmentedStatBar
var _loadout_panel: HudLoadoutPanel
var _banner_overlay: HudBannerOverlay
var _radial_wheel: HudRadialWheel

var _bound_player: PlayerCombatController
var _last_hp: float = -1.0
var _last_entity_id: StringName = &""
var _hit_vignette_alpha: float = 0.0
var _low_hp_intensity: float = 0.0
var _weapon_name_to_id: Dictionary = {} # String -> StringName
var _melee_count_by_char: Dictionary = {} # char_id -> int

var _last_player_hit_target: StringName = &""
var _last_player_hit_ms: int = -10000
var _last_player_shot_ms: int = -10000

var _has_world_state: bool = false
var _world_day: int = 1
var _world_hours: float = 17.5
var _world_phase: StringName = &"dusk"
var _world_weather: StringName = &"ground_mist"

# Contexto para la rueda radial
var _radial_companions: Array[Dictionary] = [] # [{"id": StringName, "name": String, "order": StringName}]
var _radial_active_order: StringName = EntityTags.ORDER_FOLLOW
var _radial_stash_in_range: bool = false
var _radial_in_base: bool = true
var _radial_mouse_prev: int = Input.MOUSE_MODE_CAPTURED
var _cached_medkits: int = 0
var _cached_flashlight: bool = true
var _cached_crouching: bool = false


func _ready() -> void:
	layer = 10
	_index_weapon_names()
	_build_hud_layers()
	_connect_events()
	visibility_changed.connect(_on_visibility_changed)
	sync_settings()


func sync_settings() -> void:
	if _loadout_panel != null:
		_loadout_panel.set_hints_visible(GameSettings.should_show_hud_hints())


func is_radial_open() -> bool:
	return _radial_wheel != null and _radial_wheel.is_open()


func close_radial_wheel() -> void:
	if _radial_wheel != null and _radial_wheel.is_open():
		_radial_wheel.close_wheel(false)


func set_radial_context(
	companions: Array[Dictionary],
	active_order: StringName,
	stash_in_range: bool,
	in_base: bool
) -> void:
	_radial_companions = companions.duplicate(true)
	_radial_active_order = active_order
	_radial_stash_in_range = stash_in_range
	_radial_in_base = in_base
	if is_radial_open():
		_refresh_radial_data()


func _on_visibility_changed() -> void:
	if not visible:
		close_radial_wheel()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _radial_wheel == null:
		return
	if not _radial_wheel.is_open() and event.is_action_pressed(InputActions.RADIAL_WHEEL):
		_refresh_radial_data()
	if _radial_wheel.handle_radial_input(event):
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
	for wid: StringName in GameDataCatalog.WEAPON_DISPLAY_NAMES.keys():
		var disp: String = str(GameDataCatalog.WEAPON_DISPLAY_NAMES[wid])
		if not _weapon_name_to_id.has(disp):
			_weapon_name_to_id[disp] = wid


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
	_compass_bar.offset_bottom = 34
	_compass_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_compass_bar)

	_world_info_label = Label.new()
	_world_info_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_world_info_label.offset_left = -165
	_world_info_label.offset_top = 36
	_world_info_label.offset_right = 165
	_world_info_label.offset_bottom = 52
	_world_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_world_info_label.add_theme_font_size_override("font_size", 11)
	_world_info_label.add_theme_color_override("font_color", UiPalette.TEXT_SECONDARY)
	DarkThemeFactory.apply_text_outline(_world_info_label, 3)
	_world_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_info_label.visible = false
	add_child(_world_info_label)

	# Inferior izquierda: Retratos del escuadrón (fijos) + barra minimalista de stamina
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

	var stam_ico := TextureRect.new()
	stam_ico.texture = UiIcons.get_icon(&"stat_stamina", 24)
	stam_ico.custom_minimum_size = Vector2(11.0, 11.0)
	stam_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stam_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stam_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stam_ico.modulate = UiPalette.STAMINA_BAR_FILL
	stam_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stam_row.add_child(stam_ico)

	_stamina_bar = UiSegmentedStatBar.new(0.0, 100.0, 100.0, UiPalette.STAMINA_BAR_FILL, 5)
	_stamina_bar.custom_minimum_size = Vector2(148.0, 6.0)
	_stamina_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stam_row.add_child(_stamina_bar)

	# Inferior derecha: Lectura limpia de arma y munición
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
	_radial_wheel.action_triggered.connect(_on_radial_action_triggered)
	_radial_wheel.open_state_changed.connect(_on_radial_open_state_changed)
	add_child(_radial_wheel)


func bind_player(player: PlayerCombatController) -> void:
	if player == null:
		return
	_bound_player = player
	if not player.hud_updated.is_connected(_on_combat_hud_updated):
		player.hud_updated.connect(_on_combat_hud_updated)
	if not player.stance_updated.is_connected(_on_player_stance_updated):
		player.stance_updated.connect(_on_player_stance_updated)
	player.emit_hud_now()


func _connect_events() -> void:
	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.shot_fired.connect(_on_shot_fired)
	EventBus.damage_requested.connect(_on_damage_requested)
	EventBus.mid_shot_hit.connect(_on_mid_shot_hit)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.system_notification.connect(_on_system_notification)

	EventBus.character_recruited.connect(_on_character_recruited)
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.expedition_squad_changed.connect(_on_expedition_squad_changed)
	EventBus.companion_order_changed.connect(_on_companion_order_changed)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)
	EventBus.world_time_updated.connect(_on_world_time_updated)
	EventBus.weather_changed.connect(_on_weather_changed)
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.aim_state_changed.is_connected(_on_aim_state_changed):
		EventBus.aim_state_changed.disconnect(_on_aim_state_changed)
	if EventBus.shot_fired.is_connected(_on_shot_fired):
		EventBus.shot_fired.disconnect(_on_shot_fired)
	if EventBus.damage_requested.is_connected(_on_damage_requested):
		EventBus.damage_requested.disconnect(_on_damage_requested)
	if EventBus.mid_shot_hit.is_connected(_on_mid_shot_hit):
		EventBus.mid_shot_hit.disconnect(_on_mid_shot_hit)
	if EventBus.hit_confirmed.is_connected(_on_hit_confirmed):
		EventBus.hit_confirmed.disconnect(_on_hit_confirmed)
	if EventBus.melee_outcome_triggered.is_connected(_on_melee_outcome_triggered):
		EventBus.melee_outcome_triggered.disconnect(_on_melee_outcome_triggered)
	if EventBus.system_notification.is_connected(_on_system_notification):
		EventBus.system_notification.disconnect(_on_system_notification)
	if EventBus.character_recruited.is_connected(_on_character_recruited):
		EventBus.character_recruited.disconnect(_on_character_recruited)
	if EventBus.character_switched.is_connected(_on_character_switched):
		EventBus.character_switched.disconnect(_on_character_switched)
	if EventBus.expedition_squad_changed.is_connected(_on_expedition_squad_changed):
		EventBus.expedition_squad_changed.disconnect(_on_expedition_squad_changed)
	if EventBus.companion_order_changed.is_connected(_on_companion_order_changed):
		EventBus.companion_order_changed.disconnect(_on_companion_order_changed)
	if EventBus.character_vitals_updated.is_connected(_on_character_vitals_updated):
		EventBus.character_vitals_updated.disconnect(_on_character_vitals_updated)
	if EventBus.character_weapons_sync.is_connected(_on_character_weapons_sync):
		EventBus.character_weapons_sync.disconnect(_on_character_weapons_sync)
	if EventBus.character_loadout_updated.is_connected(_on_character_loadout_updated):
		EventBus.character_loadout_updated.disconnect(_on_character_loadout_updated)
	if EventBus.character_died_permanently.is_connected(_on_character_died_permanently):
		EventBus.character_died_permanently.disconnect(_on_character_died_permanently)
	if EventBus.world_time_updated.is_connected(_on_world_time_updated):
		EventBus.world_time_updated.disconnect(_on_world_time_updated)
	if EventBus.weather_changed.is_connected(_on_weather_changed):
		EventBus.weather_changed.disconnect(_on_weather_changed)
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


func _on_radial_open_state_changed(open_now: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if open_now:
		_radial_mouse_prev = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _bound_player != null:
			_bound_player.suppress_combat_input_ms(100)
	else:
		if _bound_player != null:
			_bound_player.suppress_combat_input_ms(110)
		call_deferred("_restore_mouse_capture_deferred")


func _restore_mouse_capture_deferred() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if visible and not is_radial_open() and _radial_mouse_prev == Input.MOUSE_MODE_CAPTURED and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_radial_action_triggered(action_id: StringName, payload: Variant) -> void:
	match action_id:
		&"ranged_slot":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"ranged_slot", int(payload))
		&"melee_cycle":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"melee_cycle")
		&"reload":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"reload")
		&"use_medkit":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"use_medkit")
		&"toggle_flashlight":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"toggle_flashlight")
		&"toggle_crouch":
			if _bound_player != null:
				_bound_player.queue_radial_command(&"toggle_crouch")
		_:
			radial_system_action_requested.emit(action_id, payload)


func _refresh_radial_data() -> void:
	if _radial_wheel == null:
		return
	var arsenal: Dictionary = _bound_player.get_radial_arsenal_snapshot() if _bound_player != null else {}
	var ranged_list: Array = arsenal.get("ranged", []) as Array
	var medkits: int = int(arsenal.get("medkits", _cached_medkits))
	var light_on: bool = bool(arsenal.get("flashlight_on", _cached_flashlight))
	var crouch_on: bool = bool(arsenal.get("is_crouching", _cached_crouching))
	var melee_count: int = int(arsenal.get("melee_count", 1))
	var melee_id: StringName = StringName(str(arsenal.get("melee_id", &"")))
	var melee_name: String = str(arsenal.get("melee_name", "Cuerpo a cuerpo"))

	# Categoría 0: ARMAS
	var weapons_items: Array[Dictionary] = []
	for slot_v: Variant in ranged_list:
		var slot: Dictionary = slot_v as Dictionary
		var wid := StringName(str(slot.get("weapon_id", &"")))
		var ammo: int = int(slot.get("ammo", 0))
		var reserve: int = int(slot.get("reserve", 0))
		weapons_items.append({
			"id": &"ranged_slot",
			"payload": int(slot.get("slot_idx", 0)),
			"label": str(slot.get("name", "Arma")),
			"badge": "%d/%d" % [ammo, reserve],
			"icon": DarkThemeFactory.get_weapon_icon(wid),
			"icon_id": &"slot_ranged",
			"enabled": true,
			"active": bool(slot.get("active", false)),
		})
	weapons_items.append({
		"id": &"reload",
		"payload": 0,
		"label": "Recargar",
		"badge": "R",
		"icon_id": &"action_reset",
		"enabled": not ranged_list.is_empty(),
		"active": false,
	})
	if melee_count > 1:
		weapons_items.append({
			"id": &"melee_cycle",
			"payload": 0,
			"label": "Melee: %s" % melee_name,
			"badge": "V",
			"icon": DarkThemeFactory.get_weapon_icon(melee_id),
			"icon_id": &"slot_melee",
			"enabled": true,
			"active": false,
		})

	# Categoría 1: TÁCTICO
	var tactical_items: Array[Dictionary] = [
		{
			"id": &"use_medkit",
			"payload": 0,
			"label": "Botiquín",
			"badge": "×%d" % medkits,
			"icon_id": &"action_heal",
			"enabled": medkits > 0,
			"active": false,
		},
		{
			"id": &"toggle_flashlight",
			"payload": 0,
			"label": "Linterna",
			"badge": "ON" if light_on else "OFF",
			"icon_id": &"stance_flashlight",
			"enabled": true,
			"active": light_on,
		},
		{
			"id": &"toggle_crouch",
			"payload": 0,
			"label": "Sigilo",
			"badge": "ON" if crouch_on else "OFF",
			"icon_id": &"stance_crouch" if crouch_on else &"stance_stand",
			"enabled": true,
			"active": crouch_on,
		},
	]

	# Categoría 2: ESCUADRÓN
	var squad_items: Array[Dictionary] = [
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_FOLLOW,
			"label": "Seguir",
			"badge": "G",
			"icon_id": &"order_follow",
			"enabled": true,
			"active": _radial_active_order == EntityTags.ORDER_FOLLOW,
		},
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_HOLD,
			"label": "Mantener",
			"badge": "",
			"icon_id": &"order_hold",
			"enabled": true,
			"active": _radial_active_order == EntityTags.ORDER_HOLD,
		},
		{
			"id": &"set_companion_order",
			"payload": EntityTags.ORDER_STEALTH,
			"label": "Sigilo escuadrón",
			"badge": "",
			"icon_id": &"order_stealth",
			"enabled": true,
			"active": _radial_active_order == EntityTags.ORDER_STEALTH,
		},
	]
	if _radial_companions.is_empty():
		squad_items.append({
			"id": &"switch_companion",
			"payload": &"",
			"label": "Cambiar compañero",
			"badge": "F",
			"icon_id": &"switch_char",
			"enabled": false,
			"active": false,
		})
	else:
		for comp: Dictionary in _radial_companions:
			var cid := StringName(str(comp.get("id", &"")))
			var cname: String = str(comp.get("name", "Compañero"))
			squad_items.append({
				"id": &"switch_companion",
				"payload": cid,
				"label": "Controlar: %s" % cname,
				"badge": "F",
				"icon_id": &"switch_char",
				"enabled": true,
				"active": false,
			})

	# Categoría 3: SISTEMA / GESTIÓN
	var system_items: Array[Dictionary] = [
		{
			"id": &"open_inventory",
			"payload": 0,
			"label": "Inventario",
			"badge": "I",
			"icon_id": &"tab_inventory",
			"enabled": true,
			"active": false,
		},
		{
			"id": &"open_community",
			"payload": 0,
			"label": "Comunidad",
			"badge": "C",
			"icon_id": &"tab_community",
			"enabled": true,
			"active": false,
		},
		{
			"id": &"interact_stash",
			"payload": 0,
			"label": "Alijo de base",
			"badge": "E",
			"icon_id": &"slot_stash",
			"enabled": _radial_stash_in_range,
			"active": false,
		},
		{
			"id": &"quick_save",
			"payload": 0,
			"label": "Guardar rápido",
			"badge": "F5",
			"icon_id": &"action_save",
			"enabled": true,
			"active": false,
		},
	]

	var categories: Array[Dictionary] = [
		{"id": &"weapons", "title": "ARMAS", "icon_id": &"slot_ranged", "items": weapons_items},
		{"id": &"tactical", "title": "TÁCTICO", "icon_id": &"action_heal", "items": tactical_items},
		{"id": &"squad", "title": "ESCUADRÓN", "icon_id": &"tab_community", "items": squad_items},
		{"id": &"system", "title": "GESTIÓN", "icon_id": &"tab_inventory", "items": system_items},
	]
	_radial_wheel.set_categories_data(categories)


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and _compass_bar != null:
		var fwd: Vector3 = -cam.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			var ang: float = rad_to_deg(atan2(fwd.x, -fwd.z))
			_compass_bar.yaw_deg = fposmod(ang, 360.0)
			_compass_bar.queue_redraw()

	if _hit_vignette_alpha > 0.0:
		_hit_vignette_alpha = maxf(0.0, _hit_vignette_alpha - delta * 2.2)
	if _vignette_rect != null:
		var vig_mat := _vignette_rect.material as ShaderMaterial
		if vig_mat != null:
			vig_mat.set_shader_parameter("hit_intensity", _hit_vignette_alpha)
			vig_mat.set_shader_parameter("low_hp_intensity", _low_hp_intensity)

	var needs_redraw: bool = false
	if _reticle_canvas.hit_flash > 0.0:
		_reticle_canvas.hit_flash = maxf(0.0, _reticle_canvas.hit_flash - delta * 6.0)
		if _reticle_canvas.hit_flash <= 0.0:
			_reticle_canvas.hit_killed = false
		needs_redraw = true
	if _reticle_canvas.shot_bloom > 0.0:
		_reticle_canvas.shot_bloom = maxf(0.0, _reticle_canvas.shot_bloom - delta * 4.5)
		needs_redraw = true
	if _reticle_canvas.is_reloading:
		_reticle_canvas.reload_spin += delta * 6.8
		needs_redraw = true
	if needs_redraw:
		_reticle_canvas.queue_redraw()


func _on_world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int) -> void:
	_has_world_state = true
	_world_hours = time_of_day_hours
	_world_phase = phase_id
	_world_day = maxi(1, day_count)
	_refresh_world_info_label()


func _on_weather_changed(weather_id: StringName, _visibility_factor: float) -> void:
	_world_weather = weather_id
	if _has_world_state:
		_refresh_world_info_label()


func _refresh_world_info_label() -> void:
	if _world_info_label == null:
		return
	if not _has_world_state:
		_world_info_label.visible = false
		return
	var total_mins: int = int(floorf(fposmod(_world_hours, 24.0) * 60.0))
	var hh: int = total_mins / 60
	var mm: int = total_mins % 60
	var weather_lbl: String = _format_weather_label(_world_weather)
	_world_info_label.text = "D%d · %02d:%02d · %s" % [_world_day, hh, mm, weather_lbl]
	var phase_col := Color(0.82, 0.84, 0.82, 0.84)
	if _world_phase == &"night":
		phase_col = Color(0.68, 0.78, 0.92, 0.86)
	elif _world_phase == &"dawn" or _world_phase == &"dusk":
		phase_col = Color(0.88, 0.78, 0.68, 0.86)
	_world_info_label.add_theme_color_override("font_color", phase_col)
	_world_info_label.visible = true


static func _format_weather_label(weather_id: StringName) -> String:
	match weather_id:
		WorldAtmosphereConfigData.WEATHER_CLEAR_HAZE:
			return "Despejado"
		WorldAtmosphereConfigData.WEATHER_HEAVY_FOG:
			return "Niebla"
		_:
			return "Bruma"


func _on_character_recruited(char_id: StringName, _community_id: StringName, skin_id: StringName) -> void:
	_squad_row.register_skin(char_id, skin_id)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_squad_row.set_active(new_active_id)
	_refresh_melee_hint(new_active_id)


func _on_expedition_squad_changed(_community_id: StringName, active_id: StringName, companion_ids: Array[StringName]) -> void:
	_squad_row.set_squad(active_id, companion_ids)


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	_squad_row.set_order(char_id, order_id)
	_radial_active_order = order_id


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	_squad_row.set_vitals(char_id, current_hp, max_hp)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, _ranged_slot_idx: int = -1) -> void:
	if _is_active_or_unset(char_id):
		_loadout_panel.update_weapon_icons(ranged_id, melee_id, true)


func _on_character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary) -> void:
	if loadout_snapshot.has("melee_slot_weapon_ids"):
		var raw_melee: Variant = loadout_snapshot["melee_slot_weapon_ids"]
		if raw_melee is Array:
			_melee_count_by_char[char_id] = (raw_melee as Array).size()
	if _is_active_or_unset(char_id):
		var r_id: StringName = StringName(str(loadout_snapshot.get("equipped_ranged_id", &"")))
		var m_id: StringName = StringName(str(loadout_snapshot.get("equipped_melee_id", &"")))
		_loadout_panel.update_weapon_icons(r_id, m_id, true)
		_refresh_melee_hint(char_id)
		if is_radial_open():
			_refresh_radial_data()


func _refresh_melee_hint(char_id: StringName) -> void:
	if _loadout_panel != null:
		_loadout_panel.set_melee_hint_visible(int(_melee_count_by_char.get(char_id, 1)) > 1)


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_melee_count_by_char.erase(dead_id)
	_squad_row.remove_character(dead_id)


func _on_world_state_reset() -> void:
	close_radial_wheel()
	_melee_count_by_char.clear()
	_squad_row.clear_all()
	_radial_companions.clear()
	_radial_active_order = EntityTags.ORDER_FOLLOW
	_radial_stash_in_range = false
	_last_hp = -1.0
	_last_entity_id = &""
	_hit_vignette_alpha = 0.0
	_low_hp_intensity = 0.0
	_last_player_hit_target = &""
	_last_player_hit_ms = -10000
	_last_player_shot_ms = -10000
	_has_world_state = false
	_world_day = 1
	_world_hours = 17.5
	_world_phase = &"dusk"
	_world_weather = WorldAtmosphereConfigData.WEATHER_GROUND_MIST
	if _world_info_label != null:
		_world_info_label.visible = false
	if _loadout_panel != null:
		_loadout_panel.set_melee_hint_visible(false)
	if _banner_overlay != null:
		_banner_overlay.reset()
	if _reticle_canvas != null:
		_reticle_canvas.is_aiming = false
		_reticle_canvas.is_reloading = false
		_reticle_canvas.reload_progress = 0.0
		_reticle_canvas.shot_bloom = 0.0
		_reticle_canvas.hit_flash = 0.0
		_reticle_canvas.hit_killed = false
		_reticle_canvas.queue_redraw()


func _is_player_entity(entity_id: StringName) -> bool:
	if _last_entity_id != &"":
		return entity_id == _last_entity_id
	return _is_active_or_unset(entity_id)


func _is_active_or_unset(char_id: StringName) -> bool:
	var active: StringName = _squad_row.get_active_char_id()
	return active == &"" or char_id == active


func _on_system_notification(message: String) -> void:
	if _banner_overlay != null:
		_banner_overlay.show_notification(message)


func _on_aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int) -> void:
	if not _is_player_entity(entity_id):
		return
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()
	if weapon_id != &"" and _loadout_panel != null:
		_loadout_panel.update_weapon_icons(weapon_id, &"")


func _on_shot_fired(shooter_id: StringName, _origin: Vector3, _direction: Vector3, _weapon_id: StringName, _max_range: float, _damage: float) -> void:
	if shooter_id == &"" or not _is_player_entity(shooter_id):
		return
	_last_player_shot_ms = Time.get_ticks_msec()
	if _reticle_canvas != null:
		_reticle_canvas.shot_bloom = minf(1.0, _reticle_canvas.shot_bloom + 0.45)
		_reticle_canvas.queue_redraw()


func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, _hit_pos: Vector3, _is_melee: bool, _weapon_id: StringName = &"") -> void:
	if amount <= 0.0 or target_id == source_id:
		return
	if source_id == &"" or not _is_player_entity(source_id):
		return
	_last_player_hit_target = target_id
	_last_player_hit_ms = Time.get_ticks_msec()
	_reticle_canvas.hit_killed = false
	_reticle_canvas.hit_flash = 1.0
	_reticle_canvas.queue_redraw()


func _on_mid_shot_hit(shooter_id: StringName, _hit_pos: Vector3) -> void:
	if shooter_id == &"" or not _is_player_entity(shooter_id):
		return
	_reticle_canvas.hit_flash = 1.0
	_reticle_canvas.queue_redraw()


func _on_hit_confirmed(target_id: StringName, amount: float, killed: bool, _hit_pos: Vector3) -> void:
	if amount <= 0.0 or not killed:
		return
	var now_ms: int = Time.get_ticks_msec()
	var is_recent_target: bool = (target_id == _last_player_hit_target) and (now_ms - _last_player_hit_ms <= 100)
	var is_recent_shot: bool = (now_ms - _last_player_shot_ms <= 50)
	if is_recent_target or is_recent_shot:
		_reticle_canvas.hit_killed = true
		_reticle_canvas.hit_flash = 1.0
		_reticle_canvas.queue_redraw()


func _on_melee_outcome_triggered(_target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, _hit_pos: Vector3) -> void:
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
	if p_entity_id != _last_entity_id:
		_last_entity_id = p_entity_id
		_last_hp = hp
	elif _last_hp > hp + 0.5:
		_hit_vignette_alpha = 1.0
	_last_hp = hp
	_cached_medkits = medkits
	var hp_ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	_low_hp_intensity = clampf((0.35 - hp_ratio) / 0.35, 0.0, 1.0)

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
		stamina,
		max_stamina,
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
	_cached_crouching = is_crouching
	_cached_flashlight = flashlight_on
	if _loadout_panel != null:
		_loadout_panel.update_stance(is_crouching, flashlight_on, dodge_ready_ratio)
