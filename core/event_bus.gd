extends Node

## Bus central de eventos entre módulos (Autoload: EventBus).
## Ningún módulo en features/ debe referenciar nodos o scripts de otro módulo;
## toda comunicación cruzada pasa por estas señales usando IDs (StringName).
## Se agregan señales conforme se diseñan y completan los módulos.

# --- Combate ---
signal aim_state_changed(entity_id: StringName, is_aiming: bool, weapon_id: StringName, reticle_type: int)
signal melee_attack_performed(attacker_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName)
signal shot_fired(shooter_id: StringName, origin: Vector3, direction: Vector3, weapon_id: StringName, max_range: float, damage: float)
signal damage_requested(target_id: StringName, amount: float, source_id: StringName, hit_position: Vector3, is_melee: bool)
signal hit_confirmed(target_id: StringName, amount: float, killed: bool, hit_position: Vector3)
signal entity_died(entity_id: StringName, entity_type: StringName, position: Vector3)
signal combat_hud_updated(
	entity_id: StringName,
	hp: float,
	max_hp: float,
	stamina: float,
	max_stamina: float,
	ammo: int,
	max_ammo: int,
	reloading: bool,
	is_aiming: bool,
	reticle_type: int,
	ranged_name: String,
	melee_name: String
)
