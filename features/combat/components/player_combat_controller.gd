class_name PlayerCombatController
extends CharacterBody3D

## Controlador modular del superviviente activo:
## - Por defecto: exploración 3.ª persona cercana, clic izquierdo pega melee.
## - Al mantener clic derecho: equipa/alza el arma de fuego, zoom sobre el hombro y mira según arma.
## - Aplica los stats y bonificaciones del personaje activo recibidos vía EventBus.

@export var ranged_weapons: Array[RangedWeaponData] = []
@export var melee_weapons: Array[MeleeWeaponData] = []
@export var base_walk_speed: float = 5.2
@export var base_sprint_speed: float = 8.0
@export var base_aim_walk_speed: float = 3.2
@export var acceleration: float = 16.0
@export var gravity_strength: float = 24.0

var entity_id: StringName = &"player_00001"
var health_component: HealthComponent
var stamina: StaminaLogic = StaminaLogic.new(100.0)
var melee_slots: Array[MeleeWeaponLogic] = []
var active_melee_index: int = 0
var weapon_slots: Array[RangedWeaponLogic] = []
var active_slot_index: int = 0

var _move_speed_mult: float = 1.0
var _melee_damage_mult: float = 1.0
var _ranged_damage_mult: float = 1.0
var _reload_speed_mult: float = 1.0
var _spread_mult: float = 1.0
var _dismember_bonus: float = 0.0
var _knockdown_bonus: float = 0.0
var _instant_kill_bonus: float = 0.0

var _camera_rig: CombatCameraRig
var _visual_root: Node3D
var _body_mat: StandardMaterial3D
var _melee_hand_mesh: MeshInstance3D
var _ranged_hand_mesh: MeshInstance3D
var _ranged_back_mesh: MeshInstance3D
var _muzzle_marker: Marker3D

var _is_aiming: bool = false
var _melee_anim_timer: float = 0.0
var _sprint_noise_timer: float = 0.0
var _melee_shape: SphereShape3D
var _char_vitals: Dictionary = {} # char_id -> {"hp": float, "stamina": float}
var _stats_cache_by_char: Dictionary = {} # char_id -> Dictionary
var _active_initialized_char_id: StringName = &""


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 2
	collision_mask = 1 | 4

	_load_default_weapons()

	health_component = HealthComponent.new()
	health_component.name = "HealthComponent"
	health_component.entity_id = entity_id
	health_component.max_hp = 100.0
	health_component.entity_type = &"player"
	add_child(health_component)

	_build_visuals_and_collision()

	_camera_rig = CombatCameraRig.new()
	_camera_rig.name = "CombatCameraRig"
	add_child(_camera_rig)
	_camera_rig.set_weapon_profile(_active_weapon().data)

	_melee_shape = SphereShape3D.new()
	_melee_shape.radius = _active_melee().data.attack_range

	EventBus.character_switched.connect(_on_character_switched)
	EventBus.character_effective_stats_updated.connect(_on_character_stats_updated)
	EventBus.character_died_permanently.connect(_on_character_died_permanently)

	_sync_equipped_visuals()
	_emit_hud_snapshot()


func _load_default_weapons() -> void:
	if melee_weapons.is_empty():
		melee_weapons = [
			load("res://data/weapons/crowbar.tres") as MeleeWeaponData,
			load("res://data/weapons/combat_knife.tres") as MeleeWeaponData,
			load("res://data/weapons/spiked_bat.tres") as MeleeWeaponData,
			load("res://data/weapons/machete.tres") as MeleeWeaponData,
			load("res://data/weapons/fire_axe.tres") as MeleeWeaponData,
		]
	melee_slots.clear()
	for mdata: MeleeWeaponData in melee_weapons:
		if mdata != null:
			melee_slots.append(MeleeWeaponLogic.new(mdata))
	if melee_slots.is_empty():
		melee_slots.append(MeleeWeaponLogic.new(MeleeWeaponData.new()))

	if ranged_weapons.is_empty():
		ranged_weapons = [
			load("res://data/weapons/shotgun.tres") as RangedWeaponData,
			load("res://data/weapons/sniper.tres") as RangedWeaponData,
			load("res://data/weapons/pistol.tres") as RangedWeaponData,
			load("res://data/weapons/crossbow.tres") as RangedWeaponData,
			load("res://data/weapons/assault_rifle.tres") as RangedWeaponData,
			load("res://data/weapons/smg.tres") as RangedWeaponData,
		]
	weapon_slots.clear()
	for wdata: RangedWeaponData in ranged_weapons:
		if wdata != null:
			weapon_slots.append(RangedWeaponLogic.new(wdata))
	if weapon_slots.is_empty():
		weapon_slots.append(RangedWeaponLogic.new(RangedWeaponData.new()))


