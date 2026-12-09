class_name InventoryItemVisuals
extends RefCounted

## Dibujo vectorial minimalista, etiquetas cortas, constantes compartidas y tooltips para los ítems de la grilla D2:
## armas a distancia/melee, equipamiento por 4 zonas, mods de armas, 3 medicinas y munición por categoría.

const SRC_BACKPACK: StringName = &"backpack"
const SRC_STASH: StringName = &"stash"
const SRC_WORLD_CRATE: StringName = &"world_crate"
const SRC_EQUIPPED: StringName = &"equipped"
const NO_CELL: Vector2i = Vector2i(-1, -1)


static func get_category_color(template: Resource) -> Color:
	if template is RangedWeaponData:
		return Color(0.84, 0.68, 0.34, 1.0)
	if template is MeleeWeaponData:
		return Color(0.74, 0.78, 0.84, 1.0)
	if template is EquipmentData:
		var tier: int = (template as EquipmentData).tier
		if tier >= 3:
			return Color(0.46, 0.72, 0.90, 1.0)
		if tier == 2:
			return Color(0.56, 0.76, 0.64, 1.0)
		return Color(0.66, 0.66, 0.62, 1.0)
	if template is WeaponModData:
		return Color(0.38, 0.78, 0.84, 1.0)
	if template is MedicineData:
		return Color(0.38, 0.82, 0.52, 1.0)
	if template is AmmoTypeData:
		return Color(0.82, 0.66, 0.32, 1.0)
	if template is MaterialItemData:
		return Color(0.68, 0.56, 0.42, 1.0)
	if template is DeployableItemData:
		return Color(0.86, 0.62, 0.28, 1.0)
	return Color(0.70, 0.70, 0.70, 1.0)


static func get_short_code(item_id: StringName, template: Resource) -> String:
	match item_id:
		&"ammo_shotgun":
			return "12G"
		&"ammo_sniper":
			return ".308"
		&"ammo_pistol":
			return "9MM"
		&"ammo_bolt":
			return "VIR"
		&"ammo_rifle":
			return "5.56"
		&"ammo_smg":
			return "SMG"
		&"med_bandage":
			return "VENDA"
		&"med_painkiller":
			return "ANALG."
		&"med_medkit":
			return "BOTIQ."
		&"mod_suppressor":
			return "SIL."
		&"mod_compensator":
			return "COMP."
		&"mod_choke":
			return "CHOKE"
		&"mod_red_dot":
			return "RED DOT"
		&"mod_scope_4x":
			return "4X"
		&"mod_mag_extended":
			return "+CARG"
		&"mod_mag_fast":
			return "RÁPIDO"
		&"mod_string_reinforced":
			return "CUERDA"
		&"mod_grip_vertical":
			return "EMP."
		&"mod_bipod":
			return "BÍPODE"
		&"mod_laser_light":
			return "LÁSER"
		&"mat_scrap":
			return "CHAT."
		&"base_stash_chest":
			return "COFRE"
	if template is EquipmentData:
		var eq := template as EquipmentData
		return EquipmentData.get_slot_label(eq.slot).left(4).to_upper()
	if template is RangedWeaponData or template is MeleeWeaponData:
		return GameDataCatalog.get_weapon_display_name(item_id).left(8).to_upper()
	return String(item_id).left(6).to_upper()


static func _draw_fitted_texture(canvas: Control, rect: Rect2, tex: Texture2D) -> void:
	if tex == null:
		return
	var pad: Vector2 = rect.size * 0.10
	var box := Rect2(rect.position + pad, rect.size - pad * 2.0)
	var tex_sz: Vector2 = tex.get_size()
	if tex_sz.x > 0.0 and tex_sz.y > 0.0:
		var scale_f: float = minf(box.size.x / tex_sz.x, box.size.y / tex_sz.y)
		var draw_sz: Vector2 = tex_sz * scale_f
		var draw_pos: Vector2 = box.position + (box.size - draw_sz) * 0.5
		canvas.draw_texture_rect(tex, Rect2(draw_pos, draw_sz), false)


