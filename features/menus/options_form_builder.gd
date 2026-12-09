class_name OptionsFormBuilder
extends RefCounted

## Constructor de pestañas y filas estilo PC minimalista para `OptionsMenuPanel`.
## Usa filas planas con barra vertical carmesí al foco/hover, `< VALOR >`, `UiTacticalSlider`
## y notifica metadatos al inspector derecho.
## Aislado en `features/menus/`: solo depende de `res://core/`.

const WINDOW_MODE_OPTIONS: Array[String] = ["PANTALLA COMPLETA", "SIN BORDES", "VENTANA"]
const RESOLUTION_OPTIONS: Array[String] = ["1280×720", "1600×900", "1920×1080", "2560×1440"]
const FPS_OPTIONS: Array[String] = ["60 FPS", "120 FPS", "144 FPS", "SIN LÍMITE"]
const QUALITY_OPTIONS: Array[String] = ["BAJA", "MEDIA", "ALTA", "ULTRA"]

const CONTROL_BINDINGS_SPEC: Array[Dictionary] = [
	{"label": "Moverse", "keys": ["W", "A", "S", "D"], "desc": "Desplazamiento del superviviente activo en todas direcciones."},
	{"label": "Esprintar", "keys": ["SHIFT"], "desc": "Aumenta la velocidad de carrera consumiendo stamina."},
	{"label": "Agacharse", "keys": ["CTRL"], "desc": "Reduce tu silueta y el ruido emitido al desplazarte."},
	{"label": "Esquivar", "keys": ["ESPACIO"], "desc": "Evasión rápida para escapar de agarres o ataques cuerpo a cuerpo."},
	{"label": "Atacar / Disparar", "keys": ["CLIC IZQ"], "desc": "Dispara el arma de fuego al apuntar o ejecuta golpe melee."},
	{"label": "Apuntar", "keys": ["CLIC DER"], "desc": "Activa la mira táctica y estabiliza el disparo."},
	{"label": "Recargar", "keys": ["R"], "desc": "Recarga el cargador del arma a distancia activa."},
	{"label": "Ciclar arma / Melee", "keys": ["TAB", "V"], "desc": "Alterna entre ranuras a distancia o armas cuerpo a cuerpo."},
	{"label": "Ranuras rápidas", "keys": ["1 - 6"], "desc": "Selección directa de ranura de armamento."},
	{"label": "Botiquín", "keys": ["H"], "desc": "Usa la mejor medicina disponible en tu mochila para curarte."},
	{"label": "Rueda táctica", "keys": ["Q", "CLIC MED"], "desc": "Despliega la rueda multi-anillo para armas, consumibles, escuadrón y gestión."},
	{"label": "Linterna", "keys": ["T"], "desc": "Enciende o apaga la linterna táctica en zonas oscuras."},
	{"label": "Interactuar", "keys": ["E"], "desc": "Abre el alijo del campamento o recoge suministros cercanos."},
	{"label": "Inventario", "keys": ["I"], "desc": "Abre la mochila y equipamiento en tiempo real."},
	{"label": "Comunidad", "keys": ["C"], "desc": "Gestiona supervivientes, habilidades y atributos en zona segura."},
	{"label": "Cambiar compañero", "keys": ["F"], "desc": "Toma el control de un compañero cercano o dentro de la base."},
	{"label": "Orden escuadrón", "keys": ["G"], "desc": "Cicla la postura táctica del escuadrón (Seguir / Mantener / Sigilo)."},
	{"label": "Guardado rápido", "keys": ["F5"], "desc": "Guarda el estado actual de la campaña al instante."},
	{"label": "Carga rápida", "keys": ["F9"], "desc": "Restaura el último guardado rápido disponible."},
	{"label": "Pausa / Cerrar", "keys": ["ESC"], "desc": "Abre la pausa en juego o cierra la ventana activa."},
]

var _draft: Dictionary
var _sync_callbacks: Array[Callable]
var _on_changed: Callable
var _on_focus_info: Callable
var _tab_focus_controls: Array[Array] = []


func _init(
	p_draft: Dictionary,
	p_sync_callbacks: Array[Callable],
	p_on_changed: Callable,
	p_on_focus_info: Callable = Callable()
) -> void:
	_draft = p_draft
	_sync_callbacks = p_sync_callbacks
	_on_changed = p_on_changed
	_on_focus_info = p_on_focus_info


