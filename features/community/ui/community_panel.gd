class_name CommunityPanel
extends PanelContainer

## Pantalla de comunidad (tecla C):
## - Lista de 6–8 supervivientes (activos, acompañantes máx. 2, en base, y bajas permanentes).
## - Botones para cambiar control al personaje, asignarlo como acompañante o simular muerte permanente.
## - Contenedor derecho donde la escena raíz monta el panel de progresión/árbol de habilidades del personaje elegido.

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal close_requested()

var _roster_box: VBoxContainer
var _dead_label: Label
var _right_slot: VBoxContainer
var _selected_char_id: StringName = &""


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(980, 560)
	offset_left = -490
	offset_top = -280
	offset_right = 490
	offset_bottom = 280

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	margin.add_child(root_v)

	var top_bar := HBoxContainer.new()
	root_v.add_child(top_bar)
	var title := Label.new()
	title.text = "COMUNIDAD Y PROGRESIÓN (Solo progresa el personaje activo | C cierra)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "Cerrar [C]"
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	root_v.add_child(body)

	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(410, 0)
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left_scroll)

	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left_v)

	_roster_box = VBoxContainer.new()
	_roster_box.add_theme_constant_override("separation", 6)
	left_v.add_child(_roster_box)

	_dead_label = Label.new()
	_dead_label.modulate = Color(0.85, 0.45, 0.42, 1.0)
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_v.add_child(_dead_label)

	_right_slot = VBoxContainer.new()
	_right_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_right_slot)


func get_right_slot() -> VBoxContainer:
	return _right_slot


func get_selected_char_id() -> StringName:
	return _selected_char_id


func refresh(roster: CommunityRosterLogic, class_names: Dictionary) -> void:
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	for c: Node in _roster_box.get_children():
		c.queue_free()

	var header := Label.new()
	header.text = "Vivos: %d/%d | Acompañantes: %d/%d" % [
		roster.get_alive_count(),
		CommunityRosterLogic.MAX_ALIVE_MEMBERS,
		roster.companion_ids.size(),
		CommunityRosterLogic.MAX_COMPANIONS,
	]
	_roster_box.add_child(header)

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_name: String = str(class_names.get(rec["class_id"], rec["class_id"]))
		var role_tag: String = "EN BASE"
		if cid == roster.active_char_id:
			role_tag = "ACTIVO"
		elif roster.companion_ids.has(cid):
			role_tag = "ACOMPAÑANTE"

		var card := PanelContainer.new()
		_roster_box.add_child(card)

		var row := HBoxContainer.new()
		card.add_child(row)

		var inspect_btn := Button.new()
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "> " if cid == _selected_char_id else ""
		inspect_btn.text = "%s%s (%s) [%s]" % [prefix, str(rec["name"]), cls_name, role_tag]
		var target_id: StringName = cid
		inspect_btn.pressed.connect(func() -> void:
			_selected_char_id = target_id
			inspect_character_requested.emit(target_id)
		)
		row.add_child(inspect_btn)

		if cid != roster.active_char_id:
			var switch_btn := Button.new()
			switch_btn.text = "Controlar"
			switch_btn.pressed.connect(func() -> void: switch_character_requested.emit(target_id))
			row.add_child(switch_btn)

			var comp_btn := Button.new()
			comp_btn.text = "Quitar" if roster.companion_ids.has(cid) else "+Acomp"
			comp_btn.disabled = (not roster.companion_ids.has(cid)) and roster.companion_ids.size() >= CommunityRosterLogic.MAX_COMPANIONS
			comp_btn.pressed.connect(func() -> void: toggle_companion_requested.emit(target_id))
			row.add_child(comp_btn)

		var kill_btn := Button.new()
		kill_btn.text = "Baja"
		kill_btn.tooltip_text = "Simular muerte permanente"
		kill_btn.disabled = roster.get_alive_count() <= 1
		kill_btn.pressed.connect(func() -> void: simulate_permadeath_requested.emit(target_id))
		row.add_child(kill_btn)

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_label.text = ""
	else:
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas permanentes: " + ", ".join(names)
