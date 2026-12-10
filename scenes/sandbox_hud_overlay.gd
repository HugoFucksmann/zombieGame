class_name SandboxHudOverlay
extends CanvasLayer

## Capa HUD minimalista de GameSandbox (`scenes/`).
## Barra de estado superior sin cajas pesadas (zona + personaje activo + hint único `[Q]`),
## aviso limpio de interacción con el alijo (`[E]`) y banner temporal de alertas.

var _reticle_hud: WeaponReticleHud
var _status_bar: HBoxContainer
var _status_accent: ColorRect
var _zone_icon: TextureRect
var _status_label: Label
var _xp_track: Control
var _xp_fill: ColorRect
var _points_group: HBoxContainer
var _points_label: Label
var _points_key_badge: Control
var _hud_hints_row: HBoxContainer
var _interact_prompt: PanelContainer
var _context_prompt: Label
const ALERT_FADE_IN_SEC: float = 0.14
const ALERT_TOTAL_SEC: float = 3.0

var _ui_alert_banner: PanelContainer
var _ui_alert_label: Label
var _ui_alert_timer: float = 0.0


func _init() -> void:
	layer = 16
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_reticle_hud: WeaponReticleHud) -> void:
	_reticle_hud = p_reticle_hud
	_build_status_bar()
	_build_interact_prompt()
	_build_context_prompt()
	_build_alert_banner()
	if not EventBus.interact_prompt_changed.is_connected(_on_interact_prompt_changed):
		EventBus.interact_prompt_changed.connect(_on_interact_prompt_changed)
	sync_settings()


func _process(delta: float) -> void:
	if _ui_alert_timer <= 0.0:
		return
	_ui_alert_timer -= delta
	if _ui_alert_banner == null:
		return
	if _ui_alert_timer <= 0.0:
		_ui_alert_banner.visible = false
		_ui_alert_banner.modulate.a = 1.0
	else:
		var elapsed: float = ALERT_TOTAL_SEC - _ui_alert_timer
		var in_a: float = clampf(elapsed / ALERT_FADE_IN_SEC, 0.0, 1.0)
		var out_a: float = clampf(_ui_alert_timer / 0.45, 0.0, 1.0)
		_ui_alert_banner.modulate.a = minf(in_a, out_a)


func update_status(
	active_name: String,
	active_lvl: int,
	in_base: bool,
	xp: int = 0,
	xp_to_next: int = 100,
	unspent_skill_pts: int = 0,
	unspent_stat_pts: int = 0,
	is_max_level: bool = false
) -> void:
	var accent_col: Color = UiPalette.STATUS_OK if in_base else UiPalette.ACCENT_CRIMSON
	if _status_accent != null:
		_status_accent.color = accent_col
	if _zone_icon != null:
		_zone_icon.texture = UiIcons.get_icon(&"action_home" if in_base else &"zone_wild", 28)
		_zone_icon.modulate = accent_col
		_zone_icon.tooltip_text = "En base" if in_base else "En zona"

	if _status_label != null:
		if is_max_level:
			_status_label.text = "%s · NV.%d MÁX" % [active_name.to_upper(), active_lvl]
		else:
			_status_label.text = "%s · NV.%d" % [active_name.to_upper(), active_lvl]

	if _xp_track != null and _xp_fill != null:
		_xp_track.visible = not is_max_level
		var ratio: float = clampf(float(xp) / float(maxi(1, xp_to_next)), 0.0, 1.0)
		_xp_fill.anchor_right = ratio

	if _points_group != null and _points_label != null:
		var sk: int = maxi(0, unspent_skill_pts)
		var st: int = maxi(0, unspent_stat_pts)
		var has_pts: bool = (sk + st) > 0
		_points_group.visible = has_pts
		if has_pts:
			var parts: Array[String] = []
			if sk > 0:
				parts.append("+%d ÁRB" % sk)
			if st > 0:
				parts.append("+%d STAT" % st)
			_points_label.text = " · ".join(parts)


func set_radial_context(
	companions: Array[Dictionary],
	active_order: StringName,
	stash_in_range: bool,
	in_base: bool
) -> void:
	if _reticle_hud != null:
		_reticle_hud.set_radial_context(companions, active_order, stash_in_range, in_base)