## Rompe los ciclos de referencia (el builder guarda lambdas que lo capturan a él mismo).
## Debe llamarse al destruir el panel dueño; luego el builder no se puede reutilizar.
func release() -> void:
	_sync_callbacks.clear()
	_on_changed = Callable()
	_on_focus_info = Callable()
	_tab_focus_controls.clear()


func get_tab_first_focus(tab_idx: int) -> Control:
	if tab_idx < 0 or tab_idx >= _tab_focus_controls.size():
		return null
	var list: Array = _tab_focus_controls[tab_idx]
	for item: Variant in list:
		var c := item as Control
		if c != null and c.visible and c.focus_mode != Control.FOCUS_NONE:
			return c
	return null


func build_video_tab(parent: Control) -> Control:
	var focus_list: Array[Control] = []
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(_make_section_subheader("PANTALLA"))
	box.add_child(_make_cycle_row(
		"Modo de ventana",
		"window_mode",
		WINDOW_MODE_OPTIONS,
		"Alterna entre pantalla completa exclusiva, ventana sin bordes o ventana redimensionable.",
		focus_list
	))
	box.add_child(_make_cycle_row(
		"Resolución",
		"resolution",
		RESOLUTION_OPTIONS,
		"Define la resolución nativa de renderizado en modo ventana.",
		focus_list
	))
	box.add_child(_make_slider_row(
		"Gamma",
		"gamma",
		0.80,
		1.20,
		0.05,
		func(v: float) -> String: return "%.2f" % v,
		"Ajusta el brillo global de la escena nocturna y las zonas con niebla.",
		focus_list
	))
	box.add_child(_make_section_subheader("RENDIMIENTO"))
	box.add_child(_make_toggle_row(
		"V-Sync",
		"vsync",
		"Sincroniza los fotogramas con la frecuencia del monitor para evitar cortes en la imagen.",
		focus_list
	))
	box.add_child(_make_cycle_row(
		"Límite FPS",
		"fps_limit",
		FPS_OPTIONS,
		"Limita la tasa máxima de fotogramas por segundo.",
		focus_list
	))
	box.add_child(_make_cycle_row(
		"Calidad gráfica",
		"quality",
		QUALITY_OPTIONS,
		"Ajusta la densidad de sombras, suavizado de bordes y detalle ambiental.",
		focus_list
	))
	_register_tab_focus(focus_list)
	return box.get_parent() as Control


func build_audio_tab(parent: Control) -> Control:
	var focus_list: Array[Control] = []
	var box: VBoxContainer = _make_tab_scroll(parent)
	var pct_fmt: Callable = func(v: float) -> String: return "%d%%" % int(roundf(v))
	box.add_child(_make_section_subheader("CANALES"))
	box.add_child(_make_slider_row("Volumen maestro", "master_volume", 0.0, 100.0, 1.0, pct_fmt, "Controla el volumen general de todos los canales de audio.", focus_list))
	box.add_child(_make_slider_row("Combate / SFX", "sfx_volume", 0.0, 100.0, 1.0, pct_fmt, "Volumen de disparos, impactos, pasos y recargas.", focus_list))
	box.add_child(_make_slider_row("Ambiente / Horda", "ambient_volume", 0.0, 100.0, 1.0, pct_fmt, "Nivel del viento, niebla y vocalizaciones de infectados lejanos.", focus_list))
	box.add_child(_make_slider_row("Música", "music_volume", 0.0, 100.0, 1.0, pct_fmt, "Nivel de la banda sonora atmosférica.", focus_list))
	box.add_child(_make_slider_row("Interfaz", "ui_volume", 0.0, 100.0, 1.0, pct_fmt, "Nivel de confirmaciones y navegación en menús.", focus_list))
	box.add_child(_make_section_subheader("SISTEMA"))
	box.add_child(_make_toggle_row("Silenciar en segundo plano", "mute_unfocused", "Silencia el audio cuando la ventana del juego pierde el foco.", focus_list))
	_register_tab_focus(focus_list)
	return box.get_parent() as Control


