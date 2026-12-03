class_name HudBannerOverlay
extends Control

## Capa superpuesta de banners temporales del HUD:
## - Feedback de golpes críticos melee (muerte instantánea, desmembramiento, derribo).
## - Notificaciones del sistema centradas arriba.

var _melee_event_panel: PanelContainer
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
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0 and _notify_panel != null:
			_notify_panel.visible = false


func _build_panels() -> void:
	_melee_event_panel = PanelContainer.new()
	_melee_event_panel.theme = DarkThemeFactory.get_survival_theme()
	_melee_event_panel.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_panel.offset_left = -165
	_melee_event_panel.offset_top = 42
	_melee_event_panel.offset_right = 165
	_melee_event_panel.offset_bottom = 76
	_melee_event_panel.visible = false
	_melee_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(6, Color(1.0, 0.86, 0.72, 0.94))
	)
	add_child(_melee_event_panel)

	_melee_event_label = Label.new()
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.add_theme_font_size_override("font_size", 14)
	_melee_event_label.modulate = Color(1.0, 0.84, 0.36, 1.0)
	_melee_event_panel.add_child(_melee_event_label)

	_notify_panel = PanelContainer.new()
	_notify_panel.theme = DarkThemeFactory.get_survival_theme()
	_notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notify_panel.offset_left = -260
	_notify_panel.offset_top = 44
	_notify_panel.offset_right = 260
	_notify_panel.offset_bottom = 78
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notify_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(8, Color(0.94, 0.92, 0.86, 0.94))
	)
	add_child(_notify_panel)

	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.add_theme_font_size_override("font_size", 13)
	_notify_label.modulate = Color(0.96, 0.90, 0.66, 1.0)
	_notify_panel.add_child(_notify_label)


func show_melee_outcome(dismembered: bool, knocked_down: bool, instant_kill: bool) -> void:
	var tags: Array[String] = []
	if instant_kill:
		tags.append("¡MUERTE INSTANTÁNEA!")
	if dismembered:
		tags.append("¡DESMEMBRADO!")
	if knocked_down:
		tags.append("¡DERRIBADO!")
	if tags.is_empty():
		return
	_melee_event_label.text = " ".join(tags)
	_melee_event_panel.visible = true
	_melee_event_timer = 1.1


func show_notification(message: String) -> void:
	_notify_label.text = message
	_notify_panel.visible = true
	_notify_timer = 2.6


func reset() -> void:
	_melee_event_timer = 0.0
	_notify_timer = 0.0
	if _melee_event_panel != null:
		_melee_event_panel.visible = false
	if _notify_panel != null:
		_notify_panel.visible = false
