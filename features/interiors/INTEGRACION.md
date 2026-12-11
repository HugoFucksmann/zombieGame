# Generador de interiores a demanda

Carpeta sugerida: `features/world/interiors/`. Probado en Godot 4.4.1 headless contra copias de tus
`TraversalLink`/`TraversalSurface` y stubs del resto (1050 layouts, flujo entrar/salir, 540 rayos de física).
**No probado dentro de tu proyecto real.**

## Archivos
| Archivo | Rol |
|---|---|
| `interior_spec.gd` | Pedido: tipo, huella, semilla, tier, lado de la puerta, dónde reaparece el jugador |
| `interior_config.gd` | Medidas y densidades (Resource, editable en inspector) |
| `interior_catalog.gd` + `interior_furniture_data.gd` | Tus assets. Todo opcional: vacío = cajas de color |
| `interior_layout_logic.gd` | Generador PURO (RefCounted), determinista por semilla |
| `interior_layout.gd` | Datos resultantes (cuartos, puertas, paredes, escaleras, muebles, botín, mutados) |
| `interior_builder.gd` | Datos -> nodos, repartido por presupuesto de frame |
| `interior_controller.gd` | Ciclo de vida: entrar, salir, botín, publicación de mutados/traversal |
| `event_bus_interiores.txt` | Señales a pegar en tu `event_bus.gd` |

## Conectar (4 pasos)
1. Pegar las señales de `event_bus_interiores.txt` en `event_bus.gd`.
2. Agregar un `InteriorController` a la escena del mundo; llamar `bind_chunk_service(chunk_service)` y conectar
   `crate_open_requested` al mismo handler que `WorldChunkTerrainService.crate_open_requested`.
3. Al abrir una puerta:
   ```gdscript
   var spec := InteriorSpec.make(&"int_%d_%d_%d" % [cx, cz, building_idx], chunk_coord, &"house",
       Vector2(piece_size.x, piece_size.z), hash_seed, danger_tier, entrance_side,
       pos_afuera_de_la_puerta, yaw_mirando_afuera)
   EventBus.interior_enter_requested.emit(spec)
   ```
   `interior_id` debe ser único y estable por edificio (define semilla de botín y persistencia).
4. Quien spawnea mutados escucha `interior_mutants_requested` (spots en coordenadas de mundo) y despawnea con
   `interior_mutants_released`.

## Cómo funciona
- El interior se arma en `space_y = -2000` con el mismo x/z que la puerta exterior: el streaming de chunks no ve
  cambio de posición y no choca con nada. Al salir se libera todo.
- Salida: el jugador cruza la puerta de entrada hacia afuera (geometría pura, sin capas de física) o `exit_to_world()`.
- Planta baja se construye antes de teletransportar; el resto por presupuesto (`BUILD_BUDGET_MS = 4`).
- Escaleras A/B alternadas por planta para que ninguna choque con el hueco de la anterior. Si la rejilla no da,
  baja la cantidad de plantas/sótano. Rampa de colisión lisa + escalones visuales sin colisión.
- Botín: cada mueble `container` genera `WorldLootCrate3D` con `loot_key` estable y persiste en
  `WorldChunkService` bajo `spec.chunk_coord`, igual que el terreno.
- Muebles: nunca bloquean puertas ni escaleras (se verifica conectividad con flood fill).

## Poner assets
`InteriorCatalog` (Resource): `wall_scene`/`door_scene`/`floor_scene` de UNA celda de ancho (`cell_m`, origen al
centro de la base, pared a lo largo de X), `stair_scene`, materiales y `furniture` (`InteriorFurnitureData`: id,
escena, `size_cells` ancho×fondo, frente = +Z local, `room_kinds`, `against_wall`, `container`, `height_m`).
Con un catálogo con muebles, reemplaza a los placeholder. Ajustá `cell_m` al ancho de tu módulo de pared.

## Decisiones que tomé yo (cambiables)
- Interior independiente del tamaño de la pieza exterior (solo usa la huella como guía).
- Tablas de tipos de cuarto y reglas de plantas/sótano por tipo: constantes al inicio de `interior_layout_logic.gd`.
- Tier de botín = `danger_tier` (+1 en sótano). Revisá que coincida con la escala de `roll_loot_bundle`.
- Un solo interior activo a la vez. Sin ventanas ni luces por defecto (`room_lights` opcional).
- Elección de caja a interactuar: la más cercana (más simple que la del terreno, que usa la cámara).

## Pendientes que dependen de tu proyecto
- **Kill-plane / caída al vacío**: si tenés un límite de y, que no cuente `y = -2000` mientras `interior_entered`.
- **Mutados**: no sé cómo los spawneás; solo publico spots. No persisto mutados muertos.
- **Navegación**: publico `TraversalLink` (escaleras) y `TraversalSurface` (una por planta) en
  `interior_traversal_changed`; no horneo navmesh.
- **Yaw del jugador**: se asigna `rotation.y` directo; si tu cámara/cuerpo se orienta distinto, ajustá `_teleport`.
- **Streaming**: si tu streamer usa distancia 3D (no solo x/z), puede reaccionar al teleport.
