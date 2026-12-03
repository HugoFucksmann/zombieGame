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

	summary_col.add_child(UiChrome.make_section_header("ESTADÍSTICAS EFECTIVAS", "COMBAT & EQUIPO", 12))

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
		lbl.custom_minimum_size = Vector2(236, 0)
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
			btn.text = "MÁX" if at_cap else "+%d%%" % int(roundf(prog.config.get_stat_point_bonus(stat_id) * 100.0))
		elif is_carry:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var roll_rows: int = 1 if base_roll >= prog.config.carry_roll_bonus_threshold else 0
			var pts_rows: int = lvl / maxi(1, prog.config.carry_points_per_row)
			lbl.text = "%s: %d (+%df · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), base_roll, roll_rows + pts_rows, lvl, max_pts]
			bar.set_values(3.0, 18.0 + float(max_pts), float(base_roll + lvl), Color(0.46, 0.68, 0.42, 0.96), 6)
			btn.text = "MÁX" if at_cap else "+1 pt"
		else:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var step_pct: int = int(roundf(prog.config.get_stat_point_bonus(stat_id) * 100.0))
			var total_pct: int = lvl * step_pct
			var sign_str: String = "-" if stat_id == StatDefinitionData.STAT_DODGE_COOLDOWN else "+"
			lbl.text = "%s: %d (%s%d%% · %d/%d)" % [StatDefinitionData.get_stat_label(stat_id), base_roll, sign_str, total_pct, lvl, max_pts]
			bar.set_values(3.0, 18.0 + float(max_pts), float(base_roll + lvl), Color(0.46, 0.68, 0.42, 0.96), 6)
			btn.text = "MÁX" if at_cap else "%s%d%%" % [sign_str, step_pct]


func _refresh_role_summary(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	var categories_txt: String = prog.class_data.format_allowed_categories()
	var melee_name: String = GameDataCatalog.get_weapon_display_name(StringName(str(eff.get("starting_melee_id", &"crowbar"))))
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
	var cat_dmg: Dictionary = eff.get("ranged_category_damage_mult", {}) as Dictionary
	var cat_reload: Dictionary = eff.get("ranged_category_reload_mult", {}) as Dictionary
	var pistol_cat: int = int(RangedWeaponData.WeaponCategory.PISTOL)
	var pistol_dmg: float = float(cat_dmg.get(pistol_cat, eff.get("pistol_damage_mult", 1.0)))
	var pistol_reload: float = float(cat_reload.get(pistol_cat, eff.get("reload_speed_mult", 1.0)))
	var primary_txt_parts: Array[String] = []
	for p_cat: int in prog.class_data.allowed_primary_categories:
		var lbl_cat: String = RangedWeaponData.get_category_label(p_cat as RangedWeaponData.WeaponCategory)
		var d_val: float = float(cat_dmg.get(p_cat, eff.get("ranged_damage_mult", 1.0)))
		var r_val: float = float(cat_reload.get(p_cat, eff.get("reload_speed_mult", 1.0)))
		primary_txt_parts.append("%s x%.2f (Rec. x%.2f)" % [lbl_cat, d_val, r_val])
	var primary_line: String = ", ".join(primary_txt_parts) if not primary_txt_parts.is_empty() else ("Global x%.2f" % float(eff.get("ranged_damage_mult", 1.0)))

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
		"COMBATE Y ESPECIALIDAD",
		"• Melee: Daño x%.2f   |   Vel x%.2f   |   Arco x%.2f" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
			float(eff.get("melee_arc_mult", 1.0)),
		],
		"• Fuego (%s): %s" % [prog.class_data.specialty_label, primary_line],
		"• Pistola: Daño x%.2f (Rec. x%.2f)   |   Headshot: x%.2f" % [
			pistol_dmg,
			pistol_reload,
			float(eff.get("headshot_damage_mult", 1.0)),
		],
		"• Críticos Melee: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [dism_pct, kd_pct, ik_pct],
		"• Curación: x%.2f (Aura: %.1fm)   |   Stamina/baja: +%.0f · Perforar: +%d" % [
			float(eff.get("healing_efficiency_mult", 1.0)),
			float(eff.get("field_medic_aura_radius", 0.0)),
			float(eff.get("stamina_on_own_kill", 0.0)),
			int(eff.get("ranged_pierce_count", 0)),
		],
		"",
		"EQUIPO PERMITIDO",
		"• Categorías de armas: %s" % categories_txt,
		"• Arma melee base: %s (sin mods)" % melee_name,
	]
	_role_summary_label.text = "\n".join(lines)
