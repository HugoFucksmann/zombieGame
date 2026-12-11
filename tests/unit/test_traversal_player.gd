class_name TestTraversalPlayer
extends TestCaseBase

## Interacción del jugador con enlaces de traversal: búsqueda por alcance/orientación, avisos, inicio de cruce y clips.

const ABILITY_PLAYER_EDGE_M := 2.2


func run() -> void:
	_test_find_vault_needs_facing()
	_test_find_ladder_both_ends()
	_test_find_respects_ability_and_height()
	_test_prompt_text()
	_test_drop_only_at_edge()
	_test_begin_link_styles()
	_test_clip_selection_and_libs()
	_test_input_frame_interact_roundtrip()
	_test_feed_tracks_event_bus()
	_test_registry_spatial_index()


func _reg(link: TraversalLink) -> TraversalRegistry:
	var r := TraversalRegistry.new()
	r.set_chunk_links(Vector2i.ZERO, [link])
	return r


func _ability() -> TraversalAbility:
	return TraversalAbility.make(ABILITY_PLAYER_EDGE_M, true, 4.0)


func _test_find_vault_needs_facing() -> void:
	var link := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(0, 0, 1), Vector3(0, 0, -1), 1.5, true)
	var r: TraversalRegistry = _reg(link)
	var hit: Dictionary = TraversalInteractionLogic.find(r, Vector3(0, 0, 1.2), Vector3(0, 0, -1), _ability())
	assert_false(hit.is_empty(), "mirando hacia la salida se ofrece el vault")
	assert_false(bool(hit["reverse"]), "lado directo")
	var away: Dictionary = TraversalInteractionLogic.find(r, Vector3(0, 0, 1.2), Vector3(0, 0, 1), _ability())
	assert_true(away.is_empty(), "de espaldas a la salida no se ofrece")
	var from_other: Dictionary = TraversalInteractionLogic.find(r, Vector3(0, 0, -1.2), Vector3(0, 0, 1), _ability())
	assert_true(bool(from_other.get("reverse", false)), "desde el otro lado usa el sentido inverso")
	assert_true(TraversalInteractionLogic.find(r, Vector3(5, 0, 1.2), Vector3(0, 0, -1), _ability()).is_empty(), "lejos no hay enlace")


func _test_find_ladder_both_ends() -> void:
	var link := TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0, 0, 0), Vector3(0, 4, 0.4), 4.0, true)
	var r: TraversalRegistry = _reg(link)
	var up: Dictionary = TraversalInteractionLogic.find(r, Vector3(0, 0, 0.5), Vector3.ZERO, _ability())
	assert_false(up.is_empty(), "al pie se ofrece subir")
	assert_false(bool(up["reverse"]), "subir = sentido directo")
	var down: Dictionary = TraversalInteractionLogic.find(r, Vector3(0, 4, 0.5), Vector3.ZERO, _ability())
	assert_true(bool(down.get("reverse", false)), "arriba se ofrece bajar")
	assert_true(TraversalInteractionLogic.prompt_text(link, false).contains("Subir"), "texto subir")
	assert_true(TraversalInteractionLogic.prompt_text(link, true).contains("Bajar"), "texto bajar")


func _test_find_respects_ability_and_height() -> void:
	var high := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(0, 0, 1), Vector3(0, 0, -1), 3.0, true)
	assert_true(TraversalInteractionLogic.find(_reg(high), Vector3(0, 0, 1.2), Vector3(0, 0, -1), _ability()).is_empty(), "un borde de 3 m supera al jugador")
	var ladder := TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3.ZERO, Vector3(0, 4, 0), 4.0, true)
	var no_ladder: TraversalAbility = TraversalAbility.make(2.2, false, 4.0)
	assert_true(TraversalInteractionLogic.find(_reg(ladder), Vector3(0, 0, 0.2), Vector3.ZERO, no_ladder).is_empty(), "sin habilidad de escalera no se ofrece")
	assert_true(TraversalInteractionLogic.find(null, Vector3.ZERO, Vector3.ZERO, _ability()).is_empty(), "sin registro no hay enlace")


func _test_prompt_text() -> void:
	var drop := TraversalLink.crossing(TraversalLink.Kind.DROP, Vector3(0, 3, 0), Vector3(0, 0, 1), 3.0, false)
	assert_true(TraversalInteractionLogic.prompt_text(drop, false).contains("Saltar"), "texto de caída")
	var mantle := TraversalLink.crossing(TraversalLink.Kind.MANTLE, Vector3.ZERO, Vector3(0, 2, -0.5), 2.0, false)
	assert_true(TraversalInteractionLogic.prompt_text(mantle, false).contains("Trepar"), "texto de izado")


func _test_begin_link_styles() -> void:
	var st := TraversalState.new()
	var ladder := TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0, 0, 0), Vector3(0, 4, 0), 4.0, true)
	st.begin_link(ladder, false, Vector3(0.3, 0, 0.3), 0.75)
	assert_true(st.style == TraversalMotion.Style.LADDER, "escalera → estilo LADDER")
	assert_true(st.start.is_equal_approx(Vector3.ZERO), "se monta desde el pie exacto")
	assert_near(st.duration, TraversalState.LADDER_MOUNT_SEC + 4.0 / TraversalState.LADDER_SPEED_MPS, 0.01, "duración por altura")
	st.begin_link(ladder, true, Vector3(0, 4, 0), 0.75)
	assert_true(st.start.is_equal_approx(Vector3(0, 4, 0)) and st.end.is_equal_approx(Vector3.ZERO), "bajar invierte")
	var fence := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(0, 0, 1), Vector3(0, 0, -1), 1.5, true)
	st.begin_link(fence, false, Vector3(0, 0, 1.1), 0.75)
	assert_true(st.style == TraversalMotion.Style.ARC and st.is_active(), "vault → ARC")
	var guard := 0
	while not st.step(0.05) and guard < 200:
		guard += 1
	assert_true(st.position().is_equal_approx(Vector3(0, 0, -1)), "termina en la salida")
	assert_near(TraversalState.yaw_for(Vector3.ZERO, Vector3(0, 0, -1), 9.0), 0.0, 0.001, "yaw hacia -Z")


