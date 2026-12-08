class_name CommunitySaveLogic
extends RefCounted

## Serialización pura del núcleo de datos de la comunidad (roster, baúl, mochilas,
## contadores de ID y posición de base) para guardado/carga sin depender de escena.


static func export_core_state(
	id_gen: IdGenerator,
	base_position: Vector3,
	roster: CommunityRosterLogic,
	base_stash: BaseStashLogic,
	inventories: Dictionary,
	base_placed: bool = false
) -> Dictionary:
	var inv_out: Dictionary = {}
	for cid: StringName in inventories.keys():
		var inv: CharacterInventoryLogic = inventories[cid] as CharacterInventoryLogic
		if inv != null:
			inv_out[String(cid)] = inv.to_dict()

	return {
		"id_counters": id_gen.export_counters(),
		"base_placed": base_placed,
		"base_position": MathUtils.vec3_to_array(base_position),
		"roster": roster.to_dict(),
		"base_stash": base_stash.to_dict(),
		"inventories": inv_out,
	}


static func import_core_state(
	data: Dictionary,
	id_gen: IdGenerator,
	item_templates: Dictionary
) -> Dictionary:
	var counters_raw: Variant = data.get("id_counters", {})
	if counters_raw is Dictionary:
		id_gen.import_counters(counters_raw as Dictionary)
	else:
		id_gen.reset()

	var base_placed: bool = bool(data.get("base_placed", false))
	var base_pos: Vector3 = MathUtils.array_to_vec3(data.get("base_position", null), Vector3.ZERO)

	var roster_raw: Variant = data.get("roster", {})
	var roster: CommunityRosterLogic = CommunityRosterLogic.from_dict(
		roster_raw as Dictionary if roster_raw is Dictionary else {}
	)

	var stash_raw: Variant = data.get("base_stash", {})
	var base_stash := BaseStashLogic.new()
	if stash_raw is Dictionary:
		base_stash.from_dict(stash_raw as Dictionary, item_templates)

	var inventories: Dictionary = {}
	var inv_raw: Variant = data.get("inventories", {})
	var inv_dict: Dictionary = inv_raw as Dictionary if inv_raw is Dictionary else {}
	for cid: StringName in roster.get_alive_ids():
		var raw_char_inv: Variant = inv_dict.get(String(cid), null)
		var inv: CharacterInventoryLogic
		if raw_char_inv is Dictionary and not (raw_char_inv as Dictionary).is_empty():
			inv = CharacterInventoryLogic.from_dict(raw_char_inv as Dictionary, item_templates, id_gen)
		else:
			inv = CharacterInventoryLogic.new(cid, item_templates, id_gen)
		inventories[cid] = inv

	return {
		"base_placed": base_placed,
		"base_position": base_pos,
		"roster": roster,
		"base_stash": base_stash,
		"inventories": inventories,
	}
