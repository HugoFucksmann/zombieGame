# features/community/

Gestión de la comunidad (hasta 8 miembros), expediciones con acompañantes, relevo de personaje, inventario en grilla, baúl de base y muerte permanente.

## Reglas

- **Roster sin clases**: hasta `8` supervivientes vivos con aspecto cosmético seleccionable (`skin_id`) y hasta `2` acompañantes simultáneos (`CompanionFollower3D`). En nueva partida (`game_sandbox`) se inicia con el protagonista + `1` acompañante que difiere solo en su arma melee inicial (`crowbar`).
- **Inventario y baúl**: kit de supervivencia común (sin armadura inicial, `pistol` + `combat_knife`/`crowbar`, `45` `ammo_pistol`, `2` vendas, `1` analgésico), 4 ranuras de equipo (`HEAD`, `BODY`, `LEGS`, `FEET`), 2 ranuras a distancia libres (sin bloqueo por categoría) + 1 melee, y mochila en grilla sin rotación (`8×4` base hasta `8×13` según Capacidad de Carga y equipo). El baúl compartido de base (`BaseStashLogic`) es una grilla `10×8`.
- **Cofre Base portátil y zona dinámica (`base_placed` / `base_position`)**: `base_stash_chest` (`DeployableItemData`, `2×3`) es único, no se puede tirar, vender ni depositar dentro del propio baúl (`can_drop = false`, `can_sell = false`, `can_store_in_stash = false`). Inicia sin colocar (`base_placed = false`) y solo puede recogerse cuando el baúl está vacío (`base_stash.is_empty()`) y existe espacio `2×3` en la mochila; al morir su portador se transfiere automáticamente al nuevo personaje activo o superviviente disponible. Mientras `base_placed == false`, `is_player_in_base()` devuelve `false`.
- **Relevo**: solo a miembros cercanos (`<= 25 m`) o si ambos están dentro de la zona de base (`<= 22 m` cuando la base está colocada).
- **Acompañantes**: IA con bandas por arma, histéresis, salto de obstáculos, evasión activa de trampas (`GROUP_HAZARD_TRAP`), selección de amenazas (`alerted`, `attacking`, reparto por `threat_id`), recarga sin consumo de munición del inventario y órdenes (`follow`, `hold`, `stealth`).
- **Descanso en base**: los miembros en campamento recuperan `2` HP cada `5 s`.

## Capas

- `logic/`: `CommunityRosterLogic`, `CommunitySupplyLogic`, `CommunitySaveLogic`, `CharacterInventoryLogic`, `InventoryArmorLogic`, `InventoryWeaponsLogic`, `InventorySerializationLogic`, `GridInventoryLogic`, `BaseStashLogic`, `ContainerLootLogic` (grilla temporal y transferencia de botín desde contenedores externos sin acoplarse a nodos de `world/`), `ItemInstanceLogic`, `CompanionStateMachine`, `CompanionTacticsLogic`, `CompanionSteeringLogic`.
- `components/`: `CompanionSquadController`, `CompanionObstacleSensor`, `CompanionCombatExecutor`, `CommunityStashChestHandler` (reglas del Cofre Base: portador, recoger/colocar y traspaso al morir) y `CommunitySupplyBridge` (botín, consumo de materiales y medicinas; escucha `loot_pickup_requested`, `supply_consume_requested` y `medkit_use_requested`).
- `nodes/`: `CommunityService` (fachada: `export_state`/`import_state`, `base_zone_changed`, operaciones de inventario/baúl y contenedores vía `ContainerLootLogic`; delega en los componentes anteriores), `CompanionFollower3D`, `BaseStashChest3D` (objeto físico interactuable `[E]` con luz de campamento portátil).
- `ui/`: `CharacterCreatorPanel`, `CampfireDiorama3D`, `InventoryOverlayPanel` (ventana flotante transparente y compacta en vivo `[I]` / `[E]`, cierre por clic exterior y `Shift+Clic` entre mochila y baúl), `InventoryQuickBar` (acciones rápidas, equipamiento y desequipado), `CommunityPanel` (mando `[C]` en zona segura), `CommunityRosterTab`, `InventoryGridView`, `InventoryItemVisuals`, `PaperDollPreview`, `EquipDropSlot`.

## Eventos (`EventBus`)

- **Escucha**: `companion_order_changed`, `entity_died`, `character_effective_stats_updated`, `character_vitals_updated`, `character_ammo_sync`, `character_weapons_sync`, `medkit_use_requested`, `loot_pickup_requested`, `supply_consume_requested`, `world_state_reset` (y eventos de daño/curación/órdenes en `CompanionFollower3D`).
- **Emite**: `character_recruited`, `character_switched`, `character_died_permanently`, `expedition_squad_changed`, `character_loadout_updated`, `character_vitals_updated`, `character_healed`, `companion_order_changed`, `base_zone_changed`, `loot_pickup_resolved`, `supply_consume_resolved`, `supply_counts_changed`, `system_notification` (y `shot_fired` / `mid_hitscan_requested` / eventos de combate propios de los acompañantes).
