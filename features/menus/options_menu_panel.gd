class_name OptionsMenuPanel
extends Control

## Modal de opciones por pestañas (`VIDEO`, `AUDIO`, `JUGABILIDAD`, `CONTROLES`).
## Implementa la estructura visual, edición local de borrador, restauración de valores
## por defecto y señales limpias, sin acoplar persistencia ni subsistemas aún.

signal close_requested()
signal settings_applied(settings: Dictionary)
signal defaults_restored()

enum TabIndex {
	VIDEO = 0,
	AUDIO = 1,
	GAMEPLAY = 2,
	CONTROLES = 3,
}

const TAB_TITLES: Array[String] = [
	"VIDEO",
	"AUDIO",
	"JUGABILIDAD",
	"CONTROLES",
]

const WINDOW_MODE_OPTIONS: Array[String] = ["Pantalla completa", "Sin bordes", "Ventana"]
const RESOLUTION_OPTIONS: Array[String] = ["1280×720", "1600×900", "1920×1080", "2560×1440"]
const FPS_OPTIONS: Array[String] = ["60 FPS", "120 FPS", "144 FPS", "Sin límite"]
const QUALITY_OPTIONS: Array[String] = ["Baja", "Media", "Alta", "Ultra"]
const LANGUAGE_OPTIONS: Array[String] = ["Español", "English"]

const DEFAULT_SETTINGS: Dictionary = {
	"window_mode": 0,
	"resolution": 1,
	"vsync": true,
	"fps_limit": 1,
	"quality": 2,
	"gamma": 1.0,
	"master_volume": 80.0,
	"sfx_volume": 85.0,
	"ambient_volume": 75.0,
	"music_volume": 65.0,
	"ui_volume": 80.0,
	"mute_unfocused": false,
	"mouse_sensitivity": 1.0,
	"aim_sensitivity": 0.75,
	"invert_y": false,
	"camera_shake": true,
	"show_hud_hints": true,
	"language": 0,
}

const CONTROL_BINDINGS_SPEC: Array[Dictionary] = [
	{"label": "Moverse", "keys": ["W", "A", "S", "D"]},
	{"label": "Esprintar", "keys": ["SHIFT"]},
	{"label": "Agacharse", "keys": ["CTRL"]},
	{"label": "Esquivar / Rodar", "keys": ["ESPACIO"]},
	{"label": "Disparar / Cuerpo a cuerpo", "keys": ["CLIC IZQ"]},
	{"label": "Apuntar (zoom lateral)", "keys": ["CLIC DER"]},
	{"label": "Recargar arma", "keys": ["R"]},
	{"label": "Ciclar arma / Melee", "keys": ["TAB", "V"]},
	{"label": "Ranuras rápidas", "keys": ["1 - 6"]},
	{"label": "Usar botiquín", "keys": ["H"]},
	{"label": "Linterna", "keys": ["T"]},
	{"label": "Interactuar / Saquear", "keys": ["E"]},
	{"label": "Inventario / Mochila", "keys": ["I"]},
	{"label": "Comunidad y habilidades", "keys": ["C"]},
	{"label": "Cambiar compañero", "keys": ["F"]},
	{"label": "Ordenar al escuadrón", "keys": ["G"]},
	{"label": "Guardado rápido", "keys": ["F5"]},
	{"label": "Carga rápida", "keys": ["F9"]},
	{"label": "Pausa / Cerrar menú", "keys": ["ESC"]},
]

var _active_tab: int = TabIndex.VIDEO
var _draft: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var _sync_callbacks: Array[Callable] = []

var _tab_buttons: Array[UiChrome.TacticalTabButton] = []
var _tab_pages: Array[Control] = []
var _section_title_label: Label
var _status_label: Label


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_select_tab(TabIndex.VIDEO)
	_sync_controls_from_draft()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		close_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_Q:
				_select_tab(posmod(_active_tab - 1, _tab_buttons.size()))
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_E:
				_select_tab(posmod(_active_tab + 1, _tab_buttons.size()))
				get_viewport().set_input_as_handled()


func open_options() -> void:
	_clear_status()
	_sync_controls_from_draft()
	visible = true


func get_current_settings() -> Dictionary:
	return _draft.duplicate(true)


