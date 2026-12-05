class_name SkillTreeIconMapper
extends RefCounted

## Resuelve el ícono vectorial (`UiIcons`) correspondiente a cada nodo del árbol
## según su tipo, categoría de arma, rama y claves de bono.


static func resolve_icon_id(node: SkillNodeData) -> StringName:
	if node == null:
		return &"skill_hub"

	if node.node_type == SkillNodeData.NodeType.KEYSTONE:
		return _resolve_keystone_icon(node)
	if node.node_type == SkillNodeData.NodeType.CENTER:
		return _resolve_bonus_icon(node, &"skill_star")
	if node.node_type == SkillNodeData.NodeType.START:
		return _resolve_start_node_icon(node.skill_id, &"skill_star")

	var bonuses: Dictionary = node.bonuses_per_rank
	if bonuses.is_empty():
		return _resolve_branch_fallback(node)

	return _resolve_bonus_icon(node, _resolve_branch_fallback(node))


static func _resolve_keystone_icon(node: SkillNodeData) -> StringName:
	var bonuses: Dictionary = node.bonuses_per_rank
	if bonuses.has("ranged_pierce_count"):
		return &"skill_pierce"
	if bonuses.has("pellets_bonus"):
		return &"skill_shotgun"
	if bonuses.has("instant_kill_bonus") or bonuses.has("dismember_bonus"):
		return &"skill_execute"
	if bonuses.has("healing_efficiency_mult") or bonuses.has("base_heal_power"):
		return &"skill_heal"
	if bonuses.has("not_sprinting_dr_pct") or bonuses.has("sprint_dodge_dr_pct"):
		return &"skill_armor"
	if bonuses.has("post_dodge_damage_mult") or bonuses.has("on_kill_mobility_boost"):
		return &"skill_dodge"
	if bonuses.has("post_reload_damage_mult"):
		return &"skill_reload"
	if bonuses.has("full_hp_target_headshot_mult") or bonuses.has("unalerted_damage_mult"):
		return &"skill_headshot"
	return _resolve_bonus_icon(node, &"skill_star")


static func _resolve_bonus_icon(node: SkillNodeData, fallback: StringName) -> StringName:
	var bonuses: Dictionary = node.bonuses_per_rank

	if bonuses.has("ranged_pierce_count"):
		return &"skill_pierce"
	if bonuses.has("headshot_damage_mult") or bonuses.has("full_hp_target_headshot_mult"):
		return &"skill_headshot"
	if bonuses.has("reload_speed_mult") or bonuses.has("post_reload_damage_mult"):
		return &"skill_reload"
	if bonuses.has("extra_ammo_mult") or bonuses.has("magazine_size_mult"):
		return &"skill_ammo"
	if bonuses.has("recoil_reduction_mult") or bonuses.has("spread_reduction_mult"):
		return &"skill_recoil"
	if bonuses.has("ranged_damage_mult") or bonuses.has("fire_rate_mult") or bonuses.has("max_range_mult") or bonuses.has("pellets_bonus") or bonuses.has("low_mag_damage_mult") or bonuses.has("stationary_damage_mult") or bonuses.has("close_range_damage_mult") or bonuses.has("point_blank_damage_mult"):
		if node.weapon_category >= 0:
			return _weapon_category_enum_to_icon(node.weapon_category)
		return &"skill_ranged"

	if bonuses.has("instant_kill_bonus") or bonuses.has("dismember_bonus"):
		return &"skill_execute"
	if bonuses.has("melee_damage_mult") or bonuses.has("melee_speed_mult") or bonuses.has("melee_arc_mult") or bonuses.has("knockdown_bonus") or bonuses.has("melee_stamina_cost_mult"):
		return &"skill_melee"

	if bonuses.has("healing_efficiency_mult") or bonuses.has("heal_speed_mult") or bonuses.has("base_heal_power"):
		return &"skill_heal"
	if bonuses.has("damage_reduction_pct") or bonuses.has("melee_incoming_dr_pct") or bonuses.has("not_sprinting_dr_pct") or bonuses.has("sprint_dodge_dr_pct") or bonuses.has("interruption_resistance"):
		return &"skill_armor"
	if bonuses.has("max_hp_mult") or bonuses.has("stat_pts_max_hp"):
		return &"skill_hp"

	if bonuses.has("dodge_cooldown_reduction") or bonuses.has("stat_pts_dodge_cooldown") or bonuses.has("post_dodge_damage_mult"):
		return &"skill_dodge"
	if bonuses.has("noise_reduction_mult") or bonuses.has("unalerted_damage_mult"):
		return &"skill_stealth"
	if bonuses.has("mobility_mult") or bonuses.has("stat_pts_mobility") or bonuses.has("on_kill_mobility_boost"):
		return &"skill_speed"
	if bonuses.has("max_stamina_mult") or bonuses.has("stamina_regen_mult") or bonuses.has("stat_pts_max_stamina") or bonuses.has("stat_pts_stamina_regen") or bonuses.has("stamina_on_own_kill"):
		return &"skill_stamina"

	if bonuses.has("carry_grid_rows") or bonuses.has("stat_pts_carry_capacity"):
		return &"skill_carry"
	if not node.unlocked_blueprints.is_empty():
		return &"skill_craft"

	return fallback


static func _weapon_category_enum_to_icon(cat_int: int) -> StringName:
	match cat_int:
		RangedWeaponData.WeaponCategory.PISTOL:
			return &"skill_pistol"
		RangedWeaponData.WeaponCategory.SHOTGUN:
			return &"skill_shotgun"
		RangedWeaponData.WeaponCategory.SMG:
			return &"skill_smg"
		RangedWeaponData.WeaponCategory.ASSAULT_RIFLE:
			return &"skill_rifle"
		RangedWeaponData.WeaponCategory.SNIPER:
			return &"skill_sniper"
		RangedWeaponData.WeaponCategory.BOW_CROSSBOW:
			return &"skill_bow"
	return &"skill_ranged"


static func _resolve_start_node_icon(skill_id: StringName, fallback: StringName) -> StringName:
	match skill_id:
		&"start_soldier":
			return &"skill_rifle"
		&"start_sniper":
			return &"skill_sniper"
		&"start_hunter":
			return &"skill_bow"
		&"start_raider":
			return &"skill_smg"
		&"start_breacher":
			return &"skill_shotgun"
		&"start_gunslinger":
			return &"skill_pistol"
	return fallback


static func _resolve_branch_fallback(node: SkillNodeData) -> StringName:
	var branch_low: String = node.branch_name.to_lower()
	if branch_low.contains("distancia"):
		return &"skill_ranged"
	if branch_low.contains("movilidad"):
		return &"skill_speed"
	if branch_low.contains("médic") or branch_low.contains("medic"):
		return &"skill_heal"
	if branch_low.contains("melee"):
		return &"skill_melee"
	if branch_low.contains("resistencia"):
		return &"skill_armor"
	if branch_low.contains("logíst") or branch_low.contains("logist"):
		return &"skill_carry"
	if node.node_type == SkillNodeData.NodeType.NOTABLE:
		return &"skill_hub"
	return &"skill_star"
