class_name PaperDollPreview
extends Control

## Panel de equipamiento visual del superviviente ("personaje visible"):
## - Izquierda: 4 ranuras de equipamiento corporal (Cabeza, Cuerpo, Piernas, Pies).
## - Centro: PaperDollViewport3D con el modelo 3D vivo y rotación con ratón.
## - Derecha: Primaria + 4 sockets de mods, Secundaria + 4 sockets de mods, y Melee (sin mods).
## - Base: Resumen en vivo de los 7 stats efectivos tras cualquier cambio de equipo o mod.

signal armor_equip_requested(instance_id: StringName, slot_key: int)
signal armor_unequip_requested(slot_key: int)
signal ranged_equip_requested(instance_id: StringName, slot_idx: int)
signal ranged_unequip_requested(slot_idx: int)
signal ranged_select_requested(slot_idx: int)
signal ranged_swap_requested()
signal melee_equip_requested(instance_id: StringName)
signal mod_attach_requested(slot_idx: int, mod_instance_id: StringName)
signal mod_detach_requested(slot_idx: int, mod_slot_type: int)
signal slot_item_inspected(inst: ItemInstanceLogic)

var _templates: Dictionary = {}
var _viewport_3d: PaperDollViewport3D
var _armor_slots: Dictionary = {} # EquipSlot -> EquipDropSlot
var _primary_slot: EquipDropSlot
var _secondary_slot: EquipDropSlot
var _melee_slot: EquipDropSlot
var _mod_sockets: Dictionary = {} # "0_0" -> EquipDropSlot
var _stats_labels: Array[Label] = []


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# 1. Escenario central sin bordes con modelo 3D protagonista y 4 ranuras de armadura flanqueando
	var hero_stage := Control.new()
	hero_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_stage.custom_minimum_size = Vector2(420, 310)
	root_v.add_child(hero_stage)

	_viewport_3d = PaperDollViewport3D.new()
	hero_stage.add_child(_viewport_3d)

	var left_armor := VBoxContainer.new()
	left_armor.anchor_left = 0.0
	left_armor.anchor_top = 0.0
	left_armor.offset_left = 2.0
	left_armor.offset_top = 14.0
	left_armor.offset_right = 88.0
	left_armor.add_theme_constant_override("separation", 14)
	hero_stage.add_child(left_armor)

	for slot_key: int in [EquipmentData.EquipSlot.HEAD, EquipmentData.EquipSlot.BODY]:
		var slot_card := _create_slot_card(
			&"armor_slot",
			EquipmentData.get_slot_label(slot_key as EquipmentData.EquipSlot).to_upper(),
			Vector2(86, 86),
			true,
			true
		)
		slot_card.armor_slot_key = slot_key
		left_armor.add_child(slot_card)
		_armor_slots[slot_key] = slot_card

	var right_armor := VBoxContainer.new()
	right_armor.anchor_left = 1.0
	right_armor.anchor_right = 1.0
	right_armor.anchor_top = 0.0
	right_armor.offset_left = -88.0
	right_armor.offset_right = -2.0
	right_armor.offset_top = 14.0
	right_armor.add_theme_constant_override("separation", 14)
	hero_stage.add_child(right_armor)

	for slot_key: int in [EquipmentData.EquipSlot.LEGS, EquipmentData.EquipSlot.FEET]:
		var slot_card := _create_slot_card(
			&"armor_slot",
			EquipmentData.get_slot_label(slot_key as EquipmentData.EquipSlot).to_upper(),
			Vector2(86, 86),
			true,
			true
		)
		slot_card.armor_slot_key = slot_key
		right_armor.add_child(slot_card)
		_armor_slots[slot_key] = slot_card

	var rot_hint := Label.new()
	rot_hint.text = "↻ Arrastrá para rotar"
	rot_hint.anchor_left = 1.0
	rot_hint.anchor_top = 1.0
	rot_hint.anchor_right = 1.0
	rot_hint.anchor_bottom = 1.0
	rot_hint.offset_left = -140.0
	rot_hint.offset_top = -18.0
	rot_hint.offset_right = -4.0
	rot_hint.offset_bottom = -2.0
	rot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rot_hint.add_theme_font_size_override("font_size", 10)
	rot_hint.modulate = Color(0.56, 0.60, 0.66, 0.52)
	rot_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_stage.add_child(rot_hint)

	# 2. Bloque inferior de armamento (Primaria + Mods | Secundaria + Mods | Melee + Swap)
	root_v.add_child(_build_weapons_cluster())

	# 3. Tira limpia de atributos sin caja pesada
	root_v.add_child(_build_stats_strip())


