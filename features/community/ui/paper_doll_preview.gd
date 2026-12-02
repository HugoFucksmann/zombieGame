class_name PaperDollPreview
extends Control

## Panel de equipamiento visual del superviviente ("personaje visible"):
## - Centro: SubViewport 3D vivo con el modelo del superviviente, su armadura por zona, arma y mods visibles (rotación con ratón).
## - Izquierda: 4 ranuras de equipamiento corporal (Cabeza, Cuerpo, Piernas, Pies).
## - Derecha: Primaria + 4 sockets de mods, Secundaria + 4 sockets de mods, y Melee (sin mods).
## - Base: Resumen en vivo de los 8 stats efectivos tras cualquier cambio de equipo o mod.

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

var _char_id: StringName = &""
var _inv: CharacterInventoryLogic
var _templates: Dictionary = {}

# Preview 3D en SubViewport
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _preview_pivot: Node3D
var _rig: Dictionary = {}
var _weapon_meshes: Dictionary = {}
var _last_tint: Color = Color(0.24, 0.36, 0.52, 1.0)
var _last_armor_sig: Dictionary = {}
var _last_ranged_id: StringName = &""
var _last_melee_id: StringName = &""
var _last_mods_sig: Dictionary = {}
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _motion_state: Dictionary = {
	"flat_speed": 0.0,
	"is_aiming": false,
	"is_crouching": false,
	"is_sprinting": false,
	"is_dodging": false,
	"is_reloading": false,
	"melee_swing_t": 0.0,
}
var _preview_yaw: float = 0.38
var _dragging_rot: bool = false

var _char_header_label: Label
var _dr_badge_label: Label
var _armor_slots: Dictionary = {} # EquipSlot -> _EquipDropSlot
var _primary_slot: _EquipDropSlot
var _secondary_slot: _EquipDropSlot
var _melee_slot: _EquipDropSlot
var _mod_sockets: Dictionary = {} # "0_0" -> _EquipDropSlot
var _stats_labels: Array[Label] = []


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if not visible or _rig.is_empty():
		return
	_motion_driver.step(_rig, delta, _motion_state)


