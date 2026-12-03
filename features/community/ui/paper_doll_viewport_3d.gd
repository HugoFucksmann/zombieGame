class_name PaperDollViewport3D
extends PanelContainer

## Vista 3D en SubViewport del superviviente para PaperDollPreview:
## construye el rig humanoide, actualiza armadura/armas/mods de forma incremental
## y permite rotar el modelo con arrastre de ratón.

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
var _preview_yaw: float = 0.38
var _dragging_rot: bool = false

var _char_header_label: Label
var _dr_badge_label: Label


func _ready() -> void:
	_build_ui()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _rig.is_empty():
		return
	_motion_driver.step(_rig, delta, _motion_state)


func _build_ui() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(220, 0)
	add_theme_stylebox_override("panel", DarkThemeFactory.make_dark_glass_style(0.38, UiPalette.BORDER_RECESSED, 10))

	var center_v := VBoxContainer.new()
	center_v.add_theme_constant_override("separation", 6)
	add_child(center_v)

	_char_header_label = Label.new()
	_char_header_label.text = "SUPERVIVIENTE"
	_char_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_header_label.add_theme_font_size_override("font_size", 13)
	_char_header_label.modulate = UiPalette.TEXT_TITLE
	center_v.add_child(_char_header_label)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport_container.tooltip_text = "Arrastrá con el ratón para rotar la vista 3D del personaje"
	_viewport_container.gui_input.connect(_on_viewport_gui_input)
	center_v.add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_setup_preview_world()

	_dr_badge_label = Label.new()
	_dr_badge_label.text = "Red. Daño: 0% · Rotar ↻"
	_dr_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dr_badge_label.add_theme_font_size_override("font_size", 11)
	_dr_badge_label.modulate = UiPalette.TEXT_SECONDARY
	center_v.add_child(_dr_badge_label)

	add_child(UiChrome.CornerReticleFrame.new(12.0, UiPalette.BRACKET_ACCENT))


func _setup_preview_world() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.08, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72, 1.0)
	env.ambient_light_energy = 0.75
	env_node.environment = env
	_viewport.add_child(env_node)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	key_light.light_energy = 1.45
	key_light.light_color = Color(0.95, 0.92, 0.86, 1.0)
	_viewport.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	rim_light.light_energy = 0.70
	rim_light.light_color = Color(0.55, 0.74, 0.95, 1.0)
	_viewport.add_child(rim_light)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.06, 2.55)
	cam.look_at_from_position(Vector3(0.0, 1.06, 2.55), Vector3(0.0, 0.96, 0.0), Vector3.UP)
	cam.fov = 38.0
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
	if _char_header_label != null:
		_char_header_label.text = char_name.to_upper()


func update_preview(inv: CharacterInventoryLogic, tint_color: Color, dr_pct: int) -> void:
	if _dr_badge_label != null:
		_dr_badge_label.text = "Red. Daño: %d%% · Arrastrá para rotar" % dr_pct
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
