class_name WeaponReticleHud
extends CanvasLayer

## HUD minimalista y realista oscuro:
## - Mira dinámica según las 6 familias de armas al apuntar con clic derecho.
## - Retratos circulares en esquina inferior izquierda (activo + acompañantes) con aro radial de vida alrededor.
## - Bloque compacto de arma activa (icono + cargador/reserva), stamina, melee y botiquines.
## - Brújula táctica superior sutil y banner centrado para eventos/notificaciones.


class CompassBar extends Control:
	var yaw_deg: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.03, 0.036, 0.36), true)
		draw_line(Vector2(0.0, size.y - 1.0), Vector2(size.x, size.y - 1.0), Color(0.45, 0.39, 0.28, 0.42), 1.0)

		var cx: float = size.x * 0.5
		var marks: Array[Dictionary] = [
			{"deg": 0.0, "lbl": "N", "major": true},
			{"deg": 45.0, "lbl": "NE", "major": false},
			{"deg": 90.0, "lbl": "E", "major": true},
			{"deg": 135.0, "lbl": "SE", "major": false},
			{"deg": 180.0, "lbl": "S", "major": true},
			{"deg": 225.0, "lbl": "SO", "major": false},
			{"deg": 270.0, "lbl": "O", "major": true},
			{"deg": 315.0, "lbl": "NO", "major": false},
		]
		var font: Font = ThemeDB.fallback_font
		var px_per_deg: float = size.x / 150.0
		for m: Dictionary in marks:
			var d: float = float(m["deg"])
			var diff: float = fposmod(d - yaw_deg + 540.0, 360.0) - 180.0
			if absf(diff) > 72.0:
				continue
			var x: float = cx + diff * px_per_deg
			var is_major: bool = bool(m["major"])
			var col: Color = Color(0.95, 0.80, 0.42, 0.94) if is_major else Color(0.76, 0.78, 0.76, 0.72)
			draw_line(Vector2(x, 2.0), Vector2(x, 7.0 if is_major else 5.0), col, 1.4)
			draw_string(font, Vector2(x - 12.0, 20.0), str(m["lbl"]), HORIZONTAL_ALIGNMENT_CENTER, 24.0, 11 if is_major else 9, col)

		draw_line(Vector2(cx, 0.0), Vector2(cx, size.y), Color(0.96, 0.78, 0.34, 0.65), 1.4)


