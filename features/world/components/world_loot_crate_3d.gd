class_name WorldLootCrate3D
extends StaticBody3D

## Caja de suministros en chunks del mundo abierto:
## - Primera apertura: mantener [E] (`InputActions.INTERACT`) dentro de rango durante `SEARCH_DURATION_SEC`.
## - Si se suelta o se sale de rango antes de tiempo, se cancela y vuelve a 0.
## - Una vez abierta, si la mochila no tuvo espacio para todo, se recoge el sobrante al instante con [E].

signal loot_searched(chunk_coord: Vector2i, loot_key: StringName)
signal loot_emptied(chunk_coord: Vector2i, loot_key: StringName)

const INTERACT_RADIUS: float = 2.6
const SEARCH_DURATION_SEC: float = 1.4
const BAR_WIDTH: float = 0.88

var chunk_coord: Vector2i = Vector2i.ZERO
var loot_key: StringName = &""
var search_logic: WorldLootSearchLogic = WorldLootSearchLogic.new()

var _lid_pivot: Node3D
var _latch_mat: StandardMaterial3D
var _prompt_label: Label3D
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _in_range: bool = false
var _pending_requests: Dictionary = {} # pickup_id -> item_id
var _req_seq: int = 0
var _bound_events: Array[Array] = []


func configure(
	p_chunk_coord: Vector2i,
	p_loot_key: StringName,
	p_items: Array[Dictionary],
	already_taken: bool
) -> void:
	chunk_coord = p_chunk_coord
	loot_key = p_loot_key
	search_logic.configure(p_items, already_taken, SEARCH_DURATION_SEC)
	_refresh_visual_state()


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_build_visuals()
	_refresh_visual_state()
	_bound_events = SignalBinder.bind([
		[EventBus.loot_pickup_resolved, _on_loot_pickup_resolved],
	])


func _exit_tree() -> void:
	SignalBinder.unbind(_bound_events)
	_bound_events.clear()


func _process(delta: float) -> void:
	var player: Node3D = _find_nearest_player_in_range()
	var can_interact: bool = (
		player != null
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		and not EntityTags.is_actor_dead(player)
	)
	_in_range = (player != null)

	var holding: bool = can_interact and Input.is_action_pressed(InputActions.INTERACT)
	var just_pressed: bool = can_interact and Input.is_action_just_pressed(InputActions.INTERACT)
	var state_res: StringName = search_logic.step_interaction(delta, holding, just_pressed, can_interact)

	if state_res == WorldLootSearchLogic.RESULT_SEARCH_COMPLETED:
		loot_searched.emit(chunk_coord, loot_key)
		_refresh_visual_state()
		_dispatch_loot_to_player(player)
	elif state_res == WorldLootSearchLogic.RESULT_COLLECT_REMAINDER:
		_dispatch_loot_to_player(player)

	_update_prompt_ui(state_res)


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


func _dispatch_loot_to_player(player: Node3D) -> void:
	if player == null or not player.has_meta(EntityTags.META_ENTITY_ID):
		return
	if not _pending_requests.is_empty():
		return
	var char_id: StringName = player.get_meta(EntityTags.META_ENTITY_ID) as StringName
	if char_id == &"":
		return
	var bundle: Array = search_logic.items.duplicate(true)
	for entry_var: Variant in bundle:
		var entry := entry_var as Dictionary
		if entry.is_empty():
			continue
		var item_id: StringName = entry["item_id"] as StringName
		var amount: int = int(entry["amount"])
		if amount <= 0:
			continue
		_req_seq += 1
		var pickup_id := StringName("wlc_%s_%d" % [String(loot_key), _req_seq])
		_pending_requests[pickup_id] = item_id
		EventBus.loot_pickup_requested.emit(pickup_id, char_id, item_id, amount)


func _on_loot_pickup_resolved(pickup_id: StringName, remaining_amount: int) -> void:
	if not _pending_requests.has(pickup_id):
		return
	var item_id: StringName = _pending_requests[pickup_id] as StringName
	_pending_requests.erase(pickup_id)
	var emptied_now: bool = search_logic.apply_resolved_item(item_id, remaining_amount)
	if emptied_now and _pending_requests.is_empty():
		loot_emptied.emit(chunk_coord, loot_key)
	_refresh_visual_state()


func _refresh_visual_state() -> void:
	if _lid_pivot != null:
		_lid_pivot.rotation.x = -0.68 if search_logic.is_searched else 0.0
	if _latch_mat != null:
		if search_logic.is_searched and search_logic.is_empty():
			_latch_mat.emission_enabled = false
			_latch_mat.albedo_color = Color(0.28, 0.30, 0.32, 1.0)
		else:
			_latch_mat.emission_enabled = true
			_latch_mat.albedo_color = Color(0.84, 0.70, 0.32, 1.0)
			_latch_mat.emission = Color(0.55, 0.42, 0.14, 1.0)


