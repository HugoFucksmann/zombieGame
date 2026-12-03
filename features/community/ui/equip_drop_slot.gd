class_name EquipDropSlot
extends Control

## Ranura interactiva de equipamiento, arma o socket de modificador para PaperDollPreview.
## Soporta drag & drop bidireccional con InventoryGridView, tooltips contextuales y desequipado rápido.

signal drop_received(slot_card: EquipDropSlot, payload: Dictionary)
signal quick_unequip(slot_card: EquipDropSlot)
signal slot_clicked(slot_card: EquipDropSlot)

var slot_kind: StringName = &"armor_slot"
var slot_title: String = ""
var empty_icon_id: StringName = &""
var key_badge: String = ""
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
var _mouse_over: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_hover()


func _on_mouse_entered() -> void:
	if not _mouse_over:
		_mouse_over = true
		queue_redraw()


func _on_mouse_exited() -> void:
	_mouse_over = false
	_clear_hover()
	queue_redraw()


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
		return "Melee · Solo armas cuerpo a cuerpo"
	if slot_kind == &"mod_socket":
		var mod_lbl: String = WeaponModData.get_slot_label(mod_slot_type as WeaponModData.ModSlotType)
		if not socket_supported:
			return "%s · No compatible con este arma" % mod_lbl
		return "%s · Arrastrá un modificador compatible" % mod_lbl
	return "%s · Arrastrá un ítem compatible" % slot_title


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


func _draw_empty_silhouette(center: Vector2, icon_sz: float, tint: Color) -> void:
	var icon_tex: Texture2D = UiIcons.get_icon(empty_icon_id, 48) if empty_icon_id != &"" else null
	if icon_tex != null:
		var r := Rect2(center - Vector2(icon_sz * 0.5, icon_sz * 0.5), Vector2(icon_sz, icon_sz))
		draw_texture_rect(icon_tex, r, false, tint)
		return
	draw_line(center + Vector2(-5.0, 0.0), center + Vector2(5.0, 0.0), tint, 1.0)
	draw_line(center + Vector2(0.0, -5.0), center + Vector2(0.0, 5.0), tint, 1.0)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var font: Font = ThemeDB.fallback_font
	var tmpl: Resource = bound_inst.get_template(templates) if bound_inst != null else null

	var bg: Color = UiPalette.SLOT_GLASS_HOVER if _mouse_over else UiPalette.SLOT_GLASS_BG
	var brd: Color = Color(UiPalette.SLOT_GLASS_BORDER.r, UiPalette.SLOT_GLASS_BORDER.g, UiPalette.SLOT_GLASS_BORDER.b, 0.78 if _mouse_over else UiPalette.SLOT_GLASS_BORDER.a)
	if slot_kind == &"mod_socket" and not socket_supported:
		bg = Color(0.032, 0.038, 0.046, 0.22)
		brd = Color(0.20, 0.23, 0.27, 0.30)
	elif bound_inst != null:
		bg = UiPalette.SLOT_SMOKY_SELECTED_BG if is_active_weapon else UiPalette.SLOT_SMOKY_OCCUPIED_BG
		if is_active_weapon:
			brd = UiPalette.SLOT_SMOKY_BORDER_ACTIVE
		elif slot_kind == &"mod_socket":
			brd = Color(0.42, 0.80, 0.88, 0.82)
		else:
			brd = Color(0.42, 0.46, 0.52, 0.84)

	if _hovering:
		bg = Color(0.14, 0.34, 0.20, 0.74) if _hover_valid else Color(0.38, 0.13, 0.13, 0.74)
		brd = UiPalette.STATUS_OK if _hover_valid else UiPalette.STATUS_DANGER

	if compact_mode:
		UiChrome.draw_tactical_slot(self, rect, bg, brd, 1.4 if _hovering else 1.0, false)
		if bound_inst != null:
			InventoryItemVisuals.draw_item_graphic(self, Rect2(Vector2(4.0, 3.0), size - Vector2(8.0, 6.0)), bound_inst.item_id, tmpl)
		else:
			var ghost_col: Color = Color(0.68, 0.74, 0.80, 0.34) if (_mouse_over and socket_supported) else (UiPalette.ICON_GHOST if socket_supported else Color(0.42, 0.46, 0.52, 0.12))
			var icon_sz: float = clampf(minf(size.x - 8.0, size.y - 6.0), 12.0, 20.0)
			_draw_empty_silhouette(size * 0.5, icon_sz, ghost_col)
			if not socket_supported:
				draw_line(Vector2(4.0, 4.0), Vector2(size.x - 4.0, size.y - 4.0), Color(0.35, 0.38, 0.42, 0.18), 1.0)
		return

	UiChrome.draw_tactical_slot(
		self,
		rect,
		bg,
		brd,
		1.5 if (is_active_weapon or _hovering) else 1.0,
		is_active_weapon,
		"",
		false,
		key_badge
	)

	if bound_inst != null:
		var icon_pad_x: float = 10.0 if size.x < 100.0 else 16.0
		var icon_rect := Rect2(
			Vector2(icon_pad_x, 6.0),
			Vector2(maxf(12.0, size.x - icon_pad_x * 2.0), maxf(12.0, size.y - 14.0))
		)
		InventoryItemVisuals.draw_item_graphic(self, icon_rect, bound_inst.item_id, tmpl)

		if tmpl is RangedWeaponData:
			var eff: Dictionary = bound_inst.compute_effective_ranged_stats(templates, false)
			draw_string(
				font,
				Vector2(7.0, 14.0),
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
				var py: float = size.y - 7.0
				if filled:
					draw_circle(Vector2(px, py), 2.3, Color(0.45, 0.88, 0.94, 0.95))
				else:
					draw_arc(Vector2(px, py), 2.1, 0.0, TAU, 10, Color(0.55, 0.60, 0.66, 0.42), 1.0)
				pip_i += 1
		elif tmpl is EquipmentData:
			var clean: Dictionary = (tmpl as EquipmentData).get_sanitized_modifiers()
			var dr_p: int = int(roundf(float(clean[&"damage_reduction_pct"]) * 100.0))
			if dr_p > 0:
				draw_string(font, Vector2(6.0, 14.0), "+%d%%" % dr_p, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 9, UiPalette.TEXT_SECONDARY)
		elif tmpl is MeleeWeaponData:
			draw_string(font, Vector2(7.0, 14.0), "%.0f" % (tmpl as MeleeWeaponData).damage, HORIZONTAL_ALIGNMENT_LEFT, size.x - 14.0, 9, UiPalette.TEXT_SECONDARY)
	else:
		var ghost_col: Color = Color(0.68, 0.74, 0.80, 0.36) if _mouse_over else UiPalette.ICON_GHOST
		var icon_sz: float = clampf(minf(size.x, size.y) * 0.48, 20.0, 36.0)
		_draw_empty_silhouette(size * 0.5, icon_sz, ghost_col)
