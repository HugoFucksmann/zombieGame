class_name ProgressionPanel
extends VBoxContainer

## Panel de progresión estilo Path of Exile / Diablo 2:
## - Cabecera de XP/nivel + puntos disponibles.
## - Modo Habilidades: SkillTreeCanvas interactivo + inspector inferior.
## - Modo Atributos: ProgressionAttributesView con barras y resumen efectivo.

signal skill_invest_requested(char_id: StringName, skill_id: StringName)
signal stat_invest_requested(char_id: StringName, stat_id: StringName)
signal test_xp_requested()

enum ViewMode {
	ALL = 0,
	SKILL_TREE = 1,
	ATTRIBUTES = 2,
}

var _header_label: Label
var _xp_bar: ProgressBar
var _points_label: Label
var _left_panel: PanelContainer
var _attributes_view: ProgressionAttributesView
var _tree_canvas: SkillTreeCanvas
var _node_detail_label: Label
var _invest_skill_btn: Button

var _current_char_id: StringName = &""
var _selected_skill_id: StringName = &""
var _last_prog: CharacterProgressionLogic
var _view_mode: int = ViewMode.SKILL_TREE


func _ready() -> void:
	_build_layout()
	set_view_mode(_view_mode)


func _build_layout() -> void:
	add_theme_constant_override("separation", 8)
	add_child(_build_top_bar())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)

	_left_panel = _build_skill_tree_panel()
	columns.add_child(_left_panel)

	_attributes_view = ProgressionAttributesView.new()
	_attributes_view.stat_invest_requested.connect(func(stat_id: StringName) -> void:
		if _current_char_id != &"":
			stat_invest_requested.emit(_current_char_id, stat_id)
	)
	columns.add_child(_attributes_view)


func _build_top_bar() -> PanelContainer:
	var top_bar_panel := PanelContainer.new()
	top_bar_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10))

	var top_v := VBoxContainer.new()
	top_v.add_theme_constant_override("separation", 6)
	top_bar_panel.add_child(top_v)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_v.add_child(top_row)

	_header_label = Label.new()
	_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_label.add_theme_font_size_override("font_size", 15)
	_header_label.modulate = Color(0.95, 0.88, 0.70, 1.0)
	_header_label.text = "Superviviente"
	top_row.add_child(_header_label)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 12)
	_points_label.modulate = Color(0.86, 0.88, 0.82, 1.0)
	_points_label.text = "Pts. Árbol: 0 · Pts. Stats: 0"
	top_row.add_child(_points_label)

	if OS.is_debug_build():
		var xp_btn := Button.new()
		xp_btn.text = "+50 XP"
		xp_btn.tooltip_text = "Otorgar 50 XP de prueba al personaje activo"
		DarkThemeFactory.style_tactical_button(xp_btn, false)
		xp_btn.pressed.connect(func() -> void: test_xp_requested.emit())
		top_row.add_child(xp_btn)

	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 10)
	_xp_bar.show_percentage = false
	DarkThemeFactory.style_progress_bar(_xp_bar, Color(0.78, 0.60, 0.22, 0.96))
	top_v.add_child(_xp_bar)

	return top_bar_panel


func _build_skill_tree_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10))

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	panel.add_child(left_vbox)

	_tree_canvas = SkillTreeCanvas.new()
	_tree_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_canvas.node_selected.connect(_on_node_selected)
	left_vbox.add_child(_tree_canvas)

	var detail_card := PanelContainer.new()
	detail_card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, Color(0.84, 0.85, 0.88, 0.98)))
	left_vbox.add_child(detail_card)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 12)
	detail_card.add_child(detail_row)

	_node_detail_label = Label.new()
	_node_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_detail_label.custom_minimum_size = Vector2(0, 52)
	_node_detail_label.add_theme_font_size_override("font_size", 12)
	detail_row.add_child(_node_detail_label)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "Invertir (+1 fijo)"
	_invest_skill_btn.custom_minimum_size = Vector2(146, 44)
	DarkThemeFactory.style_tactical_button(_invest_skill_btn, true)
	_invest_skill_btn.pressed.connect(func() -> void:
		if _current_char_id != &"" and _selected_skill_id != &"":
			skill_invest_requested.emit(_current_char_id, _selected_skill_id)
	)
	detail_row.add_child(_invest_skill_btn)

	return panel


func set_view_mode(mode: int) -> void:
	_view_mode = mode
	if _left_panel == null or _attributes_view == null:
		return
	match _view_mode:
		ViewMode.SKILL_TREE:
			_left_panel.visible = true
			_attributes_view.visible = false
		ViewMode.ATTRIBUTES:
			_left_panel.visible = false
			_attributes_view.visible = true
		_:
			_left_panel.visible = true
			_attributes_view.visible = true


