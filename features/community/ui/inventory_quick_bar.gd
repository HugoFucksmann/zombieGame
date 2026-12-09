class_name InventoryQuickBar
extends PanelContainer

## Barra contextual icónica inferior del inventario en vivo:
## muestra el ítem inspeccionado, sus acciones rápidas de un clic y resuelve doble clic.

signal armor_equip_requested(char_id: StringName, instance_id: StringName)
signal armor_unequip_requested(char_id: StringName, slot_key: int)
signal ranged_equip_requested(char_id: StringName, instance_id: StringName, slot_idx: int)
signal ranged_unequip_requested(char_id: StringName, slot_idx: int)
signal melee_equip_requested(char_id: StringName, instance_id: StringName)
signal mod_attach_requested(char_id: StringName, slot_idx: int, mod_instance_id: StringName)
signal mod_detach_requested(char_id: StringName, slot_idx: int, mod_slot_type: int)
signal medicine_use_requested(char_id: StringName, instance_id: StringName)
signal stash_deposit_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal stash_withdraw_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)
signal crate_withdraw_requested(char_id: StringName, instance_id: StringName, target_cell: Vector2i)

var _quick_item_label: Label
var _quick_actions_row: HBoxContainer


func _init() -> void:
	custom_minimum_size = Vector2(0.0, 30.0)
	add_theme_stylebox_override("panel", DarkThemeFactory.make_transparent_glass_style(0.42, 0.36, 6))

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 8)
	add_child(q_row)

	_quick_item_label = Label.new()
	_quick_item_label.text = "—"
	_quick_item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_item_label.clip_text = true
	_quick_item_label.add_theme_font_size_override("font_size", 11)
	_quick_item_label.modulate = UiPalette.TEXT_MUTED
	q_row.add_child(_quick_item_label)

	_quick_actions_row = HBoxContainer.new()
	_quick_actions_row.add_theme_constant_override("separation", 5)
	q_row.add_child(_quick_actions_row)


func perform_quick_action(
	char_id: StringName,
	inv: CharacterInventoryLogic,
	inst_id: StringName,
	src_kind: StringName
) -> void:
	if inv == null:
		return
	if src_kind == InventoryItemVisuals.SRC_STASH:
		stash_withdraw_requested.emit(char_id, inst_id, InventoryItemVisuals.NO_CELL)
		return
	if src_kind == InventoryItemVisuals.SRC_WORLD_CRATE:
		crate_withdraw_requested.emit(char_id, inst_id, InventoryItemVisuals.NO_CELL)
		return
	var inst: ItemInstanceLogic = inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	if inst == null:
		return
	var tmpl: Resource = inst.get_template(inv.templates)
	if tmpl is EquipmentData:
		armor_equip_requested.emit(char_id, inst_id)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		var slot_idx: int = 0 if inv.can_equip_in_ranged_slot(0, rw) else 1
		ranged_equip_requested.emit(char_id, inst_id, slot_idx)
	elif tmpl is MeleeWeaponData:
		melee_equip_requested.emit(char_id, inst_id)
	elif tmpl is WeaponModData:
		var target_slot: int = inv.active_ranged_slot
		var target_w: ItemInstanceLogic = inv.get_ranged_slot(target_slot)
		if target_w == null or not target_w.can_attach_mod(inst, inv.templates):
			target_slot = 1 - target_slot
		mod_attach_requested.emit(char_id, target_slot, inst_id)
	elif tmpl is MedicineData:
		medicine_use_requested.emit(char_id, inst_id)


