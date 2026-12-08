# features/community/

Gestión de la comunidad (hasta 8 miembros), expediciones con acompañantes, relevo de personaje, inventario en grilla, baúl de base y muerte permanente.

## Reglas

- **Roster sin clases**: hasta `8` supervivientes vivos con aspecto cosmético seleccionable (`skin_id`) y hasta `2` acompañantes simultáneos (`CompanionFollower3D`). En nueva partida (`game_sandbox`) se inicia con el protagonista + `1` acompañante que difiere solo en su arma melee inicial (`crowbar`).
- **Inventario y baúl**: kit de supervivencia común (sin armadura inicial, `pistol` + `combat_knife`/`crowbar`, `45` `ammo_pistol`, `2` vendas, `1` analgésico), 4 ranuras de equipo (`HEAD`, `BODY`, `LEGS`, `FEET`), 2 ranuras a distancia libres (sin bloqueo por categoría) + 1 melee, y mochila en grilla sin rotación (`8×4` base hasta `8×13` según Capacidad de Carga y equipo). El baúl compartido de base (`BaseStashLogic`) es una grilla `10×8`.
- **Relevo**: solo a miembros cercanos (`<= 25 m`) o si ambos están dentro de la zona de base (`<= 22 m`).
- **Acompañantes**: IA con bandas por arma, histéresis, salto de obstáculos, evasión activa de trampas (`GROUP_HAZARD_TRAP`), selección de amenazas (`alerted`, `attacking`, reparto por `threat_id`), recarga sin consumo de munición del inventario y órdenes (`follow`, `hold`, `stealth`).
- **Descanso en base**: los miembros en campamento recuperan `2` HP cada `5 s`.

## Capas

- `logic/`: `CommunityRosterLogic`, `CommunitySupplyLogic`, `CommunitySaveLogic`, `CharacterInventoryLogic`, `InventoryArmorLogic`, `InventoryWeaponsLogic`, `InventorySerializationLogic`, `GridInventoryLogic`, `BaseStashLogic`, `ItemInstanceLogic`, `CompanionStateMachine`, `CompanionTacticsLogic`, `CompanionSteeringLogic`.
- `components/`: `CompanionSquadController`, `CompanionObstacleSensor`, `CompanionCombatExecutor`.
- `nodes/`: `CommunityService` (`export_state`/`import_state`), `CompanionFollower3D`, `BaseStashChest3D` (objeto físico interactuable `[E]` en campamento).
- `ui/`: `CharacterCreatorPanel`, `CampfireDiorama3D`, `InventoryOverlayPanel` (ventana flotante transparente y compacta en vivo `[I]` / `[E]`, cierre por clic exterior y `Shift+Clic` entre mochila y baúl), `InventoryQuickBar` (acciones rápidas, equipamiento y desequipado), `CommunityPanel` (mando `[C]` en zona segura), `CommunityRosterTab`, `InventoryGridView`, `InventoryItemVisuals`, `PaperDollPreview`, `EquipDropSlot`.

## Eventos (`EventBus`)

- **Escucha**: `companion_order_changed`, `entity_died`, `character_effective_stats_updated`, `character_vitals_updated`, `character_ammo_sync`, `character_weapons_sync`, `medkit_use_requested`, `loot_pickup_requested`, `supply_consume_requested`, `world_state_reset` (y eventos de daño/curación/órdenes en `CompanionFollower3D`).
- **Emite**: `character_recruited`, `character_switched`, `character_died_permanently`, `expedition_squad_changed`, `character_loadout_updated`, `character_vitals_updated`, `character_healed`, `companion_order_changed`, `loot_pickup_resolved`, `loot_collected`, `supply_consume_resolved`, `supply_counts_changed`, `system_notification` (y eventos de combate propios de los acompañantes).
