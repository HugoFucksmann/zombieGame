# features/community/

Sistema de comunidad del jugador (6 a 8 supervivientes), expediciones (1–2 acompañantes), cambio de personaje y muerte permanente.

## Reglas

- Hasta 8 supervivientes vivos (inicio con 7, clases repetibles).
- Cada miembro tiene stats, vida, almacén, munición, botiquines y chatarra independientes (`CharacterInventoryLogic`).
- Solo se puede cambiar el control a personajes cercanos (`<= 25m` para acompañantes o ambos en zona de base `<= 22m`).
- Máximo 2 acompañantes simultáneos en expedición (`CompanionFollower3D` con IA de combate independiente y muerte permanente).
- El Médico cura a los heridos descansando en base (manual y pasivo); el Mecánico fabrica munición desde chatarra.

## Capas

- `logic/`: `CommunityRosterLogic`, `CharacterInventoryLogic`.
- `nodes/`: `CommunityService`, `CompanionFollower3D`.
- `ui/`: `CharacterCreatorPanel` (tirada aleatoria *Baldur's Gate* con reroll ilimitado), `CommunityPanel` (carcasa con pestañas y reenvío de señales), `InventoryTab` (paper doll, grilla, inspector y baúl), `CommunityRosterTab` (roster, relevo y acompañantes).
