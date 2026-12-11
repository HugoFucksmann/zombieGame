class_name WorldSurvivorEncounter3D
extends StaticBody3D

## Superviviente varado en chunks del mundo abierto rescatable al mantener [E].
## - Emite `rescue_completed` cuando termina la interacción sin soltar ni alejarse.
## - Respeta `can_recruit_provider` para bloquear el rescate si la comunidad alcanzó 8/8 vivos.

signal rescue_completed(chunk_coord: Vector2i, encounter_key: StringName, survivor_profile: Dictionary)

const INTERACT_RADIUS: float = 2.8
const RESCUE_DURATION_SEC: float = 1.6
const BAR_WIDTH: float = 0.88

var chunk_coord: Vector2i = Vector2i.ZERO
var encounter_key: StringName = &""
var can_recruit_provider: Callable = Callable()
var interact_allowed: bool = true:
	set(v):
		if interact_allowed == v:
			return
		interact_allowed = v
		if not interact_allowed:
			if _prompt_label != null:
				_prompt_label.visible = false
			if _bar_root != null:
				_bar_root.visible = false
var encounter_logic: WorldSurvivorEncounterLogic = WorldSurvivorEncounterLogic.new()

static var _shared_ready: bool = false
static var _shared_col_box: BoxShape3D
static var _shared_lantern_base_mesh: BoxMesh
static var _shared_lantern_glow_mesh: BoxMesh
static var _shared_bar_bg_mesh: QuadMesh
static var _shared_bar_fill_mesh: QuadMesh
static var _shared_lantern_base_mat: StandardMaterial3D
static var _shared_lantern_glow_mat: StandardMaterial3D
static var _shared_bar_bg_mat: StandardMaterial3D
static var _shared_bar_fill_mat: StandardMaterial3D

var _col_shape: CollisionShape3D
var _rig_root: Node3D
var _rig_dict: Dictionary = {}
var _prompt_label: Label3D
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _in_range: bool = false


func configure(
	p_chunk_coord: Vector2i,
	p_encounter_key: StringName,
	p_profile: Dictionary,
	already_resolved: bool = false
) -> void:
	chunk_coord = p_chunk_coord
	encounter_key = p_encounter_key
	encounter_logic.configure(p_profile, already_resolved, RESCUE_DURATION_SEC)
	_refresh_visual_state()


func can_recruit() -> bool:
	if can_recruit_provider.is_valid():
		return bool(can_recruit_provider.call())
	return true


func _ready() -> void:
	collision_layer = EntityTags.LAYER_WORLD_SOLID
	collision_mask = 0
	_build_visuals()
	_refresh_visual_state()


func _process(delta: float) -> void:
	if encounter_logic.is_resolved:
		return
	var player: Node3D = _find_nearest_player_in_range()
	var can_interact: bool = (
		interact_allowed
		and player != null
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		and not EntityTags.is_actor_dead(player)
	)
	_in_range = (player != null)

	var holding: bool = can_interact and Input.is_action_pressed(InputActions.INTERACT)
	var state_res: StringName = encounter_logic.step_interaction(delta, holding, can_interact, can_recruit())
	if state_res == WorldSurvivorEncounterLogic.RESULT_COMPLETED:
		_on_completed()
		return

	_update_prompt_ui(state_res)


func _on_completed() -> void:
	if _prompt_label != null:
		_prompt_label.visible = false
	if _bar_root != null:
		_bar_root.visible = false
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	visible = false
	set_process(false)
	rescue_completed.emit(chunk_coord, encounter_key, encounter_logic.profile.duplicate(true))


func _find_nearest_player_in_range() -> Node3D:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var r_sq: float = INTERACT_RADIUS * INTERACT_RADIUS
	for node: Node in tree.get_nodes_in_group(EntityTags.GROUP_PLAYER):
		var p3 := node as Node3D
		if p3 == null:
			continue
		if SimLod.flat_distance_sq(p3.global_position, global_position) <= r_sq:
			return p3
	return null


func _refresh_visual_state() -> void:
	var tint: Color = encounter_logic.profile.get("tint_color", GameDataCatalog.DEFAULT_SURVIVOR_TINT) as Color
	if not _rig_dict.is_empty():
		HumanoidRigBuilder.set_rig_tint(_rig_dict, tint)
	if encounter_logic.is_resolved:
		visible = false
		if _col_shape != null:
			_col_shape.disabled = true


