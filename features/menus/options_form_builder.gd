class_name OptionsFormBuilder
extends RefCounted

## Constructor de pestañas y filas de configuración para `OptionsMenuPanel`.
## Aislado en `features/menus/`: solo depende de `res://core/`.

const WINDOW_MODE_OPTIONS: Array[String] = ["Pantalla completa", "Sin bordes", "Ventana"]
const RESOLUTION_OPTIONS: Array[String] = ["1280×720", "1600×900", "1920×1080", "2560×1440"]
const FPS_OPTIONS: Array[String] = ["60 FPS", "120 FPS", "144 FPS", "Sin límite"]
const QUALITY_OPTIONS: Array[String] = ["Baja", "Media", "Alta", "Ultra"]

const CONTROL_BINDINGS_SPEC: Array[Dictionary] = [
	{"label": "Moverse", "keys": ["W", "A", "S", "D"]},
	{"label": "Esprintar", "keys": ["SHIFT"]},
	{"label": "Agacharse", "keys": ["CTRL"]},
	{"label": "Esquivar", "keys": ["ESPACIO"]},
	{"label": "Atacar / Disparar", "keys": ["CLIC IZQ"]},
	{"label": "Apuntar", "keys": ["CLIC DER"]},
	{"label": "Recargar", "keys": ["R"]},
	{"label": "Ciclar arma / Melee", "keys": ["TAB", "V"]},
	{"label": "Ranuras rápidas", "keys": ["1 - 6"]},
	{"label": "Botiquín", "keys": ["H"]},
	{"label": "Linterna", "keys": ["T"]},
	{"label": "Interactuar", "keys": ["E"]},
	{"label": "Inventario", "keys": ["I"]},
	{"label": "Comunidad", "keys": ["C"]},
	{"label": "Cambiar compañero", "keys": ["F"]},
	{"label": "Orden escuadrón", "keys": ["G"]},
	{"label": "Guardado rápido", "keys": ["F5"]},
	{"label": "Carga rápida", "keys": ["F9"]},
	{"label": "Pausa / Cerrar", "keys": ["ESC"]},
]

var _draft: Dictionary
var _sync_callbacks: Array[Callable]
var _on_changed: Callable


func _init(p_draft: Dictionary, p_sync_callbacks: Array[Callable], p_on_changed: Callable) -> void:
	_draft = p_draft
	_sync_callbacks = p_sync_callbacks
	_on_changed = p_on_changed


func build_video_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(_make_cycle_row("Modo de ventana", "window_mode", WINDOW_MODE_OPTIONS))
	box.add_child(_make_cycle_row("Resolución", "resolution", RESOLUTION_OPTIONS))
	box.add_child(_make_toggle_row("V-Sync", "vsync"))
	box.add_child(_make_cycle_row("Límite FPS", "fps_limit", FPS_OPTIONS))
	box.add_child(_make_cycle_row("Calidad", "quality", QUALITY_OPTIONS))
	box.add_child(_make_slider_row("Gamma", "gamma", 0.80, 1.20, 0.05, func(v: float) -> String:
		return "%.2f" % v
	))
	return box.get_parent() as Control


func build_audio_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	var pct_fmt: Callable = func(v: float) -> String: return "%d%%" % int(roundf(v))
	box.add_child(_make_slider_row("Maestro", "master_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Combate / SFX", "sfx_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Ambiente / Horda", "ambient_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Música", "music_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_slider_row("Interfaz", "ui_volume", 0.0, 100.0, 1.0, pct_fmt))
	box.add_child(_make_toggle_row("Silenciar en segundo plano", "mute_unfocused"))
	return box.get_parent() as Control


func build_gameplay_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	var sens_fmt: Callable = func(v: float) -> String: return "%.2fx" % v
	box.add_child(_make_slider_row("Sensibilidad ratón", "mouse_sensitivity", 0.25, 2.50, 0.05, sens_fmt))
	box.add_child(_make_slider_row("Sensibilidad apuntado", "aim_sensitivity", 0.20, 2.00, 0.05, sens_fmt))
	box.add_child(_make_toggle_row("Invertir eje Y", "invert_y"))
	box.add_child(_make_toggle_row("Sacudida de cámara", "camera_shake"))
	box.add_child(_make_toggle_row("Atajos en HUD", "show_hud_hints"))
	return box.get_parent() as Control


func build_controls_tab(parent: Control) -> Control:
	var box: VBoxContainer = _make_tab_scroll(parent)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	for spec: Dictionary in CONTROL_BINDINGS_SPEC:
		var card: PanelContainer = _make_row_card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)

		var lbl := Label.new()
		lbl.text = str(spec.get("label", ""))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var keys: Array = spec.get("keys", []) as Array
		for k_txt: Variant in keys:
			row.add_child(UiChrome.make_keycap_badge(str(k_txt), 10))

	return box.get_parent() as Control


func _make_tab_scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	return box


func _make_row_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 11)
	)
	return card


