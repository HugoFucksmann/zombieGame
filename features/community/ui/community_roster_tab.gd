class_name CommunityRosterTab
extends VBoxContainer

## Pestaña COMUNIDAD: filas planas PC sin cajas pesadas,
## barra vertical de rol (carmesí activo / verde acompañante), retrato, barra de vida y acciones compactas.

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)

var _count_label: Label
var _roster_box: VBoxContainer
var _dead_row: HBoxContainer
var _dead_label: Label


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 10)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hdr)

	var bar := ColorRect.new()
	bar.color = UiPalette.ACCENT_CRIMSON
	bar.custom_minimum_size = Vector2(3.0, 20.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(bar)

	var title := Label.new()
	title.text = "SUPERVIVIENTES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.modulate = UiPalette.TEXT_TITLE
	DarkThemeFactory.apply_text_outline(title, 2)
	hdr.add_child(title)

	_count_label = Label.new()
	_count_label.text = "0/0"
	_count_label.add_theme_font_size_override("font_size", 11)
	_count_label.modulate = UiPalette.TEXT_SECONDARY
	hdr.add_child(_count_label)

	add_child(UiChrome.make_divider_rule(0.16, Color.WHITE))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_roster_box)

	_dead_row = HBoxContainer.new()
	_dead_row.add_theme_constant_override("separation", 8)
	_dead_row.visible = false
	add_child(_dead_row)

	var skull_icon := TextureRect.new()
	skull_icon.texture = UiIcons.get_icon(&"skull_danger", 32)
	skull_icon.custom_minimum_size = Vector2(15.0, 15.0)
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skull_icon.modulate = UiPalette.STATUS_DANGER
	_dead_row.add_child(skull_icon)

	_dead_label = Label.new()
	_dead_label.modulate = UiPalette.STATUS_DANGER
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dead_label.add_theme_font_size_override("font_size", 11)
	_dead_row.add_child(_dead_label)


func _make_portrait_avatar(skin_id: StringName, px: float, is_highlighted: bool, hp: float, max_hp: float) -> Control:
	var badge := UiPortraitRing.new(px, true, is_highlighted)
	badge.set_portrait(DarkThemeFactory.get_portrait_texture(skin_id))
	badge.set_vitals(hp, max_hp)
	return badge