static func draw_item_graphic(canvas: Control, rect: Rect2, item_id: StringName, template: Resource) -> void:
	if rect.size.x < 8.0 or rect.size.y < 8.0:
		return
	var accent: Color = get_category_color(template)

	# 1. Armas: usan sus PNG dedicados
	if template is RangedWeaponData or template is MeleeWeaponData:
		var tex: Texture2D = DarkThemeFactory.get_weapon_icon(item_id)
		if tex != null:
			_draw_fitted_texture(canvas, rect, tex)
			return

	# 1b. Ítems generales (medicinas, armaduras, mods, munición) con PNG dedicado
	var item_tex: Texture2D = DarkThemeFactory.get_item_icon(item_id)
	if item_tex != null:
		_draw_fitted_texture(canvas, rect, item_tex)
		return

	var c: Vector2 = rect.get_center()
	var s: float = minf(rect.size.x, rect.size.y) * 0.34

	# 2. Equipamiento por zona
	if template is EquipmentData:
		var eq := template as EquipmentData
		match eq.slot:
			EquipmentData.EquipSlot.HEAD:
				canvas.draw_arc(c + Vector2(0.0, s * 0.1), s * 0.78, PI, TAU, 16, accent, 2.2)
				canvas.draw_line(c + Vector2(-s * 0.85, s * 0.15), c + Vector2(s * 0.95, s * 0.15), accent, 2.2)
				canvas.draw_rect(Rect2(c + Vector2(-s * 0.55, -s * 0.18), Vector2(s * 1.1, s * 0.30)), Color(accent.r, accent.g, accent.b, 0.25), true)
			EquipmentData.EquipSlot.BODY:
				var pts := PackedVector2Array([
					c + Vector2(-s * 0.72, -s * 0.78),
					c + Vector2(-s * 0.28, -s * 0.78),
					c + Vector2(0.0, -s * 0.45),
					c + Vector2(s * 0.28, -s * 0.78),
					c + Vector2(s * 0.72, -s * 0.78),
					c + Vector2(s * 0.82, s * 0.78),
					c + Vector2(-s * 0.82, s * 0.78),
				])
				canvas.draw_colored_polygon(pts, Color(accent.r, accent.g, accent.b, 0.24))
				canvas.draw_polyline(pts + PackedVector2Array([pts[0]]), accent, 2.0)
			EquipmentData.EquipSlot.LEGS:
				var l_leg := Rect2(c + Vector2(-s * 0.65, -s * 0.75), Vector2(s * 0.52, s * 1.50))
				var r_leg := Rect2(c + Vector2(s * 0.13, -s * 0.75), Vector2(s * 0.52, s * 1.50))
				canvas.draw_rect(Rect2(c + Vector2(-s * 0.65, -s * 0.75), Vector2(s * 1.30, s * 0.42)), Color(accent.r, accent.g, accent.b, 0.28), true)
				canvas.draw_rect(l_leg, accent, false, 1.8)
				canvas.draw_rect(r_leg, accent, false, 1.8)
			EquipmentData.EquipSlot.FEET:
				var boot := PackedVector2Array([
					c + Vector2(-s * 0.50, -s * 0.75),
					c + Vector2(s * 0.15, -s * 0.75),
					c + Vector2(s * 0.20, s * 0.22),
					c + Vector2(s * 0.82, s * 0.35),
					c + Vector2(s * 0.82, s * 0.75),
					c + Vector2(-s * 0.50, s * 0.75),
				])
				canvas.draw_colored_polygon(boot, Color(accent.r, accent.g, accent.b, 0.25))
				canvas.draw_polyline(boot + PackedVector2Array([boot[0]]), accent, 2.0)
		return

	# 3. Modificadores de arma
	if template is WeaponModData:
		var m := template as WeaponModData
		match m.slot_type:
			WeaponModData.ModSlotType.MUZZLE:
				canvas.draw_rect(Rect2(c + Vector2(-s * 0.90, -s * 0.28), Vector2(s * 1.80, s * 0.56)), Color(accent.r, accent.g, accent.b, 0.28), true)
				canvas.draw_rect(Rect2(c + Vector2(-s * 0.90, -s * 0.28), Vector2(s * 1.80, s * 0.56)), accent, false, 1.8)
			WeaponModData.ModSlotType.OPTIC:
				canvas.draw_circle(c, s * 0.62, Color(accent.r, accent.g, accent.b, 0.22))
				canvas.draw_arc(c, s * 0.62, 0.0, TAU, 18, accent, 1.8)
				canvas.draw_circle(c, 2.4, Color(0.95, 0.25, 0.22, 1.0))
			WeaponModData.ModSlotType.MAGAZINE:
				var mag := PackedVector2Array([
					c + Vector2(-s * 0.42, -s * 0.75),
					c + Vector2(s * 0.30, -s * 0.75),
					c + Vector2(s * 0.55, s * 0.75),
					c + Vector2(-s * 0.18, s * 0.75),
				])
				canvas.draw_colored_polygon(mag, Color(accent.r, accent.g, accent.b, 0.26))
				canvas.draw_polyline(mag + PackedVector2Array([mag[0]]), accent, 1.8)
			WeaponModData.ModSlotType.UNDERBARREL:
				if item_id == &"mod_bipod":
					canvas.draw_line(c + Vector2(0.0, -s * 0.55), c + Vector2(-s * 0.68, s * 0.72), accent, 2.2)
					canvas.draw_line(c + Vector2(0.0, -s * 0.55), c + Vector2(s * 0.68, s * 0.72), accent, 2.2)
					canvas.draw_line(c + Vector2(-s * 0.50, -s * 0.55), c + Vector2(s * 0.50, -s * 0.55), accent, 2.4)
				else:
					canvas.draw_rect(Rect2(c + Vector2(-s * 0.28, -s * 0.65), Vector2(s * 0.56, s * 1.30)), Color(accent.r, accent.g, accent.b, 0.28), true)
					canvas.draw_rect(Rect2(c + Vector2(-s * 0.28, -s * 0.65), Vector2(s * 0.56, s * 1.30)), accent, false, 1.8)
		return

	# 4. Medicinas (3 tipos bien diferenciados)
	if template is MedicineData:
		if item_id == &"med_bandage":
			var r_roll := Rect2(c + Vector2(-s * 0.95, -s * 0.42), Vector2(s * 1.90, s * 0.84))
			canvas.draw_rect(r_roll, Color(0.85, 0.90, 0.88, 0.22), true)
			canvas.draw_rect(r_roll, Color(0.55, 0.88, 0.72, 0.95), false, 1.8)
			canvas.draw_line(c + Vector2(-s * 0.40, -s * 0.42), c + Vector2(-s * 0.40, s * 0.42), Color(0.55, 0.88, 0.72, 0.8), 1.5)
		elif item_id == &"med_painkiller":
			var cap_r := Rect2(c + Vector2(-s * 0.45, -s * 0.92), Vector2(s * 0.90, s * 0.32))
			var body_r := Rect2(c + Vector2(-s * 0.56, -s * 0.58), Vector2(s * 1.12, s * 1.46))
			canvas.draw_rect(cap_r, Color(0.92, 0.86, 0.74, 0.85), true)
			canvas.draw_rect(body_r, Color(0.86, 0.52, 0.18, 0.34), true)
			canvas.draw_rect(body_r, Color(0.94, 0.64, 0.26, 0.95), false, 1.8)
		else:
			var box_r := Rect2(c + Vector2(-s * 0.85, -s * 0.72), Vector2(s * 1.70, s * 1.44))
			canvas.draw_rect(box_r, Color(0.18, 0.42, 0.26, 0.38), true)
			canvas.draw_rect(box_r, accent, false, 2.0)
			canvas.draw_rect(Rect2(c + Vector2(-s * 0.16, -s * 0.46), Vector2(s * 0.32, s * 0.92)), Color(0.42, 0.90, 0.54, 0.92), true)
			canvas.draw_rect(Rect2(c + Vector2(-s * 0.46, -s * 0.16), Vector2(s * 0.92, s * 0.32)), Color(0.42, 0.90, 0.54, 0.92), true)
		return

	# 5. Munición
	if template is AmmoTypeData:
		for i: int in 3:
			var bx: float = c.x + float(i - 1) * (s * 0.46) - s * 0.14
			canvas.draw_rect(Rect2(Vector2(bx, c.y - s * 0.58), Vector2(s * 0.28, s * 1.16)), Color(accent.r, accent.g, accent.b, 0.35), true)
			canvas.draw_rect(Rect2(Vector2(bx, c.y - s * 0.58), Vector2(s * 0.28, s * 1.16)), accent, false, 1.4)
		return

	# 6. Materiales de construcción
	if template is MaterialItemData:
		var plate := Rect2(c + Vector2(-s * 0.78, -s * 0.56), Vector2(s * 1.56, s * 1.12))
		canvas.draw_rect(plate, Color(accent.r, accent.g, accent.b, 0.30), true)
		canvas.draw_rect(plate, accent, false, 1.8)
		canvas.draw_line(plate.position + Vector2(3.0, 3.0), plate.end - Vector2(3.0, 3.0), accent, 1.6)
		canvas.draw_circle(c, s * 0.24, accent)
		return

	# 7. Estructuras portátiles desplegables
	if template is DeployableItemData:
		var chest_w: float = rect.size.x * 0.72
		var chest_h: float = rect.size.y * 0.54
		var chest_r := Rect2(c - Vector2(chest_w * 0.5, chest_h * 0.5), Vector2(chest_w, chest_h))
		canvas.draw_rect(chest_r, Color(accent.r, accent.g, accent.b, 0.28), true)
		canvas.draw_rect(chest_r, accent, false, 2.0)
		var lid_y: float = chest_r.position.y + chest_h * 0.36
		canvas.draw_line(Vector2(chest_r.position.x, lid_y), Vector2(chest_r.end.x, lid_y), accent, 1.8)
		var lock_r := Rect2(Vector2(c.x - 4.0, lid_y - 3.5), Vector2(8.0, 8.0))
		canvas.draw_rect(lock_r, accent, true)