func _build_weapons_cluster() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.72
	left_col.add_theme_constant_override("separation", 4)
	row.add_child(left_col)

	_primary_slot = _create_ranged_slot_card(0, "PRIMARIA")
	_primary_slot.key_badge = "1"
	left_col.add_child(_primary_slot)
	left_col.add_child(_build_mod_socket_row(0))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(gap)

	_secondary_slot = _create_ranged_slot_card(1, "SECUNDARIA")
	_secondary_slot.key_badge = "2"
	left_col.add_child(_secondary_slot)
	left_col.add_child(_build_mod_socket_row(1))

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.custom_minimum_size = Vector2(146, 0)
	right_col.add_theme_constant_override("separation", 4)
	row.add_child(right_col)

	_melee_slot = _create_slot_card(&"melee_slot", "MELEE", Vector2(146, 72), false, false)
	_melee_slot.key_badge = "V"
	right_col.add_child(_melee_slot)

	var swap_btn := Button.new()
	swap_btn.text = "⇄ CAMBIAR 1/2"
	swap_btn.tooltip_text = "Intercambiar Primaria / Secundaria (si la clase lo permite)"
	swap_btn.custom_minimum_size = Vector2(0, 30)
	swap_btn.add_theme_font_size_override("font_size", 10)
	DarkThemeFactory.style_tactical_button(swap_btn, false)
	swap_btn.pressed.connect(func() -> void: ranged_swap_requested.emit())
	right_col.add_child(swap_btn)

	return row


func _build_stats_strip() -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)

	var rule := ColorRect.new()
	rule.color = Color(UiPalette.SECTION_LINE.r, UiPalette.SECTION_LINE.g, UiPalette.SECTION_LINE.b, 0.42)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(rule)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 4
	stats_grid.add_theme_constant_override("h_separation", 14)
	stats_grid.add_theme_constant_override("v_separation", 3)
	wrap.add_child(stats_grid)

	for _i: int in 7:
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		stats_grid.add_child(lbl)
		_stats_labels.append(lbl)

	return wrap


func _create_slot_card(
	p_slot_kind: StringName,
	title_txt: String,
	min_size: Vector2,
	connect_unequip: bool = true,
	p_top_tab_centered: bool = false
) -> EquipDropSlot:
	var card := EquipDropSlot.new()
	card.slot_kind = p_slot_kind
	card.slot_title = title_txt
	card.top_tab_centered = p_top_tab_centered
	card.custom_minimum_size = min_size
	card.drop_received.connect(_on_slot_drop_received)
	if connect_unequip:
		card.quick_unequip.connect(_on_slot_quick_unequip)
	card.slot_clicked.connect(_on_slot_clicked)
	return card


func _create_ranged_slot_card(slot_idx: int, title_txt: String) -> EquipDropSlot:
	var card := _create_slot_card(&"ranged_slot", title_txt, Vector2(248, 72), true, false)
	card.ranged_slot_idx = slot_idx
	return card


func _build_mod_socket_row(ranged_slot_idx: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var socket_specs: Array[Dictionary] = [
		{"type": WeaponModData.ModSlotType.MUZZLE, "lbl": "Boca"},
		{"type": WeaponModData.ModSlotType.OPTIC, "lbl": "Mira"},
		{"type": WeaponModData.ModSlotType.MAGAZINE, "lbl": "Carg"},
		{"type": WeaponModData.ModSlotType.UNDERBARREL, "lbl": "Bajo"},
	]
	for spec: Dictionary in socket_specs:
		var m_type: int = int(spec["type"])
		var sock := _create_slot_card(&"mod_socket", str(spec["lbl"]), Vector2(54, 30), true, false)
		sock.ranged_slot_idx = ranged_slot_idx
		sock.mod_slot_type = m_type
		sock.compact_mode = true
		sock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sock)
		_mod_sockets["%d_%d" % [ranged_slot_idx, m_type]] = sock
	return row


