class_name PaperDollViewport3D
extends Control

## Vista 3D en SubViewport sin marco del superviviente para PaperDollPreview:
## construye el rig humanoide con iluminación dramática de estudio,
## actualiza armadura/armas/mods de forma incremental y permite rotar con arrastre de ratón.

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _preview_pivot: Node3D
var _rig: Dictionary = {}
var _weapon_meshes: Dictionary = {}
var _last_tint: Color = Color(0.24, 0.36, 0.52, 1.0)
var _last_armor_sig: Dictionary = {}
var _last_ranged_id: StringName = &""
var _last_melee_id: StringName = &""
var _last_mods_sig: Dictionary = {}
var _motion_driver: HumanoidMotionDriver = HumanoidMotionDriver.new()
var _motion_state: Dictionary = {
	"flat_speed": 0.0,
	"is_aiming": false,
	"is_crouching": false,
	"is_sprinting": false,
	"is_dodging": false,
	"is_reloading": false,
	"melee_swing_t": 0.0,
}
var _preview_yaw: float = 0.34
var _dragging_rot: bool = false
var _char_title: String = "SUPERVIVIENTE"


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _rig.is_empty():
		return
	_motion_driver.step(_rig, delta, _motion_state)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 20.0 or h < 20.0:
		return
	# Halo ambiental tenue detrás del torso y sombra suave bajo los pies
	var torso_c := Vector2(w * 0.5, h * 0.42)
	for i: int in 3:
		var r: float = minf(w, h) * (0.34 - float(i) * 0.07)
		draw_circle(torso_c, r, Color(0.76, 0.82, 0.90, 0.018))

	var foot_c := Vector2(w * 0.5, h * 0.89)
	draw_set_transform(foot_c, 0.0, Vector2(1.0, 0.28))
	draw_circle(Vector2.ZERO, minf(w * 0.24, 88.0), Color(0.0, 0.0, 0.0, 0.38))
	draw_circle(Vector2.ZERO, minf(w * 0.14, 52.0), Color(0.0, 0.0, 0.0, 0.46))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport_container.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_viewport_container.tooltip_text = "%s · Arrastrá para rotar la vista 3D" % _char_title
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_setup_preview_world()


func _setup_preview_world() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.045, 0.055, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.52, 0.60, 1.0)
	env.ambient_light_energy = 0.42
	env_node.environment = env
	_viewport.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-28.0, 38.0, 0.0)
	key_light.light_energy = 1.85
	key_light.light_color = Color(0.98, 0.96, 0.92, 1.0)
	_viewport.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-16.0, -140.0, 0.0)
	rim_light.light_energy = 1.45
	rim_light.light_color = Color(0.70, 0.82, 0.98, 1.0)
	_viewport.add_child(rim_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(12.0, -48.0, 0.0)
	fill_light.light_energy = 0.36
	fill_light.light_color = Color(0.62, 0.68, 0.76, 1.0)
	_viewport.add_child(fill_light)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.02, 2.34)
	cam.look_at_from_position(Vector3(0.0, 1.02, 2.34), Vector3(0.0, 0.96, 0.0), Vector3.UP)
	cam.fov = 34.0
	_viewport.add_child(cam)

	_preview_pivot = Node3D.new()
	_preview_pivot.rotation.y = _preview_yaw
	_viewport.add_child(_preview_pivot)

	_rig = HumanoidRigBuilder.build_survivor_rig(_preview_pivot, _last_tint)
	_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
		_rig["hand_mount"] as Node3D,
		_rig["back_mount"] as Node3D,
		_rig["muzzle"] as Marker3D,
		&"pistol",
		&"combat_knife",
		{}
	)
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, true)


func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_rot = mb.pressed
	elif event is InputEventMouseMotion and _dragging_rot and _preview_pivot != null:
		var mm := event as InputEventMouseMotion
		_preview_yaw = wrapf(_preview_yaw + mm.relative.x * 0.015, -PI, PI)
		_preview_pivot.rotation.y = _preview_yaw


func set_character_header(char_name: String) -> void:
	_char_title = char_name.to_upper()
	if _viewport_container != null:
		_viewport_container.tooltip_text = "%s · Arrastrá para rotar la vista 3D" % _char_title


func update_preview(inv: CharacterInventoryLogic, tint_color: Color, _dr_pct: int) -> void:
	if inv == null or _rig.is_empty():
		return

	if tint_color != _last_tint:
		_last_tint = tint_color
		HumanoidRigBuilder.set_rig_tint(_rig, tint_color)
		_motion_driver.set_base_tint(tint_color)

	var snap: Dictionary = inv.to_snapshot()
	var eq_ids: Dictionary = snap.get("equipped_armor_ids", {})
	if eq_ids != _last_armor_sig:
		_last_armor_sig = eq_ids.duplicate(true)
		HumanoidRigBuilder.apply_equipped_armor(_rig, _last_armor_sig)

	var active_inst: ItemInstanceLogic = inv.get_active_ranged_instance()
	var active_slot_idx: int = 1 if (active_inst != null and active_inst == inv.secondary_weapon) else 0
	var r_id: StringName = inv.get_equipped_ranged_id()
	var m_id: StringName = inv.get_equipped_melee_id()
	var mods_by_slot: Dictionary = snap.get("equipped_mod_ids_by_slot", {}) as Dictionary
	var active_mods: Dictionary = (mods_by_slot.get(active_slot_idx, {}) as Dictionary) if active_inst != null else {}
	if r_id != _last_ranged_id or m_id != _last_melee_id or active_mods != _last_mods_sig or _weapon_meshes.is_empty():
		_last_ranged_id = r_id
		_last_melee_id = m_id
		_last_mods_sig = active_mods.duplicate(true)
		_weapon_meshes = HumanoidRigBuilder.attach_equipped_weapons(
			_rig["hand_mount"] as Node3D,
			_rig["back_mount"] as Node3D,
			_rig["muzzle"] as Marker3D,
			r_id if r_id != &"" else &"pistol",
			m_id if m_id != &"" else &"combat_knife",
			_weapon_meshes,
			_last_mods_sig
		)
	HumanoidRigBuilder.sync_weapon_visibility(_weapon_meshes, r_id != &"")
