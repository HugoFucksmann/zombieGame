class_name BaseBuildHud
extends CanvasLayer

## HUD táctico del modo construcción (`[B]`):
## - Muestra las 9 piezas `[1-9]` con costo/estado, recursos totales disponibles,
##   progreso de reparación canalizada, escombros y aviso contextual (`[X]` / `Shift+X`).

const CARD_BG_IDLE := Color(0.048, 0.054, 0.064, 0.88)
const CARD_BG_SELECTED := Color(0.11, 0.14, 0.17, 0.95)
const CARD_BORDER_IDLE := Color(0.24, 0.27, 0.32, 0.88)
const CARD_BORDER_SELECTED := Color(0.46, 0.82, 0.62, 0.96)
const CARD_BORDER_NO_SCRAP := Color(0.76, 0.28, 0.28, 0.90)

var _root: VBoxContainer
var _status_strip: PanelContainer
var _status_label: Label
var _hotbar_panel: PanelContainer
var _cards_row: HBoxContainer
var _scrap_value_lbl: Label
var _alloy_value_lbl: Label
var _orient_lbl: Label
var _card_nodes: Array[Dictionary] = []
var _sb_card_idle: StyleBoxFlat
var _sb_card_unaffordable: StyleBoxFlat
var _sb_card_selected: StyleBoxFlat


func _init() -> void:
	layer = 16
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_ui()
	visible = false


func apply_snapshot(snapshot: Dictionary) -> void:
	if _root == null:
		return
	var is_active: bool = bool(snapshot.get("active", false))
	visible = is_active
	if not is_active:
		return

	var scrap: int = int(snapshot.get("scrap_count", 0))
	if _scrap_value_lbl != null:
		_scrap_value_lbl.text = "%d" % scrap
		_scrap_value_lbl.modulate = UiPalette.STATUS_OK if scrap > 0 else UiPalette.STATUS_DANGER

	var alloy: int = int(snapshot.get("alloy_count", 0))
	if _alloy_value_lbl != null:
		_alloy_value_lbl.text = "%d" % alloy
		_alloy_value_lbl.modulate = UiPalette.TEXT_TITLE if alloy > 0 else UiPalette.TEXT_SECONDARY

	var dir_names: PackedStringArray = PackedStringArray(["N", "O", "S", "E"])
	var rot_idx: int = posmod(int(snapshot.get("rot_steps", 0)), 4)
	var rot_locked: bool = bool(snapshot.get("manual_rot_locked", false))
	if _orient_lbl != null:
		_orient_lbl.text = "%s · %s" % [dir_names[rot_idx], "FIJO" if rot_locked else "AUTO"]

	var pieces: Array = snapshot.get("pieces", []) as Array
	for i: int in mini(_card_nodes.size(), pieces.size()):
		var card_meta: Dictionary = _card_nodes[i]
		var pinfo: Dictionary = pieces[i] as Dictionary
		var panel: PanelContainer = card_meta["panel"] as PanelContainer
		var name_lbl: Label = card_meta["name"] as Label
		var cost_lbl: Label = card_meta["cost"] as Label
		var selected: bool = bool(pinfo.get("selected", false))
		var affordable: bool = bool(pinfo.get("affordable", true))

		name_lbl.text = str(pinfo.get("name", ""))
		if bool(pinfo.get("requires_item", false)):
			if bool(pinfo.get("already_placed", false)):
				cost_lbl.text = "COLOCADO"
				cost_lbl.modulate = UiPalette.TEXT_SECONDARY
			elif bool(pinfo.get("has_item", false)):
				cost_lbl.text = "EN MOCH."
				cost_lbl.modulate = UiPalette.STATUS_OK
			else:
				cost_lbl.text = "SIN COFRE"
				cost_lbl.modulate = UiPalette.STATUS_DANGER
		else:
			var scrap_c: int = int(pinfo.get("cost", 0))
			var alloy_c: int = int(pinfo.get("alloy_cost", 0))
			cost_lbl.text = BaseGridLogic.format_material_pair(scrap_c, alloy_c)
			cost_lbl.modulate = UiPalette.STATUS_OK if affordable else UiPalette.STATUS_DANGER

		var next_state: int = 2 if selected else (0 if affordable else 1)
		if int(card_meta.get("style_state", -1)) != next_state:
			card_meta["style_state"] = next_state
			var sb: StyleBoxFlat = _sb_card_selected if next_state == 2 else (_sb_card_idle if next_state == 0 else _sb_card_unaffordable)
			panel.add_theme_stylebox_override("panel", sb)

	_update_status_strip(snapshot)


func set_gameplay_visible(in_live_play: bool, menu_open: bool, controller_active: bool) -> void:
	visible = in_live_play and not menu_open and controller_active