func refresh_by_id(
	char_id: StringName,
	inv: CharacterInventoryLogic,
	base_stash: BaseStashLogic,
	in_base: bool,
	show_stash_mode: bool,
	inst_id: StringName,
	src_kind: StringName,
	crate_grid: GridInventoryLogic = null
) -> void:
	var inst: ItemInstanceLogic = null
	if src_kind == InventoryItemVisuals.SRC_BACKPACK and inv != null:
		inst = inv.backpack.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == InventoryItemVisuals.SRC_STASH and base_stash != null:
		inst = base_stash.grid.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == InventoryItemVisuals.SRC_WORLD_CRATE and crate_grid != null:
		inst = crate_grid.items.get(inst_id, null) as ItemInstanceLogic
	elif src_kind == InventoryItemVisuals.SRC_EQUIPPED and inv != null:
		inst = find_equipped_instance(inv, inst_id)
	refresh_instance(char_id, inv, in_base, show_stash_mode, inst, src_kind)


func refresh_instance(
	char_id: StringName,
	inv: CharacterInventoryLogic,
	in_base: bool,
	show_stash_mode: bool,
	inst: ItemInstanceLogic,
	src_kind: StringName = InventoryItemVisuals.SRC_BACKPACK
) -> void:
	if _quick_actions_row == null or _quick_item_label == null:
		return
	for c: Node in _quick_actions_row.get_children():
		c.queue_free()

	if inst == null or inv == null:
		_quick_item_label.text = "—"
		_quick_item_label.modulate = UiPalette.TEXT_MUTED
		_quick_item_label.tooltip_text = ""
		return

	var tmpl: Resource = inst.get_template(inv.templates)
	_quick_item_label.text = GameDataCatalog.get_item_display_name(inst.item_id, inv.templates).to_upper()
	_quick_item_label.modulate = UiPalette.TEXT_TITLE
	_quick_item_label.tooltip_text = InventoryItemVisuals.build_item_tooltip(inst, inv.templates)

	if src_kind == InventoryItemVisuals.SRC_STASH and in_base:
		_add_quick_icon_btn(&"tab_inventory", "Mover a mochila", true, func() -> void:
			stash_withdraw_requested.emit(char_id, inst.instance_id, InventoryItemVisuals.NO_CELL)
		)
		return
	if src_kind == InventoryItemVisuals.SRC_WORLD_CRATE:
		_add_quick_icon_btn(&"tab_inventory", "Mover a mochila", true, func() -> void:
			crate_withdraw_requested.emit(char_id, inst.instance_id, InventoryItemVisuals.NO_CELL)
		)
		return

	if src_kind == InventoryItemVisuals.SRC_EQUIPPED:
		_add_equipped_unequip_btn(char_id, inv, inst)
		return

	if src_kind != InventoryItemVisuals.SRC_BACKPACK:
		return

	if tmpl is EquipmentData:
		_add_quick_icon_btn(&"action_equip", "Equipar armadura", true, func() -> void:
			armor_equip_requested.emit(char_id, inst.instance_id)
		)
	elif tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		if inv.can_equip_in_ranged_slot(0, rw):
			_add_quick_icon_btn(&"slot_ranged", "Equipar en ranura primaria [1]", true, func() -> void:
				ranged_equip_requested.emit(char_id, inst.instance_id, 0)
			, "1")
		if inv.can_equip_in_ranged_slot(1, rw):
			_add_quick_icon_btn(&"slot_ranged", "Equipar en ranura secundaria [2]", false, func() -> void:
				ranged_equip_requested.emit(char_id, inst.instance_id, 1)
			, "2")
	elif tmpl is MeleeWeaponData:
		_add_quick_icon_btn(&"slot_melee", "Equipar cuerpo a cuerpo [V]", true, func() -> void:
			melee_equip_requested.emit(char_id, inst.instance_id)
		, "V")
	elif tmpl is WeaponModData:
		var mod_data := tmpl as WeaponModData
		var mod_icon: StringName = _get_mod_slot_icon(mod_data.slot_type)
		for r_idx: int in [0, 1]:
			var w_inst: ItemInstanceLogic = inv.get_ranged_slot(r_idx)
			if w_inst != null and w_inst.can_attach_mod(inst, inv.templates):
				var s_idx: int = r_idx
				_add_quick_icon_btn(mod_icon, "Acoplar en ranura %d" % (r_idx + 1), r_idx == inv.active_ranged_slot, func() -> void:
					mod_attach_requested.emit(char_id, s_idx, inst.instance_id)
				, str(r_idx + 1))
	elif tmpl is MedicineData:
		_add_quick_icon_btn(&"action_heal", "Usar medicina", true, func() -> void:
			medicine_use_requested.emit(char_id, inst.instance_id)
		)

	if in_base and show_stash_mode and GameDataCatalog.can_store_item_in_stash(tmpl):
		_add_quick_icon_btn(&"slot_stash", "Depositar en baúl", false, func() -> void:
			stash_deposit_requested.emit(char_id, inst.instance_id, InventoryItemVisuals.NO_CELL)
		)