func refresh(
	char_id: StringName,
	char_name: String,
	tint_color: Color,
	inv: CharacterInventoryLogic,
	stats: Dictionary,
	templates: Dictionary
) -> void:
	_templates = templates
	_viewport_3d.set_character_header(char_name)

	if inv == null:
		return

	# 1. Actualizar slots de armadura
	for slot_key: int in _armor_slots.keys():
		var card: EquipDropSlot = _armor_slots[slot_key] as EquipDropSlot
		var eq_inst: ItemInstanceLogic = inv.equipped_armor.get(slot_key, null) as ItemInstanceLogic
		card.bind_state(char_id, eq_inst, templates, inv.class_data, false)

	# 2. Actualizar armas y sus 4 mod sockets
	_primary_slot.bind_state(char_id, inv.primary_weapon, templates, inv.class_data, inv.active_ranged_slot == 0)
	_secondary_slot.bind_state(char_id, inv.secondary_weapon, templates, inv.class_data, inv.active_ranged_slot == 1)
	_melee_slot.bind_state(char_id, inv.melee_weapon, templates, inv.class_data, false)

	for r_idx: int in [0, 1]:
		var w_inst: ItemInstanceLogic = inv.get_ranged_slot(r_idx)
		var wdata: RangedWeaponData = w_inst.get_template(templates) as RangedWeaponData if w_inst != null else null
		for m_type: int in [
			WeaponModData.ModSlotType.MUZZLE,
			WeaponModData.ModSlotType.OPTIC,
			WeaponModData.ModSlotType.MAGAZINE,
			WeaponModData.ModSlotType.UNDERBARREL,
		]:
			var sock: EquipDropSlot = _mod_sockets["%d_%d" % [r_idx, m_type]] as EquipDropSlot
			var m_inst: ItemInstanceLogic = w_inst.installed_mods.get(m_type, null) as ItemInstanceLogic if w_inst != null else null
			sock.parent_weapon_inst = w_inst
			sock.socket_supported = (wdata != null and wdata.supported_mod_slots.has(m_type))
			sock.bind_state(char_id, m_inst, templates, inv.class_data, false)

	# 3. Actualizar modelo 3D y tira de 7 stats
	var dr_pct: int = int(roundf(float(stats.get("damage_reduction", inv.get_equipment_modifiers().get(&"damage_reduction_pct", 0.0))) * 100.0))
	_viewport_3d.update_preview(inv, tint_color, dr_pct)

	var stat_texts: Array[String] = [
		"VIDA  %.0f" % float(stats.get("max_hp", 100.0)),
		"STAMINA  %.0f" % float(stats.get("max_stamina", 100.0)),
		"RECUP.  %.1f/s" % float(stats.get("stamina_regen", 20.0)),
		"RED. DAÑO  %d%%" % dr_pct,
		"MOVILIDAD  %.2fx" % float(stats.get("mobility_mult", 1.0)),
		"CARGA  %dx%d" % [inv.backpack.columns, inv.backpack.unlocked_rows],
		"ESQUIVE  %.2fs" % float(stats.get("dodge_cooldown", 2.4)),
	]
	for i: int in mini(_stats_labels.size(), stat_texts.size()):
		_stats_labels[i].text = stat_texts[i]


func _on_slot_drop_received(slot_card: EquipDropSlot, payload: Dictionary) -> void:
	var src: StringName = StringName(str(payload.get("source", "")))
	var inst_id: StringName = StringName(str(payload.get("instance_id", "")))
	var item_id: StringName = StringName(str(payload.get("item_id", "")))
	var tmpl: Resource = _templates.get(item_id, null) as Resource

	if slot_card.slot_kind == &"armor_slot" and src == &"backpack":
		armor_equip_requested.emit(inst_id, slot_card.armor_slot_key)
	elif slot_card.slot_kind == &"ranged_slot" and src == &"backpack":
		if tmpl is WeaponModData:
			mod_attach_requested.emit(slot_card.ranged_slot_idx, inst_id)
		elif tmpl is RangedWeaponData:
			ranged_equip_requested.emit(inst_id, slot_card.ranged_slot_idx)
	elif slot_card.slot_kind == &"ranged_slot" and src == &"ranged_slot":
		var from_idx: int = int(payload.get("ranged_slot", -1))
		if from_idx != slot_card.ranged_slot_idx:
			ranged_swap_requested.emit()
	elif slot_card.slot_kind == &"melee_slot" and src == &"backpack":
		if tmpl is MeleeWeaponData:
			melee_equip_requested.emit(inst_id)
	elif slot_card.slot_kind == &"mod_socket" and src == &"backpack":
		mod_attach_requested.emit(slot_card.ranged_slot_idx, inst_id)


func _on_slot_quick_unequip(slot_card: EquipDropSlot) -> void:
	if slot_card.slot_kind == &"armor_slot":
		armor_unequip_requested.emit(slot_card.armor_slot_key)
	elif slot_card.slot_kind == &"ranged_slot":
		ranged_unequip_requested.emit(slot_card.ranged_slot_idx)
	elif slot_card.slot_kind == &"mod_socket":
		mod_detach_requested.emit(slot_card.ranged_slot_idx, slot_card.mod_slot_type)


func _on_slot_clicked(slot_card: EquipDropSlot) -> void:
	if slot_card.slot_kind == &"ranged_slot" and slot_card.bound_inst != null:
		ranged_select_requested.emit(slot_card.ranged_slot_idx)
	if slot_card.bound_inst != null:
		slot_item_inspected.emit(slot_card.bound_inst)
