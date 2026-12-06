class_name CommunityPanel
extends Control

## Centro de Mando Estratégico PC a pantalla completa (`[C]`, solo en zona segura):
## - Fondo vivo 3D nocturno alrededor de la fogata (`CampfireDiorama3D`) con niebla atmosférica.
## - Barra superior unificada `[Q/E]` (`UiTabStrip`) con badges de puntos y selector de superviviente.
## - Sin cajas pesadas ni botón de prueba de muerte permanente.

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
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

var _selected_char_id: StringName = &""
var _active_tab: int = TabIndex.COMMUNITY
var _alive_ids: Array[StringName] = []
var _inventories: Dictionary = {}
var _char_meta: Dictionary = {}

var _diorama: CampfireDiorama3D
var _smoky_overlay: ColorRect
var _tab_strip: UiTabStrip
var _stage_margin: MarginContainer
var _roster_tab: CommunityRosterTab
var _progression_tab: VBoxContainer
var _progression_slot: VBoxContainer
var _footer_bar: HBoxContainer

var _hdr_portrait: UiPortraitRing
var _hdr_level_lbl: Label
var _hdr_name_lbl: Label


func _init() -> void:
	_build_ui()
	_select_tab(_active_tab)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if visible:
		modulate.a = 1.0
		if _stage_margin != null:
			UiChrome.animate_panel_enter(_stage_margin, null, 0.14)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _tab_strip == null:
		return
	var next_tab: int = _tab_strip.resolve_qe_step(event, _active_tab, get_viewport())
	if next_tab >= 0:
		_select_tab(next_tab)
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# 0. Fondo sólido obsidiana para impedir que se filtre el mundo del juego durante transiciones
	var solid_bg := ColorRect.new()
	solid_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	solid_bg.color = Color(0.010, 0.012, 0.016, 1.0)
	solid_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(solid_bg)

	# 1. Diorama 3D nocturno con todos los supervivientes alrededor del fuego
	_diorama = CampfireDiorama3D.new()
	add_child(_diorama)

	# 2. Niebla y atmósfera sutil sobre el diorama
	add_child(UiChrome.make_menu_fog_layer(0.75, UiPalette.FOG_MIST_TINT, 0.54, 0.0, 0.18))

	# 3. Capa ahumada izquierda disuelta orgánicamente hacia la escena 3D
	_smoky_overlay = UiChrome.make_smoky_panel_layer(
		Color(0.022, 0.026, 0.034, 0.90),
		0.48,
		0.96,
		0.14
	)
	_smoky_overlay.anchor_left = 0.0
	_smoky_overlay.anchor_top = 0.0
	_smoky_overlay.anchor_right = 0.56
	_smoky_overlay.anchor_bottom = 1.0
	add_child(_smoky_overlay)

	# 4. Estructura vertical limpia: Cabecera superior [Q/E] + Escenario
	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 0)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_v)

	_build_top_bar(root_v)

	_stage_margin = MarginContainer.new()
	_stage_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage_margin.add_theme_constant_override("margin_left", 42)
	_stage_margin.add_theme_constant_override("margin_top", 16)
	_stage_margin.add_theme_constant_override("margin_right", 42)
	_stage_margin.add_theme_constant_override("margin_bottom", 20)
	_stage_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(_stage_margin)

	var tab_stage := Control.new()
	tab_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_margin.add_child(tab_stage)

	# Roster en el tercio izquierdo para dejar visible el diorama 3D a la derecha
	var roster_col := VBoxContainer.new()
	roster_col.anchor_left = 0.0
	roster_col.anchor_top = 0.0
	roster_col.anchor_right = 0.44
	roster_col.anchor_bottom = 1.0
	roster_col.add_theme_constant_override("separation", 10)
	roster_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_stage.add_child(roster_col)

	_roster_tab = CommunityRosterTab.new()
	_roster_tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_col.add_child(_roster_tab)

	_footer_bar = UiChrome.make_left_footer_bar([
		{"key": "Q/E", "label": "Pestañas"},
		{"key": "C / Esc", "label": "Cerrar"},
	])
	roster_col.add_child(_footer_bar)

	_build_progression_tab(tab_stage)

	_roster_tab.inspect_character_requested.connect(_on_inspect_requested)
	_roster_tab.switch_character_requested.connect(switch_character_requested.emit)
	_roster_tab.toggle_companion_requested.connect(toggle_companion_requested.emit)
	_roster_tab.companion_order_requested.connect(companion_order_requested.emit)