func refresh(prog: CharacterProgressionLogic, char_name: String, is_active: bool) -> void:
	if prog == null:
		return
	var char_changed: bool = (_current_char_id != prog.char_id)
	_last_prog = prog
	_current_char_id = prog.char_id
	var active_tag: String = "ACTIVO" if is_active else "BASE / ACOMPAÑANTE"
	var cap_tag: String = " (MÁX)" if prog.level >= prog.get_max_level() else ""
	_header_label.text = "%s — %s (%s) · Nv.%d%s  [%s]" % [
		char_name,
		prog.class_data.display_name,
		prog.class_data.specialty_label,
		prog.level,
		cap_tag,
		active_tag,
	]
	_xp_bar.max_value = prog.xp_to_next
	_xp_bar.value = prog.xp
	_points_label.text = "XP %d/%d  ·  Árbol: %d  ·  Stats: %d" % [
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
	_refresh_selected_node_detail()
	_attributes_view.refresh(prog)


func _on_node_selected(skill_id: StringName) -> void:
	_selected_skill_id = skill_id
	_refresh_selected_node_detail()


func _refresh_selected_node_detail() -> void:
	if _last_prog == null:
		return
	var node: SkillNodeData = _last_prog.find_skill_node(_selected_skill_id)
	if node == null:
		_node_detail_label.text = "Seleccioná un nodo del árbol compartido (arrastrá para mover, rueda para zoom)."
		_node_detail_label.modulate = Color(0.88, 0.88, 0.84, 1.0)
		_invest_skill_btn.text = "Comprar"
		_invest_skill_btn.disabled = true
		return

	var st: Dictionary = _last_prog.get_skill_status(node.skill_id)
	var rank: int = int(_last_prog.skill_ranks.get(node.skill_id, 0))
	var t_name: String = "Normal"
	match node.node_type:
		SkillNodeData.NodeType.NOTABLE:
			t_name = "Notable"
		SkillNodeData.NodeType.KEYSTONE:
			t_name = "Keystone"
		SkillNodeData.NodeType.START:
			t_name = "Inicio"
		SkillNodeData.NodeType.CENTER:
			t_name = "Centro"

	var scope_txt: String = "ESPECIAL" if node.node_scope == SkillNodeData.NodeScope.SPECIAL else "COMÚN"
	if node.cluster_theme != SkillNodeData.ClusterTheme.NONE:
		scope_txt += " (%s)" % SkillNodeData.get_cluster_theme_label(node.cluster_theme)
	var cat_txt: String = " · %s" % scope_txt
	if node.weapon_category >= 0:
		cat_txt += " · Solo %s" % RangedWeaponData.get_category_label(node.weapon_category as RangedWeaponData.WeaponCategory)

	var bp_txt: String = ""
	if not node.unlocked_blueprints.is_empty():
		bp_txt = " | Planos: %s" % GameDataCatalog.format_blueprint_list(node.unlocked_blueprints)

	var is_owned: bool = bool(st.get("owned", false))
	var is_own_start: bool = bool(st.get("is_own_start", false))
	var is_other_start: bool = bool(st.get("is_other_start", false))
	var pending_warn: bool = bool(st.get("pending_warn", false))
	var pending_blocked: bool = bool(st.get("pending_blocked", false))
	var can_buy: bool = bool(st.get("can_buy", false))
	var reason: String = str(st.get("reason", ""))

	var state_badge: String = "BLOQUEADO"
	if is_own_start:
		state_badge = "INICIO DE TU CLASE"
	elif is_other_start:
		state_badge = "INICIO DE OTRA CLASE"
	elif is_owned:
		state_badge = "ADQUIRIDO"
	elif pending_blocked:
		state_badge = "PENDIENTE (NO COMPRABLE)"
	elif can_buy and pending_warn:
		state_badge = "COMPRABLE CON AVISO"
	elif can_buy:
		state_badge = "DISPONIBLE (1 pt)"

	var extra_line: String = ""
	if not reason.is_empty() and not is_owned:
		extra_line = "\n[%s] %s" % [state_badge, reason]
	else:
		extra_line = "\nEstado: %s" % state_badge

	_node_detail_label.text = "[%s · %s%s] %s (%d/%d)%s — %s%s" % [
		node.branch_name,
		t_name,
		cat_txt,
		node.display_name,
		rank,
		node.max_rank,
		bp_txt,
		node.description,
		extra_line,
	]

	if pending_blocked:
		_node_detail_label.modulate = Color(0.95, 0.62, 0.58, 1.0)
	elif pending_warn and not is_owned:
		_node_detail_label.modulate = Color(0.98, 0.80, 0.48, 1.0)
	elif is_owned:
		_node_detail_label.modulate = Color(0.76, 0.96, 0.80, 1.0)
	else:
		_node_detail_label.modulate = Color(0.92, 0.92, 0.88, 1.0)

	if is_own_start:
		_invest_skill_btn.text = "INICIO CLASE"
	elif is_other_start:
		_invest_skill_btn.text = "OTRA CLASE"
	elif is_owned:
		_invest_skill_btn.text = "ADQUIRIDO"
	elif pending_blocked:
		_invest_skill_btn.text = "PENDIENTE"
	elif can_buy and pending_warn:
		_invest_skill_btn.text = "Comprar (c/aviso)"
	else:
		_invest_skill_btn.text = "Comprar (1 pt)"
	_invest_skill_btn.disabled = not can_buy
