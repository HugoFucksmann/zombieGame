class_name SquadPortraitRow
extends HBoxContainer

## Fila de retratos circulares del HUD (personaje activo + acompañantes) con aro radial de vida.
## Mantiene su propio estado por ID (aspecto, vida) alimentado por eventos que reenvía el HUD.

var _active_char_id: StringName = &""
var _companion_ids: Array[StringName] = []
var _char_skins: Dictionary = {} # char_id -> StringName
var _char_vitals: Dictionary = {}  # char_id -> Vector2(hp, max_hp)
var _char_orders: Dictionary = {}  # char_id -> StringName
var _badges: Dictionary = {} # char_id -> Dictionary {root, hp_ring, hp_lbl, order_lbl}
var _critical_ids: Dictionary = {} # char_id -> bool
var _pulse_time: float = 0.0


func _init() -> void:
	add_theme_constant_override("separation", 10)
	alignment = BoxContainer.ALIGNMENT_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)


func _process(delta: float) -> void:
	if _critical_ids.is_empty():
		set_process(false)
		return
	_pulse_time += delta
	var pulse_a: float = 0.74 + 0.26 * (0.5 + 0.5 * sin(_pulse_time * 6.5))
	for cid_v: Variant in _critical_ids.keys():
		var cid := StringName(str(cid_v))
		if not _badges.has(cid):
			continue
		var ring := (_badges[cid] as Dictionary).get("ring") as UiPortraitRing
		if ring != null:
			ring.modulate = Color(1.0, 0.82, 0.82, pulse_a)


func get_active_char_id() -> StringName:
	return _active_char_id


func register_skin(char_id: StringName, skin_id: StringName) -> void:
	_char_skins[char_id] = skin_id


func set_active(char_id: StringName) -> void:
	_active_char_id = char_id
	_rebuild_badges()


func set_squad(active_id: StringName, companion_ids: Array[StringName]) -> void:
	_active_char_id = active_id
	_companion_ids = companion_ids.duplicate()
	_rebuild_badges()


func set_vitals(char_id: StringName, current_hp: float, max_hp: float) -> void:
	_char_vitals[char_id] = Vector2(current_hp, max_hp)
	_apply_badge_vitals(char_id, current_hp, max_hp)


func set_order(char_id: StringName, order_id: StringName) -> void:
	_char_orders[char_id] = order_id
	_apply_badge_order(char_id, order_id)


func remove_character(char_id: StringName) -> void:
	_char_skins.erase(char_id)
	_char_vitals.erase(char_id)
	_char_orders.erase(char_id)
	_companion_ids.erase(char_id)
	if _active_char_id == char_id:
		_active_char_id = &""
	_rebuild_badges()


func clear_all() -> void:
	_active_char_id = &""
	_companion_ids.clear()
	_char_skins.clear()
	_char_vitals.clear()
	_char_orders.clear()
	_critical_ids.clear()
	set_process(false)
	_rebuild_badges()


func update_from_hud(entity_id: StringName, hp: float, max_hp: float) -> void:
	## Respaldo: si el HUD se usa en una escena aislada sin CommunityService, adopta al emisor como activo.
	if _active_char_id == &"":
		_active_char_id = entity_id
		if not _char_skins.has(entity_id):
			_char_skins[entity_id] = GameDataCatalog.DEFAULT_SKIN_ID
		_rebuild_badges()
	var badge_id: StringName = _active_char_id if _badges.has(_active_char_id) else entity_id
	set_vitals(badge_id, hp, max_hp)


func _rebuild_badges() -> void:
	for c: Node in get_children():
		c.queue_free()
	_badges.clear()
	_critical_ids.clear()
	set_process(false)

	if _active_char_id == &"":
		return

	_add_portrait_badge(_active_char_id, true)
	for comp_id: StringName in _companion_ids:
		if comp_id != _active_char_id:
			_add_portrait_badge(comp_id, false)