func _build_visuals_and_collision() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var body := MeshInstance3D.new()
	var body_cap := CapsuleMesh.new()
	body_cap.radius = 0.32
	body_cap.height = 1.42
	body.mesh = body_cap
	body.position = Vector3(0.0, 0.80, 0.0)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.24, 0.33, 0.42, 1.0)
	_body_mat.roughness = 0.86
	body.material_override = _body_mat
	_visual_root.add_child(body)

	var head := MeshInstance3D.new()
	var head_box := BoxMesh.new()
	head_box.size = Vector3(0.34, 0.34, 0.34)
	head.mesh = head_box
	head.position = Vector3(0.0, 1.62, 0.0)
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.84, 0.72, 0.60, 1.0)
	head.material_override = skin_mat
	_visual_root.add_child(head)

	var visor := MeshInstance3D.new()
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(0.26, 0.09, 0.07)
	visor.mesh = visor_box
	visor.position = Vector3(0.0, 1.65, -0.17)
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.16, 0.20, 1.0)
	visor.material_override = dark_mat
	_visual_root.add_child(visor)

	_melee_hand_mesh = MeshInstance3D.new()
	var melee_box := BoxMesh.new()
	melee_box.size = Vector3(0.08, 0.08, 0.76)
	_melee_hand_mesh.mesh = melee_box
	_melee_hand_mesh.position = Vector3(0.36, 1.02, -0.24)
	_melee_hand_mesh.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	var melee_mat := StandardMaterial3D.new()
	melee_mat.albedo_color = Color(0.62, 0.22, 0.18, 1.0)
	melee_mat.metallic = 0.65
	_melee_hand_mesh.material_override = melee_mat
	_visual_root.add_child(_melee_hand_mesh)

	_ranged_back_mesh = MeshInstance3D.new()
	var gun_box := BoxMesh.new()
	gun_box.size = Vector3(0.09, 0.14, 0.72)
	_ranged_back_mesh.mesh = gun_box
	_ranged_back_mesh.position = Vector3(0.05, 1.12, 0.28)
	_ranged_back_mesh.rotation_degrees = Vector3(0.0, 0.0, -32.0)
	_ranged_back_mesh.material_override = dark_mat
	_visual_root.add_child(_ranged_back_mesh)

	_ranged_hand_mesh = MeshInstance3D.new()
	_ranged_hand_mesh.mesh = gun_box
	_ranged_hand_mesh.position = Vector3(0.32, 1.24, -0.36)
	_ranged_hand_mesh.material_override = dark_mat
	_visual_root.add_child(_ranged_hand_mesh)

	_muzzle_marker = Marker3D.new()
	_muzzle_marker.position = Vector3(0.32, 1.26, -0.74)
	_visual_root.add_child(_muzzle_marker)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_camera_rig.add_look_input(motion.relative)


func _physics_process(delta: float) -> void:
	var allow_combat: bool = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var frame: PlayerInputFrame = InputActions.read_local_frame(_camera_rig.yaw, _camera_rig.pitch, allow_combat)
	apply_input_frame(frame, delta)


