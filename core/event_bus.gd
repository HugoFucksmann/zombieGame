extends Node

## Bus central de eventos entre módulos (Autoload: EventBus).
## Ningún módulo en features/ debe referenciar nodos o scripts de otro módulo;
## toda comunicación cruzada pasa por estas señales usando IDs (StringName).

# --- Combate ---
signal aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int)
signal melee_attack_performed(attacker_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName)
signal melee_outcome_triggered(target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_position: Vector3)
signal shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float)
signal shot_visual_requested(shooter_id: StringName, origin: Vector3, end_pos: Vector3, hit_any: bool, weapon_id: StringName, show_muzzle: bool)
signal mid_shot_hit(shooter_id: StringName, hit_pos: Vector3)
signal projectile_spawn_requested(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, damage: float, max_range: float, exclude_rids: Array[RID])
signal projectile_segment_stepped(projectile_id: int, shooter_id: StringName, from_pos: Vector3, to_pos: Vector3, damage: float)
signal projectile_mid_hit(projectile_id: int, hit_pos: Vector3)
signal damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool)
signal hit_confirmed(target_id: StringName, amount: float, killed: bool, hit_position: Vector3)
signal entity_died(entity_id: StringName, entity_type: StringName, position: Vector3)
signal noise_emitted(origin: Vector3, radius: float, source_id: StringName, noise_type: StringName)
signal dodge_performed(entity_id: StringName, direction: Vector3)
signal player_stance_updated(entity_id: StringName, is_crouching: bool, flashlight_on: bool, dodge_ready_ratio: float)
signal zombie_state_changed(zombie_id: StringName, ai_state: int, is_dismembered: bool)
signal combat_hud_updated(
	entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	max_ammo: int,
	reserve_ammo: int,
	medkits: int,
	ranged_slot_count: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String
)

# --- Comunidad ---
signal character_recruited(char_id: StringName, community_id: StringName, skin_id: StringName)
signal character_switched(new_active_id: StringName, previous_active_id: StringName)
signal character_died_permanently(char_id: StringName, community_id: StringName)
signal expedition_squad_changed(community_id: StringName, active_id: StringName, companion_ids: Array[StringName])
signal character_switch_requested(target_char_id: StringName)
signal quick_switch_companion_requested()
signal companion_order_requested(target_char_id: StringName, order_id: StringName, world_pos: Vector3)
signal companion_order_changed(char_id: StringName, order_id: StringName)

# --- Progresión ---
signal xp_awarded(char_id: StringName, amount: int)
signal character_progressed(char_id: StringName, level: int, skill_points: int, stat_points: int)
signal skill_unlocked(char_id: StringName, skill_id: StringName, new_rank: int)
signal stat_upgraded(char_id: StringName, stat_id: StringName, new_level: int)
signal character_effective_stats_updated(char_id: StringName, stats_snapshot: Dictionary)

# --- Almacén propio, armas y curación ---
signal character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary)
signal character_ammo_sync(char_id: StringName, weapon_id: StringName, mag_ammo: int, reserve_ammo: int)
signal character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, ranged_slot_idx: int)
signal medkit_use_requested(char_id: StringName, aura_radius: float)
signal character_healed(char_id: StringName, heal_amount: float, aura_radius: float)
signal character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float)
signal loot_pickup_requested(pickup_id: StringName, char_id: StringName, pickup_type: StringName, amount: int)
signal loot_pickup_resolved(pickup_id: StringName, remaining_amount: int)
signal loot_collected(char_id: StringName, pickup_type: StringName, amount: int)
signal system_notification(message: String)

# --- Guardado y estado global ---
signal save_game_requested(slot_name: String)
signal load_game_requested(slot_name: String)
signal save_game_completed(slot_name: String, success: bool, message: String)
signal load_game_completed(slot_name: String, success: bool, message: String)
signal world_state_reset()

# --- Mundo y Atmósfera ---
signal world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int)
signal weather_changed(weather_id: StringName, visibility_factor: float)
