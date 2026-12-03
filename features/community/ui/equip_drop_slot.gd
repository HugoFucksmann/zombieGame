class_name EquipDropSlot
extends Control

## Ranura interactiva de equipamiento, arma o socket de modificador para PaperDollPreview.
## Soporta drag & drop bidireccional con InventoryGridView, tooltips contextuales y desequipado rápido.

signal drop_received(slot_card: EquipDropSlot, payload: Dictionary)
signal quick_unequip(slot_card: EquipDropSlot)
signal slot_clicked(slot_card: EquipDropSlot)

var slot_kind: StringName = &"armor_slot"
var slot_title: String = ""
var key_badge: String = ""
var top_tab_centered: bool = false
var armor_slot_key: int = 0
var ranged_slot_idx: int = 0
var mod_slot_type: int = 0
var compact_mode: bool = false
var socket_supported: bool = true
var parent_weapon_inst: ItemInstanceLogic

var char_id: StringName = &""
var bound_inst: ItemInstanceLogic
var templates: Dictionary = {}
var class_data: CharacterClassData
var is_active_weapon: bool = false

var _hovering: bool = false
var _hover_valid: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_clear_hover)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_hover()


func _clear_hover() -> void:
	if _hovering:
		_hovering = false
		queue_redraw()


func bind_state(
	p_char_id: StringName,
	p_inst: ItemInstanceLogic,
	p_templates: Dictionary,
	p_class_data: CharacterClassData,
	p_active: bool
) -> void:
	char_id = p_char_id
	bound_inst = p_inst
	templates = p_templates
	class_data = p_class_data
	is_active_weapon = p_active
	queue_redraw()


