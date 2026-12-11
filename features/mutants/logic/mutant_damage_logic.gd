class_name MutantDamageLogic
extends RefCounted

## Lógica pura de daño zonal, resultados cuerpo a cuerpo (desmembramiento, derribo,
## muerte instantánea), retroceso, raycast en nivel MID y transición a muerte.

const HEADSHOT_DAMAGE_MULT: float = 2.20
const HEADSHOT_INSTANT_KILL_CHANCE: float = 0.25
const LEGS_DAMAGE_MULT: float = 0.65
const LEGS_KNOCKDOWN_CHANCE: float = 0.45
const LEGS_DISMEMBER_CHANCE: float = 0.35

enum HitZone {
	BODY = 0,
	HEAD = 1,
	LEGS = 2,
}


static func resolve_hit_zone_from_height(
	hit_pos: Vector3,
	mutant_pos: Vector3,
	body_height: float,
	is_dismembered: bool = false,
	is_crawler_profile: bool = false
) -> HitZone:
	var h: float = maxf(0.5, body_height)
	var rel_y: float = (hit_pos.y - mutant_pos.y) / h
	if is_dismembered:
		return HitZone.HEAD if rel_y >= 0.42 else HitZone.BODY
	if is_crawler_profile:
		return HitZone.HEAD if rel_y >= 0.52 else HitZone.BODY
	if rel_y >= 0.76:
		return HitZone.HEAD
	if rel_y <= 0.36:
		return HitZone.LEGS
	return HitZone.BODY


static func apply_zonal_damage(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	base_amount: float,
	hit_zone: HitZone,
	source_id: StringName,
	hit_pos: Vector3,
	rng: RandomNumberGenerator,
	headshot_bonus_mult: float = 1.0,
	unalerted_bonus_mult: float = 1.0,
	full_hp_headshot_mult: float = 1.0,
	body_bonus_mult: float = 1.0
) -> Dictionary:
	if rec == null or rec.is_dead or base_amount <= 0.0:
		return {
			"damage_applied": 0.0,
			"killed": false,
			"hit_zone": hit_zone,
			"dismembered": false,
			"knocked_down": false,
			"headshot": false,
		}

	var was_unalerted: bool = not rec.is_alerted()
	var was_full_hp: bool = rec.hp >= rec.max_hp - 0.01
	var dmg_mult: float = 1.0
	if hit_zone == HitZone.HEAD:
		var hs_scale: float = maxf(0.5, headshot_bonus_mult) * (maxf(1.0, full_hp_headshot_mult) if was_full_hp else 1.0)
		dmg_mult = HEADSHOT_DAMAGE_MULT * hs_scale
	elif hit_zone == HitZone.BODY:
		dmg_mult = maxf(0.5, body_bonus_mult)
	elif hit_zone == HitZone.LEGS:
		dmg_mult = LEGS_DAMAGE_MULT
	if was_unalerted and unalerted_bonus_mult > 1.0:
		dmg_mult *= unalerted_bonus_mult

	var final_damage: float = base_amount * dmg_mult
	var killed: bool = apply_damage(rec, final_damage, source_id, hit_pos)
	var dismembered: bool = false
	var knocked_down: bool = false

	if not killed:
		if hit_zone == HitZone.HEAD and rng.randf() < HEADSHOT_INSTANT_KILL_CHANCE:
			var ik_res: Dictionary = apply_melee_outcome(rec, arch, false, false, true, rng)
			killed = bool(ik_res["killed"])
		elif hit_zone == HitZone.LEGS:
			var want_dism: bool = rng.randf() < LEGS_DISMEMBER_CHANCE
			var want_kd: bool = rng.randf() < LEGS_KNOCKDOWN_CHANCE
			if want_dism or want_kd:
				var leg_res: Dictionary = apply_melee_outcome(rec, arch, want_dism, want_kd, false, rng)
				dismembered = bool(leg_res["dismembered"])
				knocked_down = bool(leg_res["knocked_down"])

	return {
		"damage_applied": final_damage,
		"killed": killed,
		"hit_zone": hit_zone,
		"dismembered": dismembered,
		"knocked_down": knocked_down,
		"headshot": hit_zone == HitZone.HEAD,
	}


static func apply_damage(
	rec: MutantRecord,
	amount: float,
	source_id: StringName,
	hit_pos: Vector3 = Vector3.ZERO,
	unalerted_bonus_mult: float = 1.0
) -> bool:
	if rec == null or rec.is_dead or amount <= 0.0:
		return false

	var effective_amount: float = amount
	if unalerted_bonus_mult > 1.0 and not rec.is_alerted():
		effective_amount *= unalerted_bonus_mult

	rec.hp = maxf(0.0, rec.hp - effective_amount)
	if rec.hp <= 0.0:
		mark_dead(rec)
		return true

	# Al recibir daño, se alerta hacia el origen del ataque si puede detectar
	if MutantStateMachine.can_detect(rec.ai_state):
		if not EntityTags.is_environment_source(source_id):
			rec.target_id = source_id
		if hit_pos != Vector3.ZERO:
			rec.investigate_pos = hit_pos
			rec.investigate_timer = 8.0
		rec.alert_timer = 8.0
		if rec.ai_state == MutantStateMachine.AiState.IDLE or rec.ai_state == MutantStateMachine.AiState.WANDER:
			rec.ai_state = MutantStateMachine.AiState.INVESTIGATE
	return false


