class_name HudBannerOverlay
extends Control

## Capa superpuesta minimalista de banners temporales del HUD:
## - Feedback breve de golpes críticos melee (muerte instantánea, desmembramiento, derribo).
## - Cola FIFO con desvanecimiento suave para notificaciones del sistema.

const MAX_NOTIFY_QUEUE: int = 4
const NOTIFY_FADE_IN_SEC: float = 0.14
const NOTIFY_HOLD_SEC: float = 2.15
const NOTIFY_FADE_OUT_SEC: float = 0.38
const MELEE_TOTAL_SEC: float = 1.10

var _melee_event_panel: PanelContainer
var _melee_event_icon: TextureRect
var _melee_event_label: Label
var _melee_event_timer: float = 0.0

var _notify_panel: PanelContainer
var _notify_label: Label
var _notify_elapsed: float = 0.0
var _notify_active: bool = false
var _notify_queue: Array[String] = []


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
			var elapsed_m: float = MELEE_TOTAL_SEC - _melee_event_timer
			var in_a: float = clampf(elapsed_m / 0.10, 0.0, 1.0)
			var out_a: float = clampf(_melee_event_timer / 0.35, 0.0, 1.0)
			_melee_event_panel.modulate.a = minf(in_a, out_a)

	if _notify_active and _notify_panel != null:
		_notify_elapsed += delta
		var total_dur: float = NOTIFY_FADE_IN_SEC + NOTIFY_HOLD_SEC + NOTIFY_FADE_OUT_SEC
		if _notify_elapsed >= total_dur:
			_notify_active = false
			_notify_panel.visible = false
			_advance_notify_queue()
		elif _notify_elapsed < NOTIFY_FADE_IN_SEC:
			_notify_panel.modulate.a = clampf(_notify_elapsed / NOTIFY_FADE_IN_SEC, 0.0, 1.0)
		elif _notify_elapsed > NOTIFY_FADE_IN_SEC + NOTIFY_HOLD_SEC:
			var rem: float = total_dur - _notify_elapsed
			_notify_panel.modulate.a = clampf(rem / NOTIFY_FADE_OUT_SEC, 0.0, 1.0)
		else:
			_notify_panel.modulate.a = 1.0


func _build_panels() -> void:
	_melee_event_panel = PanelContainer.new()
	_melee_event_panel.theme = DarkThemeFactory.get_survival_theme()
	_melee_event_panel.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_panel.offset_left = -140
	_melee_event_panel.offset_top = 48
	_melee_event_panel.offset_right = 140
	_melee_event_panel.offset_bottom = 76
	_melee_event_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_melee_event_panel.visible = false
	_melee_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_melee_event_panel)

	var melee_row := HBoxContainer.new()
	melee_row.alignment = BoxContainer.ALIGNMENT_CENTER
	melee_row.add_theme_constant_override("separation", 6)
	melee_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_child(melee_row)

	_melee_event_icon = TextureRect.new()
	_melee_event_icon.texture = UiIcons.get_icon(&"skull_danger", 28)
	_melee_event_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_melee_event_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_event_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_event_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_melee_event_icon.modulate = UiPalette.ACCENT_CRIMSON
	_melee_event_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	melee_row.add_child(_melee_event_icon)

	_melee_event_label = Label.new()
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.add_theme_font_size_override("font_size", 11)
	_melee_event_label.modulate = Color(0.98, 0.88, 0.72, 1.0)
	DarkThemeFactory.apply_text_outline(_melee_event_label, 3)
	melee_row.add_child(_melee_event_label)

	_notify_panel = PanelContainer.new()
	_notify_panel.theme = DarkThemeFactory.get_survival_theme()
	_notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notify_panel.offset_left = 0
	_notify_panel.offset_top = 58
	_notify_panel.offset_right = 0
	_notify_panel.offset_bottom = 86
	_notify_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var notif_sb := StyleBoxFlat.new()
	notif_sb.bg_color = Color(0.048, 0.054, 0.064, 0.84)
	notif_sb.border_color = UiPalette.ACCENT_CRIMSON
	notif_sb.border_width_left = 3
	notif_sb.border_width_top = 0
	notif_sb.border_width_right = 0
	notif_sb.border_width_bottom = 0
	notif_sb.content_margin_left = 12.0
	notif_sb.content_margin_top = 5.0
	notif_sb.content_margin_right = 14.0
	notif_sb.content_margin_bottom = 5.0
	_notify_panel.add_theme_stylebox_override("panel", notif_sb)
	add_child(_notify_panel)

	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.add_theme_font_size_override("font_size", 12)
	_notify_label.modulate = UiPalette.TEXT_TITLE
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
		_melee_event_icon.modulate = UiPalette.ACCENT_CRIMSON if instant_kill else UiPalette.HORROR_EMBER
	_melee_event_label.text = " · ".join(tags)
	_melee_event_panel.modulate.a = 0.0
	_melee_event_panel.visible = true
	_melee_event_timer = MELEE_TOTAL_SEC


func show_notification(message: String) -> void:
	var clean: String = message.strip_edges()
	if clean.is_empty():
		return
	if _notify_active and _notify_label != null and _notify_label.text == clean:
		_notify_elapsed = minf(_notify_elapsed, NOTIFY_FADE_IN_SEC)
		return
	if not _notify_queue.is_empty() and _notify_queue[_notify_queue.size() - 1] == clean:
		return
	if _notify_active:
		if _notify_queue.size() >= MAX_NOTIFY_QUEUE:
			_notify_queue.pop_front()
		_notify_queue.append(clean)
		return
	_present_notification(clean)


func _present_notification(clean: String) -> void:
	if _notify_label == null or _notify_panel == null:
		return
	_notify_label.text = clean
	_notify_panel.modulate.a = 0.0
	_notify_panel.visible = true
	_notify_elapsed = 0.0
	_notify_active = true


func _advance_notify_queue() -> void:
	if _notify_queue.is_empty():
		return
	var next_msg: String = _notify_queue.pop_front()
	_present_notification(next_msg)


func reset() -> void:
	_melee_event_timer = 0.0
	_notify_elapsed = 0.0
	_notify_active = false
	_notify_queue.clear()
	if _melee_event_panel != null:
		_melee_event_panel.visible = false
	if _notify_panel != null:
		_notify_panel.visible = false