func _build_top_bar(parent: VBoxContainer) -> void:
	var top_bg := PanelContainer.new()
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.020, 0.024, 0.030, 0.72)
	top_sb.border_color = Color(1.0, 1.0, 1.0, 0.08)
	top_sb.border_width_bottom = 1
	top_sb.content_margin_left = 42.0
	top_sb.content_margin_top = 12.0
	top_sb.content_margin_right = 32.0
	top_sb.content_margin_bottom = 8.0
	top_bg.add_theme_stylebox_override("panel", top_sb)
	parent.add_child(top_bg)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bg.add_child(top_row)

	_tab_strip = UiTabStrip.new(TAB_TITLES, true)
	_tab_strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tab_strip.tab_selected.connect(_select_tab)
	top_row.add_child(_tab_strip)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	# Selector rápido de superviviente sin caja pesada
	var switcher := HBoxContainer.new()
	switcher.add_theme_constant_override("separation", 10)
	switcher.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(switcher)

	var accent_bar := ColorRect.new()
	accent_bar.color = UiPalette.ACCENT_CRIMSON
	accent_bar.custom_minimum_size = Vector2(2.0, 28.0)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	switcher.add_child(accent_bar)

	_hdr_portrait = UiPortraitRing.new(32.0, false, true)
	_hdr_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	switcher.add_child(_hdr_portrait)

	var name_v := VBoxContainer.new()
	name_v.custom_minimum_size = Vector2(138.0, 0.0)
	name_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_v.add_theme_constant_override("separation", 0)
	switcher.add_child(name_v)

	_hdr_level_lbl = Label.new()
	_hdr_level_lbl.text = "NV. 1"
	UiFonts.apply_numeric(_hdr_level_lbl, 10)
	_hdr_level_lbl.modulate = UiPalette.ACCENT_CRIMSON
	name_v.add_child(_hdr_level_lbl)

	_hdr_name_lbl = Label.new()
	_hdr_name_lbl.text = "SUPERVIVIENTE"
	_hdr_name_lbl.clip_text = true
	UiFonts.apply_display(_hdr_name_lbl, 15)
	_hdr_name_lbl.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(_hdr_name_lbl, 2)
	name_v.add_child(_hdr_name_lbl)

	var prev_btn := UiChrome.make_icon_button(&"chevron_left", "Superviviente anterior", Vector2(28.0, 28.0), false)
	prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prev_btn.pressed.connect(func() -> void: _cycle_selected_char(-1))
	switcher.add_child(prev_btn)

	var next_btn := UiChrome.make_icon_button(&"chevron_right", "Siguiente superviviente", Vector2(28.0, 28.0), false)
	next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	next_btn.pressed.connect(func() -> void: _cycle_selected_char(1))
	switcher.add_child(next_btn)

	var close_btn: Button = UiChrome.make_close_button("Cerrar [C / ESC]", Vector2(28.0, 28.0))
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	switcher.add_child(close_btn)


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
	_progression_tab.anchor_top = 0.0
	_progression_tab.anchor_right = 1.0
	_progression_tab.anchor_bottom = 1.0
	parent.add_child(_progression_tab)

	_progression_slot = VBoxContainer.new()
	_progression_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progression_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_progression_tab.add_child(_progression_slot)