class ReticleCanvas extends Control:
	var reticle_type: int = RangedWeaponData.ReticleType.CARBINE_CROSS
	var is_aiming: bool = false
	var is_reloading: bool = false
	var reload_spin: float = 0.0
	var hit_flash: float = 0.0
	var damage_vignette: float = 0.0

	func _draw() -> void:
		if damage_vignette > 0.01:
			var vc := Color(0.55, 0.04, 0.04, clampf(damage_vignette * 0.45, 0.0, 0.5))
			var border: float = 34.0
			draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, border)), vc)
			draw_rect(Rect2(Vector2(0.0, size.y - border), Vector2(size.x, border)), vc)
			draw_rect(Rect2(Vector2.ZERO, Vector2(border, size.y)), vc)
			draw_rect(Rect2(Vector2(size.x - border, 0.0), Vector2(border, size.y)), vc)

		var c: Vector2 = size * 0.5
		if is_reloading:
			var r_col := Color(0.88, 0.72, 0.36, 0.90)
			draw_arc(c, 18.0, reload_spin, reload_spin + PI * 1.25, 16, r_col, 2.2, true)
		elif is_aiming:
			var col := Color(0.96, 0.98, 0.94, 0.94)
			match reticle_type:
				RangedWeaponData.ReticleType.CARBINE_CROSS:
					draw_circle(c, 2.0, col)
					draw_line(c + Vector2(-15, 0), c + Vector2(-6, 0), col, 2.0)
					draw_line(c + Vector2(6, 0), c + Vector2(15, 0), col, 2.0)
					draw_line(c + Vector2(0, -15), c + Vector2(0, -6), col, 2.0)
					draw_line(c + Vector2(0, 6), c + Vector2(0, 15), col, 2.0)
				RangedWeaponData.ReticleType.SHOTGUN_CIRCLE:
					draw_circle(c, 2.2, col)
					var r: float = 28.0
					for q: int in 4:
						var start_a: float = float(q) * PI * 0.5 + 0.18
						var end_a: float = float(q + 1) * PI * 0.5 - 0.18
						draw_arc(c, r, start_a, end_a, 14, col, 2.0, true)
				RangedWeaponData.ReticleType.PISTOL_COMPACT:
					draw_circle(c, 1.8, col)
					draw_line(c + Vector2(-10, 0), c + Vector2(-4, 0), col, 2.0)
					draw_line(c + Vector2(4, 0), c + Vector2(10, 0), col, 2.0)
					draw_line(c + Vector2(0, 5), c + Vector2(0, 11), col, 2.0)
				RangedWeaponData.ReticleType.SNIPER_SCOPE:
					draw_circle(c, 1.8, Color(1.0, 0.35, 0.3, 0.95))
					draw_line(c + Vector2(-44, 0), c + Vector2(-5, 0), col, 1.5)
					draw_line(c + Vector2(5, 0), c + Vector2(44, 0), col, 1.5)
					draw_line(c + Vector2(0, -44), c + Vector2(0, -5), col, 1.5)
					draw_line(c + Vector2(0, 5), c + Vector2(0, 44), col, 1.5)
					draw_line(c + Vector2(-5, 14), c + Vector2(5, 14), col, 1.5)
					draw_line(c + Vector2(-4, 26), c + Vector2(4, 26), col, 1.5)
				RangedWeaponData.ReticleType.BOW_CROSSHAIR:
					draw_circle(c, 1.8, Color(0.75, 1.0, 0.72, 0.95))
					draw_line(c + Vector2(-12, 8), c, col, 1.8)
					draw_line(c + Vector2(12, 8), c, col, 1.8)
					draw_line(c + Vector2(-7, 14), c + Vector2(7, 14), col, 1.5)
					draw_line(c + Vector2(-5, 22), c + Vector2(5, 22), col, 1.5)
				RangedWeaponData.ReticleType.SMG_COMPACT_CROSS:
					draw_circle(c, 2.0, col)
					draw_arc(c, 16.0, -0.55, 0.55, 8, col, 2.0, true)
					draw_arc(c, 16.0, PI - 0.55, PI + 0.55, 8, col, 2.0, true)
					draw_line(c + Vector2(0, -13), c + Vector2(0, -6), col, 1.8)

		if hit_flash > 0.0:
			var hcol := Color(1.0, 0.32, 0.22, clampf(hit_flash, 0.0, 1.0))
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					draw_line(c + Vector2(sx * 5.0, sy * 5.0), c + Vector2(sx * 11.0, sy * 11.0), hcol, 2.2)


var _reticle_canvas: ReticleCanvas
var _compass_bar: CompassBar
var _squad_row: HBoxContainer
var _stamina_bar: ProgressBar
var _ranged_icon: TextureRect
var _melee_icon: TextureRect
var _ammo_main_label: Label
var _ammo_sub_label: Label
var _melee_hint_label: Label
var _medkit_label: Label
var _slot_hint_label: Label
var _stance_label: Label
var _light_label: Label
var _dodge_label: Label
var _melee_event_panel: PanelContainer
var _melee_event_label: Label
var _melee_event_timer: float = 0.0
var _notify_panel: PanelContainer
var _notify_label: Label
var _notify_timer: float = 0.0

var _last_hp: float = -1.0
var _last_entity_id: StringName = &""
var _active_char_id: StringName = &""
var _companion_ids: Array[StringName] = []
var _char_classes: Dictionary = {} # char_id -> StringName
var _char_vitals: Dictionary = {}  # char_id -> Vector2(hp, max_hp)
var _squad_badges: Dictionary = {} # char_id -> Dictionary {root, hp_ring, hp_lbl}
var _weapon_name_to_id: Dictionary = {} # String -> StringName


