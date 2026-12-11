# Faltantes de traversal (trepar, saltar, escaleras)

Lista simple de lo que falta para pulir el sistema. Entre paréntesis, el nombre en inglés para buscarlo (Mixamo, Sketchfab, etc.).
Hoy se usan clips provisionales; al conseguirlos se reemplazan sin tocar código (ver `core/clip_selection_logic.gd` y `features/mutants/components/mutant_clip_driver.gd`).

## Animaciones del jugador

- Bajar una escalera vertical (`Climbing Down Ladder` / `Ladder Climb Down`). Hoy se reproduce la subida.
- Subirse a una repisa o borde alto, izado completo (`Climbing Up Wall` / `Braced Hang To Crouch` / `Climb Up`). Hoy se usa un colgado quieto (`Hanging Idle`).
- Saltar una valla o muro bajo (`Vault Over Fence` / `Jump Over Obstacle` / `Running Jump Over`). Hoy se usa `Jumping_pj_run_mid`.
- Montar y desmontar la escalera arriba y abajo (`Ladder Mount` / `Ladder Top Out` / `Ladder Dismount`).
- Aterrizaje suave tras saltar desde poca altura (`Soft Landing` / `Jump Landing`).
- Aterrizaje con voltereta al caer de altura media (`Fall And Roll` / `Landing Roll`).
- Dejarse caer desde un borde, colgarse y soltarse (`Drop To Hang` / `Ledge Drop`).

## Animaciones de mutados

- Bajar una escalera vertical (`Zombie Ladder Down` / `Climbing Down Ladder`). Hoy sube y baja con el mismo clip.
- Saltar una valla baja, versión corta (`Zombie Vault` / `Zombie Jump Over`). Hoy se estira `Mutant_jump_wall`.
- Trepar para el tipo reptador (`Crawling Climb` / `Crawler Climb Wall`). Hoy usa el clip común.
- Aterrizaje corto sin caída fuerte (`Zombie Landing` / `Zombie Jump Down`).
- Mutado pesado subiendo un escalón o rampa (`Heavy Zombie Climb` / `Zombie Step Up`).

- Pila de cuerpos: mutado tumbado retorciéndose bajo otros (`Zombie Pile` / `Zombie Crawl Over Bodies`). Hoy usa el gateo.
- Trepar sobre una pila de cuerpos (`Climb Over Pile` / `Scramble Up`). Hoy se usa la voltereta de cruce.
- Mutado agachado haciendo de escalón, empujando el muro (`Boost Crouch` / `Brace Against Wall`). Hoy usa el empuje contra barrera.
- Mutado colgado del borde sosteniendo a otros (`Ledge Hang` / `Hanging Idle`). Hoy usa el clip de escalera.
- Caída desde la pila (`Fall Off Ledge` / `Falling Back`).

## Assets 3D

- Escalera de madera para el andamio del muro alto (`Wooden Ladder` / `Low Poly Ladder`). Hoy el andamio no tiene escalera visible; el enlace de traversal existe pero sin modelo.
- Escalera de incendios en edificios de la ciudad (`Fire Escape Ladder` / `Fire Escape Stairs`), para tener el primer enlace de escalera real en el mundo fijo.
- Escalera de mano apoyada a una azotea (`Ladder Leaning On Wall`).
- Cajas, contenedores y palés que sirvan de escalón para izarse (`Wooden Crate` / `Pallet` / `Dumpster`), con su punto de trepa (`crossings` en `world_city_piece_proxy_data`).
- Valla y muro bajo con volumen definido para saltar (`Low Wall` / `Concrete Barrier`).
- Plataforma o azotea con borde (`Rooftop Ledge` / `Flat Roof Parapet`) para probar izado.

## Sonidos

- Pasos en escalera metálica o de madera (`Metal Ladder Climb SFX` / `Wooden Ladder Climb SFX`).
- Aterrizaje de caída corta y larga (`Land Thud` / `Hard Landing SFX`).
- Esfuerzo al izarse (`Climb Grunt` / `Effort Grunt`).
- Agarre y tirón de reja o valla (`Fence Rattle`).
- Gruñidos de esfuerzo y cuerpos apilándose (`Zombie Effort Grunts` / `Body Pile Squish`).

## Pendiente de diseño (no son assets)

- Un solo clip de escalera sirve a subir y bajar; el movimiento vertical lo pone el código a 1,4 m/s.
- La capacidad máxima de 2 personas por andamio ya no se aplica al usar la escalera; solo valía con el [E] antiguo.
