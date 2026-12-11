extends Node3D

## Dev: campo de pruebas de traversal. Estaciones separadas a lo largo de +X, cada una con su cartel:
## 1 Valla (vault) · 2 Izado + caída · 3 Escalera vertical + caída alta · 4 Rampa + caída + escalón de 1 m ·
## 5 Andamio de la base (escalera real de `BaseService`). Los bloques se trepan y se dejan por todas sus caras libres
## (`TraversalBlockLinks`).
## Se abre con: godot --path . res://scenes/dev/traversal_range.tscn
## Teclas: 1-5 teleport a estación · M mutado común al otro lado · C reptador · T tanque · L largo ·
## H horda mixta (8 comunes + tanque + largo + reptador: forma pila física contra el muro) · K borrar mutados ·
## Esc libera/captura el ratón · [E] ejecuta el enlace al alcance.

const STATION_SPACING_M: float = 30.0
const FAR_SIDE_Z: float = -9.0
const GROUND_SIZE_M: float = 400.0

var _player: PlayerCombatController
var _mutants: MutantService
var _base: BaseService
var _hud: Label
var _station_x: Array[float] = []
var _current: int = 0
var _spawned_ids: Array[StringName] = []
## Enlaces y superficies acumulados por estación (cada `_publish` reemplaza lo de esa estación).
var _station_links: Dictionary = {} # int -> Array
var _station_surfaces: Dictionary = {} # int -> Array


func _ready() -> void:
	InputActions.ensure_registered()
	SandboxArenaBuilder.setup_environment(self)
	_brighten_environment()
	_build_ground()

	_mutants = MutantService.new()
	_mutants.name = "MutantService"
	add_child(_mutants)
	_mutants.set_hostility_enabled(true)

	_base = BaseService.new()
	_base.name = "BaseService"
	add_child(_base)

	_player = PlayerCombatController.new()
	_player.name = "Player"
	add_child(_player)
	_base.bind_player_node(_player)

	for i: int in 5:
		_station_x.append(20.0 + STATION_SPACING_M * float(i))
	_build_vault_station(0)
	_build_mantle_station(1)
	_build_ladder_station(2)
	_build_ramp_station(3)
	_build_scaffold_station(4)

	_build_hud()
	_teleport_to(0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_teleport_to(int(key.keycode) - int(KEY_1))
		KEY_M:
			_spawn(&"common")
		KEY_C:
			_spawn(&"crawler")
		KEY_T:
			_spawn(&"tank")
		KEY_L:
			_spawn(&"long")
		KEY_H:
			for i: int in 8:
				_spawn(&"common", float(i % 4) * 0.7 - 1.05, -float(i / 4) * 0.8)
			_spawn(&"tank", 0.0, -2.0)
			_spawn(&"long", 1.0, -2.6)
			_spawn(&"crawler", -1.0, -2.6)
		KEY_K:
			for z_id: StringName in _spawned_ids:
				_mutants.sim.remove_mutant(z_id)
			_spawned_ids.clear()
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(_delta: float) -> void:
	# Campo de pruebas: los mutados invocados no pierden al jugador (así siempre intentan cruzar el obstáculo).
	for z_id: StringName in _spawned_ids:
		var rec: MutantRecord = _mutants.sim.records.get(z_id, null) as MutantRecord
		if rec == null or rec.is_dead:
			continue
		rec.target_id = _player.entity_id
		rec.target_pos = _player.global_position
		rec.alert_timer = 120.0
		if rec.ai_state == MutantStateMachine.AiState.IDLE or rec.ai_state == MutantStateMachine.AiState.WANDER or rec.ai_state == MutantStateMachine.AiState.INVESTIGATE:
			rec.ai_state = MutantStateMachine.AiState.CHASE


func _process(_delta: float) -> void:
	if _hud == null or _player == null:
		return
	var trav: String = "libre"
	if _player.is_traversing():
		trav = "cruzando"
	_hud.text = "ESTACIÓN %d/5 · %s · mutados: %d\n1-5 teleport · M común · C reptador · T tanque · L largo · H horda · K borrar · Esc ratón · [E] cruzar" % [
		_current + 1, trav, _spawned_ids.size()
	]


func _teleport_to(idx: int) -> void:
	_current = clampi(idx, 0, _station_x.size() - 1)
	_player.global_position = Vector3(_station_x[_current], 0.1, 4.0)
	_player.velocity = Vector3.ZERO


func _spawn(archetype_id: StringName, dx: float = 0.0, dz: float = 0.0) -> void:
	var pos := Vector3(_station_x[_current] + dx, 0.1, FAR_SIDE_Z + dz)
	var z_id: StringName = _mutants.spawn_mutant(archetype_id, pos)
	var rec: MutantRecord = _mutants.sim.records.get(z_id, null) as MutantRecord
	if rec != null:
		rec.ai_state = MutantStateMachine.AiState.CHASE
		rec.target_id = _player.entity_id
		rec.alert_timer = 120.0
		rec.awareness = 1.0
	_spawned_ids.append(z_id)


# --- Estaciones -----------------------------------------------------------------------------------

func _build_vault_station(i: int) -> void:
	var x: float = _station_x[i]
	_sign(i, "1 · VALLA (vault)", Vector3(x, 0.0, 6.0))
	_box(Vector3(x, 0.0, 0.0), Vector3(7.0, 1.5, 0.15), Color(0.55, 0.38, 0.25))
	var links: Array = []
	for off: float in [-2.0, 0.0, 2.0]:
		links.append(TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(x + off, 0.0, 0.9), Vector3(x + off, 0.0, -0.9), 1.5, true))
	_publish(i, links)


