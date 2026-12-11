class_name TestAnimationClips
extends TestCaseBase

## Selección de clips (jugador y mutados) y existencia de los clips referenciados en las librerías `assets/animations/libs`.


func run() -> void:
	_test_direction_sectors()
	_test_gait_and_idle()
	_test_dodge_direction()
	_test_death_clips()
	_test_torso_lean_correction()
	_test_melee_swing_pose()
	_test_aim_pitch()
	_test_mutant_clip_keys()
	_test_referenced_clips_exist()


func _test_direction_sectors() -> void:
	assert_eq(ClipSelectionLogic.direction_suffix(0.0, -3.0), "forward", "forward")
	assert_eq(ClipSelectionLogic.direction_suffix(3.0, 0.0), "right", "right")
	assert_eq(ClipSelectionLogic.direction_suffix(-3.0, 0.0), "left", "left")
	assert_eq(ClipSelectionLogic.direction_suffix(0.0, 3.0), "backward", "backward")
	assert_eq(ClipSelectionLogic.direction_suffix(2.0, -2.0), "forward_right", "forward right")
	assert_eq(ClipSelectionLogic.direction_suffix(-2.0, 2.0), "backward_left", "backward left")


func _test_gait_and_idle() -> void:
	assert_eq(ClipSelectionLogic.gait_name(5.0, true, true, false), "walk_crouching", "crouch wins over sprint")
	assert_eq(ClipSelectionLogic.gait_name(8.0, false, true, false), "sprint", "sprint")
	assert_eq(ClipSelectionLogic.gait_name(5.2, false, false, false), "run", "run at normal speed")
	assert_eq(ClipSelectionLogic.gait_name(5.2, false, false, true), "walk", "aiming walks")
	assert_eq(ClipSelectionLogic.idle_clip(true, true), &"pro_rifle/idle_crouching_aiming", "crouch aim idle")
	assert_eq(ClipSelectionLogic.idle_clip(false, false), &"pro_rifle/idle", "standing idle")
	assert_eq(ClipSelectionLogic.idle_clip(false, true, "pistol"), &"pistol/pistol_aim", "pistol aim idle")
	assert_eq(ClipSelectionLogic.reload_clip("pistol"), &"pistol/pistol_reload", "pistol reload")
	assert_eq(ClipSelectionLogic.reload_clip("rifle"), &"basic_shooter/reloading", "rifle reload")
	assert_eq(ClipSelectionLogic.fire_clip("pistol"), &"pistol/pistol_shoot", "pistol fire")
	assert_eq(ClipSelectionLogic.locomotion_clip(2.0, 0.0, -2.0, true, false, false, "melee"), &"pro_longbow/crouched_walk", "melee crouch walk")


func _test_dodge_direction() -> void:
	assert_eq(ClipSelectionLogic.dodge_clip(0.0, -4.0), &"pro_longbow/standing_dodge_forward", "dodge forward")
	assert_eq(ClipSelectionLogic.dodge_clip(0.0, 4.0), &"pro_longbow/standing_dodge_backward", "dodge back")
	assert_eq(ClipSelectionLogic.dodge_clip(4.0, 0.0), &"pro_longbow/standing_dodge_right", "dodge right")


func _test_death_clips() -> void:
	for stance: String in ["rifle", "pistol", "sniper", "melee", "unarmed"]:
		var clips: Array[StringName] = ClipSelectionLogic.death_clips(stance)
		assert_true(clips.size() >= 3, "%s tiene varias muertes" % stance)
		for c: StringName in clips:
			var parts: PackedStringArray = String(c).split("/")
			var lib: AnimationLibrary = ClipMotionDriver.load_library(parts[0])
			assert_true(lib != null and lib.has_animation(StringName(parts[1])), "existe el clip de muerte %s" % c)
	assert_eq(ClipSelectionLogic.pick_death_clip("rifle", 0), &"pro_rifle/death_from_the_front", "primer clip")
	assert_eq(ClipSelectionLogic.pick_death_clip("rifle", 5), ClipSelectionLogic.pick_death_clip("rifle", 0), "el índice da la vuelta")
	assert_eq(ClipSelectionLogic.pick_death_clip("rifle", -1), ClipSelectionLogic.pick_death_clip("rifle", 4), "índice negativo válido")