func _build_ui() -> void:
	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.add_theme_constant_override("separation", 6)
	add_child(root_v)

	# Fila principal: Armadura (izq) | Personaje 3D (centro) | Armas & Mods (der)
	var main_row := HBoxContainer.new()
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 8)
	root_v.add_child(main_row)

	# 1. Columna izquierda: 4 zonas de armadura
	var armor_col := VBoxContainer.new()
	armor_col.custom_minimum_size = Vector2(142, 0)
	armor_col.add_theme_constant_override("separation", 6)
	main_row.add_child(armor_col)

	var armor_hdr := Label.new()
	armor_hdr.text = "EQUIPAMIENTO"
	armor_hdr.add_theme_font_size_override("font_size", 11)
	armor_hdr.modulate = Color(0.90, 0.78, 0.46, 1.0)
	armor_col.add_child(armor_hdr)

	for slot_key: int in [
		EquipmentData.EquipSlot.HEAD,
		EquipmentData.EquipSlot.BODY,
		EquipmentData.EquipSlot.LEGS,
		EquipmentData.EquipSlot.FEET,
	]:
		var slot_card := _EquipDropSlot.new()
		slot_card.slot_kind = &"armor_slot"
		slot_card.armor_slot_key = slot_key
		slot_card.slot_title = EquipmentData.get_slot_label(slot_key as EquipmentData.EquipSlot).to_upper()
		slot_card.custom_minimum_size = Vector2(142, 74)
		slot_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_card.drop_received.connect(_on_slot_drop_received)
		slot_card.quick_unequip.connect(_on_slot_quick_unequip)
		slot_card.slot_clicked.connect(_on_slot_clicked)
		armor_col.add_child(slot_card)
		_armor_slots[slot_key] = slot_card

	# 2. Centro: Personaje 3D visible en SubViewport
	var center_panel := PanelContainer.new()
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.custom_minimum_size = Vector2(190, 0)
	center_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(6, Color(0.84, 0.87, 0.92, 0.98)))
	main_row.add_child(center_panel)

	var center_v := VBoxContainer.new()
	center_v.add_theme_constant_override("separation", 4)
	center_panel.add_child(center_v)

	_char_header_label = Label.new()
	_char_header_label.text = "SUPERVIVIENTE"
	_char_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_header_label.add_theme_font_size_override("font_size", 11)
	_char_header_label.modulate = Color(0.94, 0.82, 0.48, 1.0)
	center_v.add_child(_char_header_label)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport_container.tooltip_text = "Arrastrá con el ratón para rotar la vista 3D del personaje"
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	center_v.add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_setup_preview_world()

	_dr_badge_label = Label.new()
	_dr_badge_label.text = "Reducción Daño: 0% · Rotar ↻"
	_dr_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dr_badge_label.add_theme_font_size_override("font_size", 10)
	_dr_badge_label.modulate = Color(0.70, 0.86, 0.74, 1.0)
	center_v.add_child(_dr_badge_label)

	# 3. Columna derecha: Armas + Modificadores
	var weapons_col := VBoxContainer.new()
	weapons_col.custom_minimum_size = Vector2(204, 0)
	weapons_col.add_theme_constant_override("separation", 5)
	main_row.add_child(weapons_col)

	var wpn_hdr_row := HBoxContainer.new()
	wpn_hdr_row.add_theme_constant_override("separation", 4)
	weapons_col.add_child(wpn_hdr_row)

	var wpn_hdr := Label.new()
	wpn_hdr.text = "ARMAS Y MODS"
	wpn_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wpn_hdr.add_theme_font_size_override("font_size", 11)
	wpn_hdr.modulate = Color(0.90, 0.78, 0.46, 1.0)
	wpn_hdr_row.add_child(wpn_hdr)

	var swap_btn := Button.new()
	swap_btn.text = "⇄"
	swap_btn.tooltip_text = "Intercambiar Primaria / Secundaria (si la clase lo permite)"
	swap_btn.custom_minimum_size = Vector2(28, 22)
	DarkThemeFactory.style_tactical_button(swap_btn, false)
	swap_btn.pressed.connect(func() -> void: ranged_swap_requested.emit())
	wpn_hdr_row.add_child(swap_btn)

	_primary_slot = _make_ranged_slot_card(0, "PRIMARIA [1]")
	weapons_col.add_child(_primary_slot)
	weapons_col.add_child(_make_mod_socket_row(0))

	_secondary_slot = _make_ranged_slot_card(1, "SECUNDARIA [2]")
	weapons_col.add_child(_secondary_slot)
	weapons_col.add_child(_make_mod_socket_row(1))

	_melee_slot = _EquipDropSlot.new()
	_melee_slot.slot_kind = &"melee_slot"
	_melee_slot.slot_title = "MELEE (SIN MODS)"
	_melee_slot.custom_minimum_size = Vector2(204, 58)
	_melee_slot.drop_received.connect(_on_slot_drop_received)
	_melee_slot.slot_clicked.connect(_on_slot_clicked)
	weapons_col.add_child(_melee_slot)

	# 4. Barra inferior: 8 Stats en vivo (4x2)
	var stats_panel := PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(6))
	root_v.add_child(stats_panel)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 4
	stats_grid.add_theme_constant_override("h_separation", 8)
	stats_grid.add_theme_constant_override("v_separation", 2)
	stats_panel.add_child(stats_grid)

	for _i: int in 8:
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.86, 0.88, 0.84, 1.0)
		stats_grid.add_child(lbl)
		_stats_labels.append(lbl)


func _make_ranged_slot_card(slot_idx: int, title_txt: String) -> _EquipDropSlot:
	var card := _EquipDropSlot.new()
	card.slot_kind = &"ranged_slot"
	card.ranged_slot_idx = slot_idx
	card.slot_title = title_txt
	card.custom_minimum_size = Vector2(204, 62)
	card.drop_received.connect(_on_slot_drop_received)
	card.quick_unequip.connect(_on_slot_quick_unequip)
	card.slot_clicked.connect(_on_slot_clicked)
	return card