func _build_mantle_station(i: int) -> void:
	var x: float = _station_x[i]
	_sign(i, "2 · IZADO (mantle) + CAÍDA (drop)", Vector3(x, 0.0, 6.0))
	_block(i, Vector3(x, 0.0, -1.5), Vector3(4.0, 2.0, 3.0), Color(0.45, 0.5, 0.55))


func _build_ladder_station(i: int) -> void:
	var x: float = _station_x[i]
	_sign(i, "3 · ESCALERA VERTICAL (ladder) + CAÍDA ALTA", Vector3(x, 0.0, 6.0))
	_ladder_mesh(Vector3(x, 0.0, 0.1), 4.0)
	# Escalera por delante (+Z); caída por los otros tres lados.
	_block(i, Vector3(x, 0.0, -1.5), Vector3(3.0, 4.0, 3.0), Color(0.5, 0.5, 0.45), TraversalBlockLinks.ALL_SIDES & ~TraversalBlockLinks.SIDE_POS_Z, [
		TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(x, 0.0, 0.6), Vector3(x, 4.0, -0.5), 4.0, true),
	])


func _build_ramp_station(i: int) -> void:
	var x: float = _station_x[i]
	_sign(i, "4 · RAMPA + CAÍDA + ESCALÓN 1 m", Vector3(x, 0.0, 6.0))
	# Plataforma de 2,5 m y rampa de pie (z=4) a cima (z=-2)
	var run: float = 6.0
	var rise: float = 2.5
	var thick: float = 0.2
	var slope: float = atan2(rise, run)
	var ramp := _box(Vector3.ZERO, Vector3(3.0, thick, sqrt(run * run + rise * rise)), Color(0.6, 0.55, 0.4))
	ramp.rotation.x = slope
	ramp.position = Vector3(x, rise * 0.5, 1.0) - Vector3(0.0, cos(slope), sin(slope)) * (thick * 0.5)
	# La plataforma se trepa y se deja por todos los lados menos el de la rampa; el escalón de 1 m aparte, por los cuatro.
	_block(i, Vector3(x, 0.0, -4.0), Vector3(4.0, 2.5, 4.0), Color(0.45, 0.5, 0.55), TraversalBlockLinks.ALL_SIDES & ~TraversalBlockLinks.SIDE_POS_Z, [
		TraversalLink.ramp(Vector3(x, 0.0, 4.0), Vector3(x, 2.5, -2.0)),
	])
	_block(i, Vector3(x + 8.0, 0.0, 0.0), Vector3(2.5, 1.0, 2.5), Color(0.6, 0.45, 0.45))


