class_name BaseGridCommandValidator
extends RefCounted

## Validación de comandos de construcción bajo autoridad única (no muta estado).


## Valida comandos de construcción bajo autoridad única sin mutar estado todavía.
static func validate_command(
	grid: BaseGridLogic,
	cmd: Dictionary,
	actor_positions: Array[Vector3] = [],
	unlocked_blueprints: Array = []
) -> Dictionary:
	var action := StringName(str(cmd.get("action", "")))
	match action:
		&"place":
			var piece_id := StringName(str(cmd.get("piece_id", "")))
			var cell: Vector2i = cmd.get("cell", Vector2i.ZERO) as Vector2i
			var level: int = int(cmd.get("level", 0))
			var rot_steps: int = int(cmd.get("rot_steps", 0))
			var check: Dictionary = grid.can_place(piece_id, cell, level, unlocked_blueprints, rot_steps)
			if not bool(check["ok"]):
				return {"ok": false, "action": action, "reason": str(check["reason"])}
			var piece: BasePieceData = grid.get_piece(piece_id)
			if BasePlacementRulesLogic.would_overlap_actor(cell, level, piece, actor_positions, grid.base_center, grid.config, 0.45, rot_steps):
				return {"ok": false, "action": action, "reason": "No podés construir sobre un superviviente o mutado"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"costs": {"scrap": piece.scrap_cost, "alloy": piece.advanced_cost},
			}
		&"repair":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not grid.structures.has(sid):
				return {"ok": false, "action": action, "reason": "Estructura no encontrada"}
			var costs: Dictionary = grid.compute_repair_costs(sid)
			if int(costs["scrap"]) <= 0 and int(costs["alloy"]) <= 0:
				return {"ok": false, "action": action, "reason": "No necesita reparación"}
			return {"ok": true, "action": action, "reason": "", "costs": costs}
		&"demolish":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not grid.structures.has(sid):
				return {"ok": false, "action": action, "reason": "Estructura no encontrada"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"refunds": grid.compute_demolish_refunds(sid),
			}
		&"toggle_door":
			var sid := StringName(str(cmd.get("structure_id", "")))
			if sid == &"" or not grid.structures.has(sid):
				return {"ok": false, "action": action, "reason": "Puerta no encontrada"}
			var rec: Dictionary = grid.structures[sid] as Dictionary
			var piece: BasePieceData = grid.get_piece(rec.get("piece_id", &"") as StringName)
			if piece == null or not piece.is_door:
				return {"ok": false, "action": action, "reason": "La pieza no es una puerta"}
			return {"ok": true, "action": action, "reason": ""}
		&"salvage_debris":
			var did := StringName(str(cmd.get("debris_id", "")))
			if did == &"" or not grid.debris.has(did):
				return {"ok": false, "action": action, "reason": "Escombro no encontrado"}
			return {
				"ok": true,
				"action": action,
				"reason": "",
				"refunds": grid.compute_debris_refunds(did),
			}
		_:
			return {"ok": false, "action": action, "reason": "Comando de construcción desconocido"}