func _make_mod_socket_row(ranged_slot_idx: int) -> HBoxContainer:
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
		var sock := _EquipDropSlot.new()
		sock.slot_kind = &"mod_socket"
		sock.ranged_slot_idx = ranged_slot_idx
		sock.mod_slot_type = m_type
		sock.slot_title = str(spec["lbl"])
		sock.compact_mode = true
		sock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sock.custom_minimum_size = Vector2(46, 36)
		sock.drop_received.connect(_on_slot_drop_received)
		sock.quick_unequip.connect(_on_slot_quick_unequip)
		sock.slot_clicked.connect(_on_slot_clicked)
		row.add_child(sock)
		_mod_sockets["%d_%d" % [ranged_slot_idx, m_type]] = sock
	return row


func _setup_preview_world() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.08, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72, 1.0)
	env.ambient_light_energy = 0.75
	env_node.environment = env
	_viewport.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	key_light.light_energy = 1.45
	key_light.light_color = Color(0.95, 0.92, 0.86, 1.0)
	_viewport.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	rim_light.light_energy = 0.70
	rim_light.light_color = Color(0.55, 0.74, 0.95, 1.0)
	_viewport.add_child(rim_light)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.06, 2.55)
	cam.look_at_from_position(Vector3(0.0, 1.06, 2.55), Vector3(0.0, 0.96, 0.0), Vector3.UP)
	cam.fov = 38.0
	_viewport.add_child(cam)

	_preview_pivot = Node3D.new()
	_preview_pivot.rotation.y = _preview_yaw
	_viewport.add_child(_preview_pivot)

	_rig = HumanoidRigBuilder.build_survivor_rig(_preview_pivot, _last_tint)
	_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
		_rig["hand_mount"] as Node3D,
		_rig["back_mount"] as Node3D,
		_rig["muzzle"] as Marker3D,
		&"pistol",
		&"combat_knife",
		{}
	)
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, true)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_rot = mb.pressed
	elif event is InputEventMouseMotion and _dragging_rot and _preview_pivot != null:
		var mm := event as InputEventMouseMotion
		_preview_yaw = wrapf(_preview_yaw + mm.relative.x * 0.015, -PI, PI)
		_preview_pivot.rotation.y = _preview_yaw


func refresh(
	char_id: StringName,
	char_name: String,
	tint_color: Color,
	inv: CharacterInventoryLogic,
	stats: Dictionary,
	templates: Dictionary
) -> void:
	_char_id = char_id
	_inv = inv
	_templates = templates
	_char_header_label.text = char_name.to_upper()

	if inv == null:
		return

	# 1. Actualizar slots de armadura
	for slot_key: int in _armor_slots.keys():
		var card: _EquipDropSlot = _armor_slots[slot_key] as _EquipDropSlot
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
			var sock: _EquipDropSlot = _mod_sockets["%d_%d" % [r_idx, m_type]] as _EquipDropSlot
			var m_inst: ItemInstanceLogic = w_inst.installed_mods.get(m_type, null) as ItemInstanceLogic if w_inst != null else null
			var supported: bool = (wdata != null and wdata.supported_mod_slots.has(m_type))
			sock.parent_weapon_inst = w_inst
			sock.socket_supported = supported
			sock.bind_state(char_id, m_inst, templates, inv.class_data, false)

	# 3. Actualizar modelo 3D visible en SubViewport
	if not _rig.is_empty():
		if tint_color != _last_tint:
			_last_tint = tint_color
			HumanoidRigBuilder.set_rig_tint(_rig, tint_color)
			_motion_driver.set_base_tint(tint_color)

		var snap: Dictionary = inv.to_snapshot()
		var eq_ids: Dictionary = snap.get("equipped_armor_ids", {})
		if eq_ids != _last_armor_sig:
			_last_armor_sig = eq_ids.duplicate(true)
			HumanoidRigBuilder.apply_equipped_armor(_rig, _last_armor_sig)

		var r_id: StringName = inv.get_equipped_ranged_id()
		var m_id: StringName = inv.get_equipped_melee_id()
		var active_mods: Dictionary = snap.get("equipped_mod_ids_by_slot", {}).get(inv.active_ranged_slot, {})
		if r_id != _last_ranged_id or m_id != _last_melee_id or active_mods != _last_mods_sig or _weapon_meshes.is_empty():
			_last_ranged_id = r_id
			_last_melee_id = m_id
			_last_mods_sig = active_mods.duplicate(true)
			_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
				_rig["hand_mount"] as Node3D,
				_rig["back_mount"] as Node3D,
				_rig["muzzle"] as Marker3D,
				r_id if r_id != &"" else &"pistol",
				m_id if m_id != &"" else &"combat_knife",
				_weapon_meshes,
				_last_mods_sig
			)
		HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, r_id != &"")

	# 4. Actualizar los 8 stats en vivo
	var dr_pct: int = int(roundf(float(stats.get("damage_reduction", inv.get_equipment_modifiers().get(&"damage_reduction_pct", 0.0))) * 100.0))
	_dr_badge_label.text = "Red. Daño: %d%% · Arrastrá para rotar" % dr_pct

	var stat_texts: Array[String] = [
		"Vida: %.0f" % float(stats.get("max_hp", 100.0)),
		"Stamina: %.0f" % float(stats.get("max_stamina", 100.0)),
		"Recup.: %.1f/s" % float(stats.get("stamina_regen", 20.0)),
		"Red. Daño: %d%%" % dr_pct,
		"Caminar: %.2fx" % float(stats.get("walk_speed_mult", 1.0)),
		"Correr: %.2fx" % float(stats.get("sprint_speed_mult", 1.0)),
		"Carga: %dx%d" % [inv.backpack.columns, inv.backpack.unlocked_rows],
		"Esquive: %.2fs" % float(stats.get("dodge_cooldown", 2.4)),
	]
	for i: int in mini(_stats_labels.size(), stat_texts.size()):
		_stats_labels[i].text = stat_texts[i]