func _build_scaffold_station(i: int) -> void:
	var x: float = _station_x[i]
	_sign(i, "5 · ANDAMIO DE LA BASE (escalera real)", Vector3(x, 0.0, 8.0))
	_base.set_base_center(Vector3(x, 0.0, 0.0), false)
	var res: Dictionary = _base.build_structure(&"base_high_wall", Vector2i(0, 0), 0, 0, &"", [], true)
	if not bool(res.get("ok", false)):
		push_warning("traversal_range: no se pudo construir el muro alto: %s" % str(res))


# --- Utilidades de escena -----------------------------------------------------------------------

func _publish(station: int, links: Array, surfaces: Array = []) -> void:
	EventBus.traversal_changed.emit(Vector2i(station, 0), links, surfaces)


## Bloque macizo trepable: caja, enlaces de izado/caída por las caras de `sides` (`TraversalBlockLinks`) y su
## cubierta. Se suma a lo ya publicado por la estación (`extra` y bloques anteriores).
func _block(station: int, base_pos: Vector3, size: Vector3, color: Color, sides: int = TraversalBlockLinks.ALL_SIDES, extra: Array = []) -> void:
	_box(base_pos, size, color)
	var links: Array = _station_links.get(station, [])
	links.append_array(extra)
	links.append_array(TraversalBlockLinks.for_block(base_pos, size, 0.0, sides))
	var surfaces: Array = _station_surfaces.get(station, [])
	surfaces.append(TraversalBlockLinks.top_surface(base_pos, size))
	_station_links[station] = links
	_station_surfaces[station] = surfaces
	_publish(station, links, surfaces)


## Caja estática de colisión (capa 1) apoyada en `base_pos` (centro de la cara inferior).
func _box(base_pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = base_pos + Vector3(0.0, size.y * 0.5, 0.0)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh_node.material_override = mat
	body.add_child(mesh_node)
	add_child(body)
	return body


## Escalera visual (sin colisión): dos largueros y peldaños cada 0,3 m.
func _ladder_mesh(foot: Vector3, height: float) -> void:
	var wood := Color(0.62, 0.45, 0.25)
	for sx: float in [-0.3, 0.3]:
		_visual_box(foot + Vector3(sx, height * 0.5, 0.0), Vector3(0.06, height, 0.06), wood)
	var rungs: int = int(height / 0.3)
	for r: int in range(1, rungs + 1):
		_visual_box(foot + Vector3(0.0, 0.3 * float(r), 0.0), Vector3(0.6, 0.04, 0.04), wood)


func _visual_box(center: Vector3, size: Vector3, color: Color) -> void:
	var mesh_node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_node.material_override = mat
	mesh_node.position = center
	add_child(mesh_node)


func _sign(_idx: int, text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = 0.0035
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.modulate = Color(1.0, 0.9, 0.4)
	label.outline_size = 12
	label.position = pos + Vector3(0.0, 3.2, 0.0)
	add_child(label)


func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(GROUND_SIZE_M, 1.0, GROUND_SIZE_M)
	col.shape = shape
	col.position = Vector3(GROUND_SIZE_M * 0.25, -0.5, 0.0)
	ground.add_child(col)
	var mesh_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE_M, GROUND_SIZE_M)
	mesh_node.mesh = plane
	mesh_node.position = Vector3(GROUND_SIZE_M * 0.25, 0.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.4, 0.38)
	mat.roughness = 1.0
	mesh_node.material_override = mat
	ground.add_child(mesh_node)
	add_child(ground)


func _brighten_environment() -> void:
	var env_node := find_child("WorldEnvironment", true, false) as WorldEnvironment
	if env_node != null and env_node.environment != null:
		var e: Environment = env_node.environment
		e.fog_enabled = false
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.78, 0.8, 0.84)
		e.ambient_light_energy = 1.0
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.55, 0.62, 0.72)
	var sun := find_child("SunLight", true, false) as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(1.0, 0.97, 0.9)
		sun.light_energy = 1.4
	# Luz de relleno desde el lado contrario para que ninguna cara quede negra
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.7
	fill.rotation_degrees = Vector3(-35.0, 222.0, 0.0)
	add_child(fill)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(16.0, 12.0)
	_hud.add_theme_font_size_override("font_size", 16)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hud)
	add_child(layer)