func _ready() -> void:
	layer = 10
	for wid: StringName in GameDataCatalog.WEAPON_DISPLAY_NAMES.keys():
		var disp: String = str(GameDataCatalog.WEAPON_DISPLAY_NAMES[wid])
		_weapon_name_to_id[disp] = wid

	_build_reticle()
	_build_compass()
	_build_minimal_hud()
	_build_melee_feedback()

	EventBus.aim_state_changed.connect(_on_aim_state_changed)
	EventBus.hit_confirmed.connect(_on_hit_confirmed)
	EventBus.melee_outcome_triggered.connect(_on_melee_outcome_triggered)
	EventBus.combat_hud_updated.connect(_on_combat_hud_updated)
	EventBus.player_stance_updated.connect(_on_player_stance_updated)
	EventBus.system_notification.connect(_on_system_notification)

	EventBus.character_recruited.connect(_on_character_recruited)
	EventBus.character_switched.connect(_on_character_switched)
	EventBus.expedition_squad_changed.connect(_on_expedition_squad_changed)
	EventBus.character_vitals_updated.connect(_on_character_vitals_updated)
	EventBus.character_weapons_sync.connect(_on_character_weapons_sync)
	EventBus.character_loadout_updated.connect(_on_character_loadout_updated)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)


func _build_reticle() -> void:
	_reticle_canvas = ReticleCanvas.new()
	_reticle_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_reticle_canvas)


func _build_compass() -> void:
	_compass_bar = CompassBar.new()
	_compass_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass_bar.offset_left = -165
	_compass_bar.offset_top = 10
	_compass_bar.offset_right = 165
	_compass_bar.offset_bottom = 34
	_compass_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_compass_bar)


func _build_minimal_hud() -> void:
	var root := HBoxContainer.new()
	root.theme = DarkThemeFactory.get_survival_theme()
	root.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	root.offset_left = 22
	root.offset_top = -128
	root.offset_right = 580
	root.offset_bottom = -20
	root.add_theme_constant_override("separation", 16)
	root.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 1. Círculos de retrato con aro radial de vida (activo + acompañantes)
	_squad_row = HBoxContainer.new()
	_squad_row.add_theme_constant_override("separation", 10)
	_squad_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_squad_row.size_flags_vertical = Control.SIZE_SHRINK_END
	_squad_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_squad_row)

	# 2. Bloque minimalista de arma activa, munición, stamina y consumibles
	var gear_col := VBoxContainer.new()
	gear_col.size_flags_vertical = Control.SIZE_SHRINK_END
	gear_col.add_theme_constant_override("separation", 5)
	gear_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(gear_col)

	var ranged_row := HBoxContainer.new()
	ranged_row.add_theme_constant_override("separation", 10)
	ranged_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(ranged_row)

	_ranged_icon = TextureRect.new()
	_ranged_icon.custom_minimum_size = Vector2(64, 34)
	_ranged_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ranged_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ranged_icon.texture = DarkThemeFactory.get_weapon_icon(&"assault_rifle")
	_ranged_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(_ranged_icon)

	var ammo_stack := HBoxContainer.new()
	ammo_stack.add_theme_constant_override("separation", 4)
	ammo_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ammo_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ranged_row.add_child(ammo_stack)

	_ammo_main_label = Label.new()
	_ammo_main_label.text = "30"
	_ammo_main_label.add_theme_font_size_override("font_size", 24)
	_ammo_main_label.add_theme_color_override("font_color", Color(0.97, 0.94, 0.84, 1.0))
	_apply_text_outline(_ammo_main_label, 4)
	ammo_stack.add_child(_ammo_main_label)

	_ammo_sub_label = Label.new()
	_ammo_sub_label.text = "/ 90"
	_ammo_sub_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_ammo_sub_label.add_theme_font_size_override("font_size", 13)
	_ammo_sub_label.add_theme_color_override("font_color", Color(0.76, 0.78, 0.74, 0.94))
	_apply_text_outline(_ammo_sub_label, 3)
	ammo_stack.add_child(_ammo_sub_label)

	_slot_hint_label = Label.new()
	_slot_hint_label.text = "[1/Tab]"
	_slot_hint_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_slot_hint_label.add_theme_font_size_override("font_size", 10)
	_slot_hint_label.add_theme_color_override("font_color", Color(0.68, 0.70, 0.66, 0.80))
	_apply_text_outline(_slot_hint_label, 2)
	ranged_row.add_child(_slot_hint_label)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(168, 6)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	DarkThemeFactory.style_progress_bar(_stamina_bar, Color(0.84, 0.64, 0.24, 0.96))
	gear_col.add_child(_stamina_bar)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(sub_row)

	var melee_chip := HBoxContainer.new()
	melee_chip.add_theme_constant_override("separation", 5)
	melee_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(melee_chip)

	_melee_icon = TextureRect.new()
	_melee_icon.custom_minimum_size = Vector2(22, 22)
	_melee_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_melee_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_melee_icon.texture = DarkThemeFactory.get_weapon_icon(&"crowbar")
	_melee_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	melee_chip.add_child(_melee_icon)

	_melee_hint_label = Label.new()
	_melee_hint_label.text = "[V]"
	_melee_hint_label.add_theme_font_size_override("font_size", 11)
	_melee_hint_label.add_theme_color_override("font_color", Color(0.84, 0.85, 0.82, 0.92))
	_apply_text_outline(_melee_hint_label, 3)
	melee_chip.add_child(_melee_hint_label)

	var med_chip := HBoxContainer.new()
	med_chip.add_theme_constant_override("separation", 5)
	med_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_child(med_chip)

	var med_icon := TextureRect.new()
	med_icon.custom_minimum_size = Vector2(20, 20)
	med_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	med_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	med_icon.texture = DarkThemeFactory.get_item_icon(&"medkit")
	med_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_chip.add_child(med_icon)

	_medkit_label = Label.new()
	_medkit_label.text = "0 [H]"
	_medkit_label.add_theme_font_size_override("font_size", 11)
	_medkit_label.add_theme_color_override("font_color", Color(0.64, 0.90, 0.68, 0.96))
	_apply_text_outline(_medkit_label, 3)
	med_chip.add_child(_medkit_label)

	var stance_row := HBoxContainer.new()
	stance_row.add_theme_constant_override("separation", 10)
	stance_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_col.add_child(stance_row)

	_stance_label = Label.new()
	_stance_label.text = "DE PIE [Ctrl]"
	_stance_label.add_theme_font_size_override("font_size", 10)
	_stance_label.add_theme_color_override("font_color", Color(0.76, 0.78, 0.74, 0.85))
	_apply_text_outline(_stance_label, 2)
	stance_row.add_child(_stance_label)

	_light_label = Label.new()
	_light_label.text = "LINTERNA ON [T]"
	_light_label.add_theme_font_size_override("font_size", 10)
	_light_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56, 0.96))
	_apply_text_outline(_light_label, 2)
	stance_row.add_child(_light_label)

	_dodge_label = Label.new()
	_dodge_label.text = "ESQUIVE LISTO [Espacio]"
	_dodge_label.add_theme_font_size_override("font_size", 10)
	_dodge_label.add_theme_color_override("font_color", Color(0.74, 0.92, 0.62, 0.95))
	_apply_text_outline(_dodge_label, 2)
	stance_row.add_child(_dodge_label)