func _on_slot_drop_received(slot_card: _EquipDropSlot, payload: Dictionary) -> void:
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


func _on_slot_quick_unequip(slot_card: _EquipDropSlot) -> void:
	if slot_card.slot_kind == &"armor_slot":
		armor_unequip_requested.emit(slot_card.armor_slot_key)
	elif slot_card.slot_kind == &"ranged_slot":
		ranged_unequip_requested.emit(slot_card.ranged_slot_idx)
	elif slot_card.slot_kind == &"mod_socket":
		mod_detach_requested.emit(slot_card.ranged_slot_idx, slot_card.mod_slot_type)


func _on_slot_clicked(slot_card: _EquipDropSlot) -> void:
	if slot_card.slot_kind == &"ranged_slot" and slot_card.bound_inst != null:
		ranged_select_requested.emit(slot_card.ranged_slot_idx)
	if slot_card.bound_inst != null:
		slot_item_inspected.emit(slot_card.bound_inst)


class _EquipDropSlot extends Control:
	signal drop_received(slot_card: _EquipDropSlot, payload: Dictionary)
	signal quick_unequip(slot_card: _EquipDropSlot)
	signal slot_clicked(slot_card: _EquipDropSlot)

	var slot_kind: StringName = &"armor_slot"
	var slot_title: String = ""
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
		var prev := _SlotDragPreview.new()
		prev.inst = bound_inst
		prev.templates = templates
		prev.custom_minimum_size = Vector2(float(item_sz.x) * 32.0, float(item_sz.y) * 32.0)
		prev.size = prev.custom_minimum_size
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
		var accent: Color = InventoryItemVisuals.get_category_color(tmpl) if bound_inst != null else Color(0.45, 0.48, 0.52, 1.0)

		var bg := Color(0.065, 0.075, 0.088, 0.94)
		var brd := Color(0.28, 0.30, 0.34, 0.90)
		if slot_kind == &"mod_socket" and not socket_supported:
			bg = Color(0.035, 0.038, 0.042, 0.72)
			brd = Color(0.16, 0.16, 0.18, 0.65)
		elif bound_inst != null:
			bg = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.96)
			brd = Color(0.95, 0.80, 0.38, 1.0) if is_active_weapon else Color(accent.r, accent.g, accent.b, 0.88)

		if _hovering:
			bg = Color(0.16, 0.44, 0.22, 0.90) if _hover_valid else Color(0.50, 0.14, 0.14, 0.90)
			brd = Color(0.38, 0.94, 0.50, 1.0) if _hover_valid else Color(0.96, 0.34, 0.30, 1.0)

		draw_rect(rect, bg, true)
		draw_rect(rect, brd, false, 2.0 if is_active_weapon or _hovering else 1.2)

		if compact_mode:
			if bound_inst != null:
				InventoryItemVisuals.draw_item_graphic(self, Rect2(Vector2(2, 2), size - Vector2(4, 10)), bound_inst.item_id, tmpl)
				draw_string(font, Vector2(2.0, size.y - 3.0), InventoryItemVisuals.get_short_code(bound_inst.item_id, tmpl), HORIZONTAL_ALIGNMENT_CENTER, size.x - 4.0, 8, Color(0.95, 0.95, 0.90, 1.0))
			else:
				var lbl_col := Color(0.62, 0.66, 0.70, 0.88) if socket_supported else Color(0.35, 0.36, 0.38, 0.60)
				draw_string(font, Vector2(2.0, size.y * 0.60), slot_title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 4.0, 9, lbl_col)
			return

		# Slot grande: título arriba, gráfico a la izq, nombre/detalle abajo
		draw_string(font, Vector2(6.0, 13.0), slot_title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 9, Color(0.88, 0.78, 0.48, 0.95) if is_active_weapon else Color(0.66, 0.70, 0.74, 0.90))
		if bound_inst != null:
			var icon_rect := Rect2(Vector2(6.0, 17.0), Vector2(minf(46.0, size.x * 0.34), size.y - 23.0))
			InventoryItemVisuals.draw_item_graphic(self, icon_rect, bound_inst.item_id, tmpl)
			var txt_x: float = icon_rect.end.x + 6.0
			var txt_w: float = size.x - txt_x - 6.0
			var item_name: String = GameDataCatalog.get_item_display_name(bound_inst.item_id, templates)
			draw_string(font, Vector2(txt_x, 32.0), item_name, HORIZONTAL_ALIGNMENT_LEFT, txt_w, 10, Color(0.95, 0.95, 0.92, 1.0))
			if tmpl is RangedWeaponData:
				var eff: Dictionary = bound_inst.compute_effective_ranged_stats(templates, false)
				draw_string(font, Vector2(txt_x, 46.0), "Daño %.0f · %d/%d" % [float(eff["damage"]), bound_inst.mag_ammo, int(eff["magazine_size"])], HORIZONTAL_ALIGNMENT_LEFT, txt_w, 9, Color(0.76, 0.86, 0.78, 0.95))
			elif tmpl is EquipmentData:
				var clean: Dictionary = (tmpl as EquipmentData).get_sanitized_modifiers()
				var dr_p: int = int(roundf(float(clean[&"damage_reduction_pct"]) * 100.0))
				draw_string(font, Vector2(txt_x, 46.0), "Red. Daño +%d%%" % dr_p, HORIZONTAL_ALIGNMENT_LEFT, txt_w, 9, Color(0.70, 0.84, 0.92, 0.95))
			elif tmpl is MeleeWeaponData:
				draw_string(font, Vector2(txt_x, 46.0), "Daño %.0f · Sin mods" % (tmpl as MeleeWeaponData).damage, HORIZONTAL_ALIGNMENT_LEFT, txt_w, 9, Color(0.76, 0.78, 0.82, 0.90))
		else:
			draw_string(font, Vector2(6.0, size.y * 0.65), "Vacío (arrastrar)", HORIZONTAL_ALIGNMENT_CENTER, size.x - 12.0, 10, Color(0.42, 0.45, 0.48, 0.78))


class _SlotDragPreview extends Control:
	var inst: ItemInstanceLogic
	var templates: Dictionary = {}

	func _draw() -> void:
		if inst == null:
			return
		var tmpl: Resource = inst.get_template(templates)
		var accent: Color = InventoryItemVisuals.get_category_color(tmpl)
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.88), true)
		draw_rect(r, Color(0.98, 0.86, 0.48, 0.95), false, 1.5)
		InventoryItemVisuals.draw_item_graphic(self, r, inst.item_id, tmpl)
