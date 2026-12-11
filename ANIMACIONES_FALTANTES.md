# Animaciones: estado y faltantes

Estado de los clips Mixamo del jugador/compañeros (`assets/animations/libs/survivors`, `shared`). Los de mutados están en `zombies/`.

## Qué descargar primero (prioridad) y cómo

Claude no puede bajar de Mixamo (pide login de Adobe; el MCP de Blender solo busca en Poly Haven, Sketchfab y Poly Pizza). Se descargan a mano:

1. **Golpes melee con arma** (3–4 clips: tajo horizontal, tajo vertical, estocada, golpe pesado). Buscar "melee", "sword slash", "great sword slash", "axe swing", "baseball bat swing".
2. **Recarga y disparo de pistola**; **recarga de escopeta**.
3. **Ballesta / arco**: apuntar y disparar (ya hay `pro_longbow` para arco).
4. **Agachado desarmado/melee**: caminar y correr.
5. **Equipar / guardar arma**.

Ajustes de exportación en Mixamo: *FBX Binary*, **Without Skin**, 30 fps, sin "In Place" si es un movimiento que avanza (carreras) y **con** "In Place" para golpes y recargas. Guardar en `assets/animations/fbx/survivors/<pack>/` y regenerar con `godot --headless --path . -s tools/build_anim_libraries.gd`.

## Correcciones aplicadas

- **Carreras "agachadas"**: los clips de carrera (sobre todo `pro_longbow/standing_run_*`, que usan melee y desarmado) inclinan el torso hasta ~30°. `ClipMotionDriver.straighten_torso` limita la inclinación a 12° mientras el personaje se desplaza.
- **Golpe melee**: el arma hace un barrido procedural sincronizado con el golpe (`HumanoidRigBuilder.apply_melee_swing`), porque no hay clips de melee con arma.

## Integradas

| Situación | Clip |
|---|---|
| Idle / caminar / correr / sprint con rifle, escopeta, SMG (8 direcciones) | `pro_rifle/*` |
| Apuntar quieto, agachado, caminar agachado | `pro_rifle/idle_aiming`, `idle_crouching*`, `walk_crouching_*` |
| Pistola: idle, caminar, correr, strafe, atrás, agachado quieto | `pistol/*` |
| Francotirador apuntando | `basic_shooter/rifle_aiming_idle` |
| Disparo y recarga (tren superior, mezclado sobre piernas) | `basic_shooter/firing_rifle`, `reloading` |
| Melee / desarmado: idle, caminar y correr | `loose/neutral_idle`, `loose/idle`, `pro_longbow/standing_walk_*`, `standing_run_*` |
| Golpe melee (puñetazo; patada si sprinta) | `pro_longbow/standing_melee_punch`, `standing_melee_kick` |
| Esquive en 4 direcciones | `pro_longbow/standing_dodge_*` |
| Reacción a golpe | `basic_shooter/hit_reaction` (alterno `standing_react_small_from_front`) |
| Muerte (**nuevo**: se elige al azar entre varias) | rifle/pistola: `pro_rifle/death_*` (5); melee/desarmado: `pro_longbow/standing_death_*` + `death_from_right` |

## Integradas desde `mixamo_nuevas` (descarga reciente)

| Clip | Librería / clave | Uso |
|---|---|---|
| Pistol Aim, Shooting Pistol, Reloading | `pistol/pistol_aim`, `pistol_shoot`, `pistol_reload` | Idle apuntando, disparo y recarga con pistola (`ClipSelectionLogic.idle_clip`/`fire_clip`/`reload_clip`) |
| Crouched Walking / Run | `pro_longbow/crouched_walk`, `crouched_run` | Caminar agachado en melee/desarmado (hacia adelante) |
| Great Sword Slash, Stabbing, Stable Sword Outward Slash, Melee 360 High | `pro_melee/great_sword_slash`, `stabbing`, `sword_outward_slash`, `melee_360_high` | **Disponibles, sin conectar**: faltan sus ventanas de golpe en `MeleeSwingClips` |
| Flying Back Death, Shoulder Hit And Fall | `pro_melee/flying_back_death`, `shoulder_hit_and_fall` | Muertes posibles en melee/desarmado |
| Standing Aim Idle 01 | `pro_longbow/standing_aim_idle_01` | Disponible (arco/ballesta) |
| Open Door Outwards, Picking Up, Sitting Idle, Vault Over Box | `loose/open_door_outwards`, `picking_up`, `sitting_idle`, `vault_over_box` | **Disponibles, sin conectar**: no hay mecánica de puerta/recoger/campamento/vault de jugador |

