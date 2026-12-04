class_name ProgressionPanel
extends VBoxContainer

## Panel de progresión:
## - Modo Habilidades: lienzo 360° a pantalla completa con inspector flotante y HUD inferior integrado.
## - Modo Atributos: cabecera de XP/puntos + ProgressionAttributesView con barras graduadas y resumen efectivo.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()

enum ViewMode {
	ALL = 0,
	SKILL_TREE = 1,
	ATTRIBUTES = 2,
}

var _top_bar_panel: PanelContainer
var _header_label: Label
var _xp_bar: UiChrome.SegmentedStatBar
var _points_label: Label
var _left_box: VBoxContainer
var _attributes_view: ProgressionAttributesView
var _tree_canvas: SkillTreeCanvas

var _current_char_id: StringName = &""
var _selected_skill_id: StringName = &""
var _last_prog: CharacterProgressionLogic
var _view_mode: int = ViewMode.SKILL_TREE


func _ready() -> void:
	_build_layout()
	set_view_mode(_view_mode)


func _build_layout() -> void:
	add_theme_constant_override("separation", 0)
	_top_bar_panel = _build_top_bar()
	add_child(_top_bar_panel)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	add_child(columns)

	_left_box = _build_skill_tree_box()
	columns.add_child(_left_box)

	_attributes_view = ProgressionAttributesView.new()
	_attributes_view.stat_invest_requested.connect(func(stat_id: StringName) -> void:
		if _current_char_id != &"":
			stat_invest_requested.emit(_current_char_id, stat_id)
	)
	columns.add_child(_attributes_view)


func _build_top_bar() -> PanelContainer:
	var top_bar_panel := PanelContainer.new()
	top_bar_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.58, UiPalette.BORDER_RECESSED, 12))

	var top_v := VBoxContainer.new()
	top_v.add_theme_constant_override("separation", 8)
	top_bar_panel.add_child(top_v)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top_v.add_child(top_row)

	_header_label = Label.new()
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 15)
	_header_label.modulate = UiPalette.TEXT_TITLE
	_header_label.text = "Superviviente"
	top_row.add_child(_header_label)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 12)
	_points_label.modulate = UiPalette.TEXT_SECONDARY
	_points_label.text = "Pts. Árbol: 0 · Pts. Stats: 0"
	top_row.add_child(_points_label)

	if OS.is_debug_build():
		var xp_btn := Button.new()
		xp_btn.text = "+50 XP"
		xp_btn.tooltip_text = "Otorgar 50 XP de prueba al personaje activo"
		xp_btn.custom_minimum_size = Vector2(78, 28)
		DarkThemeFactory.style_tactical_button(xp_btn, false)
		xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
		top_row.add_child(xp_btn)

	_xp_bar = UiChrome.SegmentedStatBar.new(0.0, 100.0, 0.0, UiPalette.XP_BAR_FILL, 10)
	_xp_bar.custom_minimum_size = Vector2(0, 10)
	top_v.add_child(_xp_bar)

	return top_bar_panel


func _build_skill_tree_box() -> VBoxContainer:
	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 0)

	_tree_canvas = SkillTreeCanvas.new()
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.node_selected.connect(_on_node_selected)
	_tree_canvas.node_activate_requested.connect(_on_skill_invest_from_ui)
	_tree_canvas.test_xp_requested.connect(func() -> void: test_xp_requested.emit())
	var inspector: SkillNodeInspector = _tree_canvas.get_inspector()
	if inspector != null:
		inspector.invest_requested.connect(_on_skill_invest_from_ui)
	left_vbox.add_child(_tree_canvas)

	return left_vbox


func set_view_mode(mode: int) -> void:
	_view_mode = mode
	if _left_box == null or _attributes_view == null:
		return
	match _view_mode:
		ViewMode.SKILL_TREE:
			if _top_bar_panel != null:
				_top_bar_panel.visible = false
			add_theme_constant_override("separation", 0)
			_left_box.visible = true
			_attributes_view.visible = false
		ViewMode.ATTRIBUTES:
			if _top_bar_panel != null:
				_top_bar_panel.visible = true
			add_theme_constant_override("separation", 10)
			_left_box.visible = false
			_attributes_view.visible = true
		_:
			if _top_bar_panel != null:
				_top_bar_panel.visible = true
			add_theme_constant_override("separation", 10)
			_left_box.visible = true
			_attributes_view.visible = true


func refresh(prog: CharacterProgressionLogic, char_name: String, _is_active: bool) -> void:
	if prog == null:
		return
	var char_changed: bool = (_current_char_id != prog.char_id)
	_last_prog = prog
	_current_char_id = prog.char_id
	var cap_tag: String = " (MÁX)" if prog.level >= prog.get_max_level() else ""
	_header_label.text = "%s · %s · Nv.%d%s" % [
		char_name,
		prog.class_data.specialty_label,
		prog.level,
		cap_tag,
	]
	_xp_bar.set_values(0.0, float(maxi(1, prog.xp_to_next)), float(prog.xp), UiPalette.XP_BAR_FILL, 10)
	_points_label.text = "XP %d/%d  ·  Árbol %d  ·  Stats %d" % [
		prog.xp,
		prog.xp_to_next,
		prog.available_skill_points,
		prog.available_stat_points,
	]

	if char_changed or prog.find_skill_node(_selected_skill_id) == null:
		var start_id: StringName = prog.get_starting_skill_id()
		if start_id != &"":
			_selected_skill_id = start_id
		else:
			var all_nodes: Array[SkillNodeData] = prog.get_all_skill_nodes()
			if not all_nodes.is_empty() and all_nodes[0] != null:
				_selected_skill_id = all_nodes[0].skill_id

	_tree_canvas.set_data(prog, _selected_skill_id)
	_attributes_view.refresh(prog)


func _on_node_selected(skill_id: StringName) -> void:
	_selected_skill_id = skill_id


func _on_skill_invest_from_ui(skill_id: StringName) -> void:
	if _current_char_id != &"" and skill_id != &"":
		skill_invest_requested.emit(_current_char_id, skill_id)