static func build_item_tooltip(inst: ItemInstanceLogic, templates: Dictionary) -> String:
	if inst == null:
		return ""
	var tmpl: Resource = inst.get_template(templates)
	if tmpl == null:
		return String(inst.item_id)

	var sz: Vector2i = inst.get_grid_size(templates)
	var lines: Array[String] = []
	lines.append("%s  [%dx%d]" % [GameDataCatalog.get_item_display_name(inst.item_id, templates), sz.x, sz.y])

	if tmpl is RangedWeaponData:
		var rw := tmpl as RangedWeaponData
		var eff: Dictionary = inst.compute_effective_ranged_stats(templates, false)
		lines.append("Categoría: %s" % RangedWeaponData.get_category_label(rw.category))
		lines.append("Daño: %.0f · Cargador: %d/%d · Ruido: %.0fm" % [
			float(eff.get("damage", rw.damage)),
			inst.mag_ammo,
			int(eff.get("magazine_size", rw.magazine_size)),
			float(eff.get("noise_radius", rw.noise_radius)),
		])
		if not inst.installed_mods.is_empty():
			var mod_names: Array[String] = []
			for m_inst: ItemInstanceLogic in inst.installed_mods.values():
				if m_inst != null:
					mod_names.append(GameDataCatalog.get_item_display_name(m_inst.item_id, templates))
			lines.append("Mods: " + ", ".join(mod_names))
		else:
			lines.append("Mods: Ninguno instalado")
	elif tmpl is MeleeWeaponData:
		var mw := tmpl as MeleeWeaponData
		lines.append("Arma cuerpo a cuerpo (No admite mods)")
		lines.append("Daño: %.0f · Alcance: %.1fm · Costo stamina: %.0f" % [mw.damage, mw.attack_range, mw.stamina_cost])
	elif tmpl is EquipmentData:
		var eq := tmpl as EquipmentData
		var clean: Dictionary = eq.get_sanitized_modifiers()
		lines.append("Zona: %s · Tier %d" % [EquipmentData.get_slot_label(eq.slot), eq.tier])
		if float(clean[&"damage_reduction_pct"]) > 0.0:
			lines.append("Reducción de daño: +%d%%" % int(roundf(float(clean[&"damage_reduction_pct"]) * 100.0)))
		if float(clean[&"max_hp_bonus"]) != 0.0:
			lines.append("Vida máx.: %+.0f" % float(clean[&"max_hp_bonus"]))
		if float(clean[&"max_stamina_bonus"]) != 0.0:
			lines.append("Stamina máx.: %+.0f" % float(clean[&"max_stamina_bonus"]))
		if float(clean[&"stamina_regen_bonus"]) != 0.0:
			lines.append("Recuperación: %+.1f/s" % float(clean[&"stamina_regen_bonus"]))
		if float(clean[&"mobility_mult_bonus"]) != 0.0:
			lines.append("Movilidad: %+d%%" % int(roundf(float(clean[&"mobility_mult_bonus"]) * 100.0)))
		if float(clean[&"dodge_cooldown_mult_bonus"]) != 0.0:
			lines.append("Cooldown esquive: %+d%%" % int(roundf(float(clean[&"dodge_cooldown_mult_bonus"]) * 100.0)))
		if int(roundf(float(clean[&"carry_grid_rows_bonus"]))) != 0:
			lines.append("Capacidad mochila: +%d fila(s)" % int(roundf(float(clean[&"carry_grid_rows_bonus"]))))
		if float(clean[&"noise_mult_bonus"]) != 0.0:
			lines.append("Ruido: %+d%%" % int(roundf(float(clean[&"noise_mult_bonus"]) * 100.0)))
	elif tmpl is WeaponModData:
		var m := tmpl as WeaponModData
		lines.append("Modificador · Ranura: %s" % WeaponModData.get_slot_label(m.slot_type))
		var cats: Array[String] = []
		for c_val: int in m.compatible_categories:
			cats.append(RangedWeaponData.get_category_label(c_val as RangedWeaponData.WeaponCategory))
		lines.append("Compatible: " + ", ".join(cats))
		lines.append(m.description)
	elif tmpl is MedicineData:
		var med := tmpl as MedicineData
		lines.append("Medicina (%d/%d) · Cura %.0f HP" % [inst.stack_count, med.max_stack, med.heal_amount])
		lines.append("Doble clic o clic derecho para usar")
	elif tmpl is AmmoTypeData:
		var am := tmpl as AmmoTypeData
		lines.append("Munición (%d/%d) · %s" % [inst.stack_count, am.max_stack, am.description])
	elif tmpl is MaterialItemData:
		var mat := tmpl as MaterialItemData
		lines.append("Material (%d/%d) · %s" % [inst.stack_count, mat.max_stack, mat.description])
	elif tmpl is DeployableItemData:
		var dep := tmpl as DeployableItemData
		lines.append("Estructura portátil · Colocar desde [B] -> [9]")
		lines.append(dep.description)
		if not dep.can_drop or not dep.can_sell or not dep.can_store_in_stash:
			lines.append("Protegido: no se puede tirar, vender ni guardar en el baúl")

	return "\n".join(lines)


