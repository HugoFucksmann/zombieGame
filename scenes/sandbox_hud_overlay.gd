class_name SandboxHudOverlay
extends CanvasLayer

## Capa HUD ligera de GameSandbox (`scenes/`).
## Gestiona barra de estado superior (zona, personaje activo, hints), aviso de interacción
## con el alijo (`[E]`) y banner temporal de alertas con desvanecimiento suave.

var _reticle_hud: WeaponReticleHud
var _status_bar: PanelContainer
var _zone_icon: TextureRect
var _status_label: Label
var _hud_hints_row: HBoxContainer
var _interact_prompt: PanelContainer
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
	_build_alert_banner()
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


func update_status(active_name: String, active_lvl: int, in_base: bool) -> void:
	if _zone_icon != null:
		_zone_icon.texture = UiIcons.get_icon(&"action_home" if in_base else &"zone_wild", 28)
		_zone_icon.modulate = UiPalette.STATUS_OK if in_base else UiPalette.HORROR_EMBER
		_zone_icon.tooltip_text = "En base" if in_base else "En zona"

	if _status_label != null:
		_status_label.text = "%s · Nv.%d" % [active_name.to_upper(), active_lvl]


func sync_visibility(in_live_play: bool, menu_open: bool, stash_in_range: bool) -> void:
	if _status_bar != null:
		_status_bar.visible = in_live_play and not menu_open
	if _interact_prompt != null:
		_interact_prompt.visible = in_live_play and not menu_open and stash_in_range
	if _reticle_hud != null:
		_reticle_hud.visible = in_live_play and not menu_open
	sync_settings()


func sync_settings() -> void:
	if _hud_hints_row != null:
		_hud_hints_row.visible = GameSettings.should_show_hud_hints()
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
	_status_bar = PanelContainer.new()
	_status_bar.theme = DarkThemeFactory.get_survival_theme()
	_status_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_bar.offset_left = 18
	_status_bar.offset_top = 12
	_status_bar.offset_right = 18
	_status_bar.offset_bottom = 38
	_status_bar.grow_horizontal = Control.GROW_DIRECTION_END
	_status_bar.visible = false
	_status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.38, 0.28, 8)
	)
	add_child(_status_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_bar.add_child(row)

	_zone_icon = TextureRect.new()
	_zone_icon.texture = UiIcons.get_icon(&"action_home", 28)
	_zone_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_zone_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_zone_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_zone_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zone_icon.modulate = UiPalette.STATUS_OK
	_zone_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_zone_icon)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.modulate = UiPalette.TEXT_PRIMARY
	_status_label.text = "—"
	row.add_child(_status_label)

	_hud_hints_row = HBoxContainer.new()
	_hud_hints_row.add_theme_constant_override("separation", 10)
	_hud_hints_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_hud_hints_row)

	var div := ColorRect.new()
	div.color = UiPalette.TAB_DIVIDER
	div.custom_minimum_size = Vector2(1.0, 14.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_hints_row.add_child(div)

	var hint_specs: Array[Dictionary] = [
		{"icon": &"tab_inventory", "key": "I"},
		{"icon": &"tab_community", "key": "C"},
		{"icon": &"switch_char", "key": "F"},
		{"icon": &"order_follow", "key": "G"},
	]
	for spec: Dictionary in hint_specs:
		var chip: Dictionary = UiChrome.make_icon_key_chip(
			spec["icon"] as StringName,
			str(spec["key"]),
			"",
			13.0
		)
		_hud_hints_row.add_child(chip["row"] as Control)


func _build_interact_prompt() -> void:
	_interact_prompt = PanelContainer.new()
	_interact_prompt.theme = DarkThemeFactory.get_survival_theme()
	_interact_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_prompt.offset_left = 0
	_interact_prompt.offset_top = -132
	_interact_prompt.offset_right = 0
	_interact_prompt.offset_bottom = -98
	_interact_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_interact_prompt.visible = false
	_interact_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_prompt.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.52, 0.48, 8)
	)
	add_child(_interact_prompt)

	var chip: Dictionary = UiChrome.make_icon_key_chip(&"slot_stash", "E", "", 16.0)
	var row := chip["row"] as HBoxContainer
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	var ico := chip["icon"] as TextureRect
	ico.modulate = Color(0.98, 0.86, 0.45, 1.0)
	var prompt_lbl := Label.new()
	prompt_lbl.text = "Alijo"
	prompt_lbl.add_theme_font_size_override("font_size", 11)
	prompt_lbl.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
	DarkThemeFactory.apply_text_outline(prompt_lbl, 3)
	prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(prompt_lbl)
	_interact_prompt.add_child(row)
	_interact_prompt.add_child(UiCornerReticleFrame.new(5.0, UiPalette.HORROR_EMBER))


func _build_alert_banner() -> void:
	_ui_alert_banner = PanelContainer.new()
	_ui_alert_banner.theme = DarkThemeFactory.get_survival_theme()
	_ui_alert_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ui_alert_banner.offset_left = 0
	_ui_alert_banner.offset_top = 92
	_ui_alert_banner.offset_right = 0
	_ui_alert_banner.offset_bottom = 124
	_ui_alert_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ui_alert_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.visible = false
	_ui_alert_banner.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_alert_panel_style(8, true)
	)
	add_child(_ui_alert_banner)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_alert_banner.add_child(row)

	var warn_ico := TextureRect.new()
	warn_ico.texture = UiIcons.get_icon(&"zone_wild", 28)
	warn_ico.custom_minimum_size = Vector2(15.0, 15.0)
	warn_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	warn_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	warn_ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	warn_ico.modulate = UiPalette.HORROR_EMBER
	warn_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(warn_ico)

	_ui_alert_label = Label.new()
	_ui_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui_alert_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui_alert_label.add_theme_font_size_override("font_size", 12)
	_ui_alert_label.modulate = Color(0.98, 0.86, 0.82, 1.0)
	row.add_child(_ui_alert_label)
