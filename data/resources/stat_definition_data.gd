class_name StatDefinitionData
extends Resource

## Definición de los 7 stats del personaje:
## - 6 stats base tirados según la fórmula y límites configurados en `ProgressionConfigData`.
## - Reducción de daño % arranca en 0 (no se tira; sube por equipo, puntos y habilidades).

const STAT_MAX_HP: StringName = &"max_hp"
const STAT_MAX_STAMINA: StringName = &"max_stamina"
const STAT_STAMINA_REGEN: StringName = &"stamina_regen"
const STAT_MOBILITY: StringName = &"mobility"
const STAT_CARRY_CAPACITY: StringName = &"carry_capacity"
const STAT_DODGE_COOLDOWN: StringName = &"dodge_cooldown"
const STAT_DAMAGE_REDUCTION: StringName = &"damage_reduction"

const ROLLED_STAT_ORDER: Array[StringName] = [
	STAT_MAX_HP,
	STAT_MAX_STAMINA,
	STAT_STAMINA_REGEN,
	STAT_MOBILITY,
	STAT_CARRY_CAPACITY,
	STAT_DODGE_COOLDOWN,
]

const STAT_ORDER: Array[StringName] = [
	STAT_MAX_HP,
	STAT_MAX_STAMINA,
	STAT_STAMINA_REGEN,
	STAT_MOBILITY,
	STAT_CARRY_CAPACITY,
	STAT_DODGE_COOLDOWN,
	STAT_DAMAGE_REDUCTION,
]

const STAT_LABELS: Dictionary = {
	&"max_hp": "Vida",
	&"max_stamina": "Stamina",
	&"stamina_regen": "Recuperación",
	&"mobility": "Movilidad",
	&"carry_capacity": "Capacidad de carga",
	&"dodge_cooldown": "Cooldown esquive",
	&"damage_reduction": "Reducción de daño %",
}

@export var stat_id: StringName = STAT_MAX_HP
@export var display_name: String = "Vida"


static func get_stat_label(p_stat_id: StringName) -> String:
	return str(STAT_LABELS.get(p_stat_id, String(p_stat_id)))


static func is_rolled_stat(p_stat_id: StringName) -> bool:
	return ROLLED_STAT_ORDER.has(p_stat_id)


static func roll_stat(config: ProgressionConfigData = null, rng: RandomNumberGenerator = null) -> int:
	var cfg: ProgressionConfigData = config if config != null else GameDataCatalog.load_progression_config()
	var dice_count: int = maxi(1, cfg.stat_roll_dice_count)
	var dice_sides: int = maxi(2, cfg.stat_roll_dice_sides)
	var s: int = cfg.stat_roll_dice_offset
	for _i: int in dice_count:
		s += rng.randi_range(1, dice_sides) if rng != null else randi_range(1, dice_sides)
	if s >= cfg.stat_roll_overdrive_threshold and cfg.stat_roll_overdrive_chance > 0.0:
		for _step: int in maxi(0, cfg.stat_roll_overdrive_max_steps):
			if s >= cfg.stat_roll_max:
				break
			var roll_f: float = rng.randf() if rng != null else randf()
			if roll_f >= cfg.stat_roll_overdrive_chance:
				break
			s += 1
	return clampi(s, cfg.stat_roll_min, cfg.stat_roll_max)


static func roll_all_stats(config: ProgressionConfigData = null, rng: RandomNumberGenerator = null) -> Dictionary:
	var cfg: ProgressionConfigData = config if config != null else GameDataCatalog.load_progression_config()
	var rolled: Dictionary = {}
	for sid: StringName in ROLLED_STAT_ORDER:
		rolled[sid] = roll_stat(cfg, rng)
	return rolled
