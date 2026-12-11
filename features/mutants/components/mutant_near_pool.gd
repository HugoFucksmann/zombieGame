class_name MutantNearPool
extends Node3D

## Pool de actores físicos `MutantActor3D` para el nivel NEAR y limpieza de registros muertos.

const PREWARM_ACTORS_PER_FRAME: int = 3

var free_actors: Array[MutantActor3D] = []
var active_actors: Dictionary = {} # mutant_id -> MutantActor3D
var _pending_prewarm: Array[Dictionary] = [] # {"actor": MutantActor3D, "path": String, "clip_profile": StringName}


## Altura del suelo para registros sin cuerpo físico (el mundo es plano; ver `WorldChunkLayoutLogic.sample_ground_y`).
const SIM_GROUND_Y: float = 0.0


func prewarm(count: int, variant_specs: Array[Dictionary] = []) -> void:
	_pending_prewarm.clear()
	for i: int in count:
		var actor := MutantActor3D.new()
		actor.name = "MutantPool_%02d" % i
		add_child(actor)
		free_actors.append(actor)
		if not variant_specs.is_empty():
			var spec: Dictionary = variant_specs[i % variant_specs.size()]
			var path: String = str(spec.get("path", ""))
			if not path.is_empty():
				var profile: StringName = spec.get("clip_profile", &"tank" if bool(spec.get("is_tank", false)) else &"common") as StringName
				_pending_prewarm.append({
					"actor": actor,
					"path": path,
					"clip_profile": profile,
				})


func _process(_delta: float) -> void:
	if _pending_prewarm.is_empty():
		return
	var budget: int = PREWARM_ACTORS_PER_FRAME
	while budget > 0 and not _pending_prewarm.is_empty():
		var item: Dictionary = _pending_prewarm.pop_front()
		var actor := item.get("actor", null) as MutantActor3D
		if actor == null or not is_instance_valid(actor) or actor.is_pooled_active or actor.has_any_skeletal():
			continue
		var profile: StringName = item.get("clip_profile", &"common") as StringName
		actor.prewarm_skeletal_variant(str(item.get("path", "")), profile)
		budget -= 1


func _pop_free_actor_for_variant(model_path: String) -> MutantActor3D:
	if free_actors.is_empty():
		return null
	if not model_path.is_empty():
		for i: int in range(free_actors.size() - 1, -1, -1):
			var candidate: MutantActor3D = free_actors[i]
			if candidate.has_skeletal_variant(model_path):
				free_actors.remove_at(i)
				return candidate
		for i: int in range(free_actors.size() - 1, -1, -1):
			var empty_cand: MutantActor3D = free_actors[i]
			if not empty_cand.has_any_skeletal():
				free_actors.remove_at(i)
				return empty_cand
	return free_actors.pop_back()


func sync_with_sim(delta: float, sim: MutantSimLogic, all_variants: Array[MutantVariantData]) -> void:
	# Liberar actores que pasaron a MID/FAR o terminaron su animación de muerte
	for z_id: StringName in active_actors.keys():
		var actor: MutantActor3D = active_actors[z_id] as MutantActor3D
		var rec: MutantRecord = sim.records.get(z_id, null) as MutantRecord
		var should_release: bool = (rec == null)
		if rec != null:
			if rec.is_dead and rec.dead_cleanup_timer >= 2.4:
				should_release = true
			elif not rec.is_dead and rec.lod_tier != SimLod.Tier.NEAR:
				should_release = true
		if should_release:
			if rec != null and not rec.is_dead:
				# La simulación MID/FAR camina en plano: un registro elevado (azotea, andamio) conserva su altura y queda
				# sobre su apoyo (`MutantAiLogic.settle_light_move`); uno a ras de suelo (escombros, rampa baja) se asienta.
				if rec.position.y <= MutantAiLogic.PERCH_MIN_Y:
					rec.position.y = SIM_GROUND_Y
			actor.deactivate()
			active_actors.erase(z_id)
			free_actors.append(actor)

	# Activar nodos para mutados NEAR que aún no tienen cuerpo físico
	for rec: MutantRecord in sim.records.values():
		if rec.is_dead or rec.lod_tier != SimLod.Tier.NEAR:
			continue
		if active_actors.has(rec.mutant_id):
			continue
		if free_actors.is_empty():
			reclaim_oldest_dead(sim)
		if free_actors.is_empty():
			# Red de seguridad: si todos los actores del pool están ocupados por mutados vivos,
			# degradamos el excedente a MID para que siga renderizándose y pueda recibir impactos.
			rec.lod_tier = SimLod.Tier.MID
			rec.last_sensor = {}
			continue
		var arch: MutantArchetypeData = sim.get_archetype(rec.archetype_id)
		var v_idx: int = posmod(rec.variant_index, all_variants.size()) if not all_variants.is_empty() else 0
		var variant: MutantVariantData = all_variants[v_idx] if not all_variants.is_empty() else MutantVariantData.new()
		var actor: MutantActor3D = _pop_free_actor_for_variant(variant.model_path)
		actor.activate(rec, arch, variant)
		active_actors[rec.mutant_id] = actor

	for actor: MutantActor3D in active_actors.values():
		actor.step_physics(delta)


func reclaim_oldest_dead(sim: MutantSimLogic) -> void:
	var best_id: StringName = &""
	var best_timer: float = -1.0
	for z_id: StringName in active_actors.keys():
		var rec: MutantRecord = sim.records.get(z_id, null) as MutantRecord
		if rec == null or rec.is_dead:
			var t: float = rec.dead_cleanup_timer if rec != null else INF
			if t > best_timer:
				best_timer = t
				best_id = z_id
	if best_id != &"":
		var actor: MutantActor3D = active_actors[best_id] as MutantActor3D
		active_actors.erase(best_id)
		if actor != null:
			actor.deactivate()
			free_actors.append(actor)


func cleanup_dead_records(sim: MutantSimLogic) -> void:
	var to_remove: Array[StringName] = []
	for z_id: StringName in sim.records.keys():
		var rec: MutantRecord = sim.records[z_id] as MutantRecord
		if rec.is_dead and rec.dead_cleanup_timer >= 2.8 and not active_actors.has(z_id):
			to_remove.append(z_id)
	for z_id: StringName in to_remove:
		sim.remove_mutant(z_id)


func trigger_hit_flash(mutant_id: StringName) -> void:
	if active_actors.has(mutant_id):
		(active_actors[mutant_id] as MutantActor3D).trigger_hit_flash()


func release_all() -> void:
	for z_id: StringName in active_actors.keys():
		var actor: MutantActor3D = active_actors[z_id] as MutantActor3D
		if actor != null:
			actor.deactivate()
			free_actors.append(actor)
	active_actors.clear()