func _update_status_strip(snapshot: Dictionary) -> void:
	if _status_label == null:
		return
	var channel: Dictionary = snapshot.get("channel", {}) as Dictionary
	if bool(channel.get("active", false)):
		var pct: int = clampi(int(roundf(float(channel.get("progress", 0.0)) * 100.0)), 0, 100)
		_status_label.text = "Reparando estructura... %d%% (no te muevas)" % pct
		_status_label.modulate = UiPalette.STATUS_OK
		return

	var target: Dictionary = snapshot.get("target_structure", {}) as Dictionary
	var demolish_hold: Dictionary = snapshot.get("demolish_hold", {}) as Dictionary
	if bool(demolish_hold.get("active", false)):
		var dem_pct: int = clampi(int(roundf(float(demolish_hold.get("progress", 0.0)) * 100.0)), 0, 100)
		var is_pickup_hold: bool = bool(target.get("pickup_on_demolish", false))
		_status_label.text = (
			"Recogiendo... %d%% (mantené [X])" % dem_pct
			if is_pickup_hold
			else "Demoliendo... %d%% (mantené [X])" % dem_pct
		)
		_status_label.modulate = UiPalette.STATUS_OK if is_pickup_hold else UiPalette.STATUS_DANGER
		return

	var debris: Dictionary = snapshot.get("target_debris", {}) as Dictionary
	var reason: String = str(snapshot.get("reason", ""))
	var can_build: bool = bool(snapshot.get("can_build", false))

	var target_txt: String = ""
	if not target.is_empty():
		var t_name: String = str(target.get("name", "Estructura"))
		var is_pickup_piece: bool = bool(target.get("pickup_on_demolish", false))
		var rep_costs: Dictionary = target.get("repair_costs", {}) as Dictionary
		var rep_scrap: int = int(rep_costs.get("scrap", target.get("repair_cost", 0)))
		var rep_alloy: int = int(rep_costs.get("alloy", 0))
		var dem_refs: Dictionary = target.get("refunds", {}) as Dictionary
		var dem_scrap: int = int(dem_refs.get("scrap", target.get("refund", 0)))
		var dem_alloy: int = int(dem_refs.get("alloy", 0))
		var pit_max: int = int(target.get("pit_max_falls", 0))
		var pit_txt: String = " [%d/%d caídas]" % [int(target.get("pit_falls", 0)), pit_max] if pit_max > 0 else ""
		var rep_txt: String = BaseGridLogic.format_material_pair(rep_scrap, rep_alloy)
		var has_dem_refund: bool = dem_scrap > 0 or dem_alloy > 0
		var dem_suffix: String = " (+%s)" % BaseGridLogic.format_material_pair(dem_scrap, dem_alloy) if has_dem_refund else ""
		if is_pickup_piece:
			target_txt = "%s · Mantener [X] Recoger" % t_name
		elif rep_scrap > 0 or rep_alloy > 0:
			target_txt = "%s%s (%d/%d) · [X] Reparar (%s) · Mantener [Shift+X] Demoler%s" % [
				t_name,
				pit_txt,
				int(roundf(float(target.get("hp", 0.0)))),
				int(roundf(float(target.get("max_hp", 1.0)))),
				rep_txt,
				dem_suffix,
			]
		else:
			target_txt = "%s%s · Mantener [X] Demoler%s" % [t_name, pit_txt, dem_suffix]
	elif not debris.is_empty():
		var deb_scrap: int = int(debris.get("refund", 0))
		var deb_alloy: int = int(debris.get("alloy_refund", 0))
		if deb_scrap > 0 or deb_alloy > 0:
			target_txt = "Escombros · [X] Recoger (+%s)" % BaseGridLogic.format_material_pair(deb_scrap, deb_alloy)
		else:
			target_txt = "Escombros · [X] Limpiar"

	if not can_build and not reason.is_empty():
		_status_label.text = reason if target_txt.is_empty() else "%s  |  %s" % [reason, target_txt]
		_status_label.modulate = UiPalette.STATUS_WARN
	elif not target_txt.is_empty():
		_status_label.text = target_txt
		_status_label.modulate = UiPalette.TEXT_TITLE
	else:
		_status_label.text = "[Click] Colocar · [R] Fijar rotación ([Shift+R] Auto) · [X] Reparar/Demoler · [B] Salir"
		_status_label.modulate = UiPalette.TEXT_SECONDARY


