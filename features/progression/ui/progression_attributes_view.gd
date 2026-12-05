class_name ProgressionAttributesView
extends HBoxContainer

## Subvista de Atributos Base y Estadísticas Efectivas del superviviente:
## muestra tarjetas de mejora con barras graduadas y un resumen limpio de estadísticas.

signal stat_invest_requested(stat_id: StringName)

var _stats_box: VBoxContainer
var _role_summary_label: Label


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 24)

	var stats_col := VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.size_flags_stretch_ratio = 1.05
	stats_col.add_theme_constant_override("separation", 10)
	add_child(stats_col)

	stats_col.add_child(UiChrome.make_section_header("ATRIBUTOS DEL PERSONAJE", "MEJORAS", 12))

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 10)
	stats_col.add_child(_stats_box)

	var summary_col := VBoxContainer.new()
	summary_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary_col.add_theme_constant_override("separation", 10)
	add_child(summary_col)

	summary_col.add_child(UiChrome.make_section_header("ESTADÍSTICAS EFECTIVAS", "COMBATE & EQUIPO", 12))

	var role_box := PanelContainer.new()
	role_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.62, UiPalette.BORDER_RECESSED, 16))
	summary_col.add_child(role_box)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.add_theme_font_size_override("font_size", 13)
	_role_summary_label.modulate = UiPalette.TEXT_PRIMARY
	role_box.add_child(_role_summary_label)

	role_box.add_child(UiChrome.CornerReticleFrame.new(10.0, UiPalette.BRACKET_ACCENT))


func refresh(prog: CharacterProgressionLogic) -> void:
	if prog == null or _stats_box == null:
		return
	var eff: Dictionary = prog.compute_effective_stats()
	_rebuild_stats(prog, eff)
	_refresh_role_summary(prog, eff)


func _rebuild_stats(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	for c: Node in _stats_box.get_children():
		c.queue_free()

	var tree_pts_map: Dictionary = eff.get("tree_attribute_points", {}) as Dictionary
	var roll_min_f: float = float(prog.config.stat_roll_min)
	var roll_max_f: float = float(prog.config.stat_roll_max)

	for stat_id: StringName in StatDefinitionData.STAT_ORDER:
		var lvl: int = int(prog.stat_upgrade_levels.get(stat_id, 0))
		var max_pts: int = prog.get_stat_max_points(stat_id)
		var at_cap: bool = lvl >= max_pts
		var is_dr: bool = (stat_id == StatDefinitionData.STAT_DAMAGE_REDUCTION)
		var is_carry: bool = (stat_id == StatDefinitionData.STAT_CARRY_CAPACITY)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.64, UiPalette.BORDER_SLOT, 12))
		_stats_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(246, 0)
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = UiPalette.TEXT_PRIMARY
		row.add_child(lbl)

		var bar := UiChrome.SegmentedStatBar.new(0.0, 100.0, 0.0, UiPalette.STATUS_OK, 6)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(0, 14)
		row.add_child(bar)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(72, 32)
		DarkThemeFactory.style_tactical_button(btn, prog.can_invest_stat(stat_id))
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(st_id))
		row.add_child(btn)

		if is_dr:
			var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
			lbl.text = "%s: %d%% (%d/%d)" % [StatDefinitionData.get_stat_label(stat_id), dr_pct, lvl, max_pts]
			bar.set_values(0.0, float(roundf(prog.config.max_damage_reduction * 100.0)), float(dr_pct), Color(0.38, 0.62, 0.82, 0.96), 5)
			btn.text = "MÁX" if at_cap else "+%.1f%%" % (prog.config.get_stat_point_bonus(stat_id) * 100.0)
		elif is_carry:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var tree_pts: int = int(tree_pts_map.get(stat_id, 0))
			var eff_roll: int = base_roll + tree_pts
			var roll_rows: int = (1 if eff_roll >= prog.config.carry_roll_bonus_threshold else 0) + (1 if eff_roll >= prog.config.carry_roll_bonus_threshold_2 else 0)
			var pts_rows: int = lvl / maxi(1, prog.config.carry_points_per_row)
			var roll_str: String = "%d+%d" % [base_roll, tree_pts] if tree_pts > 0 else "%d" % base_roll
			lbl.text = "%s: %s (+%df · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), roll_str, roll_rows + pts_rows, lvl, max_pts]
			bar.set_values(roll_min_f, roll_max_f + float(max_pts), float(eff_roll + lvl), Color(0.46, 0.68, 0.42, 0.96), 6)
			btn.text = "MÁX" if at_cap else "+1 pt"
		else:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var tree_pts: int = int(tree_pts_map.get(stat_id, 0))
			var eff_roll: int = base_roll + tree_pts
			var step_pct: float = prog.config.get_stat_point_bonus(stat_id) * 100.0
			var total_pct: float = float(lvl) * step_pct
			var sign_str: String = "-" if stat_id == StatDefinitionData.STAT_DODGE_COOLDOWN else "+"
			var roll_str: String = "%d+%d" % [base_roll, tree_pts] if tree_pts > 0 else "%d" % base_roll
			lbl.text = "%s: %s (%s%.0f%% · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), roll_str, sign_str, total_pct, lvl, max_pts]
			bar.set_values(roll_min_f, roll_max_f + float(max_pts), float(eff_roll + lvl), Color(0.46, 0.68, 0.42, 0.96), 6)
			btn.text = "MÁX" if at_cap else "%s%.1f%%" % [sign_str, step_pct]