func _apply_text_outline(lbl: Label, outline_sz: int) -> void:
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.025, 0.92))
	lbl.add_theme_constant_override("outline_size", outline_sz)


func _build_melee_feedback() -> void:
	_melee_event_panel = PanelContainer.new()
	_melee_event_panel.theme = DarkThemeFactory.get_survival_theme()
	_melee_event_panel.set_anchors_preset(Control.PRESET_CENTER)
	_melee_event_panel.offset_left = -165
	_melee_event_panel.offset_top = 42
	_melee_event_panel.offset_right = 165
	_melee_event_panel.offset_bottom = 76
	_melee_event_panel.visible = false
	_melee_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_melee_event_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(6, Color(1.0, 0.86, 0.72, 0.94))
	)
	add_child(_melee_event_panel)

	_melee_event_label = Label.new()
	_melee_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_melee_event_label.add_theme_font_size_override("font_size", 14)
	_melee_event_label.modulate = Color(1.0, 0.84, 0.36, 1.0)
	_melee_event_panel.add_child(_melee_event_label)

	_notify_panel = PanelContainer.new()
	_notify_panel.theme = DarkThemeFactory.get_survival_theme()
	_notify_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notify_panel.offset_left = -260
	_notify_panel.offset_top = 44
	_notify_panel.offset_right = 260
	_notify_panel.offset_bottom = 78
	_notify_panel.visible = false
	_notify_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notify_panel.add_theme_stylebox_override(
		"panel",
		DarkThemeFactory.make_sub_panel_style(8, Color(0.94, 0.92, 0.86, 0.94))
	)
	add_child(_notify_panel)

	_notify_label = Label.new()
	_notify_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify_label.add_theme_font_size_override("font_size", 13)
	_notify_label.modulate = Color(0.96, 0.90, 0.66, 1.0)
	_notify_panel.add_child(_notify_label)


