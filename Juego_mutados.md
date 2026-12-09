# Juego de mutados: ideas base

Resumen de las ideas ya definidas hasta ahora.

## Concepto general

Juego de supervivencia mutado de mundo abierto, con comunidad de personajes, construcción de bases y otras comunidades vivas en el mapa. Se parece a *State of Decay*, pero con clases y árboles de habilidades, comunidades móviles y una base con peso estratégico.

## Objetivo

- Mundo abierto sin final fijo: el jugador elige sus propias metas.
- La historia se irá desarrollando más adelante, junto con el juego.

## Cámara y combate

- Exploración en tercera persona.
- Al apuntar, la cámara hace zoom y pasa a una vista horizontal (lateral) para disparar con más precisión.

## Comunidad del jugador

- Entre 6 y 8 personajes en total.
- El jugador controla a uno a la vez.
- Los demás personajes se quedan en la base.
- El jugador puede llevar 1 o 2 personajes a explorar, como en *State of Decay 2*.
- Muerte permanente: si un personaje muere, se pierde para siempre.

## Clases y progresión

- Todos los personajes progresan sobre el mismo árbol compartido radial de 174 nodos estilo *Path of Exile* (con clusters de especialización y zonas de utilidad), los controle el jugador o no.
- Cada personaje pertenece a una clase (con su nodo de inicio gratuito propio en el borde del árbol), y las clases se pueden repetir (por ejemplo, dos escopeteros o dos médicos en la misma comunidad).
- Los puntos del árbol son fijos y no se pueden quitar ni reasignar.
- Además del árbol, los personajes tienen tirada inicial `4d6` y pueden mejorar sus atributos base con puntos.
- Esto incentiva volver a jugar para probar otras clases y distintas rutas por el grafo compartido.

## Base del jugador

- Construcción libre, solo para el jugador.
- No es decorativa: tiene estrategia y sirve para defenderse de los mutados.
- Los mutados pueden romper la base, por lo que hay que diseñarla, repararla y mejorarla.

## Otras comunidades

- Hay comunidades aliadas, neutrales y enemigas.
- Se sienten vivas: se desplazan por distintas zonas del mapa en lugar de quedarse quietas.
- Sus bases vienen prediseñadas en el mapa. La IA no construye libremente, para evitar complejidad técnica.

## Multijugador

- Modo online con pocos jugadores: 3 o 4.
- Los jugadores pueden ser aliados contra los mutados o enemigos en el mismo mundo.

## Pendiente por decidir

- Tono principal: ¿pesa más la amenaza de los mutados o el conflicto entre comunidades humanas?
- Cómo funcionaría el PvP: ventanas de ataque, bases asaltables solo con el dueño conectado o servidores aparte.

## Notas técnicas (Godot)

- Plataforma: PC. Motor: Godot 4.7.2 (estable a noviembre de 2026). Elegir una versión estable y no cambiar a mitad del proyecto.
- Mundo abierto: dividir el mapa en chunks y cargarlos en segundo plano; usar LOD y distancia de visibilidad. Es el mayor riesgo técnico.
- Hordas: lógica simple (máquinas de estados), IA con menor frecuencia a distancia y animaciones y físicas desactivadas en los lejanos. Probar pronto con 200 mutados.
- Navegación: recalcular el mapa de navegación por zona cuando se construye o se rompe una base; piezas de base en cuadrícula, con vida por pieza.
- Datos: clases, árboles de habilidades y stats como Resources personalizados, editables sin tocar código.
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
  data/          definiciones: clases, habilidades, mutants, facciones
  features/
    combat/      disparo, cámara de apuntado, daño
    community/   personajes, roles, expediciones
    base/        construcción, piezas, defensas, daño a la base
    mutants/     IA, hordas, tipos
    factions/    otras comunidades, relaciones, rutas
    progression/ árboles de habilidades, stats
    world/       mapa, chunks, carga de zonas
    save/        guardado
    net/         multijugador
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
- Pruebas automáticas de la lógica (GUT o gdUnit4).

## Simulación y rendimiento

- Comunidades, hordas y mutados lejanos existen como datos con estado interno (posición, rutina, recursos), no como nodos en el mundo.
- Solo lo que está cerca del jugador se convierte en personaje real, con render, física y animación.
- Cuanto más lejos, menos detalle: cerca todo completo, a media distancia IA y animación reducidas, lejos solo datos con simulación barata y poco frecuente.
- Lo que no se ve no se renderiza; el mundo se carga por zonas.