func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.theme = DarkThemeFactory.get_survival_theme()
	_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.offset_left = -495
	_root.offset_top = -126
	_root.offset_right = 495
	_root.offset_bottom = -16
	_root.alignment = BoxContainer.ALIGNMENT_END
	_root.add_theme_constant_override("separation", 6)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_status_strip = PanelContainer.new()
	_status_strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_status_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip_sb := StyleBoxFlat.new()
	strip_sb.bg_color = Color(0.036, 0.042, 0.050, 0.84)
	strip_sb.border_color = UiPalette.BORDER_SUB
	strip_sb.set_border_width_all(1)
	strip_sb.set_corner_radius_all(2)
	strip_sb.content_margin_left = 10.0
	strip_sb.content_margin_top = 3.0
	strip_sb.content_margin_right = 10.0
	strip_sb.content_margin_bottom = 3.0
	_status_strip.add_theme_stylebox_override("panel", strip_sb)
	_root.add_child(_status_strip)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiFonts.apply_header(_status_label, 10)
	DarkThemeFactory.apply_text_outline(_status_label, 2)
	_status_strip.add_child(_status_label)

	_hotbar_panel = PanelContainer.new()
	_hotbar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_sb := StyleBoxFlat.new()
	bar_sb.bg_color = Color(0.032, 0.036, 0.044, 0.90)
	bar_sb.border_color = UiPalette.BORDER_MAIN
	bar_sb.set_border_width_all(1)
	bar_sb.set_corner_radius_all(2)
	bar_sb.content_margin_left = 8.0
	bar_sb.content_margin_top = 6.0
	bar_sb.content_margin_right = 8.0
	bar_sb.content_margin_bottom = 6.0
	_hotbar_panel.add_theme_stylebox_override("panel", bar_sb)
	_root.add_child(_hotbar_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotbar_panel.add_child(hbox)

	_cards_row = HBoxContainer.new()
	_cards_row.add_theme_constant_override("separation", 4)
	_cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_cards_row)

	_sb_card_idle = _make_card_stylebox(CARD_BG_IDLE, CARD_BORDER_IDLE, 1)
	_sb_card_unaffordable = _make_card_stylebox(CARD_BG_IDLE, CARD_BORDER_NO_SCRAP, 1)
	_sb_card_selected = _make_card_stylebox(CARD_BG_SELECTED, CARD_BORDER_SELECTED, 2)

	for i: int in BaseBuildController.PIECE_ORDER.size():
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(78.0, 44.0)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cards_row.add_child(card)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(col)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 5)
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top_r)

		top_r.add_child(UiChrome.make_keycap_badge(str(i + 1), 9))

		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		UiFonts.apply_header(name_lbl, 10)
		name_lbl.modulate = UiPalette.TEXT_TITLE
		top_r.add_child(name_lbl)

		var cost_lbl := Label.new()
		UiFonts.apply_numeric(cost_lbl, 10)
		cost_lbl.modulate = UiPalette.STATUS_OK
		col.add_child(cost_lbl)

		_card_nodes.append({
			"panel": card,
			"name": name_lbl,
			"cost": cost_lbl,
			"style_state": -1,
		})

	var div := ColorRect.new()
	div.color = UiPalette.TAB_DIVIDER
	div.custom_minimum_size = Vector2(1.0, 40.0)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(div)

	var info_col := VBoxContainer.new()
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", 1)
	info_col.custom_minimum_size = Vector2(88.0, 0.0)
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info_col)

	var scrap_row := HBoxContainer.new()
	scrap_row.add_theme_constant_override("separation", 4)
	scrap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(scrap_row)

	var scrap_lbl := Label.new()
	scrap_lbl.text = "CHATARRA"
	UiFonts.apply_header(scrap_lbl, 9)
	scrap_lbl.modulate = UiPalette.TEXT_SECONDARY
	scrap_row.add_child(scrap_lbl)

	_scrap_value_lbl = Label.new()
	_scrap_value_lbl.text = "0"
	UiFonts.apply_numeric(_scrap_value_lbl, 11)
	_scrap_value_lbl.modulate = UiPalette.STATUS_OK
	scrap_row.add_child(_scrap_value_lbl)

	var alloy_row := HBoxContainer.new()
	alloy_row.add_theme_constant_override("separation", 4)
	alloy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(alloy_row)

	var alloy_lbl := Label.new()
	alloy_lbl.text = "ALEAC."
	UiFonts.apply_header(alloy_lbl, 9)
	alloy_lbl.modulate = UiPalette.TEXT_SECONDARY
	alloy_row.add_child(alloy_lbl)

	_alloy_value_lbl = Label.new()
	_alloy_value_lbl.text = "0"
	UiFonts.apply_numeric(_alloy_value_lbl, 11)
	_alloy_value_lbl.modulate = UiPalette.TEXT_TITLE
	alloy_row.add_child(_alloy_value_lbl)

	_orient_lbl = Label.new()
	_orient_lbl.text = "N · AUTO"
	UiFonts.apply_numeric(_orient_lbl, 10)
	_orient_lbl.modulate = UiPalette.TEXT_PRIMARY
	info_col.add_child(_orient_lbl)


static func _make_card_stylebox(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_right = 8.0
	sb.content_margin_bottom = 5.0
	return sb