func _rebuild_squad_badges() -> void:
	for c: Node in _squad_row.get_children():
		c.queue_free()
	_squad_badges.clear()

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
	_squad_row.add_child(root)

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
		_apply_text_outline(hp_lbl, 3)
		hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(hp_lbl)

	_squad_badges[char_id] = {
		"root": root,
		"hp_ring": hp_ring,
		"hp_lbl": hp_lbl,
	}

	var vit: Vector2 = _char_vitals.get(char_id, Vector2(100.0, 100.0)) as Vector2
	_apply_badge_vitals(char_id, vit.x, vit.y)


func _apply_badge_vitals(char_id: StringName, hp: float, max_hp: float) -> void:
	if not _squad_badges.has(char_id):
		return
	var badge: Dictionary = _squad_badges[char_id]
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


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and _compass_bar != null:
		var fwd: Vector3 = -cam.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			var ang: float = rad_to_deg(atan2(fwd.x, -fwd.z))
			_compass_bar.yaw_deg = fposmod(ang, 360.0)
			_compass_bar.queue_redraw()

	var needs_redraw: bool = false
	if _reticle_canvas.hit_flash > 0.0:
		_reticle_canvas.hit_flash = maxf(0.0, _reticle_canvas.hit_flash - delta * 6.0)
		needs_redraw = true
	if _reticle_canvas.damage_vignette > 0.0:
		_reticle_canvas.damage_vignette = maxf(0.0, _reticle_canvas.damage_vignette - delta * 2.2)
		needs_redraw = true
	if _reticle_canvas.is_reloading:
		_reticle_canvas.reload_spin += delta * 6.8
		needs_redraw = true
	if needs_redraw:
		_reticle_canvas.queue_redraw()
	if _melee_event_timer > 0.0:
		_melee_event_timer -= delta
		if _melee_event_timer <= 0.0:
			_melee_event_panel.visible = false
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			_notify_panel.visible = false


func _on_character_recruited(char_id: StringName, _community_id: StringName, class_id: StringName) -> void:
	_char_classes[char_id] = class_id


func _on_character_switched(new_active_id: StringName, _previous_active_id: StringName) -> void:
	_active_char_id = new_active_id
	_rebuild_squad_badges()


func _on_expedition_squad_changed(_community_id: StringName, active_id: StringName, companion_ids: Array[StringName]) -> void:
	_active_char_id = active_id
	_companion_ids = companion_ids.duplicate()
	_rebuild_squad_badges()


func _on_character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float) -> void:
	_char_vitals[char_id] = Vector2(current_hp, max_hp)
	_apply_badge_vitals(char_id, current_hp, max_hp)


func _on_character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName) -> void:
	if _active_char_id == &"" or char_id == _active_char_id:
		_update_weapon_icons(ranged_id, melee_id)


func _on_character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary) -> void:
	if _active_char_id == &"" or char_id == _active_char_id:
		var r_id: StringName = StringName(str(loadout_snapshot.get("equipped_ranged_id", &"")))
		var m_id: StringName = StringName(str(loadout_snapshot.get("equipped_melee_id", &"")))
		_update_weapon_icons(r_id, m_id)


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_char_classes.erase(dead_id)
	_char_vitals.erase(dead_id)
	_companion_ids.erase(dead_id)
	if _active_char_id == dead_id:
		_active_char_id = &""
	_rebuild_squad_badges()


func _update_weapon_icons(ranged_id: StringName, melee_id: StringName) -> void:
	if ranged_id != &"":
		var r_tex: Texture2D = DarkThemeFactory.get_weapon_icon(ranged_id)
		if r_tex != null:
			_ranged_icon.texture = r_tex
	if melee_id != &"":
		var m_tex: Texture2D = DarkThemeFactory.get_weapon_icon(melee_id)
		if m_tex != null:
			_melee_icon.texture = m_tex