func set_settings(values: Dictionary) -> void:
	for k: String in DEFAULT_SETTINGS.keys():
		if values.has(k):
			_draft[k] = values[k]
	_sync_controls_from_draft()


func _build_ui() -> void:
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.012, 0.015, 0.020, 0.72)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)

	var frame := PanelContainer.new()
	frame.anchor_left = 0.14
	frame.anchor_top = 0.09
	frame.anchor_right = 0.86
	frame.anchor_bottom = 0.91
	frame.offset_left = 0
	frame.offset_top = 0
	frame.offset_right = 0
	frame.offset_bottom = 0
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.add_theme_stylebox_override("panel", DarkThemeFactory.make_main_frame_style(22))
	add_child(frame)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	frame.add_child(root_v)

	# 1. Cabecera: pestañas tácticas [Q/E] + título + [×]
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	top_bar.custom_minimum_size = Vector2(0, 44)
	root_v.add_child(top_bar)

	var tab_cluster := HBoxContainer.new()
	tab_cluster.add_theme_constant_override("separation", 4)
	tab_cluster.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(tab_cluster)

	tab_cluster.add_child(UiChrome.make_keycap_badge("Q", 10))

	for t_idx: int in TAB_TITLES.size():
		var target_idx: int = t_idx
		var btn := UiChrome.TacticalTabButton.new()
		btn.text = TAB_TITLES[t_idx]
		btn.has_left_divider = (t_idx > 0)
		btn.custom_minimum_size = Vector2(124, 38)
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void: _select_tab(target_idx))
		tab_cluster.add_child(btn)
		_tab_buttons.append(btn)

	tab_cluster.add_child(UiChrome.make_keycap_badge("E", 10))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)

	_section_title_label = Label.new()
	_section_title_label.text = "OPCIONES"
	_section_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_section_title_label.add_theme_font_size_override("font_size", 24)
	_section_title_label.modulate = UiPalette.TEXT_TITLE
	top_bar.add_child(_section_title_label)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.tooltip_text = "Cerrar [ESC]"
	close_btn.custom_minimum_size = Vector2(34, 30)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var header_rule := ColorRect.new()
	header_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	header_rule.custom_minimum_size = Vector2(0, 1)
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(header_rule)

	# 2. Contenido de pestañas
	var stage := Control.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(stage)

	_tab_pages.append(_build_video_tab(stage))
	_tab_pages.append(_build_audio_tab(stage))
	_tab_pages.append(_build_gameplay_tab(stage))
	_tab_pages.append(_build_controls_tab(stage))

	# 3. Barra inferior de acciones y estado
	var bottom_rule := ColorRect.new()
	bottom_rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	bottom_rule.custom_minimum_size = Vector2(0, 1)
	bottom_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bottom_rule)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 10)
	root_v.add_child(footer_row)

	var restore_btn := Button.new()
	restore_btn.text = "RESTAURAR POR DEFECTO"
	restore_btn.custom_minimum_size = Vector2(190, 38)
	DarkThemeFactory.style_tactical_button(restore_btn, false)
	restore_btn.pressed.connect(_on_restore_defaults_pressed)
	footer_row.add_child(restore_btn)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = UiPalette.STATUS_OK
	_status_label.visible = false
	footer_row.add_child(_status_label)

	var hints := UiChrome.make_footer_bar([
		{"key": "Q/E", "label": "Pestaña"},
		{"key": "ESC", "label": "Cerrar"},
	])
	hints.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer_row.add_child(hints)

	var apply_btn := Button.new()
	apply_btn.text = "APLICAR"
	apply_btn.custom_minimum_size = Vector2(124, 38)
	DarkThemeFactory.style_tactical_button(apply_btn, true)
	apply_btn.pressed.connect(_on_apply_pressed)
	footer_row.add_child(apply_btn)

	var back_btn := Button.new()
	back_btn.text = "CERRAR"
	back_btn.custom_minimum_size = Vector2(110, 38)
	DarkThemeFactory.style_tactical_button(back_btn, false)
	back_btn.pressed.connect(func() -> void: close_requested.emit())
	footer_row.add_child(back_btn)

	frame.add_child(UiChrome.CornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT))