func build_gameplay_tab(parent: Control) -> Control:
	var focus_list: Array[Control] = []
	var box: VBoxContainer = _make_tab_scroll(parent)
	var sens_fmt: Callable = func(v: float) -> String: return "%.2fx" % v
	box.add_child(_make_section_subheader("RATÓN Y CÁMARA"))
	box.add_child(_make_slider_row("Sensibilidad ratón", "mouse_sensitivity", 0.25, 2.50, 0.05, sens_fmt, "Velocidad de giro de la cámara al explorar.", focus_list))
	box.add_child(_make_slider_row("Sensibilidad apuntado", "aim_sensitivity", 0.20, 2.00, 0.05, sens_fmt, "Multiplicador de sensibilidad al mantener el apuntado táctico.", focus_list))
	box.add_child(_make_toggle_row("Invertir eje vertical", "invert_y", "Invierte el movimiento vertical del ratón.", focus_list))
	box.add_child(_make_toggle_row("Sacudida de cámara", "camera_shake", "Activa o desactiva la vibración de cámara en disparos e impactos.", focus_list))
	box.add_child(_make_section_subheader("INTERFAZ"))
	box.add_child(_make_toggle_row("Atajos en HUD", "show_hud_hints", "Muestra u oculta las etiquetas de teclas rápidas sobre el HUD.", focus_list))
	_register_tab_focus(focus_list)
	return box.get_parent() as Control


func build_controls_tab(parent: Control) -> Control:
	var focus_list: Array[Control] = []
	var box: VBoxContainer = _make_tab_scroll(parent)
	box.add_child(_make_section_subheader("ASIGNACIÓN DE TECLADO Y RATÓN"))

	for spec: Dictionary in CONTROL_BINDINGS_SPEC:
		var lbl_txt: String = str(spec.get("label", ""))
		var desc_txt: String = str(spec.get("desc", ""))
		var row := TacticalOptionRow.new(lbl_txt, desc_txt, _on_focus_info)
		row.focus_mode = Control.FOCUS_ALL
		box.add_child(row)
		focus_list.append(row)

		var inner := _make_row_hbox()
		row.add_child(inner)
		inner.add_child(_make_row_label(lbl_txt))

		var keys_box := HBoxContainer.new()
		keys_box.add_theme_constant_override("separation", 6)
		keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(keys_box)

		var keys: Array = spec.get("keys", []) as Array
		for k_txt: Variant in keys:
			keys_box.add_child(UiChrome.make_keycap_badge(str(k_txt), 10))

	_register_tab_focus(focus_list)
	return box.get_parent() as Control


func _register_tab_focus(focus_list: Array[Control]) -> void:
	_tab_focus_controls.append(focus_list)
	UiChrome.wire_vertical_focus(focus_list, false)


func _make_tab_scroll(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	scroll.add_child(box)
	return box


func _make_section_subheader(title_text: String) -> Control:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 6)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.text = title_text.to_upper()
	UiFonts.apply_header(lbl, 11)
	lbl.modulate = UiPalette.TEXT_SECONDARY
	pad.add_child(lbl)
	return pad


func _make_row_hbox() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _make_row_label(title_text: String) -> Label:
	var lbl := Label.new()
	lbl.text = title_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.add_theme_font_override("font", UiFonts.get_body_font())
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = UiPalette.TEXT_PRIMARY
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _notify_changed() -> void:
	if _on_changed.is_valid():
		_on_changed.call()


func _make_cycle_row(
	title_text: String,
	key: String,
	options: Array[String],
	desc_text: String,
	focus_list: Array[Control]
) -> Control:
	var row := TacticalOptionRow.new(title_text, desc_text, _on_focus_info)
	var hbox := _make_row_hbox()
	row.add_child(hbox)
	hbox.add_child(_make_row_label(title_text))

	var step_fn: Callable = func(delta_idx: int) -> void:
		if options.is_empty():
			return
		_draft[key] = posmod(int(_draft.get(key, 0)) + delta_idx, options.size())
		_sync_callbacks_for_single_or_all()
		_notify_changed()

	var stepper := InlineStepperControl.new(step_fn, row)
	hbox.add_child(stepper)
	row.bind_child_focus(stepper)
	focus_list.append(stepper)

	var sync_fn: Callable = func() -> void:
		var idx: int = clampi(int(_draft.get(key, 0)), 0, maxi(0, options.size() - 1))
		stepper.set_value_text(options[idx] if not options.is_empty() else "—", true)
	_sync_callbacks.append(sync_fn)
	return row


