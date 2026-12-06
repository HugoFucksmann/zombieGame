class_name PaperDollPreview
extends VBoxContainer

## Panel compacto de equipamiento táctico (sin modelo 3D ni espacios dispersos):
## - Fila superior: 4 ranuras corporales (Cabeza, Cuerpo, Piernas, Pies).
## - Bloque central: Primaria [1] + 4 mods, Secundaria [2] + 4 mods, Melee [V] + Swap.
## - Base: tira de 1 línea con los 4 stats clave de equipamiento (ícono + valor).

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
var _armor_slots: Dictionary = {} # EquipSlot -> EquipDropSlot
var _primary_slot: EquipDropSlot
var _secondary_slot: EquipDropSlot
var _melee_slot: EquipDropSlot
var _mod_sockets: Dictionary = {} # "0_0" -> EquipDropSlot
var _stats_labels: Array[Label] = []


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	custom_minimum_size = Vector2(252.0, 0.0)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 6)

	# 1. Fila compacta de 4 ranuras corporales (sin escenario 3D)
	var armor_row := HBoxContainer.new()
	armor_row.add_theme_constant_override("separation", 6)
	add_child(armor_row)

	var armor_icons: Dictionary = {
		EquipmentData.EquipSlot.HEAD: &"slot_head",
		EquipmentData.EquipSlot.BODY: &"slot_body",
		EquipmentData.EquipSlot.LEGS: &"slot_legs",
		EquipmentData.EquipSlot.FEET: &"slot_feet",
	}
	for slot_key: int in [
		EquipmentData.EquipSlot.HEAD,
		EquipmentData.EquipSlot.BODY,
		EquipmentData.EquipSlot.LEGS,
		EquipmentData.EquipSlot.FEET,
	]:
		var slot_card := _create_slot_card(
			&"armor_slot",
			EquipmentData.get_slot_label(slot_key as EquipmentData.EquipSlot),
			Vector2(58.0, 58.0),
			true,
			armor_icons[slot_key] as StringName
		)
		slot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_card.armor_slot_key = slot_key
		armor_row.add_child(slot_card)
		_armor_slots[slot_key] = slot_card

	# 2. Armamento apilado compacto: Primaria + mods, Secundaria + mods, Melee + Swap
	add_child(_build_weapons_cluster())

	# 3. Tira de 1 sola línea con los 4 stats esenciales de equipo
	add_child(_build_stats_strip())


func _build_weapons_cluster() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)

	_primary_slot = _create_ranged_slot_card(0, "Primaria")
	_primary_slot.key_badge = "1"
	col.add_child(_primary_slot)
	col.add_child(_build_mod_socket_row(0))

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0.0, 1.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)

	_secondary_slot = _create_ranged_slot_card(1, "Secundaria")
	_secondary_slot.key_badge = "2"
	col.add_child(_secondary_slot)
	col.add_child(_build_mod_socket_row(1))

	var melee_row := HBoxContainer.new()
	melee_row.add_theme_constant_override("separation", 6)
	col.add_child(melee_row)

	_melee_slot = _create_slot_card(&"melee_slot", "Melee", Vector2(202.0, 40.0), false, &"slot_melee")
	_melee_slot.key_badge = "V"
	_melee_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	melee_row.add_child(_melee_slot)

	var swap_btn: Button = UiChrome.make_icon_button(&"action_swap", "Intercambiar Primaria / Secundaria", Vector2(42.0, 40.0), false)
	swap_btn.pressed.connect(func() -> void: ranged_swap_requested.emit())
	melee_row.add_child(swap_btn)

	return col


func _build_stats_strip() -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 5)

	wrap.add_child(UiChrome.make_divider_rule(0.32))

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 6)
	wrap.add_child(stats_row)

	var stat_specs: Array[Dictionary] = [
		{"icon": &"stat_armor", "tip": "Reducción de daño"},
		{"icon": &"stat_hp", "tip": "Vida máxima"},
		{"icon": &"stat_stamina", "tip": "Stamina máxima"},
		{"icon": &"stat_carry", "tip": "Capacidad de mochila"},
	]
	for spec: Dictionary in stat_specs:
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.tooltip_text = str(spec["tip"])
		cell.add_theme_constant_override("separation", 4)
		stats_row.add_child(cell)

		var ico := TextureRect.new()
		ico.texture = UiIcons.get_icon(spec["icon"] as StringName, 28)
		ico.custom_minimum_size = Vector2(12.0, 12.0)
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ico.modulate = UiPalette.TEXT_SECONDARY
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(ico)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		cell.add_child(lbl)
		_stats_labels.append(lbl)

	return wrap


