class_name TestCore
extends TestCaseBase


func run() -> void:
	_test_id_generator_and_persistence()
	_test_sim_lod_and_hysteresis()
	_test_player_input_frame_serialization()
	_test_math_utils()


func _test_id_generator_and_persistence() -> void:
	var gen := IdGenerator.new()
	var id1: StringName = gen.next_id(&"zombie")
	var id2: StringName = gen.next_id(&"zombie")
	assert_eq(id1, &"zombie_000001", "first sequential zombie id")
	assert_eq(id2, &"zombie_000002", "second sequential zombie id")
	assert_true(IdGenerator.is_valid_id(id1), "valid id format")
	assert_eq(IdGenerator.get_prefix(id1), &"zombie", "extracts prefix")

	var snapshot: Dictionary = gen.export_counters()
	var restored := IdGenerator.new()
	restored.import_counters(snapshot)
	assert_eq(restored.next_id(&"zombie"), &"zombie_000003", "continues without collision after restore")


func _test_sim_lod_and_hysteresis() -> void:
	assert_eq(SimLod.compute_tier(100.0, 900.0, 8100.0), SimLod.Tier.NEAR, "near tier")
	assert_eq(SimLod.compute_tier(2500.0, 900.0, 8100.0), SimLod.Tier.MID, "mid tier")
	assert_eq(SimLod.compute_tier(10000.0, 900.0, 8100.0), SimLod.Tier.FAR, "far tier")

	# Histéresis evita cambio en el borde exacto
	assert_eq(
		SimLod.compute_tier_with_hysteresis(SimLod.Tier.NEAR, 31.5, 30.0, 90.0, 3.0),
		SimLod.Tier.NEAR,
		"hysteresis holds NEAR inside margin"
	)
	assert_eq(
		SimLod.compute_tier_with_hysteresis(SimLod.Tier.NEAR, 34.0, 30.0, 90.0, 3.0),
		SimLod.Tier.MID,
		"transitions to MID past margin"
	)


func _test_player_input_frame_serialization() -> void:
	var frame := PlayerInputFrame.new()
	frame.move_axes = Vector2(3.0, 4.0)
	frame.aim = true
	frame.primary_pressed = true
	frame.dodge_pressed = true
	frame.weapon_slot_requested = 1
	frame.sanitize()
	assert_near(frame.move_axes.length(), 1.0, 0.001, "move axes clamped to unit vector")

	var restored: PlayerInputFrame = PlayerInputFrame.from_dict(frame.to_dict())
	assert_true(restored.aim, "preserves aim flag")
	assert_true(restored.primary_pressed, "preserves primary attack press")
	assert_true(restored.dodge_pressed, "preserves dodge press")
	assert_eq(restored.weapon_slot_requested, 1, "preserves weapon slot")


func _test_math_utils() -> void:
	var d: float = MathUtils.damp_float(0.0, 10.0, 10.0, 0.1)
	assert_true(d > 5.0 and d < 10.0, "framerate-independent damping approaches target")
	assert_eq(MathUtils.flat_direction(Vector3(0.0, 5.0, 0.0)), Vector3.ZERO, "vertical vector projects to zero")