func _make_toggle_row(
	title_text: String,
	key: String,
	desc_text: String,
	focus_list: Array[Control]
) -> Control:
	var row := TacticalOptionRow.new(title_text, desc_text, _on_focus_info)
	var hbox := _make_row_hbox()
	row.add_child(hbox)
	hbox.add_child(_make_row_label(title_text))

	var step_fn: Callable = func(_delta: int) -> void:
		_draft[key] = not bool(_draft.get(key, false))
		_sync_callbacks_for_single_or_all()
		_notify_changed()

	var stepper := InlineStepperControl.new(step_fn, row)
	hbox.add_child(stepper)
	row.bind_child_focus(stepper)
	focus_list.append(stepper)

	var sync_fn: Callable = func() -> void:
		var enabled: bool = bool(_draft.get(key, false))
		stepper.set_value_text("ON" if enabled else "OFF", enabled)
	_sync_callbacks.append(sync_fn)
	return row


func _sync_callbacks_for_single_or_all() -> void:
	for cb: Callable in _sync_callbacks:
		if cb.is_valid():
			cb.call()


func _make_slider_row(
	title_text: String,
	key: String,
	min_val: float,
	max_val: float,
	step_val: float,
	formatter: Callable,
	desc_text: String,
	focus_list: Array[Control]
) -> Control:
	var row := TacticalOptionRow.new(title_text, desc_text, _on_focus_info)
	var hbox := _make_row_hbox()
	row.add_child(hbox)
	hbox.add_child(_make_row_label(title_text))

	var slider := UiTacticalSlider.new(min_val, max_val, step_val, min_val)
	slider.custom_minimum_size = Vector2(210.0, 22.0)
	hbox.add_child(slider)
	row.bind_child_focus(slider)
	focus_list.append(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(54.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiFonts.apply_numeric(val_lbl, 13)
	val_lbl.modulate = UiPalette.TEXT_TITLE
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(val_lbl)

	var sync_fn: Callable = func() -> void:
		var cur: float = clampf(float(_draft.get(key, min_val)), min_val, max_val)
		slider.set_value_no_signal(cur)
		val_lbl.text = str(formatter.call(cur)) if formatter.is_valid() else "%.2f" % cur
	_sync_callbacks.append(sync_fn)

	slider.value_changed.connect(func(new_val: float) -> void:
		_draft[key] = new_val
		val_lbl.text = str(formatter.call(new_val)) if formatter.is_valid() else "%.2f" % new_val
		_notify_changed()
	)
	return row


class TacticalOptionRow extends PanelContainer:
	var option_title: String = ""
	var option_desc: String = ""
	var _on_info: Callable
	var _hovered: bool = false
	var _child_focused: bool = false
	var _hot_amount: float = 0.0

	func _init(p_title: String, p_desc: String, p_on_info: Callable) -> void:
		option_title = p_title
		option_desc = p_desc
		_on_info = p_on_info
		custom_minimum_size = Vector2(0.0, 40.0)
		mouse_filter = Control.MOUSE_FILTER_PASS

		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 14.0
		sb.content_margin_top = 6.0
		sb.content_margin_right = 14.0
		sb.content_margin_bottom = 6.0
		add_theme_stylebox_override("panel", sb)

		mouse_entered.connect(_on_hover_changed.bind(true))
		mouse_exited.connect(_on_hover_changed.bind(false))
		focus_entered.connect(_on_self_focus_changed.bind(true))
		focus_exited.connect(_on_self_focus_changed.bind(false))

	func _process(delta: float) -> void:
		var target: float = 1.0 if (_hovered or _child_focused or has_focus()) else 0.0
		if not is_equal_approx(_hot_amount, target):
			var speed: float = 14.0 if target > _hot_amount else 10.0
			_hot_amount = lerpf(_hot_amount, target, clampf(delta * speed, 0.0, 1.0))
			if absf(_hot_amount - target) < 0.005:
				_hot_amount = target
			queue_redraw()

	func bind_child_focus(ctrl: Control) -> void:
		if ctrl == null:
			return
		ctrl.focus_entered.connect(_on_self_focus_changed.bind(true))
		ctrl.focus_exited.connect(_on_self_focus_changed.bind(false))

	func _on_hover_changed(inside: bool) -> void:
		_hovered = inside
		if inside and _on_info.is_valid():
			_on_info.call(option_title, option_desc)
		queue_redraw()

	func _on_self_focus_changed(focused: bool) -> void:
		_child_focused = focused
		if focused and _on_info.is_valid():
			_on_info.call(option_title, option_desc)
		queue_redraw()

	func _draw() -> void:
		var t: float = _hot_amount
		var hot_bg: Color = UiPalette.ROW_HOT_BG.lerp(Color(0.145, 0.045, 0.052, 0.88), 0.35)
		var bg: Color = UiPalette.ROW_IDLE_BG.lerp(hot_bg, t)
		draw_rect(Rect2(Vector2.ZERO, size), bg, true)
		var line_col: Color = UiPalette.ROW_DIVIDER.lerp(
			Color(UiPalette.ACCENT_CRIMSON.r, UiPalette.ACCENT_CRIMSON.g, UiPalette.ACCENT_CRIMSON.b, 0.32),
			t
		)
		draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x, size.y - 1.0), line_col, 1.0)
		if t > 0.01:
			var bar_h: float = size.y * lerpf(0.35, 1.0, t)
			var bar_y: float = (size.y - bar_h) * 0.5
			var bar_col := UiPalette.ACCENT_CRIMSON
			bar_col.a = t
			draw_rect(Rect2(Vector2(0.0, bar_y), Vector2(3.0, bar_h)), bar_col, true)