`Standing Aim Overdraw`, `Standing Draw Arrow` y `Standing React Small From Front` ya existían en `pro_longbow` y no se duplicaron.

## Disponibles pero sin integrar (no hay mecánica en el juego todavía)

- Salto y caída: `pro_rifle/jump_up|loop|down`, `pistol/pistol_jump*`, `basic_shooter/rifle_jump`, `pro_longbow/fall_a_*`, `standing_dive_forward`, y los FBX `dodge_fall/` (`caer_simple`, `caer_y_rodar`, `rodar_esquive`).
- Granada: `basic_shooter/toss_grenade`.
- Giro en el lugar: `pro_rifle/turn_90_*`, `crouching_turn_90_*`, `basic_shooter/turn_*`, `pro_longbow/standing_turn_90_*`.
- Bloqueo: `pro_longbow/standing_block`.
- Transición de pistola agachado: `pistol/pistol_stand_to_kneel`, `pistol_kneel_to_stand`.
- Variantes `*_arc` de pistola (movimiento con apuntado en arco).
- Idles alternos: `loose/idle_1`, `idle_2`, `pro_longbow/standing_idle_02_looking`, `standing_idle_03_examine` (se pueden usar como idle de espera largo).
- Arco: `pro_longbow/standing_aim_*`, `draw_arrow`, `equip_bow`, `disarm_bow`.

## Faltan (no existen en los packs; hay que conseguirlas en Mixamo u otro origen)

1. **Melee con arma**: tajo horizontal, tajo vertical, estocada y golpe pesado (hacha, bate, machete, cuchillo). Hoy el ataque con arma usa el puñetazo, y por eso no coincide con lo que se ve.
2. **Melee: caminar/correr agachado y apuntar**: en postura melee/desarmado agachado se usan los clips de rifle.
3. **Recarga de pistola** (hoy se usa la de rifle).
4. **Recarga de escopeta** (cartucho a cartucho) y de **francotirador** (cerrojo).
5. **Ballesta**: apuntar, disparar y recargar. Hoy cae a la postura de rifle.
6. **Disparo de pistola** (hoy se usa el de rifle) y **correr agachado con pistola**.
7. **Equipar/guardar arma**: sacar pistola de la funda, colgar el rifle a la espalda, cambiar entre melee y arma de fuego.
8. **Interacciones**: abrir puerta, recoger objeto del suelo, saquear contenedor, usar botiquín/medicina, construir/reparar en la base.
9. **Reacciones a golpe direccional** (frente/espalda/costados) y **aturdimiento/derribo** (para golpes de mutados pesados).
10. **Muerte por melee/explosión** (lanzado hacia atrás) y **muerte agachado** con arma larga (solo hay con headshot).
11. **Compañeros**: sentarse junto al fuego, hablar/gesticular, dormir, curar a otro, hacer guardia (para la escena de campamento).
12. **Trepar/saltar obstáculos** (vault) y escalera. **Mutados ya integrados** (`creature/mutant_jump_wall` = vault, `creature/mutant_jump_wall2` = izado, `loose/climbing_ladder` = escalera, `creature/zombie_fall_land` = caída dura). **Pendientes**: lo mismo para el jugador/compañeros (en `Desktop/animations` hay `Climbing Ladder`, `Jumping_pj_run_mid`, `Hanging Idle`, `caida_pj_alto`, sin integrar) y un descenso de escalera (`ladder_down`; hoy se reutiliza la misma trepa).
13. **Mutados**: ataque por tipo (embestida, golpe en área, escupir/lanzar), aturdimiento y muerte por tipo; hoy `creature/mutant_*` y `scary_zombie/*` cubren lo básico.
