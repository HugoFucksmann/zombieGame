extends Node

## Bus central de eventos entre módulos (Autoload: EventBus).
## Ningún módulo en features/ debe referenciar nodos o scripts de otro módulo;
## toda comunicación cruzada pasa por estas señales usando IDs (StringName).

# --- Combate ---
signal aim_cursor_moved(position: Vector2)
signal aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int)
signal melee_attack_performed(attacker_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName)
signal melee_outcome_triggered(target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_position: Vector3, attacker_id: StringName)
signal melee_outcome_confirmed(attacker_id: StringName, target_id: StringName, dismembered: bool, knocked_down: bool, instant_kill: bool, hit_position: Vector3)
signal shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float, remaining_hits: int)
signal mid_hitscan_requested(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float, remaining_hits: int)
signal shot_visual_requested(shooter_id: StringName, origin: Vector3, end_pos: Vector3, hit_any: bool, weapon_id: StringName, show_muzzle: bool)
signal mid_shot_hit(shooter_id: StringName, hit_pos: Vector3)
signal projectile_spawn_requested(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, damage: float, max_range: float, exclude_rids: Array[RID])
signal projectile_segment_stepped(projectile_id: int, shooter_id: StringName, from_pos: Vector3, to_pos: Vector3, damage: float, weapon_id: StringName, remaining_hits: int)
signal projectile_mid_hit(projectile_id: int, hit_pos: Vector3)
signal damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool, weapon_id: StringName)
signal hit_confirmed(target_id: StringName, amount: float, killed: bool, hit_position: Vector3)
## Un disparo de `shooter_id` dio en la cabeza de `target_id` (para la marca de headshot del HUD).
signal headshot_confirmed(shooter_id: StringName, target_id: StringName, hit_position: Vector3)
signal entity_died(entity_id: StringName, entity_type: StringName, position: Vector3)
signal kill_confirmed(killer_id: StringName, target_id: StringName, target_type: StringName, position: Vector3)
signal noise_emitted(origin: Vector3, radius: float, source_id: StringName, noise_type: StringName)
signal dodge_performed(entity_id: StringName, position: Vector3, direction: Vector3)
## Mordidas: un mutado agarró a `target_id` y lo muerde (el daño llega por `damage_requested`); termina al zafarse
## la víctima (`broken_free`), al caer o morir el mordedor, o si se separan.
signal mutant_grab_started(mutant_id: StringName, target_id: StringName, mutant_position: Vector3)
signal mutant_grab_ended(mutant_id: StringName, target_id: StringName, broken_free: bool)
## La víctima `target_id` se zafa de su mordedor empujando hacia `push_dir` (lo atienden los mutados).
signal grab_break_requested(target_id: StringName, push_dir: Vector3)

# --- Comunidad ---
signal character_recruited(char_id: StringName, community_id: StringName, skin_id: StringName)
signal character_switched(new_active_id: StringName, previous_active_id: StringName)
signal character_died_permanently(char_id: StringName, community_id: StringName)
signal expedition_squad_changed(community_id: StringName, active_id: StringName, companion_ids: Array[StringName])
signal companion_order_changed(char_id: StringName, order_id: StringName)

# --- Progresión ---
signal character_progressed(char_id: StringName, level: int, skill_points: int, stat_points: int)
signal skill_unlocked(char_id: StringName, skill_id: StringName, new_rank: int)
signal stat_upgraded(char_id: StringName, stat_id: StringName, new_level: int)
signal character_effective_stats_updated(char_id: StringName, stats_snapshot: Dictionary)

# --- Almacén propio, armas y curación ---
signal character_loadout_updated(char_id: StringName, loadout_snapshot: Dictionary)
signal character_ammo_sync(char_id: StringName, weapon_id: StringName, mag_ammo: int, reserve_ammo: int)
signal character_weapons_sync(char_id: StringName, ranged_id: StringName, melee_id: StringName, ranged_slot_idx: int)
signal medkit_use_requested(char_id: StringName)
signal character_healed(char_id: StringName, heal_amount: float)
signal character_vitals_updated(char_id: StringName, current_hp: float, max_hp: float)
signal loot_pickup_requested(pickup_id: StringName, char_id: StringName, pickup_type: StringName, amount: int)
signal loot_pickup_resolved(pickup_id: StringName, remaining_amount: int)
signal system_notification(message: String)
## Aviso de interacción contextual (`[E] ...`) de una fuente; texto vacío = ocultar.
signal interact_prompt_changed(source: StringName, text: String)

# --- Guardado y estado global ---
signal save_game_completed(slot_name: String, success: bool, message: String)
signal load_game_completed(slot_name: String, success: bool, message: String)
signal world_state_reset()

# --- Mundo y Atmósfera ---
signal world_time_updated(time_of_day_hours: float, phase_id: StringName, day_count: int)
signal weather_changed(weather_id: StringName, visibility_factor: float)
signal world_region_changed(zone_id: StringName, danger_tier: int)
## Zonas ocupadas (edificios, coches, obstáculos) de un chunk que va a cargarse: se emite justo antes de
## `world_chunk_loaded`. Cada Vector3 es (centro_x, centro_z, radio) en metros de mundo. `population_mult` escala
## la población de mutados según el distrito (1 = normal).
signal world_chunk_profile_published(chunk_coord: Vector2i, blockers: PackedVector3Array, population_mult: float)
signal world_chunk_loaded(chunk_coord: Vector2i, world_origin: Vector3, chunk_size_m: float, zone_id: StringName, danger_tier: int, chunk_seed: int, is_first_visit: bool)
signal world_chunk_lod_changed(chunk_coord: Vector2i, lod_tier: int)
signal world_chunk_unloaded(chunk_coord: Vector2i)
## Traversal de un chunk: enlaces (`TraversalLink`) y superficies elevadas caminables (`TraversalSurface`). Lo publica
## quien conoce la geometría (mundo, base); cada publicación sustituye lo anterior de ese chunk.
signal traversal_changed(chunk_coord: Vector2i, links: Array, surfaces: Array)

# --- Suministros y Base ---
signal supply_consume_requested(request_id: StringName, char_id: StringName, item_id: StringName, amount: int, include_base_stash: bool)
signal supply_consume_resolved(request_id: StringName, success: bool, consumed_amount: int)
signal supply_counts_changed(char_id: StringName, item_id: StringName, backpack_count: int, stash_count: int)
signal entity_slow_requested(entity_id: StringName, slow_factor: float, duration_sec: float)
signal base_structure_damaged(structure_id: StringName, current_hp: float, max_hp: float, source_id: StringName)
signal base_structure_destroyed(structure_id: StringName, piece_id: StringName, cell: Vector2i, level: int, source_id: StringName)
signal base_nav_edges_synced(base_center: Vector3, cell_size_m: float, build_radius_m: float, edges: Array)
signal base_nav_cells_synced(base_center: Vector3, cell_size_m: float, build_radius_m: float, cells: Array)
signal base_zone_changed(placed: bool, base_position: Vector3, safe_radius_m: float)
signal pit_trap_triggered(pit_id: StringName, actor_id: StringName, pit_center: Vector3, trap_sec: float, tank_trap_sec: float, player_damage: float)
signal horde_proximity_updated(intensity: float)
