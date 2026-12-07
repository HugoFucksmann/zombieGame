class_name ProgressionAttributesView
extends HBoxContainer

## Subvista PC de Atributos Base y Estadísticas Efectivas del superviviente:
## filas planas sin cajas pesadas con barra graduada, acento carmesí al invertir y resumen limpio.

signal stat_invest_requested(stat_id: StringName)

var _stats_box: VBoxContainer
var _role_summary_label: Label


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 28)

	var stats_col := VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.size_flags_stretch_ratio = 1.05
	stats_col.add_theme_constant_override("separation", 8)
	add_child(stats_col)

	stats_col.add_child(UiChrome.make_section_header("ATRIBUTOS DEL PERSONAJE", "MEJORAS", 11))

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 4)
	stats_col.add_child(_stats_box)

	var summary_col := VBoxContainer.new()
	summary_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary_col.add_theme_constant_override("separation", 8)
	add_child(summary_col)

	summary_col.add_child(UiChrome.make_section_header("ESTADÍSTICAS EFECTIVAS", "COMBATE & EQUIPO", 11))

	var role_box := PanelContainer.new()
	role_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var role_sb := StyleBoxFlat.new()
	role_sb.bg_color = Color(0.024, 0.028, 0.036, 0.48)
	role_sb.border_color = UiPalette.ACCENT_CRIMSON
	role_sb.border_width_left = 2
	role_sb.border_width_bottom = 0
	role_sb.set_corner_radius_all(0)
	role_sb.content_margin_left = 18.0
	role_sb.content_margin_top = 12.0
	role_sb.content_margin_right = 14.0
	role_sb.content_margin_bottom = 12.0
	role_box.add_theme_stylebox_override("panel", role_sb)
	summary_col.add_child(role_box)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.add_theme_font_override("font", UiFonts.get_body_font())
	_role_summary_label.add_theme_font_size_override("font_size", 13)
	_role_summary_label.modulate = UiPalette.TEXT_PRIMARY
	role_box.add_child(_role_summary_label)


func refresh(prog: CharacterProgressionLogic) -> void:
	if prog == null or _stats_box == null:
		return
	var eff: Dictionary = prog.compute_effective_stats()
	_rebuild_stats(prog, eff)
	_refresh_role_summary(prog, eff)


func _make_stat_row_style(can_invest: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiPalette.ROW_HOT_BG if can_invest else UiPalette.ROW_IDLE_BG
	sb.border_color = UiPalette.ACCENT_CRIMSON if can_invest else Color(1.0, 1.0, 1.0, 0.08)
	sb.border_width_left = 3 if can_invest else 0
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 8.0
	return sb


func _style_invest_button(btn: Button, can_invest: bool) -> void:
	DarkThemeFactory.style_tactical_button(btn, can_invest)
	if not can_invest:
		return
	var n_sb: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "normal")
	n_sb.border_color = UiPalette.ACCENT_CRIMSON
	n_sb.border_width_left = 2
	n_sb.set_corner_radius_all(0)
	var h_sb: StyleBoxFlat = DarkThemeFactory.make_button_style(true, "hover")
	h_sb.border_color = Color(1.0, 0.72, 0.72, 0.96)
	h_sb.border_width_left = 2
	h_sb.set_corner_radius_all(0)
	btn.add_theme_stylebox_override("normal", n_sb)
	btn.add_theme_stylebox_override("hover", h_sb)
	btn.add_theme_stylebox_override("focus", h_sb)