static func apply_melee_outcome(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	dismembered: bool,
	knocked_down: bool,
	instant_kill: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	## Aplica desmembramiento (queda lento arrastrándose), derribo (cae y luego se levanta) o muerte instantánea.
	if rec == null or rec.is_dead:
		return {"changed": false, "dismembered": false, "knocked_down": false, "killed": false}

	if instant_kill:
		if arch.instant_kill_resistance <= 0.0 or rng.randf() >= arch.instant_kill_resistance:
			rec.hp = 0.0
			mark_dead(rec)
			return {"changed": true, "dismembered": dismembered, "knocked_down": false, "killed": true}

	var applied_dismember: bool = false
	var applied_knockdown: bool = false

	if dismembered and not rec.is_dismembered:
		if arch.dismember_resistance <= 0.0 or rng.randf() >= arch.dismember_resistance:
			rec.is_dismembered = true
			applied_dismember = true

	if knocked_down:
		if arch.knockdown_resistance <= 0.0 or rng.randf() >= arch.knockdown_resistance:
			var was_vaulting: bool = MutantStateMachine.is_in_air_crossing(rec.ai_state)
			MutantVaultLogic.cancel_vault(rec)
			if was_vaulting:
				rec.position.y = minf(rec.position.y, maxf(rec.traversal.start.y, rec.traversal.end.y))
			rec.ai_state = MutantStateMachine.AiState.KNOCKED_DOWN
			rec.state_timer = arch.knockdown_duration
			rec.attack_pending = false
			rec.desired_velocity = Vector3.ZERO
			applied_knockdown = true

	return {
		"changed": applied_dismember or applied_knockdown,
		"dismembered": applied_dismember,
		"knocked_down": applied_knockdown,
		"killed": false,
	}


static func apply_knockback(
	rec: MutantRecord,
	arch: MutantArchetypeData,
	direction: Vector3,
	strength: float
) -> void:
	if rec == null or rec.is_dead or strength <= 0.0:
		return
	var flat_dir: Vector3 = MathUtils.flat_direction(direction)
	if flat_dir.length_squared() < 0.001:
		return
	var resist_scale: float = clampf(1.0 - arch.knockdown_resistance * 0.65, 0.2, 1.0)
	rec.knockback_velocity += flat_dir * (strength * resist_scale)


static func find_mid_ray_hit(
	records: Dictionary,
	archetypes: Dictionary,
	ray_origin: Vector3,
	ray_dir: Vector3,
	max_range: float,
	excluded_mutant_ids: Array[StringName] = []
) -> Dictionary:
	## Permite impactar mutados en nivel MID (sin collider físico) con armas de largo alcance.
	var best_dist: float = max_range
	var best_id: StringName = &""
	var best_pos: Vector3 = Vector3.ZERO
	var dir_n: Vector3 = ray_dir.normalized()
	var fallback_arch: MutantArchetypeData = (archetypes.values()[0] as MutantArchetypeData) if not archetypes.is_empty() else MutantArchetypeData.new()

	for rec_var: Variant in records.values():
		var rec := rec_var as MutantRecord
		if rec == null or rec.is_dead or rec.lod_tier != SimLod.Tier.MID:
			continue
		if not excluded_mutant_ids.is_empty() and excluded_mutant_ids.has(rec.mutant_id):
			continue
		var arch: MutantArchetypeData = (archetypes[rec.archetype_id] as MutantArchetypeData) if archetypes.has(rec.archetype_id) else fallback_arch
		var min_y: float = rec.position.y + arch.body_height * 0.18
		var max_y: float = rec.position.y + arch.body_height * (0.50 if rec.is_dismembered else 0.95)
		var center_y: float = arch.body_height * (0.28 if rec.is_dismembered else 0.52)
		var center: Vector3 = rec.position + Vector3(0.0, center_y, 0.0)
		var to_center: Vector3 = center - ray_origin
		var proj: float = to_center.dot(dir_n)
		if proj < 0.0 or proj > best_dist:
			continue
		var closest_pt: Vector3 = ray_origin + dir_n * proj
		var clamped_center := Vector3(rec.position.x, clampf(closest_pt.y, min_y, max_y), rec.position.z)
		var hit_radius: float = arch.body_radius * 1.45
		if closest_pt.distance_squared_to(clamped_center) <= hit_radius * hit_radius:
			best_dist = proj
			best_id = rec.mutant_id
			best_pos = closest_pt

	if best_id == &"":
		return {}
	return {"mutant_id": best_id, "position": best_pos, "distance": best_dist}


static func mark_dead(rec: MutantRecord) -> void:
	var was_vaulting: bool = MutantStateMachine.is_in_air_crossing(rec.ai_state)
	MutantVaultLogic.cancel_vault(rec)
	if was_vaulting and rec.lod_tier != SimLod.Tier.NEAR:
		rec.position.y = minf(rec.position.y, maxf(rec.traversal.start.y, rec.traversal.end.y))
	rec.is_dead = true
	rec.ai_state = MutantStateMachine.AiState.DEAD
	rec.desired_velocity = Vector3.ZERO
	rec.knockback_velocity = Vector3.ZERO
	rec.attack_pending = false
	rec.dead_cleanup_timer = 0.0