func _make_tab_scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


func _build_video_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(UiChrome.make_section_header("PANTALLA Y RENDIMIENTO", "PC", 12))
	box.add_child(_make_cycle_row("Modo de ventana", "window_mode", WINDOW_MODE_OPTIONS))
	box.add_child(_make_cycle_row("Resolución", "resolution", RESOLUTION_OPTIONS))
	box.add_child(_make_toggle_row("Sincronización vertical (V-Sync)", "vsync"))
	box.add_child(_make_cycle_row("Límite de FPS", "fps_limit", FPS_OPTIONS))
	box.add_child(_make_cycle_row("Calidad gráfica", "quality", QUALITY_OPTIONS))
	box.add_child(_make_slider_row("Brillo / Gamma", "gamma", 0.80, 1.20, 0.05, func(v: float) -> String:
		return "%.2f" % v
	))
	return box.get_parent() as Control


func _build_audio_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(UiChrome.make_section_header("MEZCLA DE AUDIO", "CANALES", 12))
	var pct_fmt: Callable = func(v: float) -> String: return "%d%%" % int(roundf(v))
	box.add_child(_make_slider_row("Volumen maestro", "master_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Efectos de combate y armas", "sfx_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Ambiente y horda", "ambient_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Música", "music_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Interfaz y alertas", "ui_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(UiChrome.make_section_header("COMPORTAMIENTO", "", 12))
	box.add_child(_make_toggle_row("Silenciar audio en segundo plano", "mute_unfocused"))
	return box.get_parent() as Control


func _build_gameplay_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(UiChrome.make_section_header("CÁMARA Y CONTROL", "TERCERA PERSONA", 12))
	var sens_fmt: Callable = func(v: float) -> String: return "%.2fx" % v
	box.add_child(_make_slider_row("Sensibilidad del ratón", "mouse_sensitivity", 0.25, 2.50, 0.05, sens_fmt))
	box.add_child(_make_slider_row("Sensibilidad al apuntar", "aim_sensitivity", 0.20, 2.00, 0.05, sens_fmt))
	box.add_child(_make_toggle_row("Invertir eje vertical (Y)", "invert_y"))
	box.add_child(_make_toggle_row("Sacudida de cámara en impactos", "camera_shake"))
	box.add_child(UiChrome.make_section_header("INTERFAZ E IDIOMA", "", 12))
	box.add_child(_make_toggle_row("Mostrar atajos de teclado en HUD", "show_hud_hints"))
	box.add_child(_make_cycle_row("Idioma", "language", LANGUAGE_OPTIONS))
	return box.get_parent() as Control


func _build_controls_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(UiChrome.make_section_header("ESQUEMA DE TECLADO Y RATÓN", "REFERENCIA", 12))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)

	for spec: Dictionary in CONTROL_BINDINGS_SPEC:
		var card := _make_row_card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var lbl := Label.new()
		lbl.text = str(spec.get("label", ""))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var keys: Array = spec.get("keys", []) as Array
		for k_txt: Variant in keys:
			row.add_child(UiChrome.make_keycap_badge(str(k_txt), 10))

	return box.get_parent() as Control


func _make_row_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.62, UiPalette.BORDER_SUB, 12))
	return card


func _make_row_label(title_text: String) -> Label:
	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = UiPalette.TEXT_PRIMARY
	return lbl


