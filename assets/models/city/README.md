# Pack ciudad low poly (LowPoly_City_01)

Piezas separadas extraídas del FBX original (3.149 instancias -> 416 variantes de geometría, 153 familias).

- `<categoria>/<id>.glb`: una pieza por archivo. Pivote en el centro de la base, apoyada en Y=0, rotación/escala aplicadas, Y-up. **Sin textura embebida**: solo UV.
- `manifest.json`: `id`, `family`, `category`, `file`, `size` [x, alto, z] en metros, `polys`.
- `city_layout_original.json`: ciudad original (`v` = id de variante, `p` = posición Godot [x, y, z], `yaw` en grados sobre Y, `mir` = espejada en X local). Sirve como zona fija autorada.
- Categorías: buildings, houses, shops, industrial, farm, roads, nature, ground, vehicles, props.

## Textura / retexturizado
Todas las piezas comparten **un único atlas de paleta** (`res://assets/textures/city/city_palette.jpg`, 1024px; hay una de 128px). Cada polígono toma su color de un punto del atlas.
Para cambiar el estilo del mundo: crear un `StandardMaterial3D` con ese atlas (filtro Nearest) y asignarlo como material override; cambiar el jpg recolorea toda la ciudad. Variantes por zona = otro material con otra paleta sobre la misma malla.

## Notas
- `ground/` (green_a, landscape, water_*, land, sand_a, wall) son piezas gigantes del layout original, no sirven para generación procedural.
- `tree_*` son 176 variantes distintas.
- Piezas espejadas (`mir`) llevan escala X negativa en Godot.