func _add_portrait_badge(char_id: StringName, is_active: bool) -> void:
	var size_px: float = 84.0 if is_active else 58.0
	var root := UiPortraitRing.new(size_px, true, is_active)
	root.size_flags_vertical = Control.SIZE_SHRINK_END
	var skin_id: StringName = StringName(_char_skins.get(char_id, GameDataCatalog.DEFAULT_SKIN_ID))
	root.set_portrait(DarkThemeFactory.get_portrait_texture(skin_id))
	add_child(root)

	var hp_lbl: Label = null
	var order_icon: TextureRect = null
	if is_active:
		hp_lbl = Label.new()
		hp_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		hp_lbl.offset_left = -24
		hp_lbl.offset_top = -17
		hp_lbl.offset_right = 24
		hp_lbl.offset_bottom = 1
		hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_lbl.add_theme_font_size_override("font_size", 11)
		hp_lbl.add_theme_color_override("font_color", UiPalette.TEXT_TITLE)
		DarkThemeFactory.apply_text_outline(hp_lbl, 3)
		hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(hp_lbl)
	else:
		var order_badge := PanelContainer.new()
		order_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		order_badge.offset_left = -21.0
		order_badge.offset_top = -21.0
		order_badge.offset_right = 2.0
		order_badge.offset_bottom = 2.0
		order_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ob_sb := StyleBoxFlat.new()
		ob_sb.bg_color = Color(0.05, 0.06, 0.08, 0.92)
		ob_sb.border_color = UiPalette.BORDER_SLOT
		ob_sb.set_border_width_all(1)
		ob_sb.set_corner_radius_all(11)
		ob_sb.content_margin_left = 4.0
		ob_sb.content_margin_top = 4.0
		ob_sb.content_margin_right = 4.0
		ob_sb.content_margin_bottom = 4.0
		order_badge.add_theme_stylebox_override("panel", ob_sb)
		root.add_child(order_badge)

		order_icon = TextureRect.new()
		order_icon.custom_minimum_size = Vector2(13.0, 13.0)
		order_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		order_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		order_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		order_badge.add_child(order_icon)

	_badges[char_id] = {
		"root": root,
		"ring": root,
		"hp_lbl": hp_lbl,
		"order_icon": order_icon,
	}

	var vit: Vector2 = _char_vitals.get(char_id, Vector2(100.0, 100.0)) as Vector2
	_apply_badge_vitals(char_id, vit.x, vit.y)
	var cur_ord: StringName = StringName(_char_orders.get(char_id, EntityTags.ORDER_FOLLOW))
	_apply_badge_order(char_id, cur_ord)


func _apply_badge_order(char_id: StringName, order_id: StringName) -> void:
	if not _badges.has(char_id):
		return
	var badge: Dictionary = _badges[char_id]
	var order_icon := badge.get("order_icon") as TextureRect
	if order_icon == null:
		return
	order_icon.texture = UiIcons.get_icon(UiIcons.get_order_icon_id(order_id), 28)
	var col := Color(0.72, 0.90, 0.74, 0.95)
	if order_id == EntityTags.ORDER_HOLD:
		col = Color(0.96, 0.78, 0.34, 0.98)
	elif order_id == EntityTags.ORDER_STEALTH:
		col = Color(0.54, 0.90, 0.95, 0.98)
	order_icon.modulate = col


func _apply_badge_vitals(char_id: StringName, hp: float, max_hp: float) -> void:
	if not _badges.has(char_id):
		return
	var badge: Dictionary = _badges[char_id]
	var ring := badge.get("ring") as UiPortraitRing
	var lbl := badge.get("hp_lbl") as Label
	var safe_max: float = maxf(1.0, max_hp)
	var clamped_hp: float = clampf(hp, 0.0, safe_max)
	var ratio: float = clamped_hp / safe_max
	if ring != null:
		ring.set_vitals(clamped_hp, safe_max)
		if clamped_hp <= 0.0:
			_critical_ids.erase(char_id)
			ring.modulate = Color(0.48, 0.48, 0.52, 0.62)
		elif ratio < 0.30:
			_critical_ids[char_id] = true
		else:
			_critical_ids.erase(char_id)
			ring.modulate = Color.WHITE
	set_process(not _critical_ids.is_empty())
	if lbl != null:
		lbl.text = "%.0f" % clamped_hp
		lbl.add_theme_color_override(
			"font_color",
			UiPalette.STATUS_DANGER if ratio < 0.30 else UiPalette.TEXT_TITLE
		)