func _rebuild_stats(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	for c: Node in _stats_box.get_children():
		c.queue_free()

	var tree_pts_map: Dictionary = eff.get("tree_attribute_points", {}) as Dictionary

	for stat_id: StringName in StatDefinitionData.STAT_ORDER:
		var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
		var max_pts: int = prog.get_stat_max_points(stat_id)
		var at_cap: bool = lvl >= max_pts
		var can_invest: bool = prog.can_invest_stat(stat_id)
		var is_dr: bool = (stat_id == StatDefinitionData.STAT_DAMAGE_REDUCTION)
		var is_carry: bool = (stat_id == StatDefinitionData.STAT_CARRY_CAPACITY)

		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _make_stat_row_style(can_invest))
		_stats_box.add_child(row_panel)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_panel.add_child(row)

		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(246, 0)
		UiFonts.apply_header(lbl, 12)
		lbl.modulate = UiPalette.TEXT_TITLE if can_invest else UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar := UiSegmentedStatBar.new(0.0, 100.0, 0.0, UiPalette.STATUS_OK, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0, 8)
		row.add_child(bar)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(74, 28)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_invest_button(btn, can_invest)
		btn.disabled = not can_invest
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(st_id))
		row.add_child(btn)

		if is_dr:
			var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
			lbl.text = "%s: %d%% (%d/%d)" % [StatDefinitionData.get_stat_label(stat_id), dr_pct, lvl, max_pts]
			bar.set_values(0.0, float(roundf(prog.config.max_damage_reduction * 100.0)), float(dr_pct), Color(0.46, 0.68, 0.86, 0.96), 5)
			btn.text = "MÁX" if at_cap else "+%.1f%%" % (prog.config.get_stat_point_bonus(stat_id) * 100.0)
		else:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, prog.config.stat_roll_neutral))
			var tree_pts: int = int(tree_pts_map.get(stat_id, 0))
			var eff_roll: int = base_roll + tree_pts
			var roll_str: String = "%d+%d" % [base_roll, tree_pts] if tree_pts > 0 else "%d" % base_roll
			bar.set_values(0.0, float(maxi(1, max_pts)), float(lvl), Color(0.56, 0.76, 0.48, 0.96), 5)
			if is_carry:
				var bonus_rows: int = prog.config.get_carry_roll_bonus_rows(eff_roll) + prog.config.get_carry_points_bonus_rows(lvl)
				lbl.text = "%s: %s (+%df · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), roll_str, bonus_rows, lvl, max_pts]
				btn.text = "MÁX" if at_cap else "+1 pt"
			else:
				var step_pct: float = prog.config.get_stat_point_bonus(stat_id) * 100.0
				var total_pct: float = float(lvl) * step_pct
				var sign_str: String = "-" if stat_id == StatDefinitionData.STAT_DODGE_COOLDOWN else "+"
				lbl.text = "%s: %s (%s%.0f%% · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), roll_str, sign_str, total_pct, lvl, max_pts]
				btn.text = "MÁX" if at_cap else "%s%.1f%%" % [sign_str, step_pct]


