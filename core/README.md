# core/

Única capa compartida permitida entre todos los módulos de `res://features/`.

## Reglas

- `core/` **no** depende de `data/` ni de `features/`.
- Toda comunicación entre módulos ocurre mediante señales en `EventBus` y referencias por ID (`StringName`).
- La lectura local de controles está aislada en `InputActions` -> `PlayerInputFrame` para mantener la lógica lista para autoridad de servidor.

## Archivos

- `event_bus.gd` (Autoload `EventBus`): bus global de eventos tipados entre módulos.
- `entity_tags.gd` (`EntityTags`): grupos de escena, clave de metadato `entity_id` y tipos de entidad compartidos entre módulos.
- `id_generator.gd` (`IdGenerator`): generación de IDs únicos por prefijo con soporte de serialización de contadores para guardado.
- `sim_lod.gd` (`SimLod`): clasificación de simulación en 3 niveles (`NEAR`, `MID`, `FAR`) con histéresis.
- `player_input_frame.gd` (`PlayerInputFrame`): instantánea de entrada desacoplada de `Input` y serializable para red.
- `input_actions.gd` (`InputActions`): constantes de acciones, registro en `InputMap` y lectura local a `PlayerInputFrame`.
- `math_utils.gd` (`MathUtils`): utilidades compartidas de suavizado independiente de FPS y vectores planos.
- `steering_nav_utils.gd` (`SteeringNavUtils`): primitivas puras compartidas de rodeo de muros, detección de atasco, separación y arco de salto.
- `obstacle_probe_utils.gd` (`ObstacleProbeUtils`): sondas físicas compartidas de cintura/pecho, obstáculos salteables y línea de visión (`LOS`).
- `dark_theme_factory.gd` (`DarkThemeFactory`): tema oscuro survival reutilizable, estilos de cristal/metal y carga segura de texturas.
- `humanoid_rig_builder.gd` (`HumanoidRigBuilder`): constructor y animador procedural compartido de supervivientes y sus armas 3D.
