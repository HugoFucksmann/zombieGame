class_name GameOverPanel
extends Control

## Pantalla modal horror AA de fin de partida cuando toda la comunidad muere permanentemente.
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal load_save_requested()
signal retry_requested()
signal main_menu_requested()

var _load_error_label: Label
var _load_last_btn: UiChrome.HorrorMenuButton


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_screen_backdrop_style(UiPalette.BG_CRIMSON_TOP, UiPalette.BG_CRIMSON_EDGE)
	)
	add_child(bg)

	# Viñeta carmesí intensa + niebla + grano
	add_child(UiChrome.make_horror_atmosphere_layer(0.76, 0.88))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(400.0, 0.0)
	card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_dark_glass_style(0.84, Color(0.68, 0.20, 0.18, 0.72), 26)
	)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var skull := TextureRect.new()
	var vec_skull: Texture2D = UiIcons.get_icon(&"skull_danger", 64)
	skull.texture = vec_skull if vec_skull != null else DarkThemeFactory.get_item_icon(&"skull")
	skull.custom_minimum_size = Vector2(52.0, 52.0)
	skull.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skull.modulate = UiPalette.HORROR_BLOOD
	vbox.add_child(skull)

	var title := Label.new()
	title.text = "COMUNIDAD EXTINTA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = UiPalette.STATUS_DANGER
	DarkThemeFactory.apply_text_outline(title, 2)
	vbox.add_child(title)

	var rule := ColorRect.new()
	rule.color = Color(0.76, 0.22, 0.20, 0.45)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)

	_load_error_label = Label.new()
	_load_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_load_error_label.add_theme_font_size_override("font_size", 11)
	_load_error_label.modulate = UiPalette.STATUS_DANGER
	_load_error_label.visible = false
	vbox.add_child(_load_error_label)

	_load_last_btn = UiChrome.HorrorMenuButton.new("CARGAR", &"action_load", false, "F9", 44.0)
	_load_last_btn.visible = false
	_load_last_btn.pressed.connect(func() -> void: load_save_requested.emit())
	vbox.add_child(_load_last_btn)

	var retry_btn := UiChrome.HorrorMenuButton.new("REINICIAR", &"action_restart", true, "", 46.0)
	retry_btn.pressed.connect(func() -> void: retry_requested.emit())
	vbox.add_child(retry_btn)

	var main_menu_btn := UiChrome.HorrorMenuButton.new("MENÚ PRINCIPAL", &"action_home", false, "", 42.0)
	main_menu_btn.pressed.connect(func() -> void: main_menu_requested.emit())
	vbox.add_child(main_menu_btn)

	card.add_child(UiChrome.CornerReticleFrame.new(12.0, Color(0.86, 0.32, 0.30, 0.68)))


func show_load_error(message: String) -> void:
	if _load_error_label == null:
		return
	var clean: String = message.strip_edges()
	_load_error_label.text = clean
	_load_error_label.visible = not clean.is_empty()


func clear_load_error() -> void:
	show_load_error("")


func set_load_available(available: bool) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = available
		_load_last_btn.disabled = false
		_load_last_btn.set_label_text("CARGAR")
	if available:
		clear_load_error()


func set_load_incompatible(error_text: String) -> void:
	if _load_last_btn != null:
		_load_last_btn.visible = true
		_load_last_btn.disabled = true
		_load_last_btn.set_label_text("INCOMPATIBLE")
	show_load_error(error_text)
