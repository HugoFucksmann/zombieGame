class_name MutantDetourLogic
extends RefCounted

## Rodeo de obstáculos anchos (coches, esquinas de edificio, muros largos, entrantes) por seguimiento de pared, al
## estilo del algoritmo "bug": se activa cuando el detector de atasco ve que el mutado no avanza contra un muro (o,
## sin física, cuando el bloqueador lo frena) y entonces camina a lo largo del muro siempre por el mismo lado, doblando
## sus esquinas, hasta que el objetivo ya no queda detrás del último muro tocado. Solo cambia de lado si se atasca varias
## veces seguidas (esquina cerrada). No es búsqueda de caminos: un fondo de saco muy profundo puede agotar el tiempo.
## Puro: lee y escribe el estado transitorio del `MutantRecord`.

## Duración de un rodeo (s) y prórroga máxima tras cambiar de lado.
const DURATION_SEC: float = 4.0
const FLIPPED_DURATION_SEC: float = 6.0
## Atascos seguidos durante un rodeo antes de probar el otro lado.
const STALLS_TO_FLIP: int = 2
## Sin contacto con el muro durante este tiempo y con el objetivo ya no detrás del último muro = superado.
const FREE_EXIT_SEC: float = 0.45
## El objetivo cuenta como "detrás del muro" si su dirección va contra la normal más que esto.
const BEHIND_WALL_DOT: float = -0.15
## Sin contacto: cuánto se curva la marcha hacia el último muro para doblar su esquina.
const CORNER_PULL: float = 0.8
## Cuánto tiempo se recuerda el lado tras terminar un rodeo.
const MEMORY_SEC: float = 3.0
## Peso del objetivo frente a la tangente del muro mientras se rodea, y leve atracción al muro para no despegarse.
const GOAL_BLEND: float = 0.25
const HUG_WALL: float = 0.15


static func is_active(rec: MutantRecord) -> bool:
	return rec.detour_timer > 0.0 and rec.detour_side != 0.0


## El detector de atasco vio que no avanza: inicia el rodeo, lo prorroga o, tras varios atascos, cambia de lado.
static func on_stalled(rec: MutantRecord, desired_dir: Vector3) -> void:
	if is_active(rec):
		rec.detour_stalls += 1
		if rec.detour_stalls >= STALLS_TO_FLIP:
			rec.detour_side = -rec.detour_side
			rec.detour_stalls = 0
			rec.detour_timer = FLIPPED_DURATION_SEC
		else:
			rec.detour_timer = maxf(rec.detour_timer, DURATION_SEC)
		rec.detour_free_time = 0.0
		return
	start(rec, desired_dir)


static func start(rec: MutantRecord, desired_dir: Vector3) -> void:
	rec.detour_side = pick_side(rec, desired_dir)
	rec.detour_last_normal = rec.wall_normal
	rec.detour_timer = DURATION_SEC
	rec.detour_stalls = 0
	rec.detour_free_time = 0.0


## Lado de rodeo: el recordado si lo hay; si no, el de la tangente del muro más alineada con el objetivo; si no se
## conoce el muro, uno fijo por id (reparte la horda entre ambos lados).
static func pick_side(rec: MutantRecord, desired_dir: Vector3) -> float:
	if rec.detour_memory_timer > 0.0 and rec.detour_side != 0.0:
		return rec.detour_side
	var flat: Vector3 = MathUtils.flat_direction(desired_dir)
	if rec.wall_normal.length_squared() > 0.01 and flat.length_squared() > 0.01:
		var along: float = tangent(rec.wall_normal, 1.0).dot(flat)
		if absf(along) > 0.05:
			return 1.0 if along > 0.0 else -1.0
	return SteeringNavUtils.hash_turn_dir(rec.mutant_id)


## Tangente del muro (normal en planta hacia el mutado) para un lado: `side` elige una de las dos direcciones a lo largo
## del muro, y la convención es la misma en todas sus caras, así que al doblar una esquina se sigue por el mismo lado.
static func tangent(wall_normal: Vector3, side: float) -> Vector3:
	var n := Vector3(wall_normal.x, 0.0, wall_normal.z).normalized()
	return Vector3(-n.z, 0.0, n.x) * side


## Dirección de marcha mientras se rodea (o `Vector3.ZERO` si no hay rodeo). Avanza los temporizadores.
## `has_contacts`: hay información de contacto (NEAR: cuerpo físico; MID/FAR: normal estimada por
## `MutantAiLogic.resolve_light_move`); sin ella el rodeo dura lo que su temporizador.
static func steer(rec: MutantRecord, flat_desired: Vector3, dt: float, has_contacts: bool) -> Vector3:
	rec.detour_memory_timer = maxf(0.0, rec.detour_memory_timer - dt)
	if not is_active(rec):
		return Vector3.ZERO
	rec.detour_timer = maxf(0.0, rec.detour_timer - dt)
	var touching: bool = rec.wall_normal.length_squared() > 0.01
	if touching:
		rec.detour_last_normal = rec.wall_normal
	var last_n := Vector3(rec.detour_last_normal.x, 0.0, rec.detour_last_normal.z)
	var knows_wall: bool = last_n.length_squared() > 0.01
	if has_contacts and not touching:
		rec.detour_free_time += dt
		var goal_behind: bool = knows_wall and flat_desired.dot(last_n.normalized()) < BEHIND_WALL_DOT
		if rec.detour_free_time >= FREE_EXIT_SEC and not goal_behind:
			finish(rec)
			return Vector3.ZERO
	else:
		rec.detour_free_time = 0.0
	if rec.detour_timer <= 0.0:
		finish(rec)
		return Vector3.ZERO
	var along: Vector3
	if knows_wall:
		var n: Vector3 = last_n.normalized()
		along = tangent(n, rec.detour_side)
		# Pegado al muro: leve atracción para no despegarse; sin contacto: curva hacia él para doblar la esquina.
		along -= n * (HUG_WALL if touching else CORNER_PULL)
	else:
		along = Vector3(-flat_desired.z, 0.0, flat_desired.x) * rec.detour_side
	return MathUtils.flat_direction(along + flat_desired * GOAL_BLEND)


static func finish(rec: MutantRecord) -> void:
	rec.detour_timer = 0.0
	rec.detour_free_time = 0.0
	rec.detour_stalls = 0
	rec.detour_memory_timer = MEMORY_SEC


static func cancel(rec: MutantRecord) -> void:
	finish(rec)
	rec.detour_last_normal = Vector3.ZERO
	rec.detour_memory_timer = 0.0
	rec.detour_side = 0.0
