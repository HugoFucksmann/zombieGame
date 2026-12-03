class_name CommunityPanel
extends Control

## Centro de Mando Estratégico horror AA a pantalla completa (`[C]`, solo en zona segura):
## - Fondo vivo 3D nocturno alrededor de la fogata (`CampfireDiorama3D`): muestra a toda la comunidad
##   y hace avanzar al frente al superviviente seleccionado.
## - Rail vertical izquierdo icónico con badges de puntos sin gastar + panel izquierdo ahumado.
## - Selector rápido superior derecho (`< [Nv. / Retrato / Nombre] >`).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal tab_changed(tab_index: int)
signal close_requested()

enum TabIndex {
	COMMUNITY = 0,
	SKILLS = 1,
	ATTRIBUTES = 2,
}

const TAB_TITLES: Array[String] = [
	"COMUNIDAD",
	"HABILIDADES",
	"ATRIBUTOS",
]

const TAB_ICONS: Array[StringName] = [
	&"tab_community",
	&"tab_skills",
	&"tab_attributes",
]

var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.COMMUNITY
var _alive_ids: Array[StringName] = []
var _inventories: Dictionary = {}
var _char_meta: Dictionary = {}

var _diorama: CampfireDiorama3D
var _smoky_overlay: ColorRect
var _rail_buttons: Array[UiChrome.IconRailButton] = []
var _roster_tab: CommunityRosterTab
var _progression_tab: VBoxContainer
var _progression_slot: VBoxContainer

var _hdr_portrait: UiPortraitRing
var _hdr_level_lbl: Label
var _hdr_name_lbl: Label


func _init() -> void:
	_build_ui()
	_select_tab(_active_tab)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ek := event as InputEventKey
		if ek.pressed and not ek.echo and not (get_viewport().gui_get_focus_owner() is LineEdit):
			if ek.keycode == KEY_Q:
				_select_tab(posmod(_active_tab - 1, _rail_buttons.size()))
				get_viewport().set_input_as_handled()
			elif ek.keycode == KEY_E:
				_select_tab(posmod(_active_tab + 1, _rail_buttons.size()))
				get_viewport().set_input_as_handled()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 1. Diorama 3D nocturno con todos los supervivientes alrededor del fuego
	_diorama = CampfireDiorama3D.new()
	add_child(_diorama)

	# 2. Atmósfera horror (viñeta, niebla fría y grano sutil)
	add_child(UiChrome.make_horror_atmosphere_layer(0.50, 0.0))

	# 3. Capa ahumada izquierda disuelta orgánicamente hacia la escena 3D
	_smoky_overlay = UiChrome.make_smoky_panel_layer(
		Color(0.032, 0.044, 0.056, 0.92),
		0.56,
		0.98,
		0.15
	)
	_smoky_overlay.anchor_left = 0.0
	_smoky_overlay.anchor_top = 0.0
	_smoky_overlay.anchor_right = 0.56
	_smoky_overlay.anchor_bottom = 1.0
	add_child(_smoky_overlay)

	# 4. Contenedor principal: Rail icónico extremo izquierdo + contenido
	var main_h := HBoxContainer.new()
	main_h.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_h.add_theme_constant_override("separation", 0)
	main_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(main_h)

	var rail_panel := PanelContainer.new()
	rail_panel.custom_minimum_size = Vector2(64.0, 0.0)
	rail_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_flat_style(UiPalette.RAIL_BG, UiPalette.BORDER_SUB, 6, 0, 1)
	)
	main_h.add_child(rail_panel)

	var rail_v := VBoxContainer.new()
	rail_v.add_theme_constant_override("separation", 8)
	rail_panel.add_child(rail_v)

	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0.0, 14.0)
	top_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_v.add_child(top_pad)

	var q_badge := UiChrome.make_keycap_badge("Q", 10)
	q_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rail_v.add_child(q_badge)

	for t_idx: int in TAB_TITLES.size():
		var target_idx: int = t_idx
		var rbtn := UiChrome.IconRailButton.new(TAB_ICONS[t_idx], "%s [Q/E]" % TAB_TITLES[t_idx], 48.0)
		rbtn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rbtn.pressed.connect(func() -> void: _select_tab(target_idx))
		rail_v.add_child(rbtn)
		_rail_buttons.append(rbtn)

	var e_badge := UiChrome.make_keycap_badge("E", 10)
	e_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rail_v.add_child(e_badge)

	var rail_sp := Control.new()
	rail_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_v.add_child(rail_sp)

	var close_rail := UiChrome.IconRailButton.new(&"action_back", "Cerrar [C / ESC]", 46.0)
	close_rail.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_rail.pressed.connect(func() -> void: close_requested.emit())
	rail_v.add_child(close_rail)

	var bot_pad := Control.new()
	bot_pad.custom_minimum_size = Vector2(0.0, 10.0)
	bot_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail_v.add_child(bot_pad)

	# Escenario de contenido
	var stage_margin := MarginContainer.new()
	stage_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_margin.add_theme_constant_override("margin_left", 22)
	stage_margin.add_theme_constant_override("margin_top", 18)
	stage_margin.add_theme_constant_override("margin_right", 24)
	stage_margin.add_theme_constant_override("margin_bottom", 18)
	stage_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_h.add_child(stage_margin)

	var tab_stage := Control.new()
	tab_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_margin.add_child(tab_stage)

	# Roster compacto en la mitad izquierda para dejar libre el diorama 3D a la derecha
	_roster_tab = CommunityRosterTab.new()
	_roster_tab.anchor_left = 0.0
	_roster_tab.anchor_top = 0.0
	_roster_tab.anchor_right = 0.44
	_roster_tab.anchor_bottom = 1.0
	tab_stage.add_child(_roster_tab)

	_build_progression_tab(tab_stage)

	_roster_tab.inspect_character_requested.connect(_on_inspect_requested)
	_roster_tab.switch_character_requested.connect(switch_character_requested.emit)
	_roster_tab.toggle_companion_requested.connect(toggle_companion_requested.emit)
	_roster_tab.companion_order_requested.connect(companion_order_requested.emit)
	_roster_tab.simulate_permadeath_requested.connect(simulate_permadeath_requested.emit)

	# 5. Selector rápido de superviviente en esquina superior derecha (< [Nv/Nombre/Retrato] >)
	_build_top_right_switcher()