func _refresh_role_summary(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
	var global_ranged_dmg: float = float(eff.get("ranged_damage_mult", 1.0))
	var global_reload: float = float(eff.get("reload_speed_mult", 1.0))
	var cat_dmg: Dictionary = eff.get("ranged_category_damage_mult", {}) as Dictionary
	var cat_reload: Dictionary = eff.get("ranged_category_reload_mult", {}) as Dictionary
	var cat_rof: Dictionary = eff.get("ranged_category_fire_rate_mult", {}) as Dictionary
	var cat_mag: Dictionary = eff.get("ranged_category_magazine_mult", {}) as Dictionary
	var cat_rng: Dictionary = eff.get("ranged_category_range_mult", {}) as Dictionary
	var cat_pel: Dictionary = eff.get("ranged_category_pellets_bonus", {}) as Dictionary
	var cat_pierce: Dictionary = eff.get("ranged_category_pierce_count", {}) as Dictionary
	var cat_hs: Dictionary = eff.get("ranged_category_headshot_mult", {}) as Dictionary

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
		if absf(d_val - 1.0) > 0.005 or absf(r_val - 1.0) > 0.005 or absf(rof_val - 1.0) > 0.005 or absf(mag_val - 1.0) > 0.005 or absf(rng_val - 1.0) > 0.005 or pel_val > 0 or prc_val > 0 or absf(hs_val - 1.0) > 0.005:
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
			mastery_parts.append("%s (%s)" % [lbl_cat, " · ".join(bits)])
	var masteries_line: String = ", ".join(mastery_parts) if not mastery_parts.is_empty() else "Sin especialización aún (Global x%.2f)" % global_ranged_dmg

	var blueprints: Array = eff.get("unlocked_blueprints", []) as Array
	var bp_line: String = GameDataCatalog.format_blueprint_list(blueprints) if not blueprints.is_empty() else "Ninguno"

	var lines: Array[String] = [
		"SUPERVIVENCIA Y MOVILIDAD",
		"• Vida máx: %.0f   |   Stamina: %.0f (%.1f/s)" % [
			float(eff.get("max_hp", 110.0)),
			float(eff.get("max_stamina", 105.0)),
			float(eff.get("stamina_regen", 24.0)),
		],
		"• Reducción de daño: %d%% (máx. %d%%)" % [dr_pct, int(roundf(prog.config.max_damage_reduction * 100.0))],
		"• Movilidad: x%.2f   |   Ruido: x%.2f" % [
			float(eff.get("mobility_mult", 1.0)),
			float(eff.get("noise_mult", 1.0)),
		],
		"• Cooldown esquive: %.2fs   |   Mochila: 8x%d filas (máx %d)" % [
			float(eff.get("dodge_cooldown", 2.4)),
			int(eff.get("carry_grid_rows", prog.config.base_grid_rows)),
			prog.config.max_grid_rows,
		],
		"",
		"COMBATE Y MAESTRÍAS",
		"• Melee: Daño x%.2f   |   Vel x%.2f   |   Arco x%.2f" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
			float(eff.get("melee_arc_mult", 1.0)),
		],
		"• Fuego global: Daño x%.2f (Rec. x%.2f)   |   Headshot: x%.2f" % [
			global_ranged_dmg,
			global_reload,
			float(eff.get("headshot_damage_mult", 1.0)),
		],
		"• Maestrías activas: %s" % masteries_line,
		"• Críticos Melee: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [dism_pct, kd_pct, ik_pct],
		"• Curación: x%.2f (+%.0f base)   |   Stamina/baja: +%.0f" % [
			float(eff.get("healing_efficiency_mult", 1.0)),
			float(eff.get("base_heal_power", 0.0)),
			float(eff.get("stamina_on_own_kill", 0.0)),
		],
		"",
		"ACCESO Y PLANOS",
		"• Armamento: Todas las armas a distancia y melee disponibles",
		"• Planos desbloqueados: %s" % bp_line,
	]
	_role_summary_label.text = "\n".join(lines)