func sync_visibility(in_live_play: bool, menu_open: bool, stash_in_range: bool, build_mode_active: bool = false) -> void:
	if _status_bar != null:
		_status_bar.visible = in_live_play and not menu_open
	if _interact_prompt != null:
		_interact_prompt.visible = in_live_play and not menu_open and stash_in_range and not build_mode_active
	if _reticle_hud != null:
		_reticle_hud.visible = in_live_play and not menu_open
	sync_settings()


func sync_settings() -> void:
	var show_hints: bool = GameSettings.should_show_hud_hints()
	if _hud_hints_row != null:
		_hud_hints_row.visible = show_hints
	if _points_key_badge != null:
		_points_key_badge.visible = show_hints
	if _reticle_hud != null:
		_reticle_hud.sync_settings()


func show_alert(message: String) -> void:
	if _ui_alert_banner == null or _ui_alert_label == null:
		return
	var clean: String = message.strip_edges()
	if clean.is_empty():
		return
	_ui_alert_label.text = clean
	_ui_alert_banner.modulate.a = 0.0
	_ui_alert_banner.visible = true
	_ui_alert_timer = ALERT_TOTAL_SEC


func hide_alert() -> void:
	_ui_alert_timer = 0.0
	if _ui_alert_banner != null:
		_ui_alert_banner.visible = false
		_ui_alert_banner.modulate.a = 1.0