func apply_input_frame(frame: PlayerInputFrame, delta: float) -> void:
	_handle_weapon_switch(frame)

	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	melee.step(delta)
	weapon.step(delta, _reload_speed_mult)

	if frame.reload_pressed and weapon.start_reload():
		_emit_hud_snapshot()

	var wants_aim: bool = frame.aim and not weapon.is_reloading
	if wants_aim != _is_aiming:
		_is_aiming = wants_aim
		_camera_rig.set_aiming(_is_aiming)
		_sync_equipped_visuals()
		EventBus.aim_state_changed.emit(entity_id, _is_aiming, weapon.data.weapon_id, weapon.data.reticle_type)

	_camera_rig.update_rig(delta)

	if _is_aiming:
		if frame.primary_pressed and weapon.current_ammo <= 0 and not weapon.is_reloading:
			weapon.start_reload()
		elif weapon.try_fire(frame.primary_pressed, frame.primary_held):
			_execute_ranged_shot(weapon)
	else:
		if frame.primary_pressed:
			_execute_melee_attack(melee)

	var cam_fwd: Vector3 = _camera_rig.get_forward_flat()
	var cam_right: Vector3 = _camera_rig.get_right_flat()
	var wish_dir: Vector3 = cam_right * frame.move_axes.x - cam_fwd * frame.move_axes.y
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	var trying_sprint: bool = frame.sprint and not _is_aiming and wish_dir.length_squared() > 0.01
	var can_sprint: bool = stamina.step(delta, trying_sprint)
	if can_sprint:
		_sprint_noise_timer -= delta
		if _sprint_noise_timer <= 0.0:
			_sprint_noise_timer = 0.45
			EventBus.noise_emitted.emit(global_position, 11.0, entity_id, &"footstep")
	else:
		_sprint_noise_timer = 0.0

	var target_speed: float = base_walk_speed * _move_speed_mult
	if _is_aiming:
		target_speed = base_aim_walk_speed * _move_speed_mult
	elif can_sprint:
		target_speed = base_sprint_speed * _move_speed_mult

	var target_vel: Vector3 = wish_dir * target_speed
	velocity.x = MathUtils.damp_float(velocity.x, target_vel.x, acceleration, delta)
	velocity.z = MathUtils.damp_float(velocity.z, target_vel.z, acceleration, delta)
	if not is_on_floor():
		velocity.y -= gravity_strength * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	if _is_aiming:
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, frame.look_yaw, 18.0, delta)
	elif wish_dir.length_squared() > 0.02:
		var move_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
		_visual_root.rotation.y = MathUtils.damp_angle(_visual_root.rotation.y, move_yaw, 12.0, delta)

	if _melee_anim_timer > 0.0:
		_melee_anim_timer = maxf(0.0, _melee_anim_timer - delta)
		var t: float = _melee_anim_timer / 0.18
		_melee_hand_mesh.rotation_degrees.x = lerpf(-28.0, -105.0, sin(t * PI))
	else:
		_melee_hand_mesh.rotation_degrees.x = -28.0

	_emit_hud_snapshot()


func _handle_weapon_switch(frame: PlayerInputFrame) -> void:
	if frame.melee_cycle_pressed and melee_slots.size() > 1:
		active_melee_index = posmod(active_melee_index + 1, melee_slots.size())
		_melee_shape.radius = _active_melee().data.attack_range

	var new_index: int = active_slot_index
	if frame.weapon_slot_requested >= 0 and frame.weapon_slot_requested < weapon_slots.size():
		new_index = frame.weapon_slot_requested
	elif frame.weapon_cycle_delta != 0 and weapon_slots.size() > 1:
		new_index = posmod(active_slot_index + frame.weapon_cycle_delta, weapon_slots.size())

	if new_index == active_slot_index:
		return

	_active_weapon().cancel_reload()
	active_slot_index = new_index
	var active: RangedWeaponLogic = _active_weapon()
	_camera_rig.set_weapon_profile(active.data)
	if _is_aiming:
		EventBus.aim_state_changed.emit(entity_id, true, active.data.weapon_id, active.data.reticle_type)


