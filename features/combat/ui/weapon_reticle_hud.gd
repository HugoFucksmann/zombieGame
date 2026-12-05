class_name WeaponReticleHud
extends CanvasLayer

## Orquestador del HUD minimalista y realista oscuro:
## conecta los eventos de combate/comunidad a `HudReticleCanvas`, `HudCompassBar`,
## `SquadPortraitRow`, `HudLoadoutPanel` y `HudBannerOverlay`.

var _vignette_rect: ColorRect
var _reticle_canvas: HudReticleCanvas
var _compass_bar: HudCompassBar
var _squad_row: SquadPortraitRow
var _loadout_panel: HudLoadoutPanel
var _banner_overlay: HudBannerOverlay

var _last_hp: float = -1.0
var _last_entity_id: StringName = &""
var _hit_vignette_alpha: float = 0.0
var _low_hp_intensity: float = 0.0
var _weapon_name_to_id: Dictionary = {} # String -> StringName
var _melee_count_by_char: Dictionary = {} # char_id -> int


func _ready() -> void:
	layer = 10
	_index_weapon_names()
	_build_hud_layers()
	_connect_events()
	sync_settings()


func sync_settings() -> void:
	if _loadout_panel != null:
		_loadout_panel.set_hints_visible(GameSettings.should_show_hud_hints())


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

	var bottom_left := HBoxContainer.new()
	bottom_left.theme = DarkThemeFactory.get_survival_theme()
	bottom_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bottom_left.offset_left = 22
	bottom_left.offset_top = -128
	bottom_left.offset_right = 580
	bottom_left.offset_bottom = -20
	bottom_left.add_theme_constant_override("separation", 16)
	bottom_left.alignment = BoxContainer.ALIGNMENT_BEGIN
	bottom_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_left)

	_squad_row = SquadPortraitRow.new()
	bottom_left.add_child(_squad_row)

	_loadout_panel = HudLoadoutPanel.new()
	bottom_left.add_child(_loadout_panel)

	_banner_overlay = HudBannerOverlay.new()
	add_child(_banner_overlay)


func bind_player(player: PlayerCombatController) -> void:
	if player == null:
		return
	if not player.hud_updated.is_connected(_on_combat_hud_updated):
		player.hud_updated.connect(_on_combat_hud_updated)
	if not player.stance_updated.is_connected(_on_player_stance_updated):
		player.stance_updated.connect(_on_player_stance_updated)
	player.emit_hud_now()


func _connect_events() -> void:
	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.damage_requested.connect(_on_damage_requested)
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
	EventBus.world_state_reset.connect(_on_world_state_reset)


func _exit_tree() -> void:
	if EventBus == null:
		return
	if EventBus.aim_state_changed.is_connected(_on_aim_state_changed):
		EventBus.aim_state_changed.disconnect(_on_aim_state_changed)
	if EventBus.damage_requested.is_connected(_on_damage_requested):
		EventBus.damage_requested.disconnect(_on_damage_requested)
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
	if EventBus.world_state_reset.is_connected(_on_world_state_reset):
		EventBus.world_state_reset.disconnect(_on_world_state_reset)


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
		needs_redraw = true
	if _reticle_canvas.is_reloading:
		_reticle_canvas.reload_spin += delta * 6.8
		needs_redraw = true
	if needs_redraw:
		_reticle_canvas.queue_redraw()


func _on_character_recruited(char_id: StringName, _community_id: StringName, skin_id: StringName) -> void:
	_squad_row.register_skin(char_id, skin_id)


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_squad_row.set_active(new_active_id)
	_refresh_melee_hint(new_active_id)


func _on_expedition_squad_changed(_community_id: StringName, active_id: StringName, companion_ids: Array[StringName]) -> void:
	_squad_row.set_squad(active_id, companion_ids)


func _on_companion_order_changed(char_id: StringName, order_id: StringName) -> void:
	_squad_row.set_order(char_id, order_id)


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


func _refresh_melee_hint(char_id: StringName) -> void:
	if _loadout_panel != null:
		_loadout_panel.set_melee_hint_visible(int(_melee_count_by_char.get(char_id, 1)) > 1)


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_melee_count_by_char.erase(dead_id)
	_squad_row.remove_character(dead_id)


func _on_world_state_reset() -> void:
	_melee_count_by_char.clear()
	_squad_row.clear_all()
	_last_hp = -1.0
	_last_entity_id = &""
	_hit_vignette_alpha = 0.0
	_low_hp_intensity = 0.0
	if _loadout_panel != null:
		_loadout_panel.set_melee_hint_visible(false)
	if _banner_overlay != null:
		_banner_overlay.reset()
	if _reticle_canvas != null:
		_reticle_canvas.is_aiming = false
		_reticle_canvas.is_reloading = false
		_reticle_canvas.hit_flash = 0.0
		_reticle_canvas.queue_redraw()


## True si el ID es el del personaje que controla el jugador (el que emite `hud_updated`);
## mientras no se conozca, se usa el personaje activo del retrato.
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
	# La mira es del personaje activo: los acompañantes también emiten este evento al apuntar
	# y no deben encender, apagar ni cambiar la mira del jugador.
	if not _is_player_entity(entity_id):
		return
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()
	if weapon_id != &"" and _loadout_panel != null:
		_loadout_panel.update_weapon_icons(weapon_id, &"")


## Marcador de impacto: solo cuando el golpe lo da el personaje activo (no los de acompañantes ni el daño recibido).
func _on_damage_requested(target_id: StringName, amount: float, source_id: StringName, _hit_pos: Vector3, _is_melee: bool, _weapon_id: StringName = &"") -> void:
	if amount <= 0.0 or target_id == source_id:
		return
	if source_id == &"" or not _is_player_entity(source_id):
		return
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
	_max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String
) -> void:
	if p_entity_id != _last_entity_id:
		_last_entity_id = p_entity_id
		_last_hp = hp
	elif _last_hp > hp + 0.5:
		_hit_vignette_alpha = 1.0
	_last_hp = hp
	var hp_ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	_low_hp_intensity = clampf((0.35 - hp_ratio) / 0.35, 0.0, 1.0)

	_squad_row.update_from_hud(p_entity_id, hp, max_hp)

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	var r_id: StringName = StringName(_weapon_name_to_id.get(ranged_name, &""))
	var m_id: StringName = StringName(_weapon_name_to_id.get(melee_name, &""))
	_loadout_panel.update_combat_readout(
		stamina, max_stamina, ammo, reserve_ammo, medkits, ranged_slot_count, reloading, r_id, m_id
	)


func _on_player_stance_updated(_p_entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
	if _loadout_panel != null:
		_loadout_panel.update_stance(is_crouching, flashlight_on, dodge_ready_ratio)
