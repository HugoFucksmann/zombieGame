class_name CommunityRosterTab
extends VBoxContainer

## Pestaña COMUNIDAD del Centro de Mando: tarjetas compactas con cristal transparente,
## retrato con aro de vida, barra segmentada de HP y acciones por íconos (texto mínimo).

signal inspect_character_requested(char_id: StringName)
signal switch_character_requested(char_id: StringName)
signal toggle_companion_requested(char_id: StringName)
signal companion_order_requested(char_id: StringName, order_id: StringName)
signal simulate_permadeath_requested(char_id: StringName)

var _roster_count_badge: Label
var _roster_box: VBoxContainer
var _dead_row: HBoxContainer
var _dead_label: Label


func _ready() -> void:
	_build()


func _build() -> void:
	add_theme_constant_override("separation", 10)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	add_child(hdr)

	var title := Label.new()
	title.text = "COMUNIDAD"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = UiPalette.TEXT_TITLE
	hdr.add_child(title)

	_roster_count_badge = Label.new()
	_roster_count_badge.text = "0/0"
	_roster_count_badge.add_theme_font_size_override("font_size", 12)
	_roster_count_badge.modulate = UiPalette.TEXT_SECONDARY
	hdr.add_child(_roster_count_badge)

	var rule := ColorRect.new()
	rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.35)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_roster_box)

	_dead_row = HBoxContainer.new()
	_dead_row.add_theme_constant_override("separation", 8)
	_dead_row.visible = false
	add_child(_dead_row)

	var skull_icon := TextureRect.new()
	var vec_skull: Texture2D = UiIcons.get_icon(&"skull_danger", 32)
	skull_icon.texture = vec_skull if vec_skull != null else DarkThemeFactory.get_item_icon(&"skull")
	skull_icon.custom_minimum_size = Vector2(18.0, 18.0)
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull_icon.modulate = UiPalette.STATUS_DANGER
	_dead_row.add_child(skull_icon)

	_dead_label = Label.new()
	_dead_label.modulate = UiPalette.STATUS_DANGER
	_dead_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dead_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dead_label.add_theme_font_size_override("font_size", 11)
	_dead_row.add_child(_dead_label)


func _make_portrait_avatar(class_id: StringName, px: float, is_highlighted: bool, hp: float, max_hp: float) -> Control:
	var badge := UiPortraitRing.new(px, true, is_highlighted)
	badge.set_portrait(DarkThemeFactory.get_portrait_texture(class_id))
	badge.set_vitals(hp, max_hp)
	return badge


