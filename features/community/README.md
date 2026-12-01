# features/community/

Sistema de comunidad del jugador (6 a 8 supervivientes), expediciones (1–2 acompañantes), cambio de personaje y muerte permanente.

## Reglas

- Hasta 8 supervivientes vivos (inicio con 6–7, clases repetibles).
- Solo se controla a 1 a la vez; se puede alternar el control con los acompañantes o miembros de la base.
- Máximo 2 acompañantes simultáneos en expedición (`CompanionFollower3D` en 3D); el resto permanece en la base.
- Muerte permanente: si un personaje muere pasa al historial de bajas y no puede volver a usarse.

## Capas

- `logic/`: `CommunityRosterLogic` (puro `RefCounted`, referenciado por `StringName` ID).
- `nodes/`: `CommunityService`, `CompanionFollower3D`.
- `ui/`: `CharacterCreatorPanel` (tirada aleatoria *Baldur's Gate* con reroll ilimitado), `CommunityPanel`.
