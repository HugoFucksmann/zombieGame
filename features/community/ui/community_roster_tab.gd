class_name CommunityRosterTab
extends VBoxContainer

## Pestaña COMUNIDAD del Centro de Mando: tarjetas del roster con retrato, barra de vida,
## relevo de control, acompañantes y baja simulada. Solo emite señales; no muta el roster.

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)

var _roster_header: Label
var _roster_box: VBoxContainer
var _dead_row: HBoxContainer
var _dead_label: Label


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 10)

	_roster_header = Label.new()
	_roster_header.add_theme_font_size_override("font_size", 13)
	_roster_header.modulate = Color(0.90, 0.78, 0.48, 1.0)
	add_child(_roster_header)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_roster_box)

	_dead_row = HBoxContainer.new()
	_dead_row.add_theme_constant_override("separation", 8)
	_dead_row.visible = false
	add_child(_dead_row)

	var skull_icon := TextureRect.new()
	skull_icon.texture = DarkThemeFactory.get_item_icon(&"skull")
	skull_icon.custom_minimum_size = Vector2(20, 20)
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dead_row.add_child(skull_icon)

	_dead_label = Label.new()
	_dead_label.modulate = Color(0.88, 0.44, 0.40, 1.0)
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dead_label.add_theme_font_size_override("font_size", 12)
	_dead_row.add_child(_dead_label)


