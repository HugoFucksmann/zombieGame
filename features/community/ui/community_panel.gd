class_name CommunityPanel
extends PanelContainer

## Pantalla de comunidad (tecla C):
## - Lista de 6–8 supervivientes con vida actual, rol y resumen de almacén propio.
## - Restringe el cambio de control a personajes cercanos (muestra razón si está lejos).
## - Incluye acciones de Médico (curar en base) y Mecánico (fabricar munición con chatarra).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)
signal medic_heal_base_requested()
signal mechanic_craft_ammo_requested(char_id: StringName)
signal close_requested()

var _roster_box: VBoxContainer
var _storage_label: Label
var _dead_label: Label
var _right_slot: VBoxContainer
var _selected_char_id: StringName = &""
var _medic_heal_btn: Button
var _craft_ammo_btn: Button


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	theme = DarkThemeFactory.get_survival_theme()
	set_anchors_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(1080, 620)
	offset_left = -540
	offset_top = -310
	offset_right = 540
	offset_bottom = 310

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
	title.text = "COMUNIDAD, ALMACÉN Y PROGRESIÓN (C cierra | F cambia al acompañante cercano)"
	title.modulate = Color(0.92, 0.80, 0.48, 1.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title)

	_medic_heal_btn = Button.new()
	_medic_heal_btn.text = "Médico: Curar Base"
	_medic_heal_btn.pressed.connect(func() -> void: medic_heal_base_requested.emit())
	top_bar.add_child(_medic_heal_btn)

	_craft_ammo_btn = Button.new()
	_craft_ammo_btn.text = "Mecánico: Fabricar Munición (5 chatarra)"
	_craft_ammo_btn.pressed.connect(func() -> void: mechanic_craft_ammo_requested.emit(_selected_char_id))
	top_bar.add_child(_craft_ammo_btn)

	var close_btn := Button.new()
	close_btn.text = "Cerrar [C]"
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	top_bar.add_child(close_btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root_v.add_child(body)

	var left_v := VBoxContainer.new()
	left_v.custom_minimum_size = Vector2(455, 0)
	left_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 8)
	body.add_child(left_v)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(left_scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_roster_box)

	var storage_panel := PanelContainer.new()
	left_v.add_child(storage_panel)
	_storage_label = Label.new()
	_storage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_storage_label.text = "Almacén del personaje seleccionado"
	storage_panel.add_child(_storage_label)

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


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	inventories: Dictionary = {},
	switch_checks: Dictionary = {},
	has_medic: bool = false,
	has_mechanic: bool = false
) -> void:
	if _selected_char_id == &"" or not roster.is_alive(_selected_char_id):
		_selected_char_id = roster.active_char_id

	_medic_heal_btn.disabled = not has_medic
	_craft_ammo_btn.disabled = not has_mechanic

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
		var role_tag: String = "BASE"
		if cid == roster.active_char_id:
			role_tag = "ACTIVO"
		elif roster.companion_ids.has(cid):
			role_tag = "ACOMP"

		var hp: float = float(rec.get("hp", 100.0))
		var max_hp: float = float(rec.get("max_hp", 100.0))

		var card := PanelContainer.new()
		_roster_box.add_child(card)

		var row := HBoxContainer.new()
		card.add_child(row)

		var inspect_btn := Button.new()
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "> " if cid == _selected_char_id else ""
		inspect_btn.text = "%s%s (%s)\n[%s] %.0f/%.0f HP" % [prefix, str(rec["name"]), cls_name, role_tag, hp, max_hp]
		var hp_ratio: float = hp / maxf(1.0, max_hp)
		if hp_ratio < 0.38:
			inspect_btn.modulate = Color(0.98, 0.58, 0.55, 1.0)
		elif hp_ratio < 0.75:
			inspect_btn.modulate = Color(0.96, 0.86, 0.56, 1.0)
		var target_id: StringName = cid
		inspect_btn.pressed.connect(func() -> void:
			_selected_char_id = target_id
			inspect_character_requested.emit(target_id)
		)
		row.add_child(inspect_btn)

		if cid != roster.active_char_id:
			var switch_btn := Button.new()
			var chk: Dictionary = switch_checks.get(cid, {"allowed": true, "reason": ""})
			var allowed: bool = bool(chk.get("allowed", true))
			switch_btn.text = "Controlar" if allowed else "Lejos"
			switch_btn.disabled = not allowed
			switch_btn.tooltip_text = str(chk.get("reason", ""))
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

	# Almacén propio del personaje seleccionado
	var inv: CharacterInventoryLogic = inventories.get(_selected_char_id, null) as CharacterInventoryLogic
	if inv != null:
		var sel_name: String = str(roster.members.get(_selected_char_id, {}).get("name", ""))
		var ammo_parts: Array[String] = []
		for wid: StringName in inv.allowed_ranged_ids:
			ammo_parts.append("%s %d/%d" % [String(wid), inv.get_mag(wid), inv.get_reserve(wid)])
		_storage_label.text = "Almacén propio de %s:\nEquipada: %s | Melee: %s\nMunición: %s\nBotiquines: %d | Chatarra: %d" % [
			sel_name,
			String(inv.equipped_ranged_id),
			String(inv.equipped_melee_id),
			" · ".join(ammo_parts),
			inv.medkits,
			inv.scrap,
		]
	else:
		_storage_label.text = ""

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_label.text = ""
	else:
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas permanentes: " + ", ".join(names)
