# Referencias 2D para Generación de Modelos 3D (Image-to-3D)

Esta carpeta contiene las imágenes de estudio preparadas para generar modelos `.glb` con un generador 3D local (Hunyuan3D, TripoSR, InstantMesh, etc.). Tiene `.gdignore` para que Godot no importe estas referencias al runtime.

Cuando generes cada modelo 3D, expórtalo como `.glb` en `assets/models/<subcarpeta>/<id>.glb` respetando los IDs de `data/`.

## Estado por categoría

### `characters/` (8 clases)
- [x] `soldier_turnaround.jpg` -> `soldier` (`data/classes/soldier.tres`)
- [x] `medic_front_apose.jpg` -> `medic` (`data/classes/medic.tres`)
- [x] `breacher_front_apose.jpg` -> `breacher` (`data/classes/breacher.tres`)
- [x] `sniper_front_apose.jpg` -> `sniper` (`data/classes/sniper.tres`)
- [x] `gunslinger_front_apose.jpg` -> `gunslinger` (`data/classes/gunslinger.tres`)
- [x] `hunter_front_apose.jpg` -> `hunter` (`data/classes/hunter.tres`)
- [x] `raider_front_apose.jpg` -> `raider` (`data/classes/raider.tres`)
- [x] `mechanic_front_apose.jpg` -> `mechanic` (`data/classes/mechanic.tres`)

### `zombies/` (Arquetipos y variantes)
- [x] `common_urban_front_apose.jpg` -> `common` (`data/zombies/common_zombie.tres`)
- [x] `tank_juggernaut_front_apose.jpg` -> `tank` (`data/zombies/tank_zombie.tres`)
- [x] `common_civilian_front_apose.jpg` -> `common_civilian` (`variant_civilian.tres`)
- [x] `common_worker_front_apose.jpg` -> `common_worker` (`variant_worker.tres`)
- [x] `common_hiker_front_apose.jpg` -> `common_hiker` (`variant_hiker.tres`)
- [x] `common_office_front_apose.jpg` -> `common_office` (`variant_office.tres`)

### `weapons_ranged/` (6 familias)
- [x] `assault_rifle_side.jpg` -> `assault_rifle`
- [x] `shotgun_side.jpg` -> `shotgun`
- [x] `sniper_side.jpg` -> `sniper`
- [x] `pistol_side.jpg` -> `pistol`
- [x] `crossbow_side.jpg` -> `crossbow`
- [x] `smg_side.jpg` -> `smg`

### `weapons_melee/` (5 armas cuerpo a cuerpo)
- [x] `fire_axe_side.jpg` -> `fire_axe`
- [x] `crowbar_side.jpg` -> `crowbar`
- [x] `combat_knife_side.jpg` -> `combat_knife`
- [x] `spiked_bat_side.jpg` -> `spiked_bat`
- [x] `machete_side.jpg` -> `machete`

### `props/` (Base, botín y escenario)
- [x] `supply_crate.jpg` -> `supply_crate` (caja de suministros)
- [x] `medkit_case.jpg` -> `medkit_case` (botiquín rígido)
- [x] `ammo_crate.jpg` -> `ammo_crate` (caja metálica de munición)
- [x] `burn_barrel.jpg` -> `burn_barrel` (barril fogata de campamento)
- [x] `concrete_barricade.jpg` -> `concrete_barricade` (barricada jersey de hormigón)
- [ ] `abandoned_sedan` (vehículo abandonado de cobertura)