func refresh(
	roster: CommunityRosterLogic,
	class_names: Dictionary,
	switch_checks: Dictionary,
	selected_char_id: StringName,
	companion_orders: Dictionary = {},
	char_meta: Dictionary = {}
) -> void:
	for c: Node in _roster_box.get_children():
		c.queue_free()

	if _roster_count_badge != null:
		_roster_count_badge.text = "%d/%d  ·  %d/%d" % [
			roster.get_alive_count(),
			CommunityRosterLogic.MAX_ALIVE_MEMBERS,
			roster.companion_ids.size(),
			CommunityRosterLogic.MAX_COMPANIONS,
		]

	for cid: StringName in roster.get_alive_ids():
		var rec: Dictionary = roster.members[cid]
		var cls_id: StringName = StringName(rec.get("class_id", &"soldier"))
		var cls_name: String = str(class_names.get(cls_id, cls_id))
		var meta: Dictionary = char_meta.get(cid, {}) as Dictionary
		var lvl: int = int(meta.get("level", 1))
		var unspent_pts: int = int(meta.get("skill_points", 0)) + int(meta.get("stat_points", 0))

		var role_col := UiPalette.TEXT_MUTED
		var role_tip: String = "En base"
		if cid == roster.active_char_id:
			role_col = UiPalette.HORROR_EMBER
			role_tip = "Superviviente activo"
		elif roster.companion_ids.has(cid):
			role_col = UiPalette.STATUS_OK
			role_tip = "Acompañante de expedición"

		var hp: float = float(rec.get("hp", 100.0))
		var max_hp: float = float(rec.get("max_hp", 100.0))
		var hp_ratio: float = hp / maxf(1.0, max_hp)
		var is_sel: bool = (cid == selected_char_id)
		var is_comp: bool = roster.companion_ids.has(cid)

		var card := PanelContainer.new()
		var style_card: StyleBoxFlat = DarkThemeFactory.make_transparent_glass_style(
			0.58 if is_sel else 0.36,
			0.88 if is_sel else 0.36,
			9
		)
		if is_sel:
			style_card.border_color = UiPalette.HORROR_EMBER
		card.add_theme_stylebox_override("panel", style_card)
		_roster_box.add_child(card)

		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 10)
		card.add_child(card_row)

		var role_stripe := ColorRect.new()
		role_stripe.color = role_col
		role_stripe.custom_minimum_size = Vector2(3.0, 0.0)
		role_stripe.tooltip_text = role_tip
		card_row.add_child(role_stripe)

		card_row.add_child(_make_portrait_avatar(cls_id, 44.0, is_sel or cid == roster.active_char_id, hp, max_hp))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 4)
		card_row.add_child(info_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 6)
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
		inspect_btn.tooltip_text = "%s · %s · Nv.%d" % [str(rec["name"]), cls_name, lvl]
		inspect_btn.add_theme_font_size_override("font_size", 13)
		inspect_btn.add_theme_color_override("font_color", UiPalette.TEXT_TITLE if is_sel else UiPalette.TEXT_PRIMARY)
		inspect_btn.add_theme_color_override("font_hover_color", UiPalette.TEXT_TITLE)
		inspect_btn.pressed.connect(func() -> void: inspect_character_requested.emit(target_id))
		top_row.add_child(inspect_btn)

		var lvl_lbl := Label.new()
		lvl_lbl.text = "NV.%d" % lvl
		lvl_lbl.add_theme_font_size_override("font_size", 10)
		lvl_lbl.modulate = UiPalette.HORROR_EMBER if unspent_pts > 0 else UiPalette.TEXT_MUTED
		lvl_lbl.tooltip_text = "%d pts disponibles" % unspent_pts if unspent_pts > 0 else ""
		top_row.add_child(lvl_lbl)

		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 6)
		info_v.add_child(hp_row)

		var bar_fill := UiPalette.STATUS_OK
		if hp_ratio < 0.38:
			bar_fill = UiPalette.STATUS_DANGER
		elif hp_ratio < 0.72:
			bar_fill = UiPalette.STATUS_WARN

		var hp_bar := UiChrome.SegmentedStatBar.new(0.0, max_hp, hp, bar_fill, 5)
		hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_bar.custom_minimum_size = Vector2(0.0, 8.0)
		hp_row.add_child(hp_bar)

		var hp_txt := Label.new()
		hp_txt.text = "%.0f/%.0f" % [hp, max_hp]
		hp_txt.add_theme_font_size_override("font_size", 10)
		hp_txt.custom_minimum_size = Vector2(50.0, 0.0)
		hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_txt.modulate = UiPalette.TEXT_SECONDARY
		hp_row.add_child(hp_txt)

		if is_comp:
			var cur_ord: StringName = StringName(companion_orders.get(cid, EntityTags.ORDER_FOLLOW))
			var ord_row := HBoxContainer.new()
			ord_row.add_theme_constant_override("separation", 4)
			info_v.add_child(ord_row)

			ord_row.add_child(UiChrome.make_keycap_badge("G", 9))

			var order_icons: Dictionary = {
				EntityTags.ORDER_FOLLOW: &"order_follow",
				EntityTags.ORDER_HOLD: &"order_hold",
				EntityTags.ORDER_STEALTH: &"order_stealth",
			}
			for oid: StringName in EntityTags.ORDER_CYCLE:
				var icon_id: StringName = StringName(order_icons.get(oid, &"order_follow"))
				var obtn := UiChrome.make_icon_button(
					icon_id,
					"Orden: %s" % EntityTags.get_companion_order_label(oid),
					Vector2(28.0, 24.0),
					cur_ord == oid
				)
				obtn.pressed.connect(func() -> void: companion_order_requested.emit(target_id, oid))
				ord_row.add_child(obtn)

		# Botonera icónica compacta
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

		var kill_btn := UiChrome.make_icon_button(&"skull_danger", "Simular baja permanente", Vector2(30.0, 30.0), false)
		kill_btn.disabled = roster.get_alive_count() <= 1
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
		_dead_label.text = ", ".join(names)