func _build_top_right_switcher() -> void:
	var top_right := PanelContainer.new()
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.offset_left = -360.0
	top_right.offset_top = 18.0
	top_right.offset_right = -24.0
	top_right.offset_bottom = 72.0
	top_right.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 8)
	)
	add_child(top_right)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	top_right.add_child(row)

	_hdr_portrait = UiPortraitRing.new(36.0, false, true)
	_hdr_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_hdr_portrait)

	var name_v := VBoxContainer.new()
	name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_v.add_theme_constant_override("separation", 1)
	row.add_child(name_v)

	_hdr_level_lbl = Label.new()
	_hdr_level_lbl.text = "NV. 1"
	_hdr_level_lbl.add_theme_font_size_override("font_size", 10)
	_hdr_level_lbl.modulate = UiPalette.HORROR_EMBER
	name_v.add_child(_hdr_level_lbl)

	_hdr_name_lbl = Label.new()
	_hdr_name_lbl.text = "SUPERVIVIENTE"
	_hdr_name_lbl.clip_text = true
	_hdr_name_lbl.add_theme_font_size_override("font_size", 15)
	_hdr_name_lbl.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(_hdr_name_lbl, 2)
	name_v.add_child(_hdr_name_lbl)

	var prev_btn := UiChrome.make_icon_button(&"chevron_left", "Superviviente anterior", Vector2(30.0, 30.0), false)
	prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_btn.pressed.connect(func() -> void: _cycle_selected_char(-1))
	row.add_child(prev_btn)

	var next_btn := UiChrome.make_icon_button(&"chevron_right", "Siguiente superviviente", Vector2(30.0, 30.0), false)
	next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_btn.pressed.connect(func() -> void: _cycle_selected_char(1))
	row.add_child(next_btn)

	var close_btn := Button.new()
	close_btn.text = "×"
	close_btn.tooltip_text = "Cerrar [C / ESC]"
	close_btn.custom_minimum_size = Vector2(30.0, 30.0)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.focus_mode = Control.FOCUS_NONE
	DarkThemeFactory.style_tactical_button(close_btn, false)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(close_btn)