func _get_tooltip(_at_position: Vector2) -> String:
	if bound_inst != null:
		var base_tip: String = InventoryItemVisuals.build_item_tooltip(bound_inst, templates, class_data)
		return base_tip + "\n[Arrastrar o clic derecho para quitar]"
	if slot_kind == &"melee_slot":
		return "Ranura Melee: solo armas cuerpo a cuerpo (no admite mods)"
	if slot_kind == &"mod_socket":
		if not socket_supported:
			return "Este arma no admite mods de %s" % WeaponModData.get_slot_label(mod_slot_type as WeaponModData.ModSlotType)
		return "Socket %s: arrastrá un modificador compatible desde la mochila" % WeaponModData.get_slot_label(mod_slot_type as WeaponModData.ModSlotType)
	return "Ranura %s: arrastrá un ítem compatible desde la mochila" % slot_title


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				slot_clicked.emit(self)
			if bound_inst != null and (mb.button_index == MOUSE_BUTTON_RIGHT or (mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click)):
				quick_unequip.emit(self)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if bound_inst == null:
		return null
	var item_sz: Vector2i = bound_inst.get_grid_size(templates)
	var prev: Control = InventoryItemVisuals.create_drag_preview(
		bound_inst,
		templates,
		Vector2(float(item_sz.x) * 32.0, float(item_sz.y) * 32.0)
	)
	set_drag_preview(prev)
	return {
		"source": slot_kind,
		"char_id": char_id,
		"instance_id": bound_inst.instance_id,
		"item_id": bound_inst.item_id,
		"grid_size": item_sz,
		"grab_offset": Vector2i.ZERO,
		"armor_slot": armor_slot_key,
		"ranged_slot": ranged_slot_idx,
		"mod_slot_type": mod_slot_type,
	}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		_clear_hover()
		return false
	var d := data as Dictionary
	var src: StringName = StringName(str(d.get("source", "")))
	var item_id: StringName = StringName(str(d.get("item_id", "")))
	var tmpl: Resource = templates.get(item_id, null) as Resource
	var ok: bool = false

	if slot_kind == &"armor_slot" and src == &"backpack":
		if tmpl is EquipmentData and int((tmpl as EquipmentData).slot) == armor_slot_key:
			ok = true
	elif slot_kind == &"ranged_slot":
		if src == &"backpack":
			if tmpl is RangedWeaponData:
				var rw := tmpl as RangedWeaponData
				ok = (class_data == null) or (class_data.allows_primary_category(int(rw.category)) if ranged_slot_idx == 0 else class_data.allows_secondary_category(int(rw.category)))
			elif tmpl is WeaponModData and bound_inst != null:
				var rw_eq := bound_inst.get_template(templates) as RangedWeaponData
				ok = rw_eq != null and (tmpl as WeaponModData).is_compatible_with(rw_eq)
		elif src == &"ranged_slot" and int(d.get("ranged_slot", -1)) != ranged_slot_idx:
			ok = true
	elif slot_kind == &"melee_slot" and src == &"backpack":
		ok = (tmpl is MeleeWeaponData)
	elif slot_kind == &"mod_socket" and src == &"backpack":
		if socket_supported and parent_weapon_inst != null and tmpl is WeaponModData:
			var mdata := tmpl as WeaponModData
			var rw_parent := parent_weapon_inst.get_template(templates) as RangedWeaponData
			ok = (int(mdata.slot_type) == mod_slot_type) and mdata.is_compatible_with(rw_parent)

	_hovering = true
	_hover_valid = ok
	queue_redraw()
	return ok


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_clear_hover()
	if data is Dictionary:
		drop_received.emit(self, data as Dictionary)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var font: Font = ThemeDB.fallback_font
	var tmpl: Resource = bound_inst.get_template(templates) if bound_inst != null else null

	var bg: Color = UiPalette.SLOT_SMOKY_BG
	var brd: Color = UiPalette.SLOT_SMOKY_BORDER
	if slot_kind == &"mod_socket" and not socket_supported:
		bg = UiPalette.SLOT_SMOKY_LOCKED_BG
		brd = Color(0.18, 0.20, 0.23, 0.42)
	elif bound_inst != null:
		bg = UiPalette.SLOT_SMOKY_SELECTED_BG if is_active_weapon else UiPalette.SLOT_SMOKY_OCCUPIED_BG
		if is_active_weapon:
			brd = UiPalette.SLOT_SMOKY_BORDER_ACTIVE
		elif slot_kind == &"mod_socket":
			brd = Color(0.42, 0.80, 0.88, 0.78)
		else:
			brd = Color(0.40, 0.43, 0.48, 0.86)

	if _hovering:
		bg = Color(0.14, 0.34, 0.20, 0.82) if _hover_valid else Color(0.38, 0.13, 0.13, 0.82)
		brd = UiPalette.STATUS_OK if _hover_valid else UiPalette.STATUS_DANGER

	if compact_mode:
		UiChrome.draw_tactical_slot(self, rect, bg, brd, 1.4 if _hovering else 1.0, false)
		if bound_inst != null:
			InventoryItemVisuals.draw_item_graphic(self, Rect2(Vector2(4.0, 3.0), size - Vector2(8.0, 6.0)), bound_inst.item_id, tmpl)
		else:
			var lbl_col: Color = UiPalette.TEXT_SECONDARY if socket_supported else Color(0.36, 0.39, 0.43, 0.36)
			draw_string(font, Vector2(2.0, size.y * 0.62), slot_title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x - 4.0, 8, lbl_col)
			if not socket_supported:
				draw_line(Vector2(4.0, 4.0), Vector2(size.x - 4.0, size.y - 4.0), Color(0.30, 0.33, 0.37, 0.20), 1.0)
		return

	UiChrome.draw_tactical_slot(
		self,
		rect,
		bg,
		brd,
		1.5 if (is_active_weapon or _hovering) else 1.0,
		is_active_weapon,
		slot_title.to_upper(),
		top_tab_centered,
		key_badge
	)

	var body_top: float = 16.0
	if bound_inst != null:
		var icon_pad_x: float = 10.0 if size.x < 110.0 else 16.0
		var icon_rect := Rect2(
			Vector2(icon_pad_x, body_top + 4.0),
			Vector2(maxf(12.0, size.x - icon_pad_x * 2.0), maxf(12.0, size.y - body_top - 10.0))
		)
		InventoryItemVisuals.draw_item_graphic(self, icon_rect, bound_inst.item_id, tmpl)

		if tmpl is RangedWeaponData:
			var eff: Dictionary = bound_inst.compute_effective_ranged_stats(templates, false)
			draw_string(
				font,
				Vector2(7.0, body_top + 11.0),
				"%d/%d" % [bound_inst.mag_ammo, int(eff["magazine_size"])],
				HORIZONTAL_ALIGNMENT_LEFT,
				size.x - 14.0,
				9,
				UiPalette.TEXT_TITLE
			)
			var rw := tmpl as RangedWeaponData
			var pip_i: int = 0
			for m_slot: int in rw.supported_mod_slots:
				var filled: bool = bound_inst.installed_mods.has(m_slot)
				var px: float = 9.0 + float(pip_i) * 8.0
				var py: float = size.y - 7.5
				if filled:
					draw_circle(Vector2(px, py), 2.3, Color(0.45, 0.88, 0.94, 0.95))
				else:
					draw_arc(Vector2(px, py), 2.1, 0.0, TAU, 10, Color(0.55, 0.60, 0.66, 0.42), 1.0)
				pip_i += 1
		elif tmpl is EquipmentData:
			var clean: Dictionary = (tmpl as EquipmentData).get_sanitized_modifiers()
			var dr_p: int = int(roundf(float(clean[&"damage_reduction_pct"]) * 100.0))
			if dr_p > 0:
				draw_string(font, Vector2(6.0, body_top + 11.0), "+%d%%" % dr_p, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 9, UiPalette.TEXT_SECONDARY)
		elif tmpl is MeleeWeaponData:
			draw_string(font, Vector2(7.0, body_top + 11.0), "%.0f DMG" % (tmpl as MeleeWeaponData).damage, HORIZONTAL_ALIGNMENT_LEFT, size.x - 14.0, 9, UiPalette.TEXT_SECONDARY)
	else:
		# Cruz táctica tenue en ranura vacía para mantener lectura limpia sin ruido visual
		var c := Vector2(size.x * 0.5, (body_top + size.y) * 0.5)
		var tick_col := Color(0.55, 0.60, 0.66, 0.14)
		draw_line(c + Vector2(-5.0, 0.0), c + Vector2(5.0, 0.0), tick_col, 1.0)
		draw_line(c + Vector2(0.0, -5.0), c + Vector2(0.0, 5.0), tick_col, 1.0)