func _select_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	var is_community: bool = (_active_tab == TabIndex.COMMUNITY)
	var is_skills: bool = (_active_tab == TabIndex.SKILLS)

	if _roster_tab != null and _roster_tab.get_parent() != null:
		(_roster_tab.get_parent() as Control).visible = is_community
	if _progression_tab != null:
		_progression_tab.visible = not is_community
	if _tab_strip != null:
		_tab_strip.set_active_index(_active_tab)

	if _stage_margin != null:
		if is_skills:
			_stage_margin.add_theme_constant_override("margin_left", 0)
			_stage_margin.add_theme_constant_override("margin_top", 0)
			_stage_margin.add_theme_constant_override("margin_right", 0)
			_stage_margin.add_theme_constant_override("margin_bottom", 0)
		elif is_community:
			_stage_margin.add_theme_constant_override("margin_left", 42)
			_stage_margin.add_theme_constant_override("margin_top", 16)
			_stage_margin.add_theme_constant_override("margin_right", 42)
			_stage_margin.add_theme_constant_override("margin_bottom", 20)
		else:
			_stage_margin.add_theme_constant_override("margin_left", 52)
			_stage_margin.add_theme_constant_override("margin_top", 22)
			_stage_margin.add_theme_constant_override("margin_right", 52)
			_stage_margin.add_theme_constant_override("margin_bottom", 24)

	if _smoky_overlay != null:
		var mat := _smoky_overlay.material as ShaderMaterial
		if is_community:
			_smoky_overlay.anchor_right = 0.56
			if mat != null:
				mat.set_shader_parameter("base_color", Color(0.022, 0.026, 0.034, 0.90))
				mat.set_shader_parameter("fade_start", 0.48)
				mat.set_shader_parameter("fade_end", 0.96)
		elif is_skills:
			_smoky_overlay.anchor_right = 1.0
			if mat != null:
				mat.set_shader_parameter("base_color", Color(0.024, 0.030, 0.040, 0.96))
				mat.set_shader_parameter("fade_start", 1.08)
				mat.set_shader_parameter("fade_end", 1.28)
		else:
			_smoky_overlay.anchor_right = 1.0
			if mat != null:
				mat.set_shader_parameter("base_color", Color(0.020, 0.025, 0.032, 0.94))
				mat.set_shader_parameter("fade_start", 0.85)
				mat.set_shader_parameter("fade_end", 1.05)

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
	switch_checks: Dictionary = {},
	companion_orders: Dictionary = {}
) -> void:
	if roster == null:
		return
	_alive_ids = roster.get_alive_ids()
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	if _diorama != null:
		_diorama.sync_roster(roster, _inventories, _selected_char_id)

	var sel_rec: Dictionary = roster.members.get(_selected_char_id, {}) as Dictionary
	var sel_meta: Dictionary = _char_meta.get(_selected_char_id, {}) as Dictionary
	var sel_lvl: int = int(sel_meta.get("level", 1))
	var skill_pts: int = int(sel_meta.get("skill_points", 0))
	var stat_pts: int = int(sel_meta.get("stat_points", 0))

	if _hdr_portrait != null:
		var raw_skin := StringName(str(sel_rec.get("skin_id", "")))
		var skin_id: StringName = raw_skin if raw_skin != &"" else GameDataCatalog.DEFAULT_SKIN_ID
		_hdr_portrait.set_portrait(DarkThemeFactory.get_portrait_texture(skin_id))
	if _hdr_level_lbl != null:
		_hdr_level_lbl.text = "NV. %d" % sel_lvl
	if _hdr_name_lbl != null:
		_hdr_name_lbl.text = str(sel_rec.get("name", "SUPERVIVIENTE")).to_upper()

	if _tab_strip != null:
		_tab_strip.set_badge(TabIndex.SKILLS, str(skill_pts) if skill_pts > 0 else "")
		_tab_strip.set_badge(TabIndex.ATTRIBUTES, str(stat_pts) if stat_pts > 0 else "")

	_roster_tab.refresh(roster, switch_checks, _selected_char_id, companion_orders, _char_meta)
