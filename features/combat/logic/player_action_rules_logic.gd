class_name PlayerActionRulesLogic
extends RefCounted

## Reglas puras de intención de acción primaria y cancelación de recarga del jugador.
## Separa la decisión lógica (sin nodos 3D ni escena) de la ejecución en `PlayerWeaponCoordinator`.

enum PrimaryIntent {
	NONE = 0,
	RANGED = 1,
	MELEE = 2,
}


static func resolve_primary_intent(
	is_dodging: bool,
	is_aiming: bool,
	is_reloading: bool,
	wants_aim_input: bool,
	has_ranged: bool,
	has_melee: bool,
	primary_pressed: bool
) -> Dictionary:
	## Devuelve {"intent": PrimaryIntent, "cancel_reload": bool}.
	if is_dodging:
		return {"intent": PrimaryIntent.NONE, "cancel_reload": false}

	if is_reloading:
		# Si intenta disparar manteniendo apuntado con arma a distancia, espera sin cancelar recarga ni lanzar melee accidental.
		if wants_aim_input and has_ranged:
			return {"intent": PrimaryIntent.NONE, "cancel_reload": false}
		if primary_pressed and has_melee:
			return {"intent": PrimaryIntent.MELEE, "cancel_reload": true}
		return {"intent": PrimaryIntent.NONE, "cancel_reload": false}

	if is_aiming and has_ranged:
		return {"intent": PrimaryIntent.RANGED, "cancel_reload": false}

	if primary_pressed and has_melee and not (wants_aim_input and has_ranged):
		return {"intent": PrimaryIntent.MELEE, "cancel_reload": false}

	return {"intent": PrimaryIntent.NONE, "cancel_reload": false}
