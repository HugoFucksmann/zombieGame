class_name SkillTreeCamera
extends RefCounted

## Cámara 2D del lienzo del árbol de habilidades:
## Gestiona zoom centrado en el cursor, paneo por arrastre, doble clic, encuadre completo y foco inicial.
## Limita el alejamiento máximo para que el árbol siempre llene la altura vertical disponible.

const ZOOM_MIN_FLOOR: float = 0.12
const ZOOM_MAX: float = 1.85
const ZOOM_STEP: float = 1.18
const DRAG_THRESHOLD: float = 5.0

var zoom: float = 0.32
var pan_offset: Vector2 = Vector2.ZERO
var world_bounds_min: Vector2 = Vector2(-1720.0, -1720.0)
var world_bounds_max: Vector2 = Vector2(1720.0, 1720.0)

var is_panning_drag: bool = false
var _left_pressed: bool = false
var _left_dragged: bool = false
var _left_press_pos: Vector2 = Vector2.ZERO
var _last_mouse_pos: Vector2 = Vector2.ZERO


func set_world_bounds(nodes: Array[SkillNodeData]) -> void:
	if nodes.is_empty():
		world_bounds_min = Vector2(-1720.0, -1720.0)
		world_bounds_max = Vector2(1720.0, 1720.0)
		return
	var min_p := Vector2(INF, INF)
	var max_p := Vector2(-INF, -INF)
	for node: SkillNodeData in nodes:
		if node == null:
			continue
		min_p.x = minf(min_p.x, node.graph_pos.x)
		min_p.y = minf(min_p.y, node.graph_pos.y)
		max_p.x = maxf(max_p.x, node.graph_pos.x)
		max_p.y = maxf(max_p.y, node.graph_pos.y)
	if min_p.x < INF:
		world_bounds_min = min_p
		world_bounds_max = max_p


func get_min_zoom(viewport_size: Vector2) -> float:
	var world_h: float = maxf(400.0, (world_bounds_max.y - world_bounds_min.y) + 150.0)
	var avail_h: float = maxf(200.0, viewport_size.y - 116.0)
	return clampf(avail_h / world_h, ZOOM_MIN_FLOOR, ZOOM_MAX)


func clamp_zoom(viewport_size: Vector2) -> bool:
	var min_z: float = get_min_zoom(viewport_size)
	var clamped: float = clampf(zoom, min_z, ZOOM_MAX)
	if is_equal_approx(clamped, zoom):
		return false
	zoom = clamped
	return true


func world_to_screen(world_pos: Vector2, viewport_size: Vector2) -> Vector2:
	return viewport_size * 0.5 + pan_offset + world_pos * zoom


func screen_to_world(screen_pos: Vector2, viewport_size: Vector2) -> Vector2:
	return (screen_pos - viewport_size * 0.5 - pan_offset) / maxf(0.05, zoom)


func zoom_at(cursor_screen: Vector2, viewport_size: Vector2, factor: float) -> bool:
	var min_z: float = get_min_zoom(viewport_size)
	var new_zoom: float = clampf(zoom * factor, min_z, ZOOM_MAX)
	if is_equal_approx(new_zoom, zoom):
		return false
	var world_under_cursor: Vector2 = screen_to_world(cursor_screen, viewport_size)
	zoom = new_zoom
	pan_offset = cursor_screen - viewport_size * 0.5 - world_under_cursor * zoom
	return true


func fit_tree(nodes: Array[SkillNodeData], viewport_size: Vector2) -> void:
	set_world_bounds(nodes)
	if nodes.is_empty():
		zoom = get_min_zoom(viewport_size)
		pan_offset = Vector2.ZERO
		return

	zoom = get_min_zoom(viewport_size)
	var world_center: Vector2 = (world_bounds_min + world_bounds_max) * 0.5
	pan_offset = -world_center * zoom + Vector2(0.0, -34.0)


func center_on_start(
	start_node: SkillNodeData,
	nodes: Array[SkillNodeData],
	viewport_size: Vector2,
	layout_cfg: SkillTreeLayoutConfig = null
) -> void:
	set_world_bounds(nodes)
	var cfg: SkillTreeLayoutConfig = layout_cfg if layout_cfg != null else SkillTreeLayoutConfig.get_default()
	var view_h: float = maxf(260.0, viewport_size.y)
	var min_z: float = get_min_zoom(viewport_size)
	var height_ref: float = cfg.start_focus_height_ref
	var arm_r: float = cfg.arm_radius
	if start_node == null or start_node.graph_pos.is_zero_approx():
		if nodes.is_empty():
			fit_tree(nodes, viewport_size)
			return
		var empty_span: float = maxf(height_ref, arm_r * 1.24)
		zoom = clampf(view_h / maxf(1.0, empty_span), maxf(min_z, 0.24), 0.56)
		pan_offset = Vector2.ZERO
		return

	var sector_dir: Vector2 = start_node.graph_pos.normalized()
	var active_span: float = maxf(height_ref, arm_r * 1.18)
	zoom = clampf(view_h / maxf(1.0, active_span), maxf(min_z, 0.24), 0.62)
	var focus_world: Vector2 = sector_dir * (arm_r * 0.52)
	pan_offset = -focus_world * zoom


func reset_pointer_state() -> void:
	_left_pressed = false
	_left_dragged = false
	is_panning_drag = false


func handle_mouse_button(mb: InputEventMouseButton, viewport_size: Vector2) -> Dictionary:
	var result := {
		"accepted": false,
		"view_changed": false,
		"clicked": false,
		"double_clicked": false,
		"update_hover": false,
		"cursor": -1,
		"pos": mb.position,
	}

	if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
		result["view_changed"] = zoom_at(mb.position, viewport_size, ZOOM_STEP)
		result["accepted"] = true
		return result

	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		result["view_changed"] = zoom_at(mb.position, viewport_size, 1.0 / ZOOM_STEP)
		result["accepted"] = true
		return result

	if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
		is_panning_drag = mb.pressed
		_last_mouse_pos = mb.position
		result["cursor"] = Control.CURSOR_DRAG if is_panning_drag else Control.CURSOR_ARROW
		result["accepted"] = true
		return result

	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			if mb.double_click:
				_left_pressed = false
				_left_dragged = false
				result["double_clicked"] = true
				result["clicked"] = true
				result["accepted"] = true
				return result
			_left_pressed = true
			_left_dragged = false
			_left_press_pos = mb.position
			_last_mouse_pos = mb.position
		else:
			var was_dragged: bool = _left_dragged
			_left_pressed = false
			_left_dragged = false
			result["clicked"] = not was_dragged
			result["update_hover"] = true
		result["accepted"] = true
	return result


func handle_mouse_motion(mm: InputEventMouseMotion) -> Dictionary:
	var result := {
		"accepted": false,
		"view_changed": false,
		"check_hover": false,
		"cursor": -1,
		"pos": mm.position,
	}

	if is_panning_drag:
		pan_offset += mm.position - _last_mouse_pos
		_last_mouse_pos = mm.position
		result["view_changed"] = true
		result["accepted"] = true
		return result

	if _left_pressed:
		if not _left_dragged and mm.position.distance_to(_left_press_pos) > DRAG_THRESHOLD:
			_left_dragged = true
			result["cursor"] = Control.CURSOR_DRAG
		if _left_dragged:
			pan_offset += mm.position - _last_mouse_pos
			_last_mouse_pos = mm.position
			result["view_changed"] = true
			result["accepted"] = true
			return result

	_last_mouse_pos = mm.position
	result["check_hover"] = true
	return result
