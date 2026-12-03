class_name ProgressionAttributesView
extends PanelContainer

## Subvista de Atributos Base y Estadísticas Efectivas del superviviente:
## muestra las tarjetas de mejora de stats (+5% o +4% DR) y el resumen completo de rol/equipo.

signal stat_invest_requested(stat_id: StringName)

var _stats_box: VBoxContainer
var _role_summary_label: Label


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12))

	var attr_cols := HBoxContainer.new()
	attr_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	attr_cols.add_theme_constant_override("separation", 16)
	add_child(attr_cols)

	var stats_col := VBoxContainer.new()
	stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_col.add_theme_constant_override("separation", 8)
	attr_cols.add_child(stats_col)

	var stat_title := Label.new()
	stat_title.text = "ATRIBUTOS DEL PERSONAJE (+5% o +4% DR)"
	stat_title.add_theme_font_size_override("font_size", 13)
	stat_title.modulate = Color(0.90, 0.78, 0.46, 1.0)
	stats_col.add_child(stat_title)

	_stats_box = VBoxContainer.new()
	_stats_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_box.add_theme_constant_override("separation", 10)
	stats_col.add_child(_stats_box)

	var role_box := PanelContainer.new()
	role_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	role_box.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(12, Color(0.84, 0.88, 0.86, 0.98)))
	attr_cols.add_child(role_box)

	_role_summary_label = Label.new()
	_role_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_role_summary_label.add_theme_font_size_override("font_size", 12)
	_role_summary_label.modulate = Color(0.86, 0.90, 0.84, 1.0)
	role_box.add_child(_role_summary_label)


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
		var is_dr: bool = (stat_id == StatDefinitionData.STAT_DAMAGE_REDUCTION)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", DarkThemeFactory.make_sub_panel_style(8, Color(0.84, 0.85, 0.88, 0.94)))
		_stats_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(185, 0)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)

		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 12)
		row.add_child(bar)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(54, 28)
		DarkThemeFactory.style_tactical_button(btn, prog.can_invest_stat(stat_id))
		btn.disabled = not prog.can_invest_stat(stat_id)
		var st_id: StringName = stat_id
		btn.pressed.connect(func() -> void: stat_invest_requested.emit(st_id))
		row.add_child(btn)

		if is_dr:
			var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
			lbl.text = "%s: %d%% (base 0%%)" % [StatDefinitionData.get_stat_label(stat_id), dr_pct]
			bar.min_value = 0.0
			bar.max_value = 70.0
			bar.value = float(dr_pct)
			DarkThemeFactory.style_progress_bar(bar, Color(0.38, 0.62, 0.82, 0.96))
			btn.text = "+4%"
		else:
			var base_roll: int = int(prog.rolled_base_stats.get(stat_id, 10))
			var pct: int = lvl * 5
			lbl.text = "%s: %d (+%d%%)" % [StatDefinitionData.get_stat_label(stat_id), base_roll, pct]
			bar.min_value = 3.0
			bar.max_value = 26.0
			bar.value = float(base_roll + lvl)
			DarkThemeFactory.style_progress_bar(bar, Color(0.46, 0.68, 0.42, 0.96))
			btn.text = "+5%"


func _refresh_role_summary(prog: CharacterProgressionLogic, eff: Dictionary) -> void:
	var categories_txt: String = prog.class_data.format_allowed_categories()
	var melee_name: String = GameDataCatalog.get_weapon_display_name(StringName(str(eff.get("starting_melee_id", &"crowbar"))))
	var dism_pct: int = int(roundf(float(eff.get("dismember_bonus", 0.0)) * 100.0))
	var kd_pct: int = int(roundf(float(eff.get("knockdown_bonus", 0.0)) * 100.0))
	var ik_pct: int = int(roundf(float(eff.get("instant_kill_bonus", 0.0)) * 100.0))
	var dr_pct: int = int(roundf(float(eff.get("damage_reduction", 0.0)) * 100.0))
	var lines: Array[String] = [
		"ESTADÍSTICAS EFECTIVAS",
		"",
		"• Vida máx: %.0f  |  Stamina: %.0f (%.1f/s)" % [
			float(eff.get("max_hp", 100.0)),
			float(eff.get("max_stamina", 100.0)),
			float(eff.get("stamina_regen", 20.0)),
		],
		"• Reducción de daño: %d%% (máx. 70%%)" % dr_pct,
		"• Caminar: x%.2f  |  Correr: x%.2f  |  Ruido: x%.2f" % [
			float(eff.get("walk_speed_mult", 1.0)),
			float(eff.get("sprint_speed_mult", 1.0)),
			float(eff.get("noise_mult", 1.0)),
		],
		"• Cooldown esquive: %.2fs  |  Mochila: 8x%d filas" % [
			float(eff.get("dodge_cooldown", 2.4)),
			int(eff.get("carry_grid_rows", 4)),
		],
		"• Daño Melee: x%.2f  |  Vel. Melee: x%.2f" % [
			float(eff.get("melee_damage_mult", 1.0)),
			float(eff.get("melee_speed_mult", 1.0)),
		],
		"• Daño Fuego: x%.2f (Pistola x%.2f)  |  Recarga: x%.2f" % [
			float(eff.get("ranged_damage_mult", 1.0)),
			float(eff.get("pistol_damage_mult", 1.0)),
			float(eff.get("reload_speed_mult", 1.0)),
		],
		"• Críticos Melee: +%d%% Desm · +%d%% Derribo · +%d%% Instakill" % [dism_pct, kd_pct, ik_pct],
		"• Eficiencia curación: x%.2f" % float(eff.get("healing_efficiency_mult", 1.0)),
		"",
		"EQUIPO PERMITIDO",
		"• Categorías de armas: %s" % categories_txt,
		"• Arma melee base: %s (sin mods)" % melee_name,
	]
	_role_summary_label.text = "\n".join(lines)
