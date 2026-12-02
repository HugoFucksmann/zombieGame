# Modelos 3D (`.glb`)

Modelos generados desde `assets/3d_refs/` manteniendo los IDs de `data/`.

## Carpetas actuales

- `assets/models/`:
  - `characters/` (8 `.glb`: las 6 clases jugables + `medic`, `mechanic`).
  - `zombies/` (6 `.glb`: 5 variantes de común + `tank_juggernaut`).
  - `weapons_ranged/` (6 `.glb`) y `weapons_melee/` (5 `.glb`).
  - `props/` (5 `.glb`: `ammo_crate`, `burn_barrel`, `concrete_barricade`, `medkit_case`, `supply_crate`).
- `assets/models_v2/`: iteraciones v2 de `characters/` (`breacher`, `gunslinger`, `hunter`, `raider`, `sniper`) y pruebas (`equipment_test/`, `trellis_test/`).

> **Estado en runtime**: `PlayerVisualRig` intenta cargar un rig esquelético desde `res://assets/models_v3/characters/breacher_rigged.glb` (aún no generado) y usa el rig procedural de `HumanoidRigBuilder` como respaldo.