func _refresh_role_summary(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
	var global_ranged_dmg: float = float(eff.get("ranged_damage_mult", 1.0))
	var global_reload: float = float(eff.get("reload_speed_mult", 1.0))
	var global_spread: float = float(eff.get("spread_mult", 1.0))
	var cat_dmg: Dictionary = eff.get("ranged_category_damage_mult", {}) as Dictionary
	var cat_reload: Dictionary = eff.get("ranged_category_reload_mult", {}) as Dictionary
	var cat_rof: Dictionary = eff.get("ranged_category_fire_rate_mult", {}) as Dictionary
	var cat_mag: Dictionary = eff.get("ranged_category_magazine_mult", {}) as Dictionary
	var cat_rng: Dictionary = eff.get("ranged_category_range_mult", {}) as Dictionary
	var cat_pel: Dictionary = eff.get("ranged_category_pellets_bonus", {}) as Dictionary
	var cat_pierce: Dictionary = eff.get("ranged_category_pierce_count", {}) as Dictionary
	var cat_hs: Dictionary = eff.get("ranged_category_headshot_mult", {}) as Dictionary
	var cat_body: Dictionary = eff.get("ranged_category_body_mult", {}) as Dictionary
	var cat_spread: Dictionary = eff.get("ranged_category_spread_mult", {}) as Dictionary

	var mastery_parts: Array[String] = []
	for cat_var: Variant in RangedWeaponData.WeaponCategory.values():
		var cat: int = int(cat_var)
		var d_val: float = float(cat_dmg.get(cat, global_ranged_dmg))
		var r_val: float = float(cat_reload.get(cat, global_reload))
		var rof_val: float = float(cat_rof.get(cat, 1.0))
		var mag_val: float = float(cat_mag.get(cat, 1.0))
		var rng_val: float = float(cat_rng.get(cat, 1.0))
		var pel_val: int = int(cat_pel.get(cat, 0))
		var prc_val: int = int(cat_pierce.get(cat, 0))
		var hs_val: float = float(cat_hs.get(cat, 1.0))
		var body_val: float = float(cat_body.get(cat, 1.0))
		var spr_val: float = float(cat_spread.get(cat, global_spread))
		var has_cat_spread: bool = absf(spr_val - global_spread) > 0.005
		if absf(d_val - 1.0) > 0.005 or absf(r_val - 1.0) > 0.005 or absf(rof_val - 1.0) > 0.005 or absf(mag_val - 1.0) > 0.005 or absf(rng_val - 1.0) > 0.005 or pel_val > 0 or prc_val > 0 or absf(hs_val - 1.0) > 0.005 or absf(body_val - 1.0) > 0.005 or has_cat_spread:
			var lbl_cat: String = RangedWeaponData.get_category_label(cat as RangedWeaponData.WeaponCategory)
			var bits: Array[String] = ["Daño x%.2f" % d_val]
			if absf(r_val - 1.0) > 0.005:
				bits.append("Rec x%.2f" % r_val)
			if absf(rof_val - 1.0) > 0.005:
				bits.append("Cad x%.2f" % rof_val)
			if absf(mag_val - 1.0) > 0.005:
				bits.append("Carg x%.2f" % mag_val)
			if absf(rng_val - 1.0) > 0.005:
				bits.append("Alc x%.2f" % rng_val)
			if pel_val > 0:
				bits.append("+%d perd." % pel_val)
			if prc_val > 0:
				bits.append("Perf +%d" % prc_val)
			if absf(hs_val - 1.0) > 0.005:
				bits.append("HS x%.2f" % hs_val)
			if absf(body_val - 1.0) > 0.005:
				bits.append("Torso x%.2f" % body_val)
			if has_cat_spread:
				bits.append("Cono x%.2f" % spr_val)
			mastery_parts.append("%s (%s)" % [lbl_cat, " · ".join(bits)])
	var masteries_line: String = ", ".join(mastery_parts) if not mastery_parts.is_empty() else "Sin especialización aún (Global x%.2f)" % global_ranged_dmg

	var blueprints: Array = eff.get("unlocked_blueprints", []) as Array
	var bp_line: String = GameDataCatalog.format_blueprint_list(blueprints) if not blueprints.is_empty() else "Ninguno"

	var extra_tactical_bits: Array[String] = []
	var close_dmg: float = float(eff.get("close_range_damage_mult", 0.0))
	if close_dmg > 0.005:
		extra_tactical_bits.append("Cercano +%d%%" % int(roundf(close_dmg * 100.0)))
	var point_blank_dmg: float = float(eff.get("point_blank_damage_mult", 0.0))
	if point_blank_dmg > 0.005:
		extra_tactical_bits.append("Quemarropa +%d%%" % int(roundf(point_blank_dmg * 100.0)))
	var stat_dmg: float = float(eff.get("stationary_damage_mult", 0.0))
	if stat_dmg > 0.005:
		extra_tactical_bits.append("Quieto +%d%%" % int(roundf(stat_dmg * 100.0)))
	var unalerted_dmg: float = float(eff.get("unalerted_damage_mult", 0.0))
	if unalerted_dmg > 0.005:
		extra_tactical_bits.append("Desprevenidos +%d%%" % int(roundf(unalerted_dmg * 100.0)))
	var full_hp_hs: float = float(eff.get("full_hp_target_headshot_mult", 0.0))
	if full_hp_hs > 0.005:
		extra_tactical_bits.append("HS vida llena +%d%%" % int(roundf(full_hp_hs * 100.0)))
	var low_mag_dmg: float = float(eff.get("low_mag_damage_mult", 0.0))
	if low_mag_dmg > 0.005:
		extra_tactical_bits.append("Cargador bajo +%d%%" % int(roundf(low_mag_dmg * 100.0)))
	var post_reload_dmg: float = float(eff.get("post_reload_damage_mult", 0.0))
	if post_reload_dmg > 0.005:
		var reload_shots: int = maxi(1, int(eff.get("post_reload_empower_shots", 0)))
		extra_tactical_bits.append("Post-recarga +%d%% (%d disp.)" % [int(roundf(post_reload_dmg * 100.0)), reload_shots])
	var post_dodge_dmg: float = float(eff.get("post_dodge_damage_mult", 0.0))
	if post_dodge_dmg > 0.005:
		var dodge_shots: int = maxi(1, int(eff.get("post_dodge_empower_shots", 0)))
		extra_tactical_bits.append("Post-esquive +%d%% (%d disp.)" % [int(roundf(post_dodge_dmg * 100.0)), dodge_shots])
	var no_sprint_dr: float = float(eff.get("not_sprinting_dr_pct", 0.0))
	if no_sprint_dr > 0.005:
		extra_tactical_bits.append("DR sin esprint +%d%%" % int(roundf(no_sprint_dr * 100.0)))
	var sprint_dr: float = float(eff.get("sprint_dodge_dr_pct", 0.0))
	if sprint_dr > 0.005:
		extra_tactical_bits.append("DR esprint/esquive +%d%%" % int(roundf(sprint_dr * 100.0)))
	var melee_in_dr: float = float(eff.get("melee_incoming_dr_pct", 0.0))
	if melee_in_dr > 0.005:
		extra_tactical_bits.append("DR vs melee +%d%%" % int(roundf(melee_in_dr * 100.0)))
	var int_res: float = float(eff.get("interruption_resistance", 0.0))
	if int_res > 0.005:
		extra_tactical_bits.append("Aplomo +%d%%" % int(roundf(int_res * 100.0)))
	var kill_mob: float = float(eff.get("on_kill_mobility_boost", 0.0))
	if kill_mob > 0.005:
		extra_tactical_bits.append("Impulso/baja +%d%%" % int(roundf(kill_mob * 100.0)))

	var lines: Array[String] = [
		"SUPERVIVENCIA Y MOVILIDAD",
		"• Vida máx: %.0f   |   Stamina: %.0f (%.1f/s)" % [
			float(eff.get("max_hp", prog.config.base_max_hp)),
			float(eff.get("max_stamina", prog.config.base_max_stamina)),
			float(eff.get("stamina_regen", prog.config.base_stamina_regen)),
		],
		"• Reducción de daño: %d%% (máx. %d%%)" % [dr_pct, int(roundf(prog.config.max_damage_reduction * 100.0))],
		"• Movilidad: x%.2f   |   Ruido: x%.2f" % [
			float(eff.get("mobility_mult", 1.0)),
			float(eff.get("noise_mult", 1.0)),
		],
		"• Cooldown esquive: %.2fs   |   Mochila: 8x%d filas (máx %d)" % [
			float(eff.get("dodge_cooldown", prog.config.base_dodge_cooldown)),
			int(eff.get("carry_grid_rows", prog.config.base_grid_rows)),
			prog.config.max_grid_rows,
		],
		"",
		"COMBATE Y MAESTRÍAS",
		"• Melee: Daño x%.2f   |   Vel x%.2f   |   Arco x%.2f   |   Stam x%.2f" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
			float(eff.get("melee_arc_mult", 1.0)),
			float(eff.get("melee_stamina_cost_mult", 1.0)),
		],
		"• Fuego global: Daño x%.2f (Rec. x%.2f)   |   Disp x%.2f   |   Retro x%.2f   |   HS x%.2f" % [
			global_ranged_dmg,
			global_reload,
			float(eff.get("spread_mult", 1.0)),
			float(eff.get("recoil_mult", 1.0)),
			float(eff.get("headshot_damage_mult", 1.0)),
		],
		"• Maestrías activas: %s" % masteries_line,
		"• Críticos Melee: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [dism_pct, kd_pct, ik_pct],
		"• Curación: x%.2f (+%.0f base, vel x%.2f)   |   Munición x%.2f   |   Stam/baja +%.0f" % [
			float(eff.get("healing_efficiency_mult", 1.0)),
			float(eff.get("base_heal_power", 0.0)),
			float(eff.get("heal_speed_mult", 1.0)),
			float(eff.get("extra_ammo_mult", 1.0)),
			float(eff.get("stamina_on_own_kill", 0.0)),
		],
	]
	if not extra_tactical_bits.is_empty():
		lines.append("• Bonos tácticos: %s" % " · ".join(extra_tactical_bits))
	lines.append_array([
		"",
		"ACCESO Y PLANOS",
		"• Armamento: Todas las armas a distancia y melee disponibles",
		"• Planos desbloqueados: %s" % bp_line,
	])
	_role_summary_label.text = "\n".join(lines)
