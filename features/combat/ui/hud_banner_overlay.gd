class_name HudBannerOverlay
extends Control

## Capa superpuesta de banners temporales del HUD:
## - Feedback de golpes críticos melee (muerte instantánea, desmembramiento, derribo).
## - Notificaciones del sistema centradas arriba.

var _melee_event_panel: PanelContainer
var _melee_event_icon: TextureRect
var _melee_event_label: Label
var _melee_event_timer: float = 0.0
var _notify_panel: PanelContainer
var _notify_label: Label
var _notify_timer: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panels()


func _process(delta: float) -> void:
	if _melee_event_timer > 0.0:
		_melee_event_timer -= delta
		if _melee_event_timer <= 0.0 and _melee_event_panel != null:
			_melee_event_panel.visible = false
		elif _melee_event_panel != null:
			_melee_event_panel.modulate.a = clampf(_melee_event_timer / 0.35, 0.0, 1.0)
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0 and _notify_panel != null:
			_notify_panel.visible = false
		elif _notify_panel != null:
			_notify_panel.modulate.a = clampf(_notify_timer / 0.45, 0.0, 1.0)


func _build_panels() -> void:
	_melee_event_panel = PanelContainer.new()
	_melee_event_panel.theme = DarkThemeFactory.get_survival_theme()
	_melee_event_panel.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_panel.offset_left = -150
	_melee_event_panel.offset_top = 46
	_melee_event_panel.offset_right = 150
	_melee_event_panel.offset_bottom = 78
	_melee_event_panel.visible = false
	_melee_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.58, 0.52, 8)
	)
	add_child(_melee_event_panel)

	var melee_row := HBoxContainer.new()
	melee_row.alignment = BoxContainer.ALIGNMENT_CENTER
	melee_row.add_theme_constant_override("separation", 8)
	melee_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_child(melee_row)

	_melee_event_icon = TextureRect.new()
	_melee_event_icon.texture = UiIcons.get_icon(&"skull_danger", 28)
	_melee_event_icon.custom_minimum_size = Vector2(15.0, 15.0)
	_melee_event_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_event_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_event_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_melee_event_icon.modulate = UiPalette.HORROR_EMBER
	_melee_event_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	melee_row.add_child(_melee_event_icon)

	_melee_event_label = Label.new()
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.add_theme_font_size_override("font_size", 12)
	_melee_event_label.modulate = Color(1.0, 0.86, 0.44, 1.0)
	DarkThemeFactory.apply_text_outline(_melee_event_label, 2)
	melee_row.add_child(_melee_event_label)

	_notify_panel = PanelContainer.new()
	_notify_panel.theme = DarkThemeFactory.get_survival_theme()
	_notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notify_panel.offset_left = -240
	_notify_panel.offset_top = 42
	_notify_panel.offset_right = 240
	_notify_panel.offset_bottom = 74
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notify_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.76, UiPalette.BORDER_MAIN, 8)
	)
	add_child(_notify_panel)

	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.add_theme_font_size_override("font_size", 12)
	_notify_label.modulate = Color(0.96, 0.90, 0.66, 1.0)
	_notify_panel.add_child(_notify_label)


func show_melee_outcome(dismembered: bool, knocked_down: bool, instant_kill: bool) -> void:
	var tags: Array[String] = []
	if instant_kill:
		tags.append("EJECUCIÓN")
	if dismembered:
		tags.append("DESMEMBRADO")
	if knocked_down:
		tags.append("DERRIBADO")
	if tags.is_empty():
		return
	if _melee_event_icon != null:
		_melee_event_icon.modulate = UiPalette.STATUS_DANGER if instant_kill else UiPalette.HORROR_EMBER
	_melee_event_label.text = " · ".join(tags)
	_melee_event_panel.modulate.a = 1.0
	_melee_event_panel.visible = true
	_melee_event_timer = 1.1


func show_notification(message: String) -> void:
	_notify_label.text = message
	_notify_panel.modulate.a = 1.0
	_notify_panel.visible = true
	_notify_timer = 2.6


func reset() -> void:
	_melee_event_timer = 0.0
	_notify_timer = 0.0
	if _melee_event_panel != null:
		_melee_event_panel.visible = false
	if _notify_panel != null:
		_notify_panel.visible = false