static func extract_3d_loadout_signature(inv: CharacterInventoryLogic) -> Dictionary:
	if inv == null:
		return {
			"armor_sig": {},
			"ranged_id": &"",
			"melee_id": &"",
			"mods_sig": {},
		}
	var snap: Dictionary = inv.to_snapshot()
	var active_inst: ItemInstanceLogic = inv.get_active_ranged_instance()
	var slot_idx: int = 1 if (active_inst != null and active_inst == inv.secondary_weapon) else 0
	var mods_by_slot: Dictionary = snap.get("equipped_mod_ids_by_slot", {}) as Dictionary
	var active_mods: Dictionary = (mods_by_slot.get(slot_idx, {}) as Dictionary) if active_inst != null else {}
	return {
		"armor_sig": snap.get("equipped_armor_ids", {}) as Dictionary,
		"ranged_id": inv.get_equipped_ranged_id(),
		"melee_id": inv.get_equipped_melee_id(),
		"mods_sig": active_mods,
	}


static func create_drag_preview(inst: ItemInstanceLogic, templates: Dictionary, preview_size: Vector2) -> Control:
	var ctrl := _ItemDragPreview.new()
	ctrl.inst = inst
	ctrl.templates = templates
	ctrl.custom_minimum_size = preview_size
	ctrl.size = preview_size
	return ctrl


class _ItemDragPreview extends Control:
	var inst: ItemInstanceLogic
	var templates: Dictionary = {}

	func _draw() -> void:
		if inst == null:
			return
		var tmpl: Resource = inst.get_template(templates)
		var r := Rect2(Vector2.ZERO, size)
		UiChrome.draw_tactical_slot(self, r, UiPalette.SLOT_SMOKY_SELECTED_BG, UiPalette.SLOT_SMOKY_BORDER_ACTIVE, 1.5, true)
		var icon_r := Rect2(Vector2(4.0, 4.0), size - Vector2(8.0, 8.0))
		InventoryItemVisuals.draw_item_graphic(self, icon_r, inst.item_id, tmpl)
