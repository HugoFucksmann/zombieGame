class_name MainMenuPanel
extends Control

## Pantalla inicial horror AA (`CONTINUAR`, `NUEVA PARTIDA`, `OPCIONES`, `SALIR`).
## Fondo atmosférico a pantalla completa con panel izquierdo ahumado y lectura mínima de texto.
## Aislada en `features/menus/`: solo depende de `res://core/`.

signal continue_requested()
signal new_game_requested()
signal options_requested()
signal quit_requested()

var _continue_btn: UiHorrorMenuButton
var _new_game_btn: UiHorrorMenuButton
var _options_btn: UiHorrorMenuButton
var _quit_btn: UiHorrorMenuButton
var _save_chip: HBoxContainer
var _save_dot: ColorRect
var _save_info_label: Label
var _save_error_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _ready() -> void:
	_rewire_focus()
	_focus_default_button()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		UiChrome.animate_panel_enter(self, null, 0.18)
		_rewire_focus()
		_focus_default_button()


func _rewire_focus() -> void:
	UiChrome.wire_vertical_focus([_continue_btn, _new_game_btn, _options_btn, _quit_btn])


func focus_default() -> void:
	_focus_default_button()


func _focus_default_button() -> void:
	if not is_inside_tree() or not visible:
		return
	if _continue_btn != null and _continue_btn.visible and not _continue_btn.disabled:
		_continue_btn.call_deferred("grab_focus")
	elif _new_game_btn != null:
		_new_game_btn.call_deferred("grab_focus")


func _build_ui() -> void:
	# Base oscura de respaldo
	var base_bg := ColorRect.new()
	base_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	base_bg.color = Color(0.020, 0.025, 0.032, 1.0)
	base_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base_bg)

	# Escena horror a pantalla completa con niebla y brasa viva por shader
	var bg_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_UI_MAIN_MENU_BG)
	if bg_tex != null:
		var backdrop := TextureRect.new()
		backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
		backdrop.texture = bg_tex
		backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.material = UiShaders.make_horror_backdrop_material(Vector2(0.79, 0.77), 0.25)
		add_child(backdrop)

	# Capa atmosférica (viñeta oscura, niebla fría y grano fílmico)
	add_child(UiChrome.make_horror_atmosphere_layer(0.56, 0.0))

	# Panel izquierdo ahumado con disolución orgánica hacia el mundo horror de la derecha
	var smoky_left: ColorRect = UiChrome.make_smoky_panel_layer(
		Color(0.032, 0.044, 0.056, 0.94),
		0.48,
		0.98,
		0.16
	)
	smoky_left.anchor_left = 0.0
	smoky_left.anchor_top = 0.0
	smoky_left.anchor_right = 0.46
	smoky_left.anchor_bottom = 1.0
	add_child(smoky_left)

	# Columna izquierda de navegación
	var left_margin := MarginContainer.new()
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 0.36
	left_margin.anchor_bottom = 1.0
	left_margin.add_theme_constant_override("margin_left", 72)
	left_margin.add_theme_constant_override("margin_top", 68)
	left_margin.add_theme_constant_override("margin_right", 24)
	left_margin.add_theme_constant_override("margin_bottom", 40)
	left_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 18)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_margin.add_child(root_v)

	# 1. Marca del juego (tipografía limpia + acento brasa)
	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 14)
	brand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(brand_row)

	var ember_bar := ColorRect.new()
	ember_bar.color = UiPalette.HORROR_EMBER
	ember_bar.custom_minimum_size = Vector2(3.0, 56.0)
	ember_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ember_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_row.add_child(ember_bar)

	var brand_v := VBoxContainer.new()
	brand_v.add_theme_constant_override("separation", 2)
	brand_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_row.add_child(brand_v)

	var title := Label.new()
	title.text = "DEADLINE SANCTUARY"
	title.add_theme_font_size_override("font_size", 34)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 3)
	brand_v.add_child(title)

	var tag := Label.new()
	tag.text = "SUPERVIVENCIA  ·  PERMADEATH"
	tag.add_theme_font_size_override("font_size", 11)
	tag.modulate = UiPalette.TEXT_SECONDARY
	brand_v.add_child(tag)

	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_spacer)

	# 2. Pila de acciones principales a la izquierda
	var nav_v := VBoxContainer.new()
	nav_v.custom_minimum_size = Vector2(330.0, 0.0)
	nav_v.add_theme_constant_override("separation", 8)
	root_v.add_child(nav_v)

	_continue_btn = UiHorrorMenuButton.new("CONTINUAR", &"action_continue", true, "", 50.0)
	_continue_btn.visible = false
	_continue_btn.pressed.connect(func() -> void: continue_requested.emit())
	nav_v.add_child(_continue_btn)

	_save_chip = HBoxContainer.new()
	_save_chip.add_theme_constant_override("separation", 8)
	_save_chip.visible = false
	_save_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_v.add_child(_save_chip)

	var chip_pad := Control.new()
	chip_pad.custom_minimum_size = Vector2(14.0, 1.0)
	chip_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(chip_pad)

	_save_dot = ColorRect.new()
	_save_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_save_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_dot.color = UiPalette.STATUS_OK
	_save_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_chip.add_child(_save_dot)

	_save_info_label = Label.new()
	_save_info_label.add_theme_font_size_override("font_size", 11)
	_save_info_label.modulate = UiPalette.TEXT_SECONDARY
	_save_chip.add_child(_save_info_label)

	_save_error_label = Label.new()
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_size_override("font_size", 11)
	_save_error_label.modulate = UiPalette.STATUS_DANGER
	_save_error_label.visible = false
	nav_v.add_child(_save_error_label)

	_new_game_btn = UiHorrorMenuButton.new("NUEVA PARTIDA", &"action_new_game", true, "", 48.0)
	_new_game_btn.pressed.connect(func() -> void: new_game_requested.emit())
	nav_v.add_child(_new_game_btn)

	_options_btn = UiHorrorMenuButton.new("OPCIONES", &"action_options", false, "", 44.0)
	_options_btn.pressed.connect(func() -> void: options_requested.emit())
	nav_v.add_child(_options_btn)

	nav_v.add_child(UiChrome.make_divider_rule(0.30))

	_quit_btn = UiHorrorMenuButton.new("SALIR", &"action_quit", false, "", 44.0)
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	nav_v.add_child(_quit_btn)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 0.55
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bottom_spacer)

	# 3. Pie mínimo
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(footer)

	footer.add_child(UiChrome.make_keycap_hint("↑/↓", "Navegar"))
	footer.add_child(UiChrome.make_keycap_hint("Enter / Clic", "Seleccionar"))

	var ver_lbl := Label.new()
	ver_lbl.text = "PC  ·  4.7"
	ver_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ver_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_lbl.add_theme_font_size_override("font_size", 11)
	ver_lbl.modulate = UiPalette.TEXT_MUTED
	footer.add_child(ver_lbl)


