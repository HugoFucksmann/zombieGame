# core/

Única capa compartida permitida entre todos los módulos de `res://features/`.

## Reglas

- `core/` **no** depende de `data/` ni de `features/`.
- Toda comunicación entre módulos ocurre mediante señales en `EventBus` y referencias por ID (`StringName`).
- La lectura local de controles está aislada en `InputActions` -> `PlayerInputFrame` para mantener la lógica lista para autoridad de servidor.

## Contrato de obstáculos (para el futuro módulo de mundo)

Zombis y compañeros deciden si pueden superar un obstáculo con `ObstacleProbeUtils`. El mundo solo declara el **tipo**; la **altura la mide la sonda** (no se declara ni se cuenta en bloques).

- Todo obstáculo es un `StaticBody3D` en la capa de colisión 1.
- Superable por zombis/compañeros: añadirlo al grupo `EntityTags.GROUP_CLIMBABLE_OBSTACLE` (vallas, barricadas, vehículos). Los muros lisos **no** llevan el grupo y nunca se superan. `GROUP_VAULTABLE_OBSTACLE` es el nombre legado y se trata igual.
- Opcional: metadato `EntityTags.META_OBSTACLE_KIND` (`fence`, `barricade`, `vehicle`, `wall`) para sonido y reacciones al chocar.
- Requisitos geométricos de un escalable:
  - Espesor entre 0,15 y ~0,8 m (la altura se mide 0,06 m dentro de la cara frontal y el aterrizaje a 1,15 m).
  - Espacio libre encima (sin techos ni voladizos) y detrás (zona de caída de ~1,2 m).
  - Altura medible hasta 2,4 m; más alto se reporta `TOO_TALL_HEIGHT` y no se supera.
- La sonda devuelve, además de los bloqueos: `climbable`, `barrier_height` (m sobre los pies; `-1` si no es escalable, `99` si es demasiado alto), `obstacle_kind`, `landing_pos`, `vault_landing_ok` y `landing_free`. `is_vaultable` se mantiene por compatibilidad (escalable con borde bajo el pecho).
- La sonda mide además la extensión lateral del obstáculo escalable (`extent_left` / `extent_right`, m; `> EXTENT_MAX` = sigue más allá) para decidir si rodearlo.
- Verificación con física real: `godot --headless --script res://tests/physics/obstacle_probe_check.gd`.

## Archivos

- `event_bus.gd` (Autoload `EventBus`): bus global de eventos tipados entre módulos.
- `entity_tags.gd` (`EntityTags`): grupos de escena, metadatos compartidos (`entity_id`; en zombis `alerted` y `attacking`; en compañeros `threat_id`) y tipos de entidad compartidos entre módulos.
- `id_generator.gd` (`IdGenerator`): generación de IDs únicos por prefijo con soporte de serialización de contadores para guardado.
- `sim_lod.gd` (`SimLod`): clasificación de simulación en 3 niveles (`NEAR`, `MID`, `FAR`) con histéresis.
- `player_input_frame.gd` (`PlayerInputFrame`): instantánea de entrada desacoplada de `Input` y serializable para red.
- `input_actions.gd` (`InputActions`): constantes de acciones, registro en `InputMap` y lectura local a `PlayerInputFrame`.
- `math_utils.gd` (`MathUtils`): utilidades compartidas de suavizado independiente de FPS y vectores planos.
- `steering_nav_utils.gd` (`SteeringNavUtils`): primitivas puras compartidas de rodeo de muros, detección de atasco, separación y arco de salto.
- `obstacle_probe_utils.gd` (`ObstacleProbeUtils`): sondas físicas compartidas de cintura/pecho, obstáculos salteables y línea de visión (`LOS`).
- `dark_theme_factory.gd` (`DarkThemeFactory`): tema oscuro survival reutilizable, estilos de cristal/metal y carga segura de texturas.
- `humanoid_rig_builder.gd` (`HumanoidRigBuilder`): constructor y animador procedural compartido de supervivientes y sus armas 3D.
