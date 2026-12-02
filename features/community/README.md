# features/community/

Sistema de comunidad del jugador (6 a 8 supervivientes), expediciones (1–2 acompañantes), cambio de personaje y muerte permanente.

## Reglas

- Hasta 8 supervivientes vivos (inicio con 7, clases repetibles).
- Cada miembro tiene stats, vida, mochila en grilla (`GridInventoryLogic`), ranuras de equipo/armas/mods y reservas independientes (`CharacterInventoryLogic`).
- Baúl compartido en la base (`BaseStashLogic`, grilla 10×8) para depositar y retirar ítems entre personajes.
- Solo se puede cambiar el control a personajes cercanos (`<= 25m` para acompañantes o ambos en zona de base `<= 22m`).
- Máximo 2 acompañantes simultáneos en expedición (`CompanionFollower3D` con IA de combate independiente y muerte permanente).
- Descanso pasivo en base: los miembros en el campamento recuperan salud gradualmente cada pocos segundos además del uso manual de medicinas.

## Capas

- `logic/`: `CommunityRosterLogic`, `CharacterInventoryLogic`, `GridInventoryLogic`, `BaseStashLogic`, `ItemInstanceLogic` (con contratos `to_dict`/`from_dict` compatibles con JSON).
- `nodes/`: `CommunityService` (`export_state`/`import_state`), `CompanionFollower3D`.
- `ui/`: `CharacterCreatorPanel` (tirada aleatoria *Baldur's Gate* con reroll ilimitado y botón de continuar si hay guardado), `CommunityPanel` (carcasa con pestañas y reenvío de señales), `InventoryTab` (paper doll, grilla, inspector y baúl), `CommunityRosterTab` (roster, relevo y acompañantes).
