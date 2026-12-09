class_name CombatTestRange
extends Node3D

## Escena completa de pruebas para el módulo combat/:
## Permite probar movimiento cercano 3.ª persona, golpes melee con clic izquierdo,
## apuntado sobre el hombro con zoom (clic derecho) y miras por tipo de arma (1/2/3 o Tab).


func _ready() -> void:
	InputActions.ensure_registered()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_setup_lighting()
	_setup_arena()

	var player := PlayerCombatController.new()
	player.name = "Player"
	player.position = Vector3(0.0, 0.1, 0.0)
	add_child(player)

	var vfx_service := CombatVfxService.new()
	vfx_service.name = "CombatVfxService"
	add_child(vfx_service)
	vfx_service.bind_player(player)

	var projectile_service := CombatProjectileService.new()
	projectile_service.name = "CombatProjectileService"
	add_child(projectile_service)

	var hud := WeaponReticleHud.new()
	hud.name = "WeaponReticleHud"
	add_child(hud)
	hud.bind_player(player)

	_spawn_target_dummies()


func _setup_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.34, 0.44, 1.0)
	sky_mat.sky_horizon_color = Color(0.55, 0.59, 0.62, 1.0)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_node.environment = env
	add_child(env_node)


func _setup_arena() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	ground.collision_mask = 0
	add_child(ground)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(140.0, 1.0, 140.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(col)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(140.0, 140.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.25, 0.22, 1.0)
	floor_mat.roughness = 0.95
	floor_mesh.material_override = floor_mat
	ground.add_child(floor_mesh)

	# Muros de cobertura para probar colisión del SpringArm3D y bloqueos de tiro
	var cover_mat := StandardMaterial3D.new()
	cover_mat.albedo_color = Color(0.38, 0.37, 0.35, 1.0)
	cover_mat.roughness = 0.9
	var cover_positions: Array[Vector3] = [
		Vector3(-4.5, 1.25, -6.0),
		Vector3(5.0, 1.25, -10.0),
		Vector3(-7.0, 1.25, -18.0),
		Vector3(0.0, 1.25, -24.0),
	]
	for i: int in cover_positions.size():
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		wall.position = cover_positions[i]
		add_child(wall)

		var w_col := CollisionShape3D.new()
		var w_box := BoxShape3D.new()
		w_box.size = Vector3(3.4, 2.5, 0.7)
		w_col.shape = w_box
		wall.add_child(w_col)

		var w_mesh := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(3.4, 2.5, 0.7)
		w_mesh.mesh = wm
		w_mesh.material_override = cover_mat
		wall.add_child(w_mesh)


func _spawn_target_dummies() -> void:
	# Blancos a distancia de melee, escopeta, media distancia y larga distancia
	var positions: Array[Vector3] = [
		Vector3(-2.0, 0.0, -3.5),
		Vector3(2.2, 0.0, -3.5),
		Vector3(-3.0, 0.0, -11.0),
		Vector3(2.5, 0.0, -13.0),
		Vector3(-1.5, 0.0, -21.0),
		Vector3(4.5, 0.0, -32.0),
		Vector3(-5.0, 0.0, -45.0),
	]
	for i: int in positions.size():
		var dummy := CombatTargetDummy.new()
		dummy.dummy_id = StringName("dummy_%02d" % (i + 1))
		dummy.position = positions[i]
		add_child(dummy)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TOGGLE_MOUSE):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