func _update_prompt_ui(state_res: StringName) -> void:
	if _prompt_label == null or _bar_root == null:
		return
	if not _in_range:
		_prompt_label.visible = false
		_bar_root.visible = false
		return

	if search_logic.is_empty() and search_logic.is_searched:
		_prompt_label.text = "VACÍO"
		_prompt_label.modulate = Color(0.56, 0.58, 0.60, 0.85)
		_prompt_label.visible = true
		_bar_root.visible = false
		return

	if search_logic.is_searched:
		_prompt_label.text = "[E] RECOGER"
		_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = false
		return

	if state_res == WorldLootSearchLogic.RESULT_SEARCHING:
		var pct: int = int(roundf(search_logic.get_progress_ratio() * 100.0))
		_prompt_label.text = "REGISTRANDO... %d%%" % pct
		_prompt_label.modulate = Color(0.98, 0.82, 0.42, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = true
		if _bar_fill != null:
			var ratio: float = clampf(search_logic.get_progress_ratio(), 0.02, 1.0)
			_bar_fill.scale.x = ratio
			_bar_fill.position.x = -BAR_WIDTH * 0.5 * (1.0 - ratio)
	else:
		_prompt_label.text = "[E] MANTENER PARA REGISTRAR"
		_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
		_prompt_label.visible = true
		_bar_root.visible = false


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.06, 0.58, 0.68)
	col.shape = box
	col.position = Vector3(0.0, 0.29, 0.0)
	add_child(col)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_CRATE_WOOD)
	body_mat.albedo_color = Color(0.36, 0.40, 0.31, 1.0)
	body_mat.roughness = 0.86

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_texture = DarkThemeFactory.load_texture(DarkThemeFactory.TEX_ENV_RUST_METAL)
	metal_mat.albedo_color = Color(0.34, 0.37, 0.40, 1.0)
	metal_mat.metallic = 0.58
	metal_mat.roughness = 0.52

	_latch_mat = StandardMaterial3D.new()
	_latch_mat.albedo_color = Color(0.84, 0.70, 0.32, 1.0)
	_latch_mat.metallic = 0.78
	_latch_mat.roughness = 0.35
	_latch_mat.emission_enabled = true
	_latch_mat.emission = Color(0.55, 0.42, 0.14, 1.0)
	_latch_mat.emission_energy_multiplier = 0.55

	var base_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.00, 0.40, 0.62)
	base_mesh.mesh = bm
	base_mesh.position = Vector3(0.0, 0.20, 0.0)
	base_mesh.material_override = body_mat
	add_child(base_mesh)

	_lid_pivot = Node3D.new()
	_lid_pivot.position = Vector3(0.0, 0.40, -0.31)
	add_child(_lid_pivot)

	var lid_mesh := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.06, 0.14, 0.66)
	lid_mesh.mesh = lm
	lid_mesh.position = Vector3(0.0, 0.07, 0.31)
	lid_mesh.material_override = metal_mat
	_lid_pivot.add_child(lid_mesh)

	var latch := MeshInstance3D.new()
	var l_box := BoxMesh.new()
	l_box.size = Vector3(0.14, 0.12, 0.06)
	latch.mesh = l_box
	latch.position = Vector3(0.0, 0.36, 0.33)
	latch.material_override = _latch_mat
	add_child(latch)

	_prompt_label = Label3D.new()
	_prompt_label.text = "[E] MANTENER PARA REGISTRAR"
	_prompt_label.position = Vector3(0.0, 1.02, 0.0)
	_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt_label.font_size = 30
	_prompt_label.outline_size = 8
	_prompt_label.modulate = Color(0.94, 0.86, 0.58, 1.0)
	_prompt_label.visible = false
	add_child(_prompt_label)

	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, 0.80, 0.0)
	_bar_root.visible = false
	add_child(_bar_root)

	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.albedo_color = Color(0.06, 0.07, 0.09, 0.88)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var fill_mat := StandardMaterial3D.new()
	fill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fill_mat.albedo_color = Color(0.94, 0.72, 0.24, 1.0)

	var bg_quad := MeshInstance3D.new()
	var bg_qm := QuadMesh.new()
	bg_qm.size = Vector2(BAR_WIDTH + 0.06, 0.10)
	bg_quad.mesh = bg_qm
	bg_quad.material_override = bg_mat
	_bar_root.add_child(bg_quad)

	_bar_fill = MeshInstance3D.new()
	var fill_qm := QuadMesh.new()
	fill_qm.size = Vector2(BAR_WIDTH, 0.06)
	_bar_fill.mesh = fill_qm
	_bar_fill.position = Vector3(0.0, 0.0, 0.01)
	_bar_fill.material_override = fill_mat
	_bar_root.add_child(_bar_fill)
