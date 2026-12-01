# features/progression/

Sistema de progresión por personaje, tiradas aleatorias tipo *Baldur's Gate*, árbol de habilidades denso estilo *Path of Exile* y stats comunes.

## Reglas clave

- **Progresa solo el personaje que maneja el usuario**: la XP solo se asigna al `active_char_id`.
- **Dos progresiones separadas**:
  1. Puntos de **árbol de habilidades** exclusivos de la clase (13 nodos / 31 rangos en 3 ramas con tope nivel 15, fijos sin reasignación).
  2. Puntos de **stats del personaje** comunes a todas las clases (+5% por punto).
- **Tirada aleatoria estilo *Baldur's Gate*** (`4d6` descartando el menor) en los 6 stats básicos (sin sigilo), con reroll ilimitado al crear el personaje inicial.

## Capas

- `logic/`: `StatRollerLogic`, `CharacterProgressionLogic`, `ClassCatalog`.
- `nodes/`: `ProgressionService` (mantiene perfiles por `char_id` y escucha/emite eventos en `EventBus`).
- `ui/`: `ProgressionPanel` (grafo interactivo `SkillTreeCanvas` + resumen de rol/planos + stats compartidos).