func _test_clip_selection_and_libs() -> void:
	assert_true(ClipSelectionLogic.traversal_clip(TraversalMotion.Style.LADDER, 0.0) == &"loose/climbing_ladder", "clip escalera")
	assert_true(ClipSelectionLogic.traversal_clip(TraversalMotion.Style.DROP, 3.0) == &"loose/fall_high_pj", "caída alta")
	assert_true(ClipSelectionLogic.traversal_clip(TraversalMotion.Style.DROP, 0.8) == &"loose/jump_over_pj", "caída corta")
	assert_true(ClipSelectionLogic.traversal_clip(TraversalMotion.Style.ARC, 0.0) == &"loose/jump_over_pj", "vault")
	var lib: AnimationLibrary = ClipMotionDriver.load_library("loose")
	assert_true(lib != null, "librería loose carga")
	if lib == null:
		return
	for key: StringName in [&"climbing_ladder", &"jump_over_pj", &"hanging_idle", &"fall_high_pj"]:
		assert_true(lib.has_animation(key), "loose tiene %s" % key)
	assert_true(lib.get_animation(&"climbing_ladder").get_meta("climb_speed", 0.0) > 0.05, "escalera con climb_speed")


func _test_input_frame_interact_roundtrip() -> void:
	var f := PlayerInputFrame.new()
	f.interact_pressed = true
	assert_true(PlayerInputFrame.from_dict(f.to_dict()).interact_pressed, "interact viaja por red/guardado")


func _test_feed_tracks_event_bus() -> void:
	var r := TraversalRegistry.new()
	var feed := TraversalFeedProbe.make(r)
	var link := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(0, 0, 1), Vector3(0, 0, -1), 1.5, true)
	EventBus.traversal_changed.emit(Vector2i(3, 3), [link], [])
	assert_eq(r.link_count(), 1, "el feed recibe los enlaces del chunk")
	EventBus.world_chunk_unloaded.emit(Vector2i(3, 3))
	assert_eq(r.link_count(), 0, "y los quita al descargar")
	feed.unbind()
	EventBus.traversal_changed.emit(Vector2i(3, 3), [link], [])
	assert_eq(r.link_count(), 0, "desenlazado no recibe más")


class TraversalFeedProbe:
	static func make(r: TraversalRegistry) -> TraversalLinkFeed:
		var f := TraversalLinkFeed.new()
		f.bind(r)
		return f


func _test_registry_spatial_index() -> void:
	var r := TraversalRegistry.new()
	var near := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(1, 0, 1), Vector3(1, 0, -1), 1.5, true)
	var far := TraversalLink.crossing(TraversalLink.Kind.VAULT, Vector3(500, 0, 1), Vector3(500, 0, -1), 1.5, true)
	var ramp := TraversalLink.ramp(Vector3(40, 0, 0), Vector3(40, 3, 10))
	r.set_chunk_links(Vector2i(0, 0), [near, ramp])
	r.set_chunk_links(Vector2i(30, 0), [far])
	assert_eq(r.link_count(), 3, "cuenta todos los enlaces")
	assert_eq(r.ramp_links().size(), 1, "índice de rampas")
	var q: Array[TraversalLink] = r.links_near(Vector3(0, 0, 0), 5.0)
	assert_true(q.has(near) and not q.has(far), "la consulta espacial devuelve solo lo cercano")
	var span := TraversalLink.crossing(TraversalLink.Kind.LADDER, Vector3(0, 0, 0), Vector3(40, 4, 0), 4.0, true)
	r.set_chunk_links(Vector2i(1, 0), [span])
	var again: Array[TraversalLink] = r.links_near(Vector3(20, 0, 0), 30.0)
	assert_eq(again.count(span), 1, "un enlace indexado por dos celdas no se duplica")
	r.clear_chunk(Vector2i(30, 0))
	assert_eq(r.link_count(), 3, "se reconstruye tras descargar un chunk")
	assert_false(r.all_links().has(far), "el enlace descargado desaparece del caché")


func _test_drop_only_at_edge() -> void:
	var drop := TraversalLink.crossing(TraversalLink.Kind.DROP, Vector3(0, 3, -2.6), Vector3(0, 0, -4.4), 3.0, false)
	var r: TraversalRegistry = _reg(drop)
	var out: Vector3 = Vector3(0, 0, -1)
	assert_true(TraversalInteractionLogic.find(r, Vector3(0, 3, -1.2), out, _ability()).is_empty(), "lejos del borde no se ofrece la caída")
	assert_false(TraversalInteractionLogic.find(r, Vector3(0, 3, -2.2), out, _ability()).is_empty(), "en el borde sí")
	assert_true(TraversalInteractionLogic.find(r, Vector3(0, 3, -2.2), Vector3(0, 0, 1), _ability()).is_empty(), "de espaldas al vacío no")
