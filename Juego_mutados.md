# Juego de mutados: ideas base

Resumen de las ideas del juego y de su estado de implementación. Las secciones marcan qué está hecho (✅), parcial (🟡) o pendiente (⬜). Última alineación con el código: diciembre 2026.

## Concepto general

Juego de supervivencia mutado de mundo abierto, con comunidad de personajes, construcción de bases y otras comunidades vivas en el mapa. Se parece a *State of Decay*, pero con clases y árboles de habilidades, comunidades móviles y una base con peso estratégico.

## Objetivo

- Mundo abierto sin final fijo: el jugador elige sus propias metas.
- La historia se irá desarrollando más adelante, junto con el juego.

## Cámara y combate

- ✅ Exploración en tercera persona cercana.
- ✅ Al apuntar (clic derecho mantenido), la cámara hace zoom sobre el hombro con una mira distinta por tipo de arma.
- ✅ Melee (clic izquierdo), esquive, agacharse/sigilo y curación; 6 familias de armas a distancia (pistola, subfusil, escopeta, rifle de asalto, francotirador, ballesta) y 5 melee, con 11 mods.

## Comunidad del jugador

- ✅ Hasta 8 supervivientes vivos (`CommunityRosterLogic.MAX_ALIVE_MEMBERS`).
- ✅ El jugador controla a uno a la vez y puede relevar a miembros cercanos o dentro de la zona de base.
- ✅ Hasta 2 acompañantes simultáneos con IA propia (bandas por arma, evasión de trampas, selección de amenazas); los demás descansan en la base y recuperan vida.
- ✅ Muerte permanente: si un personaje muere, se pierde para siempre (su cofre portátil se rescata si hay mochila con espacio).
- ✅ Se reclutan supervivientes mediante encuentros de rescate generados por chunk.

## Clases y progresión

- ✅ **Sin clases fijas**: todos los personajes parten en nivel 1 sin nodos y progresan sobre el mismo árbol compartido radial de **318 nodos** estilo *Path of Exile* (Centro → Afuera en 3 anillos, 6 puertas de origen en el centro y clusters de especialización por arma y utilidad). El rol de cada personaje surge de la ruta que elija por el grafo.
- ✅ Los puntos del árbol son fijos y no se pueden quitar ni reasignar.
- ✅ Solo gana experiencia el personaje que controla el jugador (XP por tipo de mutado: común 30, rastrero 35, largo 50, tanque 130).
- ✅ Además del árbol, cada personaje tiene una tirada inicial `2d4+5` con *overdrive* (rango 7..15) y puede mejorar 7 atributos base con puntos.
- Esto incentiva volver a jugar para probar otras rutas por el grafo compartido.

## Base del jugador

- ✅ Construcción libre sobre grilla de 2 m, solo para el jugador, con 9 piezas (muros, medio muro, muro alto, puerta, reja, pinchos, foso, trampa de fuego, cofre de alijo).
- ✅ No es decorativa: los mutados presionan, escalan y rompen barreras; las piezas tienen vida, se reparan por canal interrumpible y se desgastan.
- ✅ La base nace al colocar el cofre portátil, que fija la zona segura y recentra la grilla.
- ⬜ Mejora de piezas por niveles (hoy un único nivel en suelo).

## Otras comunidades

- ⬜ **No implementado todavía** (módulo `factions/` pendiente).
- Habrá comunidades aliadas, neutrales y enemigas.
- Se sentirán vivas: se desplazan por distintas zonas del mapa en lugar de quedarse quietas.
- Sus bases vendrán prediseñadas en el mapa. La IA no construye libremente, para evitar complejidad técnica.

## Multijugador

- ⬜ **No implementado todavía** (módulo `net/` pendiente). Lo único preparado es la separación entre lectura de input (`InputActions` → `PlayerInputFrame`) y simulación.
- Modo online con pocos jugadores: 3 o 4.
- Los jugadores pueden ser aliados contra los mutados o enemigos en el mismo mundo.

## Mutados

- ✅ 4 arquetipos (común, rastrero, largo, tanque) con variantes visuales y modelos riggeados propios; amenaza escalada por día/peligro.
- ✅ IA táctica (roles frente/flancos/retaguardia), percepción, salto de obstáculos, presión sobre barreras, trampas y focos de puntería.
- ✅ Simulación en 3 niveles de detalle (NEAR / MID / FAR) y población determinista por chunk con repoblación.

## Mundo