func _add_equipped_unequip_btn(char_id: StringName, inv: CharacterInventoryLogic, inst: ItemInstanceLogic) -> void:
	for slot_key_v: Variant in inv.equipped_armor.keys():
		var eq_item := inv.equipped_armor[slot_key_v] as ItemInstanceLogic
		if eq_item != null and eq_item.instance_id == inst.instance_id:
			var s_key: int = int(slot_key_v)
			_add_quick_icon_btn(&"tab_inventory", "Guardar en mochila", false, func() -> void:
				armor_unequip_requested.emit(char_id, s_key)
			)
			return
	for r_idx: int in [0, 1]:
		var w_inst: ItemInstanceLogic = inv.get_ranged_slot(r_idx)
		if w_inst == null:
			continue
		if w_inst.instance_id == inst.instance_id:
			var slot_i: int = r_idx
			_add_quick_icon_btn(&"tab_inventory", "Guardar en mochila", false, func() -> void:
				ranged_unequip_requested.emit(char_id, slot_i)
			)
			return
		for m_type_v: Variant in w_inst.installed_mods.keys():
			var m_item := w_inst.installed_mods[m_type_v] as ItemInstanceLogic
			if m_item != null and m_item.instance_id == inst.instance_id:
				var slot_i: int = r_idx
				var m_type: int = int(m_type_v)
				_add_quick_icon_btn(&"tab_inventory", "Desacoplar a mochila", false, func() -> void:
					mod_detach_requested.emit(char_id, slot_i, m_type)
				)
				return


static func find_equipped_instance(inv: CharacterInventoryLogic, inst_id: StringName) -> ItemInstanceLogic:
	if inv == null or inst_id == &"":
		return null
	for eq_inst: Variant in inv.equipped_armor.values():
		var item := eq_inst as ItemInstanceLogic
		if item != null and item.instance_id == inst_id:
			return item
	for w_inst: ItemInstanceLogic in [inv.primary_weapon, inv.secondary_weapon, inv.melee_weapon]:
		if w_inst != null:
			if w_inst.instance_id == inst_id:
				return w_inst
			for m_inst: Variant in w_inst.installed_mods.values():
				var mod_item := m_inst as ItemInstanceLogic
				if mod_item != null and mod_item.instance_id == inst_id:
					return mod_item
	return null


func _get_mod_slot_icon(slot_type: WeaponModData.ModSlotType) -> StringName:
	match slot_type:
		WeaponModData.ModSlotType.MUZZLE:
			return &"slot_muzzle"
		WeaponModData.ModSlotType.MAGAZINE:
			return &"slot_magazine"
		WeaponModData.ModSlotType.UNDERBARREL:
			return &"slot_underbarrel"
		_:
			return &"slot_optic"


func _add_quick_icon_btn(
	icon_id: StringName,
	tooltip_txt: String,
	is_accent: bool,
	cb: Callable,
	key_badge: String = ""
) -> void:
	var has_badge: bool = not key_badge.is_empty()
	var btn: Button = UiChrome.make_icon_button(
		icon_id,
		tooltip_txt,
		Vector2(42.0 if has_badge else 28.0, 26.0),
		is_accent
	)
	if has_badge:
		btn.text = key_badge
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_constant_override("h_separation", 4)
	btn.pressed.connect(cb)
	_quick_actions_row.add_child(btn)