func _make_row_style(is_selected: bool, accent_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiPalette.ROW_HOT_BG if is_selected else UiPalette.ROW_IDLE_BG
	sb.border_color = accent_col if is_selected else Color(1.0, 1.0, 1.0, 0.08)
	sb.border_width_left = 3 if is_selected else 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 8.0
	return sb


func refresh(
	roster: CommunityRosterLogic,
	switch_checks: Dictionary,
	selected_char_id: StringName,
	companion_orders: Dictionary = {},
	char_meta: Dictionary = {}
) -> void:
	for c: Node in _roster_box.get_children():
		c.queue_free()

	if _count_label != null:
		_count_label.text = "%d/%d VIVOS  ·  %d/%d ESCUADRÓN" % [
			roster.get_alive_count(),
			CommunityRosterLogic.MAX_ALIVE_MEMBERS,
			roster.companion_ids.size(),
			CommunityRosterLogic.MAX_COMPANIONS,
		]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var raw_skin := StringName(str(rec.get("skin_id", "")))
		var skin_id: StringName = raw_skin if raw_skin != &"" else GameDataCatalog.DEFAULT_SKIN_ID
		var meta: Dictionary = char_meta.get(cid, {}) as Dictionary
		var lvl: int = int(meta.get("level", 1))
		var unspent_pts: int = int(meta.get("skill_points", 0)) + int(meta.get("stat_points", 0))

		var role_col := UiPalette.BORDER_SUB
		var role_tip: String = "En refugio"
		if cid == roster.active_char_id:
			role_col = UiPalette.ACCENT_CRIMSON
			role_tip = "Superviviente activo"
		elif roster.companion_ids.has(cid):
			role_col = UiPalette.STATUS_OK
			role_tip = "Acompañante de expedición"

		var hp: float = float(rec.get("hp", 100.0))
		var max_hp: float = float(rec.get("max_hp", 100.0))
		var hp_ratio: float = hp / maxf(1.0, max_hp)
		var is_sel: bool = (cid == selected_char_id)
		var is_comp: bool = roster.companion_ids.has(cid)

		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _make_row_style(is_sel, role_col if cid == roster.active_char_id else UiPalette.ACCENT_CRIMSON))
		_roster_box.add_child(row_panel)

		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 10)
		row_panel.add_child(card_row)

		var role_stripe := ColorRect.new()
		role_stripe.color = role_col
		role_stripe.custom_minimum_size = Vector2(2.0, 0.0)
		role_stripe.tooltip_text = role_tip
		card_row.add_child(role_stripe)

		card_row.add_child(_make_portrait_avatar(skin_id, 42.0, is_sel or cid == roster.active_char_id, hp, max_hp))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 4)
		card_row.add_child(info_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 8)
		info_v.add_child(top_row)

		var target_id: StringName = cid
		var inspect_btn := Button.new()
		inspect_btn.flat = true
		inspect_btn.focus_mode = Control.FOCUS_NONE
		inspect_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		inspect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inspect_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		inspect_btn.clip_text = true
		inspect_btn.text = str(rec["name"]).to_upper()
		inspect_btn.tooltip_text = "%s · Nv.%d" % [str(rec["name"]), lvl]
		inspect_btn.add_theme_font_size_override("font_size", 13)
		inspect_btn.add_theme_color_override("font_color", UiPalette.TEXT_TITLE if is_sel else UiPalette.TEXT_PRIMARY)
		inspect_btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
		inspect_btn.pressed.connect(func() -> void: inspect_character_requested.emit(target_id))
		top_row.add_child(inspect_btn)

		var lvl_lbl := Label.new()
		lvl_lbl.text = "NV.%d" % lvl if unspent_pts <= 0 else "NV.%d · +%d" % [lvl, unspent_pts]
		lvl_lbl.add_theme_font_size_override("font_size", 10)
		lvl_lbl.modulate = UiPalette.ACCENT_CRIMSON if unspent_pts > 0 else UiPalette.TEXT_SECONDARY
		lvl_lbl.tooltip_text = "%d puntos disponibles" % unspent_pts if unspent_pts > 0 else ""
		top_row.add_child(lvl_lbl)

		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 8)
		info_v.add_child(hp_row)

		var bar_fill := UiPalette.STATUS_OK
		if hp_ratio < 0.38:
			bar_fill = UiPalette.STATUS_DANGER
		elif hp_ratio < 0.72:
			bar_fill = UiPalette.STATUS_WARN

		var hp_bar := UiSegmentedStatBar.new(0.0, max_hp, hp, bar_fill, 5)
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_bar.custom_minimum_size = Vector2(0.0, 6.0)
		hp_row.add_child(hp_bar)

		var hp_txt := Label.new()
		hp_txt.text = "%.0f/%.0f" % [hp, max_hp]
		hp_txt.add_theme_font_size_override("font_size", 10)
		hp_txt.custom_minimum_size = Vector2(48.0, 0.0)
		hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_txt.modulate = UiPalette.TEXT_SECONDARY
		hp_row.add_child(hp_txt)

		if is_comp:
			var cur_ord: StringName = StringName(companion_orders.get(cid, EntityTags.ORDER_FOLLOW))
			var ord_row := HBoxContainer.new()
			ord_row.add_theme_constant_override("separation", 4)
			info_v.add_child(ord_row)

			ord_row.add_child(UiChrome.make_keycap_badge("G", 9))

			for oid: StringName in EntityTags.ORDER_CYCLE:
				var icon_id: StringName = UiIcons.get_order_icon_id(oid)
				var obtn := UiChrome.make_icon_button(
					icon_id,
					"Orden: %s" % EntityTags.get_companion_order_label(oid),
					Vector2(26.0, 22.0),
					cur_ord == oid
				)
				obtn.pressed.connect(func() -> void: companion_order_requested.emit(target_id, oid))
				ord_row.add_child(obtn)

		# Acciones de escuadrón (relevo y acompañante)
		var btn_row := HBoxContainer.new()
		btn_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_row.add_theme_constant_override("separation", 4)
		card_row.add_child(btn_row)

		if cid != roster.active_char_id:
			var chk: Dictionary = switch_checks.get(cid, {"allowed": true, "reason": ""})
			var allowed: bool = bool(chk.get("allowed", true))
			var switch_tip: String = "Controlar superviviente" if allowed else str(chk.get("reason", "Lejos"))
			var switch_btn := UiChrome.make_icon_button(&"switch_char", switch_tip, Vector2(30.0, 30.0), allowed)
			switch_btn.disabled = not allowed
			switch_btn.pressed.connect(func() -> void: switch_character_requested.emit(target_id))
			btn_row.add_child(switch_btn)

			var comp_icon: StringName = &"companion_remove" if is_comp else &"companion_add"
			var comp_tip: String = "Quitar acompañante" if is_comp else "Asignar como acompañante"
			var comp_btn := UiChrome.make_icon_button(comp_icon, comp_tip, Vector2(30.0, 30.0), is_comp)
			comp_btn.disabled = (not is_comp) and roster.companion_ids.size() >= CommunityRosterLogic.MAX_COMPANIONS
			comp_btn.pressed.connect(func() -> void: toggle_companion_requested.emit(target_id))
			btn_row.add_child(comp_btn)

	var dead_ids: Array[StringName] = roster.get_dead_ids()
	if dead_ids.is_empty():
		_dead_row.visible = false
		_dead_label.text = ""
	else:
		_dead_row.visible = true
		var names: Array[String] = []
		for did: StringName in dead_ids:
			names.append(str(roster.members[did]["name"]))
		_dead_label.text = "Bajas: %s" % ", ".join(names)