func set_continue_available(available: bool, info_text: String = "") -> void:
	if _continue_btn != null:
		_continue_btn.visible = available
		_continue_btn.disabled = false
		_continue_btn.set_label_text("CONTINUAR")
		_continue_btn.set_primary(true)
	if _new_game_btn != null:
		_new_game_btn.set_primary(not available)
	if _save_chip != null and _save_info_label != null and _save_dot != null:
		var clean_info: String = info_text.strip_edges()
		_save_chip.visible = available and not clean_info.is_empty()
		_save_dot.color = UiPalette.STATUS_OK
		_save_info_label.text = clean_info
		_save_info_label.modulate = UiPalette.TEXT_SECONDARY
	if available:
		clear_save_error()
	_rewire_focus()
	_focus_default_button()


func set_continue_incompatible(error_text: String) -> void:
	if _continue_btn != null:
		_continue_btn.visible = true
		_continue_btn.disabled = true
		_continue_btn.set_label_text("GUARDADO INCOMPATIBLE")
	if _new_game_btn != null:
		_new_game_btn.set_primary(true)
	if _save_chip != null and _save_info_label != null and _save_dot != null:
		_save_chip.visible = true
		_save_dot.color = UiPalette.STATUS_DANGER
		_save_info_label.text = "Archivo incompatible"
		_save_info_label.modulate = UiPalette.STATUS_DANGER
	show_save_error(error_text)
	_rewire_focus()
	_focus_default_button()


func show_save_error(message: String) -> void:
	if _save_error_label == null:
		return
	var clean: String = message.strip_edges()
	_save_error_label.text = clean
	_save_error_label.visible = not clean.is_empty()


func clear_save_error() -> void:
	show_save_error("")
