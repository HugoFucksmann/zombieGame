class_name SkillNodeInspector
extends PanelContainer

## Inspector editorial flotante del nodo seleccionado (esquina superior izquierda):
## Muestra título en mayúsculas, coste/estado, rama/arma, descripción limpia y acción de compra.

signal invest_requested(skill_id: StringName)

var _title_label: Label
var _cost_label: Label
var _branch_label: Label
var _desc_label: Label
var _invest_skill_btn: Button
var _hint_label: Label
var _selected_skill_id: StringName = &""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_ui()


func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.036, 0.042, 0.052, 0.86)
	sb.border_color = UiPalette.ACCENT_CRIMSON
	sb.border_width_left = 3
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(336.0, 0.0)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	_title_label = Label.new()
	_title_label.text = "SELECCIONA UN NODO"
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiFonts.apply_display(_title_label, 20)
	_title_label.modulate = SkillTreePalette.INSPECTOR_TITLE_COLOR
	DarkThemeFactory.apply_text_outline(_title_label, 2)
	col.add_child(_title_label)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 12)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta_row)

	_cost_label = Label.new()
	_cost_label.text = "—"
	UiFonts.apply_header(_cost_label, 11)
	_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_LOCKED
	DarkThemeFactory.apply_text_outline(_cost_label, 1)
	meta_row.add_child(_cost_label)

	_branch_label = Label.new()
	_branch_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_branch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_branch_label.text = ""
	UiFonts.apply_header(_branch_label, 11)
	_branch_label.modulate = SkillTreePalette.INSPECTOR_META_MUTED
	DarkThemeFactory.apply_text_outline(_branch_label, 1)
	meta_row.add_child(_branch_label)

	var rule := ColorRect.new()
	rule.color = Color(1.0, 1.0, 1.0, 0.12)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rule)

	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(308.0, 36.0)
	_desc_label.add_theme_font_override("font", UiFonts.get_body_font())
	_desc_label.add_theme_font_size_override("font_size", 12)
	_desc_label.modulate = SkillTreePalette.INSPECTOR_DESC_COLOR
	DarkThemeFactory.apply_text_outline(_desc_label, 1)
	col.add_child(_desc_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	action_row.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(action_row)

	_invest_skill_btn = Button.new()
	_invest_skill_btn.text = "ADQUIRIR"
	_invest_skill_btn.custom_minimum_size = Vector2(148.0, 30.0)
	_invest_skill_btn.focus_mode = Control.FOCUS_NONE
	_invest_skill_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiFonts.apply_header(_invest_skill_btn, 12)
	DarkThemeFactory.style_tactical_button(_invest_skill_btn, true)
	var buy_norm: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "normal")
	buy_norm.border_color = UiPalette.ACCENT_CRIMSON
	buy_norm.border_width_left = 3
	buy_norm.set_corner_radius_all(0)
	var buy_hov: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "hover")
	buy_hov.border_color = Color(1.0, 0.72, 0.72, 0.96)
	buy_hov.border_width_left = 3
	buy_hov.set_corner_radius_all(0)
	_invest_skill_btn.add_theme_stylebox_override("normal", buy_norm)
	_invest_skill_btn.add_theme_stylebox_override("hover", buy_hov)
	_invest_skill_btn.add_theme_stylebox_override("focus", buy_hov)
	_invest_skill_btn.pressed.connect(func() -> void:
		if _selected_skill_id != &"":
			invest_requested.emit(_selected_skill_id)
	)
	action_row.add_child(_invest_skill_btn)

	_hint_label = Label.new()
	_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_label.add_theme_font_size_override("font_size", 10)
	_hint_label.modulate = SkillTreePalette.INSPECTOR_META_MUTED
	_hint_label.text = "Doble clic en nodo"
	action_row.add_child(_hint_label)


