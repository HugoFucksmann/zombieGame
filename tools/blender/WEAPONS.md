# Armas: estándar, sockets y comprobación

Cada arma pasa **una vez** por `normalize_weapon.py` y queda en `assets/weapons/<id>.glb` con:

- origen = `Grip` (centro de la palma de la mano dominante), boca/punta hacia -Z, arriba +Y, escala real;
- empties `Grip`, `OffHand` (centro de la palma de apoyo, en la superficie donde apoya la mano) y `Muzzle`.

Godot (`WeaponModelRegistry`) usa esos modelos tal cual, sin autodetección de ejes. El agarre de la mano izquierda
(IK + orientación de la palma) y la plantilla por clase salen de `data/hold_templates/*.tres` (`WeaponHoldTemplate`).

## Añadir o corregir un arma

1. Entrada en `tools/blender/weapon_manifest.json`: `src`, `class`, `length_m`, ejes (`forward`/`up`, o `auto` +
   `head_forward` para melee rotado) y los puntos `grip` / `offhand` / `muzzle` como fracciones (`t` a lo largo,
   `h` altura, `side` lateral en metros).
2. Normalizar y generar vistas previas (rojo = Grip, verde = OffHand, azul = Muzzle):

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --python tools/blender/normalize_weapon.py -- "$PWD\tools\blender\weapon_manifest.json" "$PWD\assets\weapons" "$env:TEMP\weapon_prev" pistol
```

3. En `data/weapons/<id>.tres`: `model_path = "res://assets/weapons/<id>.glb"` y `hold = ExtResource(<plantilla de la clase>)`;
   se eliminan `grip_t`, `grip_drop`, `offhand_*` (solo valen para modelos sin normalizar).
4. Comprobar (sale con 1 si algo falla):

```powershell
& "C:/Users/hugof/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tests/animation/weapon_grip_check.gd
```

   Añade el arma a `WEAPONS` de `tests/animation/weapon_grip_check.gd`. Mide alcance del IK por pose y distancia de cada
   socket a la superficie del arma (tolerancia 3 cm). `-- --sabotage=0.4` es el control negativo: debe fallar.

## Trampas

- En Godot 4.7 el resultado de un `SkeletonModifier3D` (IK) **no** se ve en `get_bone_global_pose` fuera de su propia
  actualización: leer la pose final dentro de la señal `Skeleton3D.skeleton_updated`.
- El centro de la caja del modelo no es el agarre (en una pistola la empuñadura cuelga por debajo): por eso el socket
  `Grip` se coloca a mano en el manifiesto y se valida con las vistas previas.
