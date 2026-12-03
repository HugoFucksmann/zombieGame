class_name SkillNodeInspector
extends PanelContainer

## Inspector inferior del nodo seleccionado en el árbol de habilidades.
## Muestra categoría, tema del cluster, bonos/planos, estado y botón de compra permanente.

signal invest_requested(skill_id: StringName)

var _node_detail_label: Label
var _invest_skill_btn: Button
var _selected_skill_id: StringName = &""


func _init() -> void:
	_build_ui()


func _build_ui() -> void:
	add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.68, UiPalette.BORDER_SUB, 12))

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 14)
	add_child(detail_row)

	_node_detail_label = Label.new()
	_node_detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_node_detail_label.custom_minimum_size = Vector2(0, 56)
	_node_detail_label.add_theme_font_size_override("font_size", 12)
	detail_row.add_child(_node_detail_label)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "Invertir (+1 fijo)"
	_invest_skill_btn.custom_minimum_size = Vector2(162, 46)
	DarkThemeFactory.style_tactical_button(_invest_skill_btn, true)
	_invest_skill_btn.pressed.connect(func() -> void:
		if _selected_skill_id != &"":
			invest_requested.emit(_selected_skill_id)
	)
	detail_row.add_child(_invest_skill_btn)

	add_child(UiChrome.CornerReticleFrame.new(8.0, UiPalette.BRACKET_ACCENT))


func refresh(prog: CharacterProgressionLogic, skill_id: StringName) -> void:
	_selected_skill_id = skill_id
	if prog == null or _node_detail_label == null or _invest_skill_btn == null:
		return

	var node: SkillNodeData = prog.find_skill_node(skill_id)
	if node == null:
		_node_detail_label.text = "Seleccioná un nodo del árbol compartido (arrastrá para mover, rueda para zoom)."
		_node_detail_label.modulate = SkillTreePalette.INSPECTOR_COLOR_EMPTY
		_invest_skill_btn.text = "Comprar"
		_invest_skill_btn.disabled = true
		return

	var st: Dictionary = prog.get_skill_status(node.skill_id)
	var rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
	var t_name: String = _get_node_type_label(node.node_type)

	var scope_txt: String = "ESPECIAL" if node.node_scope == SkillNodeData.NodeScope.SPECIAL else "COMÚN"
	if node.cluster_theme != SkillNodeData.ClusterTheme.NONE:
		scope_txt += " (%s)" % SkillTreePalette.get_cluster_theme_label(node.cluster_theme)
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
		_node_detail_label.modulate = SkillTreePalette.INSPECTOR_COLOR_BLOCKED
	elif pending_warn and not is_owned:
		_node_detail_label.modulate = SkillTreePalette.INSPECTOR_COLOR_WARN
	elif is_owned:
		_node_detail_label.modulate = SkillTreePalette.INSPECTOR_COLOR_OWNED
	else:
		_node_detail_label.modulate = SkillTreePalette.INSPECTOR_COLOR_DEFAULT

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


static func _get_node_type_label(node_type: SkillNodeData.NodeType) -> String:
	match node_type:
		SkillNodeData.NodeType.NOTABLE: return "Notable"
		SkillNodeData.NodeType.KEYSTONE: return "Keystone"
		SkillNodeData.NodeType.START: return "Inicio"
		SkillNodeData.NodeType.CENTER: return "Centro"
	return "Normal"