func _test_torso_lean_correction() -> void:
	var sk := Skeleton3D.new()
	sk.add_bone("Hips")
	sk.add_bone("Spine")
	sk.set_bone_parent(1, 0)
	sk.add_bone("Head")
	sk.set_bone_parent(2, 1)
	sk.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3.ZERO))
	sk.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)))
	sk.set_bone_rest(2, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.6, 0.4)))  # cabeza 26.6° inclinada hacia +Z
	sk.reset_bone_poses()
	var excess: float = ClipMotionDriver.straighten_torso(sk, 12.0)
	assert_near(excess, 14.6, 0.2, "corrige el exceso sobre el máximo permitido")
	# (se verifica la pose local del hueso: fuera del árbol Godot cachea las poses globales)
	assert_near(rad_to_deg(sk.get_bone_pose(1).basis.get_euler().x), -14.6, 0.3, "Spine rota hacia atrás el exceso")
	assert_near(ClipMotionDriver.straighten_torso(sk, 40.0), 0.0, 0.001, "dentro del máximo no corrige")
	sk.free()


func _test_melee_swing_pose() -> void:
	var node := Node3D.new()
	HumanoidRigBuilder.apply_melee_swing(node, true, 0.0)
	assert_eq(node.rotation_degrees, HumanoidRigBuilder.melee_hold_rotation(true), "sin golpe: pose de reposo")
	HumanoidRigBuilder.apply_melee_swing(node, true, 0.5)
	assert_true(node.rotation_degrees.x > HumanoidRigBuilder.melee_hold_rotation(true).x + 60.0, "a mitad del golpe el arma sube hacia delante")
	HumanoidRigBuilder.apply_melee_swing(node, true, 0.0)
	assert_eq(node.rotation_degrees, HumanoidRigBuilder.melee_hold_rotation(true), "vuelve al reposo")
	node.free()


func _test_aim_pitch() -> void:
	var sk := Skeleton3D.new()
	sk.add_bone("Hips")
	sk.add_bone("Spine")
	sk.set_bone_parent(1, 0)
	sk.add_bone("Chest")
	sk.set_bone_parent(2, 1)
	sk.reset_bone_poses()
	ClipMotionDriver.apply_aim_pitch(sk, 0.0)
	assert_eq(sk.get_bone_pose_rotation(1), Quaternion.IDENTITY, "pitch 0 no toca los huesos")
	ClipMotionDriver.apply_aim_pitch(sk, deg_to_rad(20.0))
	assert_true(absf(sk.get_bone_pose_rotation(1).get_angle()) > 0.05, "pitch rota el tronco")
	sk.free()


func _test_mutant_clip_keys() -> void:
	var rec := MutantRecord.new()
	rec.ai_state = MutantStateMachine.AiState.IDLE
	assert_eq(MutantClipLogic.clip_key(rec, 0.0), "idle", "idle")
	rec.ai_state = MutantStateMachine.AiState.WANDER
	assert_eq(MutantClipLogic.clip_key(rec, 1.0), "walk", "wander walks")
	rec.ai_state = MutantStateMachine.AiState.CHASE
	assert_eq(MutantClipLogic.clip_key(rec, 2.0), "run", "chase runs")
	rec.barrier_pressure_timer = 1.0
	assert_eq(MutantClipLogic.clip_key(rec, 2.0), "press", "pressing against barrier")
	rec.barrier_pressure_timer = 0.0
	rec.is_dismembered = true
	assert_eq(MutantClipLogic.clip_key(rec, 2.0), "crawl", "dismembered crawls")
	rec.is_dead = true
	assert_eq(MutantClipLogic.clip_key(rec, 0.0), "death", "dead wins")

	var crawler_rec := MutantRecord.new()
	crawler_rec.ai_state = MutantStateMachine.AiState.IDLE
	assert_eq(MutantClipLogic.clip_key(crawler_rec, 0.0, &"crawler"), "crawl", "crawler idle stays in crawl pose")
	crawler_rec.ai_state = MutantStateMachine.AiState.WANDER
	assert_eq(MutantClipLogic.clip_key(crawler_rec, 1.4, &"crawler"), "crawl", "crawler wander crawls")
	crawler_rec.ai_state = MutantStateMachine.AiState.CHASE
	assert_eq(MutantClipLogic.clip_key(crawler_rec, 4.0, &"crawler"), "crawl", "crawler chase crawls")
	crawler_rec.ai_state = MutantStateMachine.AiState.ATTACK
	assert_eq(MutantClipLogic.clip_key(crawler_rec, 0.0, &"crawler"), "attack", "crawler attack plays attack")


