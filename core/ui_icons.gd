class_name UiIcons
extends RefCounted

## Librería nativa de íconos vectoriales SVG renderizados en `ImageTexture` con transparencia alpha.
## Permite interfaces minimalistas con texto mínimo (pestañas, slots vacíos, stats, acciones y órdenes).

static var _cache: Dictionary = {} # String -> ImageTexture

const SVG_HEADER: String = '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24" fill="none" stroke="#F0F4F8" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
const SVG_FOOTER: String = "</svg>"

const ICON_PATHS: Dictionary = {
	# Rail / Pestañas principales
	&"tab_inventory": '<rect x="5" y="7" width="14" height="14" rx="2"/><path d="M9 7V5a3 3 0 0 1 6 0v2"/><path d="M5 12h14"/><path d="M10 12v3h4v-3"/>',
	&"tab_community": '<circle cx="12" cy="8" r="3"/><path d="M6 19a6 6 0 0 1 12 0"/><circle cx="5.5" cy="10" r="2"/><path d="M2 19a4 4 0 0 1 4-3.5"/><circle cx="18.5" cy="10" r="2"/><path d="M22 19a4 4 0 0 0-4-3.5"/>',
	&"tab_skills": '<polygon points="12 3 15.5 8.5 21 9.5 17 14 18 20 12 17 6 20 7 14 3 9.5 8.5 8.5"/>',
	&"tab_attributes": '<line x1="4" y1="20" x2="4" y2="12"/><line x1="12" y1="20" x2="12" y2="6"/><line x1="20" y1="20" x2="20" y2="10"/><circle cx="4" cy="9" r="1.6"/><circle cx="12" cy="3.8" r="1.6"/><circle cx="20" cy="7.5" r="1.6"/>',
	&"tab_video": '<rect x="3" y="4" width="18" height="12" rx="1.5"/><line x1="8" y1="20" x2="16" y2="20"/><line x1="12" y1="16" x2="12" y2="20"/>',
	&"tab_audio": '<polygon points="11 5 6 9 2 9 2 15 6 15 11 19"/><path d="M15.5 8.5a5 5 0 0 1 0 7"/><path d="M18.5 6a8.5 8.5 0 0 1 0 12"/>',
	&"tab_gameplay": '<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.2"/><line x1="12" y1="2" x2="12" y2="5"/><line x1="12" y1="19" x2="12" y2="22"/><line x1="2" y1="12" x2="5" y2="12"/><line x1="19" y1="12" x2="22" y2="12"/>',
	&"tab_controls": '<rect x="2.5" y="6" width="19" height="12" rx="2"/><line x1="6" y1="10" x2="8" y2="10"/><line x1="11" y1="10" x2="13" y2="10"/><line x1="16" y1="10" x2="18" y2="10"/><line x1="7" y1="14" x2="17" y2="14"/>',

	# Acciones de menú / combate
	&"action_continue": '<polygon points="6 4 19 12 6 20" fill="#F0F4F8"/>',
	&"action_new_game": '<line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/><circle cx="12" cy="12" r="9"/>',
	&"action_save": '<path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z"/><polyline points="17 21 17 13 7 13 7 21"/><polyline points="7 3 7 8 15 8"/>',
	&"action_load": '<path d="M3 15v4a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/>',
	&"action_options": '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 0 1 0 4h-.09c-.66 0-1.25.4-1.51 1z"/>',
	&"action_restart": '<polyline points="1 4 1 10 7 10"/><path d="M3.51 15a9 9 0 1 0 2.13-9.36L1 10"/>',
	&"action_home": '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V20h5v-5h4v5h5V9.5"/>',
	&"action_quit": '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/>',
	&"action_back": '<polyline points="15 18 9 12 15 6"/>',
	&"action_apply": '<polyline points="20 6 9 17 4 12"/>',
	&"action_reset": '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><polyline points="3 3 3 8 8 8"/>',
	&"action_swap": '<polyline points="16 3 21 3 21 8"/><line x1="4" y1="20" x2="21" y2="3"/><polyline points="21 16 21 21 16 21"/><line x1="15" y1="15" x2="21" y2="21"/>',
	&"chevron_left": '<polyline points="15 18 9 12 15 6"/>',
	&"chevron_right": '<polyline points="9 18 15 12 9 6"/>',

	# Siluetas de ranuras vacías
	&"slot_head": '<path d="M4 14a8 8 0 0 1 16 0v3H4z"/><path d="M4 14h16"/><path d="M9 17v2h6v-2"/>',
	&"slot_body": '<path d="M8 4l4 2 4-2 4 3-2 4v9H6v-9L4 7z"/><line x1="12" y1="6" x2="12" y2="20"/>',
	&"slot_legs": '<path d="M7 4h10l1 16h-4l-2-9-2 9H6z"/>',
	&"slot_feet": '<path d="M7 5v9l-2 4h11v-3l-4-2V5z"/>',
	&"slot_ranged": '<path d="M2 10h16l2 2-2 2H9l-2 4H4l1.5-4H2z"/><line x1="18" y1="10" x2="22" y2="10"/>',
	&"slot_melee": '<path d="M18 3l3 3-9 9-3-3z"/><path d="M6 15l3 3-4 3-2-2z"/>',
	&"slot_muzzle": '<rect x="3" y="9" width="13" height="6" rx="1"/><line x1="16" y1="12" x2="21" y2="12"/><line x1="7" y1="9" x2="7" y2="15"/>',
	&"slot_optic": '<circle cx="12" cy="12" r="6"/><circle cx="12" cy="12" r="1.5"/><line x1="12" y1="4" x2="12" y2="7"/><line x1="12" y1="17" x2="12" y2="20"/>',
	&"slot_magazine": '<path d="M8 4h8l-1.5 16h-7z"/><line x1="9" y1="9" x2="15" y2="9"/><line x1="8.5" y1="14" x2="14.5" y2="14"/>',
	&"slot_underbarrel": '<rect x="5" y="6" width="14" height="4" rx="1"/><path d="M10 10v8h4v-8"/>',
	&"slot_stash": '<rect x="3" y="7" width="18" height="13" rx="1.5"/><line x1="3" y1="11" x2="21" y2="11"/><rect x="10" y="9.5" width="4" height="3" rx="0.5"/>',

	# Stats e íconos tácticos de comunidad
	&"stat_hp": '<path d="M12 20s-7-4.5-7-9.5A4.2 4.2 0 0 1 12 7a4.2 4.2 0 0 1 7 3.5C19 15.5 12 20 12 20z"/>',
	&"stat_stamina": '<polygon points="13 2 5 14 11 14 10 22 19 10 13 10"/>',
	&"stat_armor": '<path d="M12 3l7 3v5c0 4.8-3 8.2-7 10-4-1.8-7-5.2-7-10V6z"/>',
	&"stat_carry": '<rect x="4" y="8" width="16" height="12" rx="2"/><path d="M8 8V6a4 4 0 0 1 8 0v2"/>',
	&"stat_dodge": '<path d="M4 17l5-5 4 3 7-8"/><polyline points="15 7 20 7 20 12"/>',
	&"order_follow": '<circle cx="9" cy="7" r="2.5"/><path d="M4 18a5 5 0 0 1 10 0"/><polyline points="16 11 20 11 18 9"/>',
	&"order_hold": '<path d="M12 3l7 3v5c0 4.5-3 8-7 9.5C8 19 5 15.5 5 11V6z"/><line x1="9" y1="12" x2="15" y2="12"/>',
	&"order_stealth": '<path d="M2 12s3.5-6 10-6 10 6 10 6-3.5 6-10 6-10-6-10-6z"/><circle cx="12" cy="12" r="2.2"/>',
	&"companion_add": '<circle cx="9" cy="8" r="3"/><path d="M3 19a6 6 0 0 1 12 0"/><line x1="19" y1="9" x2="19" y2="15"/><line x1="16" y1="12" x2="22" y2="12"/>',
	&"companion_remove": '<circle cx="9" cy="8" r="3"/><path d="M3 19a6 6 0 0 1 12 0"/><line x1="16" y1="12" x2="22" y2="12"/>',
	&"switch_char": '<polyline points="17 2 21 6 17 10"/><path d="M3 11V9a3 3 0 0 1 3-3h15"/><polyline points="7 22 3 18 7 14"/><path d="M21 13v2a3 3 0 0 1-3 3H3"/>',
	&"skull_danger": '<circle cx="12" cy="10" r="6"/><path d="M8 15v4h8v-4"/><circle cx="9.8" cy="10" r="1"/><circle cx="14.2" cy="10" r="1"/>',

	# HUD de combate y zonas (sin texto)
	&"stance_stand": '<circle cx="12" cy="4.5" r="2"/><path d="M12 7v6"/><path d="M8.5 10.5 12 8.5l3.5 2"/><path d="M12 13l-2.5 7"/><path d="M12 13l2.5 7"/>',
	&"stance_crouch": '<circle cx="11" cy="7.5" r="2"/><path d="M11 10v4.5l4 1.5-1 4"/><path d="M11 14.5 7.5 17v3"/><path d="M8.5 12l4-1"/>',
	&"stance_flashlight": '<path d="M14 6l4 4-6 6-4-4z"/><path d="M7.5 12.5 4 16l4 4 3.5-3.5"/><line x1="17" y1="3" x2="19" y2="1"/><line x1="20" y1="7" x2="23" y2="7"/><line x1="19" y1="11" x2="22" y2="13"/>',
	&"zone_wild": '<polygon points="12 3 21 19 3 19"/><line x1="12" y1="9" x2="12" y2="14"/><circle cx="12" cy="16.8" r="0.8"/>',
	&"action_heal": '<rect x="3.5" y="5.5" width="17" height="14" rx="2"/><path d="M9 5.5V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v1.5"/><line x1="12" y1="9.5" x2="12" y2="15.5"/><line x1="9" y1="12.5" x2="15" y2="12.5"/>',
	&"action_equip": '<polyline points="12 3 12 15"/><polyline points="7 10 12 15 17 10"/><path d="M5 19h14"/>',

	# Íconos de nodos del árbol de habilidades (medallones vectoriales)
	&"skill_ranged": '<circle cx="12" cy="12" r="7"/><line x1="12" y1="2.5" x2="12" y2="7"/><line x1="12" y1="17" x2="12" y2="21.5"/><line x1="2.5" y1="12" x2="7" y2="12"/><line x1="17" y1="12" x2="21.5" y2="12"/><circle cx="12" cy="12" r="1.5"/>',
	&"skill_headshot": '<circle cx="12" cy="10.5" r="5.5"/><path d="M8.5 15.5v3.5h7v-3.5"/><line x1="12" y1="2" x2="12" y2="6.5"/><line x1="6" y1="10.5" x2="9.5" y2="10.5"/><line x1="14.5" y1="10.5" x2="18" y2="10.5"/>',
	&"skill_ammo": '<rect x="6" y="7" width="3" height="13" rx="1"/><path d="M6 7l1.5-3 1.5 3"/><rect x="11" y="7" width="3" height="13" rx="1"/><path d="M11 7l1.5-3 1.5 3"/><rect x="16" y="9" width="2.5" height="11" rx="0.8"/><path d="M16 9l1.25-2.5L18.5 9"/>',
	&"skill_reload": '<path d="M21 12a9 9 0 0 0-15.5-6.3L3 8"/><polyline points="3 3 3 8 8 8"/><path d="M3 12a9 9 0 0 0 15.5 6.3L21 16"/><polyline points="21 21 21 16 16 16"/>',
	&"skill_recoil": '<line x1="4" y1="18" x2="19" y2="18"/><path d="M7 14l4-8 3 4 5-6"/><polyline points="15 4 19 4 19 8"/>',
	&"skill_pierce": '<line x1="3" y1="12" x2="21" y2="12"/><polyline points="16 7 21 12 16 17"/><line x1="10" y1="5" x2="10" y2="19"/><line x1="15" y1="6" x2="15" y2="18"/>',
	&"skill_rifle": '<path d="M2 11h14l2 1.5-1.5 2H11l-2 4H6l1-4H2z"/><line x1="16" y1="11" x2="22" y2="11"/><line x1="10" y1="8.5" x2="14" y2="8.5"/>',
	&"skill_sniper": '<path d="M2 12h15l2 1.5-1.5 2H11l-1.5 3.5H7L8.2 15.5H2z"/><line x1="17" y1="12" x2="23" y2="12"/><rect x="7.5" y="7.5" width="7" height="2.2" rx="0.8"/>',
	&"skill_shotgun": '<path d="M2 11.5h15l1.5 2-1.5 1.5H9.5l-2 4H5l1.5-4H2z"/><line x1="17" y1="12.5" x2="22" y2="12.5"/><line x1="11" y1="15" x2="15.5" y2="15"/>',
	&"skill_pistol": '<path d="M4 9h14v4h-8l-2 6H5l1.5-6H4z"/><line x1="18" y1="10" x2="21" y2="10"/>',
	&"skill_smg": '<path d="M3 10h13l2 2-1.5 2H10.5l-1 5H7l1-5H3z"/><line x1="11.5" y1="14" x2="12.5" y2="19"/>',
	&"skill_bow": '<path d="M7 4c6 2 9 5.5 9 8s-3 6-9 8"/><line x1="7" y1="4" x2="7" y2="20"/><line x1="5" y1="12" x2="20" y2="12"/><polyline points="16.5 9 20 12 16.5 15"/>',
	&"skill_melee": '<path d="M18.5 3.5 20.5 5.5 9.5 16.5 7.5 14.5z"/><path d="M7.5 14.5 4.5 17.5 6.5 19.5 9.5 16.5"/><line x1="5" y1="5" x2="19" y2="19"/>',
	&"skill_execute": '<circle cx="12" cy="9.5" r="5.5"/><path d="M9 14.5v4.5h6v-4.5"/><circle cx="10" cy="9.5" r="1"/><circle cx="14" cy="9.5" r="1"/>',
	&"skill_hp": '<path d="M12 20.5s-7.5-4.8-7.5-10A4.3 4.3 0 0 1 12 7.2a4.3 4.3 0 0 1 7.5 3.3c0 5.2-7.5 10-7.5 10z"/>',
	&"skill_armor": '<path d="M12 3l7.5 3.2v5.3c0 5-3.2 8.4-7.5 10.2-4.3-1.8-7.5-5.2-7.5-10.2V6.2z"/><line x1="12" y1="7" x2="12" y2="17"/>',
	&"skill_heal": '<circle cx="12" cy="12" r="8.5"/><line x1="12" y1="7.5" x2="12" y2="16.5"/><line x1="7.5" y1="12" x2="16.5" y2="12"/>',
	&"skill_carry": '<rect x="4.5" y="7.5" width="15" height="12.5" rx="2"/><path d="M8.5 7.5V5.5a3.5 3.5 0 0 1 7 0v2"/><line x1="8.5" y1="13" x2="15.5" y2="13"/>',
	&"skill_stamina": '<polygon points="13.5 2.5 5.5 13.5 11.5 13.5 10.5 21.5 18.5 10.5 12.5 10.5"/>',
	&"skill_speed": '<path d="M4 16h9l4-4"/><polyline points="13 12 17 12 17 16"/><line x1="3" y1="9" x2="11" y2="9"/><line x1="5" y1="19" x2="14" y2="19"/>',
	&"skill_dodge": '<path d="M4 15.5c2.5-4.5 5.5-6.5 9.5-6.5h6"/><polyline points="15.5 5 19.5 9 15.5 13"/><circle cx="7" cy="17.5" r="2"/>',
	&"skill_stealth": '<path d="M2.5 12s3.5-5.8 9.5-5.8S21.5 12 21.5 12s-3.5 5.8-9.5 5.8S2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.4"/>',
	&"skill_craft": '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3-3a5 5 0 0 1-6.5 6.5l-6.6 6.6a1.5 1.5 0 0 1-2.1-2.1l6.6-6.6a5 5 0 0 1 6.5-6.5z"/>',
	&"skill_star": '<polygon points="12 3 14.8 8.8 21 9.7 16.5 14 17.6 20.2 12 17.2 6.4 20.2 7.5 14 3 9.7 9.2 8.8"/>',
	&"skill_hub": '<circle cx="12" cy="12" r="7.5"/><polygon points="12 7 16 12 12 17 8 12"/>',
}


static func get_icon(icon_id: StringName, size_px: int = 48) -> Texture2D:
	var key: String = "%s_%d" % [String(icon_id), size_px]
	if _cache.has(key):
		return _cache[key] as Texture2D

	var inner: String = str(ICON_PATHS.get(icon_id, ""))
	if inner.is_empty():
		return null

	var svg_xml: String = SVG_HEADER + inner + SVG_FOOTER
	var scale_f: float = clampf(float(size_px) / 48.0, 0.5, 4.0)
	var img := Image.new()
	var err: Error = img.load_svg_from_string(svg_xml, scale_f)
	if err != OK or img.is_empty():
		return null

	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func get_order_icon_id(order_id: StringName) -> StringName:
	match order_id:
		EntityTags.ORDER_HOLD:
			return &"order_hold"
		EntityTags.ORDER_STEALTH:
			return &"order_stealth"
		_:
			return &"order_follow"