func _make_row_label(title_text: String) -> Label:
	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = UiPalette.TEXT_PRIMARY
	return lbl


func _notify_changed() -> void:
	if _on_changed.is_valid():
		_on_changed.call()


func _make_cycle_row(title_text: String, key: String, options: Array[String]) -> PanelContainer:
	var card: PanelContainer = _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var prev_btn: Button = UiChrome.make_icon_button(&"chevron_left", "Anterior", Vector2(32.0, 28.0), false)
	prev_btn.focus_mode = Control.FOCUS_ALL
	row.add_child(prev_btn)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(170.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.modulate = UiPalette.TEXT_TITLE
	row.add_child(val_lbl)

	var next_btn: Button = UiChrome.make_icon_button(&"chevron_right", "Siguiente", Vector2(32.0, 28.0), false)
	next_btn.focus_mode = Control.FOCUS_ALL
	row.add_child(next_btn)

	prev_btn.focus_neighbor_right = prev_btn.get_path_to(next_btn)
	next_btn.focus_neighbor_left = next_btn.get_path_to(prev_btn)

	var sync_fn: Callable = func() -> void:
		var idx: int = clampi(int(_draft.get(key, 0)), 0, maxi(0, options.size() - 1))
		val_lbl.text = options[idx] if not options.is_empty() else "—"
	_sync_callbacks.append(sync_fn)

	prev_btn.pressed.connect(func() -> void:
		if options.is_empty():
			return
		_draft[key] = posmod(int(_draft.get(key, 0)) - 1, options.size())
		sync_fn.call()
		_notify_changed()
	)
	next_btn.pressed.connect(func() -> void:
		if options.is_empty():
			return
		_draft[key] = posmod(int(_draft.get(key, 0)) + 1, options.size())
		sync_fn.call()
		_notify_changed()
	)
	return card


func _make_toggle_row(title_text: String, key: String) -> PanelContainer:
	var card: PanelContainer = _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var toggle_btn := Button.new()
	toggle_btn.custom_minimum_size = Vector2(96.0, 28.0)
	toggle_btn.focus_mode = Control.FOCUS_ALL
	toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.add_child(toggle_btn)

	var sync_fn: Callable = func() -> void:
		var enabled: bool = bool(_draft.get(key, false))
		toggle_btn.text = "ON" if enabled else "OFF"
		DarkThemeFactory.style_tactical_button(toggle_btn, enabled)
		toggle_btn.add_theme_color_override(
			"font_color",
			UiPalette.STATUS_OK if enabled else UiPalette.TEXT_MUTED
		)
	_sync_callbacks.append(sync_fn)

	toggle_btn.pressed.connect(func() -> void:
		_draft[key] = not bool(_draft.get(key, false))
		sync_fn.call()
		_notify_changed()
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
	var card: PanelContainer = _make_row_card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	row.add_child(_make_row_label(title_text))

	var slider := HSlider.new()
	slider.min_value = min_val
	slider.max_value = max_val
	slider.step = step_val
	slider.custom_minimum_size = Vector2(210.0, 24.0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_tactical_slider(slider)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(62.0, 0.0)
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
		_notify_changed()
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
	fill.bg_color = UiPalette.HORROR_EMBER
	fill.set_corner_radius_all(2)

	var fill_hi := StyleBoxFlat.new()
	fill_hi.bg_color = UiPalette.TEXT_TITLE
	fill_hi.set_corner_radius_all(2)

	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