func _test_referenced_clips_exist() -> void:
	var libs: Dictionary = {}
	for lib: String in ["pro_rifle", "pro_longbow", "basic_shooter", "pistol", "scary_zombie", "creature", "loose", "pro_melee"]:
		var res := ClipMotionDriver.load_library(lib)
		assert_true(res != null, "library %s loads" % lib)
		if res != null:
			libs[lib] = res
	var clips: Array[StringName] = [&"pro_longbow/standing_react_small_from_front", &"pro_longbow/standing_melee_punch", &"basic_shooter/reloading"]
	for gait: String in ["walk", "run", "sprint", "walk_crouching"]:
		for dir: String in ["forward", "forward_left", "forward_right", "left", "right", "backward", "backward_left", "backward_right"]:
			var c := StringName("pro_rifle/%s_%s" % [gait, dir])
			if gait != "walk_crouching" or dir in ["forward", "forward_left", "forward_right", "backward", "backward_left", "backward_right", "right", "left"]:
				clips.append(c)
	for crouch: bool in [false, true]:
		for aim: bool in [false, true]:
			clips.append(ClipSelectionLogic.idle_clip(crouch, aim))
	for swing: StringName in MeleeSwingClips.WINDOWS.keys():
		clips.append(MeleeSwingClips.clip_path(swing))
	clips.append(&"pro_melee/block_idle")
	clips.append(&"pro_melee/react_gut")
	for stance: String in ["rifle", "pistol", "melee", "unarmed"]:
		clips.append_array(ClipSelectionLogic.death_clips(stance))
		clips.append(ClipSelectionLogic.reload_clip(stance))
		clips.append(ClipSelectionLogic.fire_clip(stance))
		for aim: bool in [false, true]:
			clips.append(ClipSelectionLogic.idle_clip(false, aim, stance))
	clips.append(ClipSelectionLogic.locomotion_clip(2.0, 0.0, -2.0, true, false, false, "melee"))
	for extra: StringName in [
		&"pro_melee/great_sword_slash", &"pro_melee/stabbing", &"pro_melee/sword_outward_slash", &"pro_melee/melee_360_high",
		&"pro_longbow/crouched_run", &"pro_longbow/standing_aim_idle_01",
		&"loose/open_door_outwards", &"loose/picking_up", &"loose/sitting_idle", &"loose/vault_over_box",
	]:
		clips.append(extra)
	for dx: float in [-1.0, 1.0]:
		clips.append(ClipSelectionLogic.dodge_clip(dx, 0.0))
		clips.append(ClipSelectionLogic.dodge_clip(0.0, dx))
	for set_dict: Dictionary in [MutantClipDriver.COMMON, MutantClipDriver.TANK, MutantClipDriver.CRAWLER, MutantClipDriver.LONG]:
		assert_eq(set_dict.keys().size(), MutantClipLogic.KEYS.size(), "mutant clip set covers all keys")
		for k: String in MutantClipLogic.KEYS:
			clips.append(set_dict[k])
	for clip: StringName in clips:
		var parts: PackedStringArray = String(clip).split("/")
		var lib_res := libs.get(parts[0]) as AnimationLibrary
		assert_true(lib_res != null and lib_res.has_animation(parts[1]), "clip exists: %s" % clip)