func _make_cycle_row(title_text: String, key: String, options: Array[String]) -> PanelContainer:
	var card := _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.custom_minimum_size = Vector2(34, 30)
	DarkThemeFactory.style_tactical_button(prev_btn, false)
	row.add_child(prev_btn)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(180, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.modulate = UiPalette.TEXT_TITLE
	row.add_child(val_lbl)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.custom_minimum_size = Vector2(34, 30)
	DarkThemeFactory.style_tactical_button(next_btn, false)
	row.add_child(next_btn)

	var sync_fn: Callable = func() -> void:
		var idx: int = clampi(int(_draft.get(key, 0)), 0, maxi(0, options.size() - 1))
		val_lbl.text = options[idx] if not options.is_empty() else "—"
	_sync_callbacks.append(sync_fn)

	prev_btn.pressed.connect(func() -> void:
		if options.is_empty():
			return
		var idx: int = posmod(int(_draft.get(key, 0)) - 1, options.size())
		_draft[key] = idx
		sync_fn.call()
		_clear_status()
	)
	next_btn.pressed.connect(func() -> void:
		if options.is_empty():
			return
		var idx: int = posmod(int(_draft.get(key, 0)) + 1, options.size())
		_draft[key] = idx
		sync_fn.call()
		_clear_status()
	)
	return card


func _make_toggle_row(title_text: String, key: String) -> PanelContainer:
	var card := _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var toggle_btn := Button.new()
	toggle_btn.custom_minimum_size = Vector2(140, 30)
	row.add_child(toggle_btn)

	var sync_fn: Callable = func() -> void:
		var enabled: bool = bool(_draft.get(key, false))
		toggle_btn.text = "ACTIVADO" if enabled else "DESACTIVADO"
		DarkThemeFactory.style_tactical_button(toggle_btn, enabled)
		toggle_btn.add_theme_color_override(
			"font_color",
			UiPalette.STATUS_OK if enabled else UiPalette.TEXT_SECONDARY
		)
	_sync_callbacks.append(sync_fn)

	toggle_btn.pressed.connect(func() -> void:
		_draft[key] = not bool(_draft.get(key, false))
		sync_fn.call()
		_clear_status()
	)
	return card


func _make_slider_row(
	title_text: String,
	key: String,
	min_val: float,
	max_val: float,
	step_val: float,
	formatter: Callable
) -> PanelContainer:
	var card := _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var slider := HSlider.new()
	slider.min_value = min_val
	slider.max_value = max_val
	slider.step = step_val
	slider.custom_minimum_size = Vector2(220, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_tactical_slider(slider)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(68, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.modulate = UiPalette.TEXT_TITLE
	row.add_child(val_lbl)

	var updating_from_code: Array[bool] = [false]
	var sync_fn: Callable = func() -> void:
		updating_from_code[0] = true
		var cur: float = clampf(float(_draft.get(key, min_val)), min_val, max_val)
		slider.value = cur
		val_lbl.text = str(formatter.call(cur)) if formatter.is_valid() else "%.2f" % cur
		updating_from_code[0] = false
	_sync_callbacks.append(sync_fn)

	slider.value_changed.connect(func(new_val: float) -> void:
		if updating_from_code[0]:
			return
		_draft[key] = new_val
		val_lbl.text = str(formatter.call(new_val)) if formatter.is_valid() else "%.2f" % new_val
		_clear_status()
	)
	return card


func _style_tactical_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = UiPalette.PANEL_RECESSED_BG
	track.border_color = UiPalette.BORDER_SUB
	track.set_border_width_all(1)
	track.set_corner_radius_all(2)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0

	var fill := StyleBoxFlat.new()
	fill.bg_color = UiPalette.BTN_ACCENT_BORDER
	fill.set_corner_radius_all(2)

	var fill_hi := StyleBoxFlat.new()
	fill_hi.bg_color = UiPalette.TEXT_TITLE
	fill_hi.set_corner_radius_all(2)

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)


func _select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, maxi(0, _tab_pages.size() - 1))
	for i: int in _tab_pages.size():
		_tab_pages[i].visible = (i == _active_tab)
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_active_tab(i == _active_tab)
	if _section_title_label != null and _active_tab >= 0 and _active_tab < TAB_TITLES.size():
		_section_title_label.text = "OPCIONES · %s" % TAB_TITLES[_active_tab]


func _sync_controls_from_draft() -> void:
	for cb: Callable in _sync_callbacks:
		if cb.is_valid():
			cb.call()


func _on_apply_pressed() -> void:
	_show_status("Ajustes aplicados")
	settings_applied.emit(_draft.duplicate(true))


func _on_restore_defaults_pressed() -> void:
	_draft = DEFAULT_SETTINGS.duplicate(true)
	_sync_controls_from_draft()
	_show_status("Valores por defecto restaurados")
	defaults_restored.emit()


func _show_status(msg: String) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.visible = not msg.is_empty()


func _clear_status() -> void:
	if _status_label != null:
		_status_label.visible = false