func _create_slot_card(
	p_slot_kind: StringName,
	title_txt: String,
	min_size: Vector2,
	connect_unequip: bool = true,
	p_empty_icon_id: StringName = &""
) -> EquipDropSlot:
	var card := EquipDropSlot.new()
	card.slot_kind = p_slot_kind
	card.slot_title = title_txt
	card.empty_icon_id = p_empty_icon_id
	card.custom_minimum_size = min_size
	card.drop_received.connect(_on_slot_drop_received)
	if connect_unequip:
		card.quick_unequip.connect(_on_slot_quick_unequip)
	card.slot_clicked.connect(_on_slot_clicked)
	return card


func _create_ranged_slot_card(slot_idx: int, title_txt: String) -> EquipDropSlot:
	var card := _create_slot_card(&"ranged_slot", title_txt, Vector2(250.0, 46.0), true, &"slot_ranged")
	card.ranged_slot_idx = slot_idx
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return card


func _build_mod_socket_row(ranged_slot_idx: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var socket_specs: Array[Dictionary] = [
		{"type": WeaponModData.ModSlotType.MUZZLE, "lbl": "Boca", "icon": &"slot_muzzle"},
		{"type": WeaponModData.ModSlotType.OPTIC, "lbl": "Mira", "icon": &"slot_optic"},
		{"type": WeaponModData.ModSlotType.MAGAZINE, "lbl": "Cargador", "icon": &"slot_magazine"},
		{"type": WeaponModData.ModSlotType.UNDERBARREL, "lbl": "Bajo cañón", "icon": &"slot_underbarrel"},
	]
	for spec: Dictionary in socket_specs:
		var m_type: int = int(spec["type"])
		var sock := _create_slot_card(&"mod_socket", str(spec["lbl"]), Vector2(59.0, 22.0), true, spec["icon"] as StringName)
		sock.ranged_slot_idx = ranged_slot_idx
		sock.mod_slot_type = m_type
		sock.compact_mode = true
		sock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sock)
		_mod_sockets["%d_%d" % [ranged_slot_idx, m_type]] = sock
	return row


func refresh(
	char_id: StringName,
	inv: CharacterInventoryLogic,
	stats: Dictionary,
	templates: Dictionary
) -> void:
	_templates = templates
	if inv == null:
		return

	for slot_key: int in _armor_slots.keys():
		var card: EquipDropSlot = _armor_slots[slot_key] as EquipDropSlot
		var eq_inst: ItemInstanceLogic = inv.equipped_armor.get(slot_key, null) as ItemInstanceLogic
		card.bind_state(char_id, eq_inst, templates, false)

	_primary_slot.bind_state(char_id, inv.primary_weapon, templates, inv.active_ranged_slot == 0)
	_secondary_slot.bind_state(char_id, inv.secondary_weapon, templates, inv.active_ranged_slot == 1)
	_melee_slot.bind_state(char_id, inv.melee_weapon, templates, false)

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
			sock.bind_state(char_id, m_inst, templates, false)

	var dr_pct: int = int(roundf(float(stats.get("damage_reduction", inv.get_equipment_modifiers().get(&"damage_reduction_pct", 0.0))) * 100.0))
	var stat_texts: Array[String] = [
		"%d%%" % dr_pct,
		"%.0f" % float(stats.get("max_hp", 100.0)),
		"%.0f" % float(stats.get("max_stamina", 100.0)),
		"%d×%d" % [inv.backpack.columns, inv.backpack.unlocked_rows],
	]
	for i: int in mini(_stats_labels.size(), stat_texts.size()):
		_stats_labels[i].text = stat_texts[i]


func _on_slot_drop_received(slot_card: EquipDropSlot, payload: Dictionary) -> void:
	var src: StringName = StringName(str(payload.get("source", "")))
	var inst_id: StringName = StringName(str(payload.get("instance_id", "")))
	var item_id: StringName = StringName(str(payload.get("item_id", "")))
	var tmpl: Resource = _templates.get(item_id, null) as Resource

	if slot_card.slot_kind == &"armor_slot" and src == InventoryItemVisuals.SRC_BACKPACK:
		armor_equip_requested.emit(inst_id, slot_card.armor_slot_key)
	elif slot_card.slot_kind == &"ranged_slot" and src == InventoryItemVisuals.SRC_BACKPACK:
		if tmpl is WeaponModData:
			mod_attach_requested.emit(slot_card.ranged_slot_idx, inst_id)
		elif tmpl is RangedWeaponData:
			ranged_equip_requested.emit(inst_id, slot_card.ranged_slot_idx)
	elif slot_card.slot_kind == &"ranged_slot" and src == &"ranged_slot":
		var from_idx: int = int(payload.get("ranged_slot", -1))
		if from_idx != slot_card.ranged_slot_idx:
			ranged_swap_requested.emit()
	elif slot_card.slot_kind == &"melee_slot" and src == InventoryItemVisuals.SRC_BACKPACK:
		if tmpl is MeleeWeaponData:
			melee_equip_requested.emit(inst_id)
	elif slot_card.slot_kind == &"mod_socket" and src == InventoryItemVisuals.SRC_BACKPACK:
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