func _execute_melee_attack(melee: MeleeWeaponLogic) -> void:
	if not melee.try_swing(stamina):
		return

	_melee_anim_timer = 0.18
	var atk_forward: Vector3 = -_visual_root.global_basis.z
	var atk_origin: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)

	MeleeSlashVfx.spawn(get_tree().current_scene, global_position, _visual_root.rotation.y, melee.data.attack_range)
	EventBus.melee_attack_performed.emit(entity_id, atk_origin, atk_forward, melee.data.weapon_id)
	EventBus.noise_emitted.emit(global_position, 5.5, entity_id, &"melee")

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _melee_shape
	params.transform = Transform3D(Basis.IDENTITY, atk_origin)
	params.exclude = [get_rid()]
	params.collision_mask = 4 | 8

	var hits: Array[Dictionary] = space_state.intersect_shape(params, 12)
	for hit_entry: Dictionary in hits:
		var collider: Object = hit_entry["collider"]
		if collider == null or not collider.has_meta(&"entity_id"):
			continue
		var target_node: Node3D = collider as Node3D
		if target_node == null:
			continue
		if not melee.is_target_in_arc(global_position, atk_forward, target_node.global_position):
			continue

		var target_id: StringName = collider.get_meta(&"entity_id")
		var outcomes: Dictionary = melee.roll_special_outcomes(_dismember_bonus, _knockdown_bonus, _instant_kill_bonus)
		var hit_pos: Vector3 = target_node.global_position + Vector3(0.0, 1.0, 0.0)
		var dmg: float = 99999.0 if outcomes["instant_kill"] else (melee.data.damage * _melee_damage_mult)

		EventBus.melee_outcome_triggered.emit(
			target_id,
			outcomes["dismembered"],
			outcomes["knocked_down"],
			outcomes["instant_kill"],
			hit_pos
		)
		EventBus.damage_requested.emit(target_id, dmg, entity_id, hit_pos, true)


func _execute_ranged_shot(weapon: RangedWeaponLogic) -> void:
	_camera_rig.add_recoil(weapon.data.recoil_kick)
	EventBus.noise_emitted.emit(global_position, weapon.data.noise_radius, entity_id, &"gunshot")

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var muzzle_pos: Vector3 = _muzzle_marker.global_position
	var spread_rad: float = weapon.get_spread_rad(_spread_mult)
	var shot_damage: float = weapon.data.damage * _ranged_damage_mult

	for _p: int in weapon.data.pellets:
		var ray_info: Dictionary = _camera_rig.get_aim_ray(spread_rad)
		var ray_origin: Vector3 = ray_info["origin"]
		var ray_dir: Vector3 = ray_info["direction"]
		var ray_end: Vector3 = ray_origin + ray_dir * weapon.data.max_range

		var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
		query.exclude = [get_rid()]
		query.collision_mask = 1 | 4 | 8
		var hit: Dictionary = space_state.intersect_ray(query)

		var impact_pos: Vector3 = ray_end
		var hit_any: bool = false
		if not hit.is_empty():
			impact_pos = hit["position"]
			hit_any = true
			var collider: Object = hit["collider"]
			if collider != null and collider.has_meta(&"entity_id"):
				var target_id: StringName = collider.get_meta(&"entity_id")
				EventBus.damage_requested.emit(target_id, shot_damage, entity_id, impact_pos, false)

		ShotTracer.spawn(get_tree().current_scene, muzzle_pos, impact_pos, hit_any)
		EventBus.shot_fired.emit(entity_id, ray_origin, ray_dir, weapon.data.weapon_id, weapon.data.max_range, shot_damage)


func _on_character_switched(new_active_id: StringName, previous_active_id: StringName) -> void:
	if previous_active_id != &"" and not health_component.logic.is_dead:
		_char_vitals[previous_active_id] = {
			"hp": health_component.logic.current_hp,
			"stamina": stamina.current_stamina,
		}

	entity_id = new_active_id
	set_meta(&"entity_id", entity_id)
	health_component.entity_id = entity_id
	health_component.logic.is_dead = false
	if _stats_cache_by_char.has(entity_id):
		_on_character_stats_updated(entity_id, _stats_cache_by_char[entity_id])


func _on_character_died_permanently(dead_id: StringName, _community_id: StringName) -> void:
	_char_vitals.erase(dead_id)
	_stats_cache_by_char.erase(dead_id)