class InlineStepperControl extends HBoxContainer:
	var _step_cb: Callable
	var _val_lbl: Label
	var _left_btn: Button
	var _right_btn: Button

	func _init(p_step_cb: Callable, _owner_row: TacticalOptionRow) -> void:
		_step_cb = p_step_cb
		custom_minimum_size = Vector2(264.0, 26.0)
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_constant_override("separation", 6)

		_left_btn = _make_arrow_btn("<")
		_left_btn.pressed.connect(func() -> void:
			grab_focus()
			if _step_cb.is_valid():
				_step_cb.call(-1)
		)
		add_child(_left_btn)

		_val_lbl = Label.new()
		_val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UiFonts.apply_numeric(_val_lbl, 12)
		_val_lbl.modulate = UiPalette.TEXT_TITLE
		_val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_val_lbl)

		_right_btn = _make_arrow_btn(">")
		_right_btn.pressed.connect(func() -> void:
			grab_focus()
			if _step_cb.is_valid():
				_step_cb.call(1)
		)
		add_child(_right_btn)

	func _make_arrow_btn(sym: String) -> Button:
		var btn := Button.new()
		btn.text = sym
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(26.0, 24.0)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", UiPalette.TEXT_SECONDARY)
		btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
		btn.add_theme_color_override("font_pressed_color", UiPalette.ACCENT_CRIMSON)
		var empty := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty)
		btn.add_theme_stylebox_override("hover", empty)
		btn.add_theme_stylebox_override("pressed", empty)
		btn.add_theme_stylebox_override("focus", empty)
		return btn

	func set_value_text(txt: String, is_active: bool) -> void:
		if _val_lbl != null:
			_val_lbl.text = txt
			_val_lbl.modulate = UiPalette.TEXT_TITLE if is_active else UiPalette.TEXT_MUTED

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				grab_focus()
				if _step_cb.is_valid():
					_step_cb.call(1)
				accept_event()
		elif event is InputEventKey:
			var ek := event as InputEventKey
			if not ek.pressed:
				return
			if ek.keycode == KEY_LEFT or ek.is_action("ui_left"):
				if _step_cb.is_valid():
					_step_cb.call(-1)
				accept_event()
			elif ek.keycode == KEY_RIGHT or ek.is_action("ui_right") or ek.keycode == KEY_ENTER or ek.keycode == KEY_KP_ENTER or ek.keycode == KEY_SPACE:
				if _step_cb.is_valid():
					_step_cb.call(1)
				accept_event()