func _cycle_selected_char(step: int) -> void:
	if _alive_ids.is_empty():
		return
	var cur_idx: int = _alive_ids.find(_selected_char_id)
	if cur_idx < 0:
		cur_idx = 0
	var next_idx: int = posmod(cur_idx + step, _alive_ids.size())
	_on_inspect_requested(_alive_ids[next_idx])


func _on_inspect_requested(char_id: StringName) -> void:
	_selected_char_id = char_id
	if _diorama != null:
		_diorama.set_selected_char(char_id, _alive_ids)
	inspect_character_requested.emit(char_id)


func _build_progression_tab(parent: Control) -> void:
	_progression_tab = VBoxContainer.new()
	_progression_tab.anchor_left = 0.0
	_progression_tab.anchor_top = 0.08
	_progression_tab.anchor_right = 0.98
	_progression_tab.anchor_bottom = 1.0
	parent.add_child(_progression_tab)

	_progression_slot = VBoxContainer.new()
	_progression_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progression_tab.add_child(_progression_slot)


func _select_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	if _roster_tab != null:
		_roster_tab.visible = (_active_tab == TabIndex.COMMUNITY)
	if _progression_tab != null:
		_progression_tab.visible = (_active_tab == TabIndex.SKILLS or _active_tab == TabIndex.ATTRIBUTES)
	for i: int in _rail_buttons.size():
		_rail_buttons[i].set_active_rail(i == _active_tab)

	if _smoky_overlay != null:
		var mat := _smoky_overlay.material as ShaderMaterial
		if _active_tab == TabIndex.COMMUNITY:
			_smoky_overlay.anchor_right = 0.56
			if mat != null:
				mat.set_shader_parameter("base_color", Color(0.032, 0.044, 0.056, 0.92))
				mat.set_shader_parameter("fade_start", 0.56)
				mat.set_shader_parameter("fade_end", 0.98)
		else:
			_smoky_overlay.anchor_right = 1.0
			if mat != null:
				mat.set_shader_parameter("base_color", Color(0.026, 0.036, 0.046, 0.94))
				mat.set_shader_parameter("fade_start", 0.80)
				mat.set_shader_parameter("fade_end", 1.0)

	tab_changed.emit(_active_tab)


func get_progression_slot() -> VBoxContainer:
	return _progression_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func set_diorama_context(inventories: Dictionary, char_meta: Dictionary) -> void:
	_inventories = inventories
	_char_meta = char_meta


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	switch_checks: Dictionary = {},
	companion_orders: Dictionary = {}
) -> void:
	if roster == null:
		return
	_alive_ids = roster.get_alive_ids()
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	# Sincronizar diorama 3D con la comunidad viva
	if _diorama != null:
		_diorama.sync_roster(roster, _inventories, _selected_char_id)

	# Sincronizar switcher superior derecho y badges del rail izquierdo
	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {}) as Dictionary
	var sel_meta: Dictionary = _char_meta.get(_selected_char_id, {}) as Dictionary
	var sel_lvl: int = int(sel_meta.get("level", 1))
	var skill_pts: int = int(sel_meta.get("skill_points", 0))
	var stat_pts: int = int(sel_meta.get("stat_points", 0))

	if _hdr_portrait != null:
		var cls_id: StringName = StringName(sel_rec.get("class_id", &"soldier"))
		_hdr_portrait.set_portrait(DarkThemeFactory.get_portrait_texture(cls_id))
	if _hdr_level_lbl != null:
		_hdr_level_lbl.text = "NV. %d" % sel_lvl
	if _hdr_name_lbl != null:
		_hdr_name_lbl.text = str(sel_rec.get("name", "SUPERVIVIENTE")).to_upper()

	if _rail_buttons.size() > TabIndex.ATTRIBUTES:
		_rail_buttons[TabIndex.SKILLS].set_badge(str(skill_pts) if skill_pts > 0 else "")
		_rail_buttons[TabIndex.ATTRIBUTES].set_badge(str(stat_pts) if stat_pts > 0 else "")

	_roster_tab.refresh(roster, class_names, switch_checks, _selected_char_id, companion_orders, _char_meta)