func _on_character_stats_updated(char_id: StringName, stats: Dictionary) -> void:
	_stats_cache_by_char[char_id] = stats
	if char_id != entity_id:
		return

	var old_max_hp: float = health_component.logic.max_hp
	var new_max_hp: float = float(stats.get("max_hp", 100.0))
	var new_max_stam: float = float(stats.get("max_stamina", 100.0))
	health_component.logic.max_hp = new_max_hp
	health_component.logic.is_dead = false
	stamina.max_stamina = new_max_stam
	stamina.regen_rate = float(stats.get("stamina_regen", 22.0))

	if _active_initialized_char_id != char_id:
		_active_initialized_char_id = char_id
		if _char_vitals.has(char_id):
			var saved: Dictionary = _char_vitals[char_id]
			health_component.logic.current_hp = clampf(float(saved.get("hp", new_max_hp)), 1.0, new_max_hp)
			stamina.current_stamina = clampf(float(saved.get("stamina", new_max_stam)), 0.0, new_max_stam)
		else:
			health_component.logic.current_hp = new_max_hp
			stamina.current_stamina = new_max_stam
	else:
		var hp_delta: float = maxf(0.0, new_max_hp - old_max_hp)
		health_component.logic.current_hp = clampf(health_component.logic.current_hp + hp_delta, 1.0, new_max_hp)
		stamina.current_stamina = clampf(stamina.current_stamina, 0.0, new_max_stam)

	_char_vitals[char_id] = {
		"hp": health_component.logic.current_hp,
		"stamina": stamina.current_stamina,
	}

	_move_speed_mult = float(stats.get("move_speed_mult", 1.0))
	_melee_damage_mult = float(stats.get("melee_damage_mult", 1.0))
	_ranged_damage_mult = float(stats.get("ranged_damage_mult", 1.0))
	_reload_speed_mult = float(stats.get("reload_speed_mult", 1.0))
	_spread_mult = float(stats.get("spread_mult", 1.0))
	_dismember_bonus = float(stats.get("dismember_bonus", 0.0))
	_knockdown_bonus = float(stats.get("knockdown_bonus", 0.0))
	_instant_kill_bonus = float(stats.get("instant_kill_bonus", 0.0))

	if stats.has("tint_color") and _body_mat != null:
		_body_mat.albedo_color = stats["tint_color"]

	if stats.has("preferred_weapon_id"):
		_select_ranged_by_id(stats["preferred_weapon_id"])
	if stats.has("starting_melee_id"):
		_select_melee_by_id(stats["starting_melee_id"])


func _select_ranged_by_id(w_id: StringName) -> void:
	for i: int in weapon_slots.size():
		if weapon_slots[i].data.weapon_id == w_id:
			active_slot_index = i
			_camera_rig.set_weapon_profile(weapon_slots[i].data)
			return


func _select_melee_by_id(m_id: StringName) -> void:
	for i: int in melee_slots.size():
		if melee_slots[i].data.weapon_id == m_id:
			active_melee_index = i
			_melee_shape.radius = melee_slots[i].data.attack_range
			return


func _sync_equipped_visuals() -> void:
	_ranged_hand_mesh.visible = _is_aiming
	_ranged_back_mesh.visible = not _is_aiming
	_melee_hand_mesh.visible = not _is_aiming


func _active_weapon() -> RangedWeaponLogic:
	return weapon_slots[active_slot_index]


func _active_melee() -> MeleeWeaponLogic:
	return melee_slots[active_melee_index]


func _emit_hud_snapshot() -> void:
	var weapon: RangedWeaponLogic = _active_weapon()
	var melee: MeleeWeaponLogic = _active_melee()
	EventBus.combat_hud_updated.emit(
		entity_id,
		health_component.logic.current_hp,
		health_component.logic.max_hp,
		stamina.current_stamina,
		stamina.max_stamina,
		weapon.current_ammo,
		weapon.data.magazine_size,
		weapon.is_reloading,
		_is_aiming,
		weapon.data.reticle_type,
		weapon.data.display_name,
		melee.data.display_name
	)