func _make_portrait_avatar(class_id: StringName, px: float) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(px, px)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var inset: float = roundf(px * 0.10)
	var portrait := TextureRect.new()
	portrait.texture = DarkThemeFactory.get_portrait_texture(class_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = inset
	portrait.offset_top = inset
	portrait.offset_right = -inset
	portrait.offset_bottom = -inset
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(portrait)

	var ring := TextureRect.new()
	ring.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_PORTRAIT_RING)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ring)
	return root


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	switch_checks: Dictionary,
	selected_char_id: StringName,
	companion_orders: Dictionary = {}
) -> void:
	for c: Node in _roster_box.get_children():
		c.queue_free()

	_roster_header.text = "SUPERVIVIENTES VIVOS: %d/%d   ·   ACOMPAÑANTES EN EXPEDICIÓN: %d/%d" % [
		roster.get_alive_count(),
		CommunityRosterLogic.MAX_ALIVE_MEMBERS,
		roster.companion_ids.size(),
		CommunityRosterLogic.MAX_COMPANIONS,
	]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_id: StringName = StringName(rec.get("class_id", &"soldier"))
		var cls_name: String = str(class_names.get(cls_id, cls_id))
		var role_tag: String = "EN BASE"
		var role_col := Color(0.68, 0.72, 0.75, 1.0)
		if cid == roster.active_char_id:
			role_tag = "ACTIVO"
			role_col = Color(0.95, 0.80, 0.38, 1.0)
		elif roster.companion_ids.has(cid):
			role_tag = "ACOMPAÑANTE"
			role_col = Color(0.54, 0.86, 0.62, 1.0)

		var hp: float = float(rec.get("hp", 100.0))
		var max_hp: float = float(rec.get("max_hp", 100.0))
		var hp_ratio: float = hp / maxf(1.0, max_hp)
		var is_sel: bool = (cid == selected_char_id)

		var card := PanelContainer.new()
		var tint := Color(1.08, 1.02, 0.88, 1.0) if is_sel else Color(0.86, 0.87, 0.90, 0.94)
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(10, tint))
		_roster_box.add_child(card)

		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 12)
		card.add_child(card_row)

		card_row.add_child(_make_portrait_avatar(cls_id, 48.0))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 5)
		card_row.add_child(info_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		info_v.add_child(top_row)

		var target_id: StringName = cid
		var inspect_btn := Button.new()
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var prefix: String = "▶ " if is_sel else ""
		inspect_btn.text = "%s%s  ·  %s" % [prefix, str(rec["name"]), cls_name]
		DarkThemeFactory.style_tactical_button(inspect_btn, is_sel)
		inspect_btn.pressed.connect(func() -> void:
			inspect_character_requested.emit(target_id)
		)
		top_row.add_child(inspect_btn)

		var role_lbl := Label.new()
		role_lbl.text = "[%s]" % role_tag
		role_lbl.add_theme_font_size_override("font_size", 11)
		role_lbl.modulate = role_col
		top_row.add_child(role_lbl)

		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 8)
		info_v.add_child(hp_row)

		var hp_bar := ProgressBar.new()
		hp_bar.min_value = 0.0
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.show_percentage = false
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.custom_minimum_size = Vector2(0, 9)
		var bar_fill := Color(0.32, 0.64, 0.36, 0.95)
		if hp_ratio < 0.38:
			bar_fill = Color(0.76, 0.20, 0.20, 0.96)
		elif hp_ratio < 0.72:
			bar_fill = Color(0.80, 0.58, 0.22, 0.96)
		DarkThemeFactory.style_progress_bar(hp_bar, bar_fill)
		hp_row.add_child(hp_bar)

		var hp_txt := Label.new()
		hp_txt.text = "%.0f/%.0f HP" % [hp, max_hp]
		hp_txt.add_theme_font_size_override("font_size", 11)
		hp_txt.custom_minimum_size = Vector2(74, 0)
		hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_row.add_child(hp_txt)

		if roster.companion_ids.has(cid):
			var cur_ord: StringName = StringName(companion_orders.get(cid, EntityTags.ORDER_FOLLOW))
			var ord_row := HBoxContainer.new()
			ord_row.add_theme_constant_override("separation", 6)
			info_v.add_child(ord_row)

			var ord_lbl := Label.new()
			ord_lbl.text = "Orden [G]:"
			ord_lbl.add_theme_font_size_override("font_size", 11)
			ord_lbl.modulate = Color(0.76, 0.78, 0.74, 0.90)
			ord_row.add_child(ord_lbl)

			var ord_specs: Array[Dictionary] = [
				{"id": EntityTags.ORDER_FOLLOW, "label": "Seguir"},
				{"id": EntityTags.ORDER_HOLD, "label": "Mantener"},
				{"id": EntityTags.ORDER_STEALTH, "label": "Sigilo"},
			]
			for spec: Dictionary in ord_specs:
				var oid: StringName = spec["id"] as StringName
				var obtn := Button.new()
				obtn.text = str(spec["label"])
				obtn.custom_minimum_size = Vector2(74, 24)
				obtn.add_theme_font_size_override("font_size", 11)
				DarkThemeFactory.style_tactical_button(obtn, cur_ord == oid)
				obtn.pressed.connect(func() -> void: companion_order_requested.emit(target_id, oid))
				ord_row.add_child(obtn)

		var btn_row := HBoxContainer.new()
		btn_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_row.add_theme_constant_override("separation", 6)
		card_row.add_child(btn_row)

		if cid != roster.active_char_id:
			var switch_btn := Button.new()
			var chk: Dictionary = switch_checks.get(cid, {"allowed": true, "reason": ""})
			var allowed: bool = bool(chk.get("allowed", true))
			switch_btn.text = "Controlar" if allowed else "Muy lejos"
			switch_btn.custom_minimum_size = Vector2(96, 34)
			switch_btn.disabled = not allowed
			switch_btn.tooltip_text = str(chk.get("reason", ""))
			DarkThemeFactory.style_tactical_button(switch_btn, allowed)
			switch_btn.pressed.connect(func() -> void: switch_character_requested.emit(target_id))
			btn_row.add_child(switch_btn)

			var comp_btn := Button.new()
			comp_btn.text = "Quitar" if roster.companion_ids.has(cid) else "+ Acomp."
			comp_btn.custom_minimum_size = Vector2(92, 34)
			comp_btn.disabled = (not roster.companion_ids.has(cid)) and roster.companion_ids.size() >= CommunityRosterLogic.MAX_COMPANIONS
			DarkThemeFactory.style_tactical_button(comp_btn, false)
			comp_btn.pressed.connect(func() -> void: toggle_companion_requested.emit(target_id))
			btn_row.add_child(comp_btn)
		else:
			var active_note := Label.new()
			active_note.text = "Control actual"
			active_note.custom_minimum_size = Vector2(194, 0)
			active_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			active_note.add_theme_font_size_override("font_size", 11)
			active_note.modulate = Color(0.84, 0.78, 0.56, 0.95)
			btn_row.add_child(active_note)

		var kill_btn := Button.new()
		kill_btn.text = "Baja"
		kill_btn.custom_minimum_size = Vector2(56, 34)
		kill_btn.tooltip_text = "Simular muerte permanente"
		kill_btn.disabled = roster.get_alive_count() <= 1
		DarkThemeFactory.style_tactical_button(kill_btn, false)
		kill_btn.pressed.connect(func() -> void: simulate_permadeath_requested.emit(target_id))
		btn_row.add_child(kill_btn)

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_row.visible = false
		_dead_label.text = ""
	else:
		_dead_row.visible = true
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas permanentes: " + ", ".join(names)