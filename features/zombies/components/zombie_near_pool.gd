class_name ZombieNearPool
extends Node3D

## Pool de actores físicos `ZombieActor3D` para el nivel NEAR y limpieza de registros muertos.

var free_actors: Array[ZombieActor3D] = []
var active_actors: Dictionary = {} # zombie_id -> ZombieActor3D


func prewarm(count: int) -> void:
	for i: int in count:
		var actor := ZombieActor3D.new()
		actor.name = "ZombiePool_%02d" % i
		add_child(actor)
		free_actors.append(actor)


func sync_with_sim(delta: float, sim: ZombieSimLogic, all_variants: Array[ZombieVariantData]) -> void:
	# Liberar actores que pasaron a MID/FAR o terminaron su animación de muerte
	for z_id: StringName in active_actors.keys():
		var actor: ZombieActor3D = active_actors[z_id] as ZombieActor3D
		var rec: ZombieRecord = sim.records.get(z_id, null) as ZombieRecord
		var should_release: bool = (rec == null)
		if rec != null:
			if rec.is_dead and rec.dead_cleanup_timer >= 2.4:
				should_release = true
			elif not rec.is_dead and rec.lod_tier != SimLod.Tier.NEAR:
				should_release = true
		if should_release:
			actor.deactivate()
			active_actors.erase(z_id)
			free_actors.append(actor)

	# Activar nodos para zombis NEAR que aún no tienen cuerpo físico
	for rec: ZombieRecord in sim.records.values():
		if rec.is_dead or rec.lod_tier != SimLod.Tier.NEAR:
			continue
		if active_actors.has(rec.zombie_id):
			continue
		if free_actors.is_empty():
			reclaim_oldest_dead(sim)
		if free_actors.is_empty():
			# Red de seguridad: si todos los actores del pool están ocupados por zombis vivos,
			# degradamos el excedente a MID para que siga renderizándose y pueda recibir impactos.
			rec.lod_tier = SimLod.Tier.MID
			rec.last_sensor = {}
			continue
		var actor: ZombieActor3D = free_actors.pop_back()
		var arch: ZombieArchetypeData = sim.get_archetype(rec.archetype_id)
		var v_idx: int = posmod(rec.variant_index, all_variants.size()) if not all_variants.is_empty() else 0
		var variant: ZombieVariantData = all_variants[v_idx] if not all_variants.is_empty() else ZombieVariantData.new()
		actor.activate(rec, arch, variant)
		active_actors[rec.zombie_id] = actor

	for actor: ZombieActor3D in active_actors.values():
		actor.step_physics(delta)


func reclaim_oldest_dead(sim: ZombieSimLogic) -> void:
	var best_id: StringName = &""
	var best_timer: float = -1.0
	for z_id: StringName in active_actors.keys():
		var rec: ZombieRecord = sim.records.get(z_id, null) as ZombieRecord
		if rec == null or rec.is_dead:
			var t: float = rec.dead_cleanup_timer if rec != null else INF
			if t > best_timer:
				best_timer = t
				best_id = z_id
	if best_id != &"":
		var actor: ZombieActor3D = active_actors[best_id] as ZombieActor3D
		active_actors.erase(best_id)
		if actor != null:
			actor.deactivate()
			free_actors.append(actor)


func cleanup_dead_records(sim: ZombieSimLogic) -> void:
	var to_remove: Array[StringName] = []
	for z_id: StringName in sim.records.keys():
		var rec: ZombieRecord = sim.records[z_id] as ZombieRecord
		if rec.is_dead and rec.dead_cleanup_timer >= 2.8 and not active_actors.has(z_id):
			to_remove.append(z_id)
	for z_id: StringName in to_remove:
		sim.remove_zombie(z_id)


func trigger_hit_flash(zombie_id: StringName) -> void:
	if active_actors.has(zombie_id):
		(active_actors[zombie_id] as ZombieActor3D).trigger_hit_flash()


func release_all() -> void:
	for z_id: StringName in active_actors.keys():
		var actor: ZombieActor3D = active_actors[z_id] as ZombieActor3D
		if actor != null:
			actor.deactivate()
			free_actors.append(actor)
	active_actors.clear()