func _update_prompt_ui(state_res: StringName) -> void:
	if _prompt_label == null or _bar_root == null:
		return
	if not _in_range or not interact_allowed or encounter_logic.is_resolved:
		_prompt_label.visible = false
		_bar_root.visible = false
		return

	var surv_name: String = str(encounter_logic.profile.get("name", "Superviviente")).to_upper()

	if state_res == WorldSurvivorEncounterLogic.RESULT_COMMUNITY_FULL:
		_prompt_label.text = "COMUNIDAD LLENA (8/8)"
		_prompt_label.modulate = Color(0.92, 0.48, 0.36, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = false
		return

	if state_res == WorldSurvivorEncounterLogic.RESULT_RESCUING:
		var pct: int = int(roundf(encounter_logic.get_progress_ratio() * 100.0))
		_prompt_label.text = "RESCATANDO A %s... %d%%" % [surv_name, pct]
		_prompt_label.modulate = Color(0.62, 0.96, 0.80, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = true
		if _bar_fill != null:
			var ratio: float = clampf(encounter_logic.get_progress_ratio(), 0.02, 1.0)
			_bar_fill.scale.x = ratio
			_bar_fill.position.x = -BAR_WIDTH * 0.5 * (1.0 - ratio)
	else:
		_prompt_label.text = "[E] MANTENER PARA RESCATAR A %s" % surv_name
		_prompt_label.modulate = Color(0.58, 0.94, 0.78, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = false


static func _ensure_shared_resources() -> void:
	if _shared_ready:
		return
	_shared_ready = true

	_shared_col_box = BoxShape3D.new()
	_shared_col_box.size = Vector3(0.70, 1.72, 0.70)

	_shared_lantern_base_mesh = BoxMesh.new()
	_shared_lantern_base_mesh.size = Vector3(0.24, 0.14, 0.24)

	_shared_lantern_glow_mesh = BoxMesh.new()
	_shared_lantern_glow_mesh.size = Vector3(0.16, 0.22, 0.16)

	_shared_bar_bg_mesh = QuadMesh.new()
	_shared_bar_bg_mesh.size = Vector2(BAR_WIDTH + 0.06, 0.10)

	_shared_bar_fill_mesh = QuadMesh.new()
	_shared_bar_fill_mesh.size = Vector2(BAR_WIDTH, 0.06)

	_shared_lantern_base_mat = StandardMaterial3D.new()
	_shared_lantern_base_mat.albedo_color = Color(0.22, 0.24, 0.26, 1.0)
	_shared_lantern_base_mat.metallic = 0.65
	_shared_lantern_base_mat.roughness = 0.45

	_shared_lantern_glow_mat = StandardMaterial3D.new()
	_shared_lantern_glow_mat.albedo_color = Color(0.96, 0.68, 0.28, 1.0)
	_shared_lantern_glow_mat.emission_enabled = true
	_shared_lantern_glow_mat.emission = Color(0.95, 0.58, 0.18, 1.0)
	_shared_lantern_glow_mat.emission_energy_multiplier = 1.45

	_shared_bar_bg_mat = StandardMaterial3D.new()
	_shared_bar_bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_bar_bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_shared_bar_bg_mat.albedo_color = Color(0.06, 0.07, 0.09, 0.88)
	_shared_bar_bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_shared_bar_fill_mat = StandardMaterial3D.new()
	_shared_bar_fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_bar_fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_shared_bar_fill_mat.albedo_color = Color(0.36, 0.88, 0.66, 1.0)


func _build_visuals() -> void:
	_ensure_shared_resources()

	_col_shape = CollisionShape3D.new()
	_col_shape.shape = _shared_col_box
	_col_shape.position = Vector3(0.0, 0.86, 0.0)
	add_child(_col_shape)

	_rig_root = Node3D.new()
	add_child(_rig_root)
	var tint: Color = encounter_logic.profile.get("tint_color", GameDataCatalog.DEFAULT_SURVIVOR_TINT) as Color
	_rig_dict = HumanoidRigBuilder.build_survivor_rig(_rig_root, tint)

	# Postura encorvada/descansando para distinguirlo visualmente de infectados
	var torso := _rig_dict.get("torso", null) as Node3D
	var l_arm := _rig_dict.get("left_arm", null) as Node3D
	var r_arm := _rig_dict.get("right_arm", null) as Node3D
	var l_leg := _rig_dict.get("left_leg", null) as Node3D
	var r_leg := _rig_dict.get("right_leg", null) as Node3D
	if torso != null:
		torso.rotation.x = 0.14
	if l_arm != null:
		l_arm.rotation.x = 0.24
	if r_arm != null:
		r_arm.rotation.x = 0.18
	if l_leg != null:
		l_leg.rotation.x = -0.14
	if r_leg != null:
		r_leg.rotation.x = 0.10

	var lantern_base := MeshInstance3D.new()
	lantern_base.mesh = _shared_lantern_base_mesh
	lantern_base.position = Vector3(0.56, 0.07, -0.34)
	lantern_base.material_override = _shared_lantern_base_mat
	add_child(lantern_base)

	var lantern_glow := MeshInstance3D.new()
	lantern_glow.mesh = _shared_lantern_glow_mesh
	lantern_glow.position = Vector3(0.56, 0.25, -0.34)
	lantern_glow.material_override = _shared_lantern_glow_mat
	add_child(lantern_glow)

	_prompt_label = Label3D.new()
	_prompt_label.text = "[E] MANTENER PARA RESCATAR"
	_prompt_label.position = Vector3(0.0, 2.15, 0.0)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.font_size = 30
	_prompt_label.outline_size = 8
	_prompt_label.modulate = Color(0.58, 0.94, 0.78, 1.0)
	_prompt_label.visible = false
	add_child(_prompt_label)

	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, 1.92, 0.0)
	_bar_root.visible = false
	add_child(_bar_root)

	var bg_quad := MeshInstance3D.new()
	bg_quad.mesh = _shared_bar_bg_mesh
	bg_quad.material_override = _shared_bar_bg_mat
	_bar_root.add_child(bg_quad)

	_bar_fill = MeshInstance3D.new()
	_bar_fill.mesh = _shared_bar_fill_mesh
	_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	_bar_fill.material_override = _shared_bar_fill_mat
	_bar_root.add_child(_bar_fill)
