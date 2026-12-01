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
- [ ] `common_civilian` (`variant_civilian.tres`)
- [ ] `common_worker` (`variant_worker.tres`)
- [ ] `common_hiker` (`variant_hiker.tres`)
- [ ] `common_office` (`variant_office.tres`)

### `weapons_ranged/` (6 familias)
- [x] `assault_rifle_side.jpg` -> `assault_rifle`
- [ ] `shotgun`
- [ ] `sniper`
- [ ] `pistol`
- [ ] `crossbow`
- [ ] `smg`

### `weapons_melee/` (5 armas cuerpo a cuerpo)
- [x] `fire_axe_side.jpg` -> `fire_axe`
- [ ] `crowbar`
- [ ] `combat_knife`
- [ ] `spiked_bat`
- [ ] `machete`

### `props/` (Base, botín y escenario)
- [ ] `supply_crate` (caja de suministros)
- [ ] `medkit_case` (botiquín rígido)
- [ ] `ammo_crate` (caja metálica de munición)
- [ ] `burn_barrel` (barril fogata de campamento)
- [ ] `concrete_barricade` (barricada jersey de hormigón)
- [ ] `abandoned_sedan` (vehículo abandonado de cobertura)