func _on_system_notification(message: String) -> void:
	_notify_label.text = message
	_notify_panel.visible = true
	_notify_timer = 2.6


func _on_aim_state_changed(_entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int) -> void:
	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()
	if weapon_id != &"":
		_update_weapon_icons(weapon_id, &"")


func _on_hit_confirmed(_target_id: StringName, _amount: float, _killed: bool, _hit_pos: Vector3) -> void:
	_reticle_canvas.hit_flash = 1.0
	_reticle_canvas.queue_redraw()


func _on_melee_outcome_triggered(_target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, _hit_pos: Vector3) -> void:
	var tags: Array[String] = []
	if instant_kill:
		tags.append("¡MUERTE INSTANTÁNEA!")
	if dismembered:
		tags.append("¡DESMEMBRADO!")
	if knocked_down:
		tags.append("¡DERRIBADO!")
	if tags.is_empty():
		return
	_melee_event_label.text = " ".join(tags)
	_melee_event_panel.visible = true
	_melee_event_timer = 1.1


func _on_combat_hud_updated(
	p_entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	_max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String
) -> void:
	if p_entity_id != _last_entity_id:
		_last_entity_id = p_entity_id
		_last_hp = hp
	elif _last_hp > hp + 0.5:
		_reticle_canvas.damage_vignette = 1.0
	_last_hp = hp

	# Respaldo automático si el HUD se usa en una escena aislada sin CommunityService
	if _active_char_id == &"":
		_active_char_id = p_entity_id
		if not _char_classes.has(p_entity_id):
			_char_classes[p_entity_id] = &"soldier"
		_rebuild_squad_badges()

	var badge_id: StringName = _active_char_id if _squad_badges.has(_active_char_id) else p_entity_id
	_char_vitals[badge_id] = Vector2(hp, max_hp)
	_apply_badge_vitals(badge_id, hp, max_hp)

	_stamina_bar.max_value = max_stamina
	_stamina_bar.value = stamina

	_reticle_canvas.is_aiming = is_aiming
	_reticle_canvas.is_reloading = reloading
	_reticle_canvas.reticle_type = reticle_type
	_reticle_canvas.queue_redraw()

	_ammo_main_label.text = "RECARGA" if reloading else "%d" % ammo
	_ammo_main_label.add_theme_color_override(
		"font_color",
		Color(0.95, 0.70, 0.28, 1.0) if reloading else Color(0.97, 0.94, 0.84, 1.0)
	)
	_ammo_sub_label.text = "/ %d" % reserve_ammo
	_medkit_label.text = "%d [H]" % medkits
	_slot_hint_label.text = "[1/Tab]" if ranged_slot_count <= 1 else "[1-%d/Tab]" % ranged_slot_count

	var r_id: StringName = StringName(_weapon_name_to_id.get(ranged_name, &""))
	var m_id: StringName = StringName(_weapon_name_to_id.get(melee_name, &""))
	_update_weapon_icons(r_id, m_id)


func _on_player_stance_updated(_p_entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float) -> void:
	if _stance_label != null:
		_stance_label.text = "SIGILO [Ctrl]" if is_crouching else "DE PIE [Ctrl]"
		_stance_label.add_theme_color_override(
			"font_color",
			Color(0.56, 0.88, 0.92, 0.96) if is_crouching else Color(0.76, 0.78, 0.74, 0.85)
		)
	if _light_label != null:
		_light_label.text = "LINTERNA ON [T]" if flashlight_on else "LINTERNA OFF [T]"
		_light_label.add_theme_color_override(
			"font_color",
			Color(0.98, 0.90, 0.56, 0.96) if flashlight_on else Color(0.56, 0.58, 0.60, 0.75)
		)
	if _dodge_label != null:
		if dodge_ready_ratio >= 0.999:
			_dodge_label.text = "ESQUIVE LISTO [Espacio]"
			_dodge_label.add_theme_color_override("font_color", Color(0.74, 0.92, 0.62, 0.95))
		else:
			_dodge_label.text = "ESQUIVE %d%%" % int(roundf(dodge_ready_ratio * 100.0))
			_dodge_label.add_theme_color_override("font_color", Color(0.86, 0.68, 0.34, 0.92))
