extends SceneTree

## Verificación con física real de `ObstacleProbeUtils` (no entra en run_tests.gd porque necesita frames de física):
##   godot --headless --script res://tests/physics/obstacle_probe_check.gd

var _fails: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var root_node := Node3D.new()
	root.add_child(root_node)

	_add_box(root_node, Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0), &"", &"") # suelo
	# Cada obstáculo a lo largo de X, sondeado desde z=+2 mirando hacia -Z
	_add_box(root_node, Vector3(0.0, 0.48, 0.0), Vector3(3.0, 0.96, 0.28), EntityTags.GROUP_CLIMBABLE_OBSTACLE, EntityTags.OBSTACLE_KIND_FENCE)
	_add_box(root_node, Vector3(6.0, 0.9, 0.0), Vector3(3.0, 1.8, 0.28), EntityTags.GROUP_CLIMBABLE_OBSTACLE, EntityTags.OBSTACLE_KIND_BARRICADE)
	_add_box(root_node, Vector3(12.0, 1.5, 0.0), Vector3(3.0, 3.0, 0.28), EntityTags.GROUP_CLIMBABLE_OBSTACLE, EntityTags.OBSTACLE_KIND_FENCE)
	_add_box(root_node, Vector3(18.0, 0.9, 0.0), Vector3(3.0, 1.8, 0.3), &"", EntityTags.OBSTACLE_KIND_WALL)
	_add_box(root_node, Vector3(24.0, 0.48, 0.0), Vector3(3.0, 0.96, 0.28), EntityTags.GROUP_VAULTABLE_OBSTACLE, &"") # legado
	_add_box(root_node, Vector3(30.0, 0.24, 0.0), Vector3(3.0, 0.48, 0.45), EntityTags.GROUP_CLIMBABLE_OBSTACLE, EntityTags.OBSTACLE_KIND_BARRICADE) # muro bajo del perímetro

	_add_box(root_node, Vector3(100.0, 0.48, 0.0), Vector3(30.0, 0.96, 0.28), EntityTags.GROUP_CLIMBABLE_OBSTACLE, EntityTags.OBSTACLE_KIND_FENCE) # valla larga

	await physics_frame
	await physics_frame

	var space: PhysicsDirectSpaceState3D = root_node.get_world_3d().direct_space_state
	var fwd := Vector3(0.0, 0.0, -1.0)

	var low: Dictionary = _probe(space, 0.0, fwd)
	_check(bool(low["center_blocked"]) and bool(low["climbable"]), "valla baja: bloqueada y climbable")
	_check(absf(float(low["barrier_height"]) - 0.96) < 0.05, "valla baja: altura medida ~0.96 (got %.3f)" % float(low["barrier_height"]))
	_check(bool(low["is_vaultable"]), "valla baja: is_vaultable (compatibilidad)")
	_check(bool(low["vault_landing_ok"]) and bool(low["landing_free"]), "valla baja: aterrizaje válido y libre")
	_check(low["obstacle_kind"] == EntityTags.OBSTACLE_KIND_FENCE, "valla baja: tipo fence")

	var high: Dictionary = _probe(space, 6.0, fwd)
	_check(bool(high["climbable"]) and absf(float(high["barrier_height"]) - 1.8) < 0.05, "barricada alta: altura medida ~1.8 (got %.3f)" % float(high["barrier_height"]))
	_check(not bool(high["is_vaultable"]), "barricada alta: is_vaultable es false (borde sobre el pecho)")
	_check(bool(high["vault_landing_ok"]), "barricada alta: aterrizaje medido desde el borde real")
	_check(high["obstacle_kind"] == EntityTags.OBSTACLE_KIND_BARRICADE, "barricada alta: tipo barricade")

	var tall: Dictionary = _probe(space, 12.0, fwd)
	_check(bool(tall["climbable"]) and float(tall["barrier_height"]) >= ObstacleProbeUtils.TOO_TALL_HEIGHT, "obstáculo de 3 m: demasiado alto")
	_check(not bool(tall["is_vaultable"]) and not bool(tall["vault_landing_ok"]), "obstáculo de 3 m: no superable")

	var wall: Dictionary = _probe(space, 18.0, fwd)
	_check(bool(wall["center_blocked"]) and not bool(wall["climbable"]), "muro liso: bloquea y no es climbable")
	_check(float(wall["barrier_height"]) < 0.0 and wall["obstacle_kind"] == EntityTags.OBSTACLE_KIND_WALL, "muro liso: sin altura de escalada, tipo wall")

	var legacy: Dictionary = _probe(space, 24.0, fwd)
	_check(bool(legacy["climbable"]) and bool(legacy["is_vaultable"]), "grupo legado vaultable se trata como climbable")

	# Muro bajo de 0,48 m: el rayo legado a 0,55 m pasaba por encima; el calibrado por defecto (0,30 m) lo detecta
	var low_old: Dictionary = ObstacleProbeUtils.probe_forward_and_vault(space, Vector3(30.0, 0.0, 1.0), fwd, [], ObstacleProbeUtils.DEFAULT_PROBE_DIST, ObstacleProbeUtils.DEFAULT_WHISKER_RAD, 0.55)
	_check(not bool(low_old["center_blocked"]), "muro de 0.48 m: un rayo a 0.55 m no lo ve")
	var low_new: Dictionary = ObstacleProbeUtils.probe_forward_and_vault(space, Vector3(30.0, 0.0, 1.0), fwd, [], ObstacleProbeUtils.DEFAULT_PROBE_DIST, ObstacleProbeUtils.DEFAULT_WHISKER_RAD, ObstacleProbeUtils.DEFAULT_WAIST_Y)
	_check(bool(low_new["center_blocked"]) and bool(low_new["climbable"]), "muro de 0.48 m: el sensor calibrado a 0.30 m lo detecta y es climbable")
	_check(absf(float(low_new["barrier_height"]) - 0.48) < 0.05 and bool(low_new["vault_landing_ok"]) and bool(low_new["landing_free"]), "muro de 0.48 m: altura medida y aterrizaje válido")

	var low_comp: Dictionary = CompanionObstacleSensor.probe_environment(space, Vector3(30.0, 0.0, 1.0), fwd, [])
	_check(bool(low_comp["center_blocked"]) and bool(low_comp["climbable"]), "muro de 0.48 m: el sensor de compañeros lo detecta y es climbable")
	_check(bool(low_comp["is_vaultable"]) and bool(low_comp["vault_landing_ok"]) and bool(low_comp["landing_free"]), "muro de 0.48 m: el compañero puede saltarlo")

	# Extensión lateral: una valla de 3 m termina cerca; una de 30 m sigue más allá del máximo medible
	var short_fence: Dictionary = _probe(space, 0.0, fwd, true)
	_check(float(short_fence["extent_left"]) <= 2.0 and float(short_fence["extent_right"]) <= 2.0, "valla de 3 m: extremos cerca (izq %.1f, der %.1f)" % [float(short_fence["extent_left"]), float(short_fence["extent_right"])])
	var long_fence: Dictionary = _probe(space, 100.0, fwd, true)
	_check(float(long_fence["extent_left"]) > ObstacleProbeUtils.EXTENT_MAX and float(long_fence["extent_right"]) > ObstacleProbeUtils.EXTENT_MAX, "valla de 30 m: se prolonga más allá del máximo medible")
	var off_center: Dictionary = _probe(space, 101.0 + 12.0, fwd, true)
	_check(float(off_center["extent_right"]) < float(off_center["extent_left"]), "cerca del extremo derecho: el lado derecho es el corto (der %.1f, izq %.1f)" % [float(off_center["extent_right"]), float(off_center["extent_left"])])

	_check(absf(float(low["hit_distance"]) - 0.86) < 0.1, "valla baja: distancia al obstáculo medida (%.2f)" % float(low["hit_distance"]))
	var far_probe: Dictionary = ObstacleProbeUtils.probe_forward_and_vault(space, Vector3(0.0, 0.0, 4.0), fwd, [], 4.5)
	_check(bool(far_probe["center_blocked"]) and float(far_probe["hit_distance"]) > 3.0, "sonda larga ve la valla desde 3,9 m")

	var no_extent: Dictionary = _probe(space, 0.0, fwd)
	_check(float(no_extent["extent_left"]) < 0.0, "sin measure_extent no se miden extremos (ahorra rayos)")
	var open: Dictionary = _probe(space, -10.0, fwd)
	_check(not bool(open["center_blocked"]) and not bool(open["climbable"]), "sin obstáculo: nada bloqueado")

	print("=== obstacle_probe_check: %s ===" % ("OK" if _fails == 0 else "%d FALLOS" % _fails))
	quit(0 if _fails == 0 else 1)


func _probe(space: PhysicsDirectSpaceState3D, x: float, fwd: Vector3, measure_extent: bool = false) -> Dictionary:
	return ObstacleProbeUtils.probe_forward_and_vault(
		space, Vector3(x, 0.0, 1.0), fwd, [], ObstacleProbeUtils.DEFAULT_PROBE_DIST, ObstacleProbeUtils.DEFAULT_WHISKER_RAD,
		ObstacleProbeUtils.DEFAULT_WAIST_Y, ObstacleProbeUtils.DEFAULT_CHEST_Y, ObstacleProbeUtils.DEFAULT_ENV_MASK, measure_extent
	)


func _add_box(parent: Node3D, pos: Vector3, size_vec: Vector3, group_name: StringName, kind: StringName) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	if group_name != &"":
		body.add_to_group(group_name)
	if kind != &"":
		body.set_meta(EntityTags.META_OBSTACLE_KIND, kind)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_vec
	col.shape = box
	body.add_child(col)
	parent.add_child(body)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   %s" % msg)
	else:
		_fails += 1
		print("  FAIL %s" % msg)