- ✅ Mundo abierto por chunks con terreno, obstáculos, cajas de botín y encuentros deterministas; zonas por peligro (perímetro del campamento, suburbio, industrial, yermo).
- ✅ Ciclo día/noche, clima y niebla.
- ✅ Guardado versionado (esquema 4, sin compatibilidad hacia atrás) con autosave, quicksave y 3 ranuras.
- ✅ Materiales de base: la chatarra y la aleación salen de cajas del mundo (la aleación es escasa y crece con el peligro) y recuperar escombros devuelve la mitad del costo. Un test verifica que todo material exigido por una pieza sea obtenible.
- ✅ Construcción: la base se funda al colocar el cofre de alijo (antes no se puede construir nada más) y las piezas no se pueden colocar sobre rocas, cajas ni otros sólidos del mundo.
- ⬜ Comercio, crafting y objetivos/misiones: no hay circuito de economía más allá de recolectar y gastar materiales.

## Pendiente por decidir

- Tono principal: ¿pesa más la amenaza de los mutados o el conflicto entre comunidades humanas?
- Cómo funcionaría el PvP: ventanas de ataque, bases asaltables solo con el dueño conectado o servidores aparte.

## Notas técnicas (Godot)

- Plataforma: PC. Motor: Godot 4.7.2 (estable a noviembre de 2026). Elegir una versión estable y no cambiar a mitad del proyecto.
- Mundo abierto: dividir el mapa en chunks y cargarlos en segundo plano; usar LOD y distancia de visibilidad. Es el mayor riesgo técnico.
- Hordas: lógica simple (máquinas de estados), IA con menor frecuencia a distancia y animaciones y físicas desactivadas en los lejanos (✅ implementado; falta una prueba de rendimiento con 200 mutados en terreno grande).
- Navegación: recalcular el mapa de navegación por zona cuando se construye o se rompe una base; piezas de base en cuadrícula, con vida por pieza.
- Datos: armas, equipo, mods, mutados, base y árbol de habilidades como Resources personalizados en `data/`, editables sin tocar código.
- Guardado: diseñarlo desde el inicio (muerte permanente, comunidades móviles, bases modificadas).
- Online (3 o 4 jugadores): multijugador integrado de Godot, con el servidor como autoridad. Separar desde ya la entrada del jugador de la lógica del juego.
- Lenguaje: GDScript para iterar rápido; C# o GDExtension solo para partes pesadas.
- Arte: estilo low poly, hecho por ti en Blender (exportación glTF). Los assets se dejan para el final; mientras tanto se usan formas simples.
- Primera prueba: sensación de la cámara con zoom al disparar y rendimiento de una horda en terreno grande.

## Arquitectura

Idea central: código modular y escalable. Cada sistema vive completo en su propia carpeta, usa solo `core` y `data`, y se comunica con los demás mediante eventos, nunca por dependencias directas. Así cada módulo se puede entender, cambiar y probar por separado, y se mantiene manejable al crecer el proyecto.

```text
res://
  core/          eventos, IDs, utilidades (lo único compartido)
  data/          definiciones (Resources): armas, equipo, mods, mutados, base, progresión
  features/
    combat/      disparo, cámara de apuntado, daño                ✅
    community/   personajes, acompañantes, inventario, expediciones ✅
    base/        construcción, piezas, defensas, daño a la base    ✅
    mutants/     IA, hordas, tipos                                 ✅
    progression/ árbol de habilidades, stats                       ✅
    world/       mapa, chunks, ciclo día/noche, clima              ✅
    save/        guardado                                          ✅
    audio/       señales de audio y mezcla por estado              ✅
    menus/       menú principal, pausa, opciones, game over        ✅
    factions/    otras comunidades, relaciones, rutas              ⬜
    net/         multijugador                                      ⬜
```

### Reglas de arquitectura

- Un módulo solo usa `core` y `data`; se comunica con los demás por eventos.
- Todo se referencia por ID (personaje, comunidad, base), no por nodos.
- Tres capas separadas: datos (Resources), lógica (clases puras) y presentación (nodos y UI).
- Entidades armadas con componentes reutilizables, sin herencia profunda.

### Reglas de trabajo con Claude

- Git desde el inicio y cambios en pasos pequeños.
- GDScript tipado, `class_name` en todo y archivos chicos.
- Un `CLAUDE.md` en la raíz y un README corto por módulo.
- Pruebas automáticas de la lógica en `res://tests/` con un ejecutor propio headless (`tests/run_tests.gd`), sin GUT/gdUnit4.

## Simulación y rendimiento

- Comunidades, hordas y mutados lejanos existen como datos con estado interno (posición, rutina, recursos), no como nodos en el mundo.
- Solo lo que está cerca del jugador se convierte en personaje real, con render, física y animación.
- Cuanto más lejos, menos detalle: cerca todo completo, a media distancia IA y animación reducidas, lejos solo datos con simulación barata y poco frecuente.
- Lo que no se ve no se renderiza; el mundo se carga por zonas.