func _build_status_bar() -> void:
	_status_bar = HBoxContainer.new()
	_status_bar.theme = DarkThemeFactory.get_survival_theme()
	_status_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_status_bar.offset_left = 24
	_status_bar.offset_top = 16
	_status_bar.offset_right = 24
	_status_bar.offset_bottom = 36
	_status_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_status_bar.add_theme_constant_override("separation", 8)
	_status_bar.visible = false
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status_bar)

	_status_accent = ColorRect.new()
	_status_accent.color = UiPalette.STATUS_OK
	_status_accent.custom_minimum_size = Vector2(2.0, 16.0)
	_status_accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(_status_accent)

	_zone_icon = TextureRect.new()
	_zone_icon.texture = UiIcons.get_icon(&"action_home", 28)
	_zone_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_zone_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_zone_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_zone_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zone_icon.modulate = UiPalette.STATUS_OK
	_zone_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(_zone_icon)

	var name_xp_box := VBoxContainer.new()
	name_xp_box.add_theme_constant_override("separation", 2)
	name_xp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_xp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(name_xp_box)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
	DarkThemeFactory.apply_text_outline(_status_label, 3)
	_status_label.text = "—"
	name_xp_box.add_child(_status_label)

	_xp_track = Control.new()
	_xp_track.custom_minimum_size = Vector2(96.0, 2.0)
	_xp_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_xp_box.add_child(_xp_track)

	var xp_bg := ColorRect.new()
	xp_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	xp_bg.color = Color(1.0, 1.0, 1.0, 0.14)
	xp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_track.add_child(xp_bg)

	_xp_fill = ColorRect.new()
	_xp_fill.anchor_left = 0.0
	_xp_fill.anchor_top = 0.0
	_xp_fill.anchor_bottom = 1.0
	_xp_fill.anchor_right = 0.0
	_xp_fill.color = UiPalette.XP_BAR_FILL
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_track.add_child(_xp_fill)

	_points_group = HBoxContainer.new()
	_points_group.add_theme_constant_override("separation", 5)
	_points_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_points_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points_group.visible = false
	_status_bar.add_child(_points_group)

	var pts_div := ColorRect.new()
	pts_div.color = Color(1.0, 1.0, 1.0, 0.16)
	pts_div.custom_minimum_size = Vector2(1.0, 12.0)
	pts_div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pts_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points_group.add_child(pts_div)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 10)
	_points_label.add_theme_color_override("font_color", UiPalette.STATUS_WARN)
	DarkThemeFactory.apply_text_outline(_points_label, 2)
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points_group.add_child(_points_label)

	_points_key_badge = UiChrome.make_keycap_badge("C", 9)
	_points_group.add_child(_points_key_badge)

	_hud_hints_row = HBoxContainer.new()
	_hud_hints_row.add_theme_constant_override("separation", 8)
	_hud_hints_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(_hud_hints_row)

	var div := ColorRect.new()
	div.color = Color(1.0, 1.0, 1.0, 0.16)
	div.custom_minimum_size = Vector2(1.0, 12.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_hints_row.add_child(div)

	var wheel_hint := UiChrome.make_keycap_hint("Q", "Táctico")
	_hud_hints_row.add_child(wheel_hint)

	var build_hint := UiChrome.make_keycap_hint("B", "Construir")
	_hud_hints_row.add_child(build_hint)


func _build_interact_prompt() -> void:
	_interact_prompt = PanelContainer.new()
	_interact_prompt.theme = DarkThemeFactory.get_survival_theme()
	_interact_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_prompt.offset_left = 0
	_interact_prompt.offset_top = -126
	_interact_prompt.offset_right = 0
	_interact_prompt.offset_bottom = -96
	_interact_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_interact_prompt.visible = false
	_interact_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var prompt_sb := StyleBoxFlat.new()
	prompt_sb.bg_color = Color(0.048, 0.054, 0.064, 0.80)
	prompt_sb.border_color = UiPalette.HORROR_EMBER
	prompt_sb.border_width_left = 3
	prompt_sb.border_width_top = 0
	prompt_sb.border_width_right = 0
	prompt_sb.border_width_bottom = 0
	prompt_sb.content_margin_left = 10.0
	prompt_sb.content_margin_top = 5.0
	prompt_sb.content_margin_right = 12.0
	prompt_sb.content_margin_bottom = 5.0
	_interact_prompt.add_theme_stylebox_override("panel", prompt_sb)
	add_child(_interact_prompt)

	var chip: Dictionary = UiChrome.make_icon_key_chip(&"slot_stash", "E", "", 15.0)
	var row := chip["row"] as HBoxContainer
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var ico := chip["icon"] as TextureRect
	ico.modulate = Color(0.98, 0.86, 0.45, 1.0)
	var prompt_lbl := Label.new()
	prompt_lbl.text = "ALIJO"
	prompt_lbl.add_theme_font_size_override("font_size", 11)
	prompt_lbl.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
	DarkThemeFactory.apply_text_outline(prompt_lbl, 2)
	prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(prompt_lbl)
	_interact_prompt.add_child(row)


## Aviso contextual `[E] ...` de otros sistemas (traversal: escalera, trepar, saltar), publicado por `EventBus`.
func _build_context_prompt() -> void:
	_context_prompt = Label.new()
	_context_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_context_prompt.offset_left = -200.0
	_context_prompt.offset_right = 200.0
	_context_prompt.offset_top = -164.0
	_context_prompt.offset_bottom = -134.0
	_context_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_context_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_context_prompt.add_theme_font_size_override("font_size", 14)
	_context_prompt.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
	DarkThemeFactory.apply_text_outline(_context_prompt, 3)
	_context_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_context_prompt.visible = false
	add_child(_context_prompt)


func _on_interact_prompt_changed(_source: StringName, text: String) -> void:
	if _context_prompt == null:
		return
	_context_prompt.text = text
	_context_prompt.visible = text != ""


func _build_alert_banner() -> void:
	_ui_alert_banner = PanelContainer.new()
	_ui_alert_banner.theme = DarkThemeFactory.get_survival_theme()
	_ui_alert_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ui_alert_banner.offset_left = 0
	_ui_alert_banner.offset_top = 92
	_ui_alert_banner.offset_right = 0
	_ui_alert_banner.offset_bottom = 122
	_ui_alert_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ui_alert_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.visible = false

	var alert_sb := StyleBoxFlat.new()
	alert_sb.bg_color = Color(0.14, 0.045, 0.048, 0.88)
	alert_sb.border_color = UiPalette.ACCENT_CRIMSON
	alert_sb.border_width_left = 3
	alert_sb.border_width_top = 0
	alert_sb.border_width_right = 0
	alert_sb.border_width_bottom = 0
	alert_sb.content_margin_left = 12.0
	alert_sb.content_margin_top = 5.0
	alert_sb.content_margin_right = 14.0
	alert_sb.content_margin_bottom = 5.0
	_ui_alert_banner.add_theme_stylebox_override("panel", alert_sb)
	add_child(_ui_alert_banner)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.add_child(row)

	var warn_ico := TextureRect.new()
	warn_ico.texture = UiIcons.get_icon(&"zone_wild", 28)
	warn_ico.custom_minimum_size = Vector2(14.0, 14.0)
	warn_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	warn_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	warn_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	warn_ico.modulate = UiPalette.ACCENT_CRIMSON
	warn_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(warn_ico)

	_ui_alert_label = Label.new()
	_ui_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui_alert_label.add_theme_font_size_override("font_size", 12)
	_ui_alert_label.modulate = UiPalette.TEXT_TITLE
	row.add_child(_ui_alert_label)
