class_name SquadPortraitRow
extends HBoxContainer

## Fila de retratos circulares del HUD (personaje activo + acompañantes) con aro radial de vida.
## Mantiene su propio estado por ID (clase, vida) alimentado por eventos que reenvía el HUD.

var _active_char_id: StringName = &""
var _companion_ids: Array[StringName] = []
var _char_classes: Dictionary = {} # char_id -> StringName
var _char_vitals: Dictionary = {}  # char_id -> Vector2(hp, max_hp)
var _char_orders: Dictionary = {}  # char_id -> StringName
var _badges: Dictionary = {} # char_id -> Dictionary {root, hp_ring, hp_lbl, order_lbl}


func _init() -> void:
	add_theme_constant_override("separation", 10)
	alignment = BoxContainer.ALIGNMENT_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func get_active_char_id() -> StringName:
	return _active_char_id


func register_class(char_id: StringName, class_id: StringName) -> void:
	_char_classes[char_id] = class_id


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
	_char_classes.erase(char_id)
	_char_vitals.erase(char_id)
	_char_orders.erase(char_id)
	_companion_ids.erase(char_id)
	if _active_char_id == char_id:
		_active_char_id = &""
	_rebuild_badges()


func clear_all() -> void:
	_active_char_id = &""
	_companion_ids.clear()
	_char_classes.clear()
	_char_vitals.clear()
	_char_orders.clear()
	_rebuild_badges()


func update_from_hud(entity_id: StringName, hp: float, max_hp: float) -> void:
	## Respaldo: si el HUD se usa en una escena aislada sin CommunityService, adopta al emisor como activo.
	if _active_char_id == &"":
		_active_char_id = entity_id
		if not _char_classes.has(entity_id):
			_char_classes[entity_id] = &"soldier"
		_rebuild_badges()
	var badge_id: StringName = _active_char_id if _badges.has(_active_char_id) else entity_id
	set_vitals(badge_id, hp, max_hp)


func _rebuild_badges() -> void:
	for c: Node in get_children():
		c.queue_free()
	_badges.clear()

	if _active_char_id == &"":
		return

	_add_portrait_badge(_active_char_id, true)
	for comp_id: StringName in _companion_ids:
		if comp_id != _active_char_id:
			_add_portrait_badge(comp_id, false)


func _add_portrait_badge(char_id: StringName, is_active: bool) -> void:
	var size_px: float = 84.0 if is_active else 58.0
	var root := Control.new()
	root.custom_minimum_size = Vector2(size_px, size_px)
	root.size_flags_vertical = Control.SIZE_SHRINK_END
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Fondo circular oscuro detrás del retrato
	var inset: float = roundf(size_px * 0.11)
	var portrait := TextureRect.new()
	var cls_id: StringName = StringName(_char_classes.get(char_id, &"soldier"))
	portrait.texture = DarkThemeFactory.get_portrait_texture(cls_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = inset
	portrait.offset_top = inset
	portrait.offset_right = -inset
	portrait.offset_bottom = -inset
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(portrait)

	# Aro metálico del retrato
	var bezel := TextureRect.new()
	bezel.texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_PORTRAIT_RING)
	bezel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bezel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bezel.set_anchors_preset(Control.PRESET_FULL_RECT)
	bezel.modulate = Color(1.0, 0.94, 0.82, 0.98) if is_active else Color(0.80, 0.82, 0.84, 0.90)
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bezel)

	# Barra radial de vida alrededor del círculo
	var hp_ring_tex: Texture2D = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_HUD_HP_RING)
	var hp_ring := TextureProgressBar.new()
	hp_ring.fill_mode = TextureProgressBar.FILL_CLOCKWISE
	hp_ring.radial_initial_angle = 0.0
	hp_ring.nine_patch_stretch = true
	hp_ring.texture_under = hp_ring_tex
	hp_ring.texture_progress = hp_ring_tex
	hp_ring.tint_under = Color(0.08, 0.09, 0.11, 0.62)
	hp_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_ring)

	var hp_lbl: Label = null
	var order_lbl: Label = null
	if is_active:
		hp_lbl = Label.new()
		hp_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		hp_lbl.offset_left = -24
		hp_lbl.offset_top = -17
		hp_lbl.offset_right = 24
		hp_lbl.offset_bottom = 1
		hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_lbl.add_theme_font_size_override("font_size", 11)
		hp_lbl.add_theme_color_override("font_color", Color(0.97, 0.96, 0.92, 1.0))
		DarkThemeFactory.apply_text_outline(hp_lbl, 3)
		hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(hp_lbl)
	else:
		order_lbl = Label.new()
		order_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		order_lbl.offset_left = -30
		order_lbl.offset_top = -15
		order_lbl.offset_right = 30
		order_lbl.offset_bottom = 2
		order_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		order_lbl.add_theme_font_size_override("font_size", 9)
		DarkThemeFactory.apply_text_outline(order_lbl, 3)
		order_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(order_lbl)

	_badges[char_id] = {
		"root": root,
		"hp_ring": hp_ring,
		"hp_lbl": hp_lbl,
		"order_lbl": order_lbl,
	}

	var vit: Vector2 = _char_vitals.get(char_id, Vector2(100.0, 100.0)) as Vector2
	_apply_badge_vitals(char_id, vit.x, vit.y)
	var cur_ord: StringName = StringName(_char_orders.get(char_id, EntityTags.ORDER_FOLLOW))
	_apply_badge_order(char_id, cur_ord)


func _apply_badge_order(char_id: StringName, order_id: StringName) -> void:
	if not _badges.has(char_id):
		return
	var badge: Dictionary = _badges[char_id]
	var order_lbl := badge.get("order_lbl") as Label
	if order_lbl == null:
		return
	match order_id:
		EntityTags.ORDER_HOLD:
			order_lbl.text = "MANTENER"
			order_lbl.add_theme_color_override("font_color", Color(0.96, 0.78, 0.34, 0.98))
		EntityTags.ORDER_STEALTH:
			order_lbl.text = "SIGILO"
			order_lbl.add_theme_color_override("font_color", Color(0.54, 0.90, 0.95, 0.98))
		_:
			order_lbl.text = "SEGUIR"
			order_lbl.add_theme_color_override("font_color", Color(0.72, 0.90, 0.74, 0.95))


func _apply_badge_vitals(char_id: StringName, hp: float, max_hp: float) -> void:
	if not _badges.has(char_id):
		return
	var badge: Dictionary = _badges[char_id]
	var ring := badge.get("hp_ring") as TextureProgressBar
	var lbl := badge.get("hp_lbl") as Label
	var safe_max: float = maxf(1.0, max_hp)
	var clamped_hp: float = clampf(hp, 0.0, safe_max)
	var ratio: float = clamped_hp / safe_max
	if ring != null:
		ring.min_value = 0.0
		ring.max_value = safe_max
		ring.value = clamped_hp
		var tint := Color(0.32, 0.86, 0.44, 0.98)
		if ratio < 0.30:
			tint = Color(0.92, 0.22, 0.22, 0.98)
		elif ratio < 0.62:
			tint = Color(0.94, 0.70, 0.22, 0.98)
		ring.tint_progress = tint
	if lbl != null:
		lbl.text = "%.0f" % clamped_hp