func refresh(prog: CharacterProgressionLogic, skill_id: StringName) -> void:
	_selected_skill_id = skill_id
	if prog == null or _title_label == null:
		return

	var node: SkillNodeData = prog.find_skill_node(skill_id)
	if node == null:
		var is_empty_tree: bool = prog.skill_ranks.is_empty()
		_title_label.text = "ELIGE TU ORIGEN" if is_empty_tree else "ÁRBOL DE HABILIDADES"
		_cost_label.text = "1 PUNTO INICIAL" if is_empty_tree else "EXPLORA LOS NODOS"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_BUYABLE if is_empty_tree else SkillTreePalette.INSPECTOR_COST_LOCKED
		_branch_label.text = "6 puertas abiertas" if is_empty_tree else ""
		_desc_label.text = (
			"Selecciona cualquiera de los 6 nodos de origen iluminados en el centro para iniciar tu especialización."
			if is_empty_tree
			else "Selecciona un nodo del árbol para inspeccionar su mejora."
		)
		_invest_skill_btn.visible = false
		_hint_label.visible = false
		return

	var st: Dictionary = prog.get_skill_status(node.skill_id)
	var rank: int = int(prog.skill_ranks.get(node.skill_id, 0))
	var is_owned: bool = bool(st.get("owned", false))
	var is_start_node: bool = bool(st.get("is_start_node", node.is_starting_node))
	var pending_warn: bool = bool(st.get("pending_warn", false))
	var pending_blocked: bool = bool(st.get("pending_blocked", false))
	var can_buy: bool = bool(st.get("can_buy", false))
	var reason: String = str(st.get("reason", ""))

	_title_label.text = node.display_name.to_upper()

	var type_tag: String = _get_node_type_label(node.node_type)
	var branch_parts: Array[String] = [node.branch_name]
	if type_tag != "Normal":
		branch_parts.append(type_tag)
	if node.node_scope == SkillNodeData.NodeScope.SPECIAL and node.node_type != SkillNodeData.NodeType.KEYSTONE:
		branch_parts.append("Especial")
	if node.weapon_category >= 0:
		branch_parts.append(RangedWeaponData.get_category_label(node.weapon_category as RangedWeaponData.WeaponCategory))
	_branch_label.text = " · ".join(branch_parts)

	if is_owned and is_start_node:
		_cost_label.text = "ORIGEN ADQUIRIDO"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_OWNED
	elif is_owned:
		_cost_label.text = "ADQUIRIDO (%d/%d)" % [rank, node.max_rank]
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_OWNED
	elif pending_blocked:
		_cost_label.text = "PENDIENTE"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_BLOCKED
	elif can_buy and pending_warn:
		_cost_label.text = "1 PUNTO · CON AVISO"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_WARN
	elif can_buy and is_start_node and prog.skill_ranks.is_empty():
		_cost_label.text = "ORIGEN DISPONIBLE · 1 PT"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_BUYABLE
	elif can_buy:
		_cost_label.text = "1 PUNTO DE HABILIDAD"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_BUYABLE
	else:
		_cost_label.text = "BLOQUEADO"
		_cost_label.modulate = SkillTreePalette.INSPECTOR_COST_LOCKED

	var desc_lines: Array[String] = [node.description]
	if not node.unlocked_blueprints.is_empty():
		desc_lines.append("Planos: %s" % GameDataCatalog.format_blueprint_list(node.unlocked_blueprints))
	if node.is_pending and not node.pending_note.is_empty():
		desc_lines.append(node.pending_note)
	if not is_owned and not reason.is_empty() and reason != node.pending_note:
		desc_lines.append(reason)
	_desc_label.text = "\n".join(desc_lines)

	_invest_skill_btn.visible = not is_owned
	if can_buy and pending_warn:
		_invest_skill_btn.text = "Adquirir (aviso)"
	elif can_buy and is_start_node and prog.skill_ranks.is_empty():
		_invest_skill_btn.text = "Elegir origen (1 pt)"
	elif can_buy:
		_invest_skill_btn.text = "Adquirir (1 pt)"
	elif pending_blocked:
		_invest_skill_btn.text = "Pendiente"
	else:
		_invest_skill_btn.text = "Bloqueado"
	_invest_skill_btn.disabled = not can_buy
	_hint_label.visible = can_buy


static func _get_node_type_label(node_type: SkillNodeData.NodeType) -> String:
	match node_type:
		SkillNodeData.NodeType.NOTABLE: return "Notable"
		SkillNodeData.NodeType.KEYSTONE: return "Keystone"
		SkillNodeData.NodeType.START: return "Inicio"
		SkillNodeData.NodeType.CENTER: return "Núcleo"
	return "Normal"
