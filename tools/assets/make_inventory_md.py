"""Genera INVENTARIO_ASSETS.md a partir de clasificacion.csv.

Uso: python -I make_inventory_md.py <clasificacion.csv> <salida.md>
La parte "Faltantes" es una lista de verificación escrita a mano (FALTANTES_TEXT).
"""
import csv
import sys
from collections import defaultdict
from pathlib import Path

CATEGORIAS = [
    ("arma_fuego", "Armas de fuego"),
    ("accesorio_arma", "Accesorios de arma (miras, silenciadores, cargadores)"),
    ("explosivo", "Explosivos"),
    ("melee", "Armas cuerpo a cuerpo"),
    ("equipo_cuerpo", "Equipo y ropa (cascos, máscaras, guantes, armaduras)"),
    ("vehiculo", "Vehículos"),
    ("vehiculo_destruido", "Vehículos destruidos"),
    ("mutado", "Mutados / monstruos (modelos candidatos)"),
    ("barrera_cerca", "Barreras y cercas"),
    ("prop", "Props de mundo (mobiliario, cajas, luces, bases)"),
    ("entorno_ciudad", "Entorno y ciudad"),
]

ESTADO_TXT = {
    "ok": "🟢 ok",
    "optimizar": "🟡 reducible",
    "muy_pesado": "🔴 muy pesado",
    "duplicado": "⚪ duplicado",
}


def accion(r: dict) -> str:
    est = r["estado"]
    if est == "muy_pesado":
        return "**Bajar versión liviana**"
    if est == "duplicado":
        return "Descartar (" + r["nota"] + ")"
    if est == "optimizar":
        return "Lo reduzco yo (" + causa(r) + ")"
    return "—"


def causa(r: dict) -> str:
    mb, tex = float(r["mb"]), float(r["mb_texturas"])
    if mb > 0 and tex / mb > 0.5:
        return "texturas"
    return "geometría"


FALTANTES_TEXT = """\
## Faltantes (lista para ir descargando)

> Armada contra lo que el juego ya define (`data/`, `Juego_zombies.md`) y contra los nombres de los archivos.
> Marcá con `[x]` lo que descargues. Lo dudoso está en **A confirmar**.

### Armas
- [ ] Ballesta (el juego tiene `crossbow`, hoy no hay modelo; el RPG7 es solo un reemplazo de prueba)
- [ ] Arco (la categoría `BOW_CROSSBOW` lo contempla)
- [ ] Sniper de cerrojo real (solo hay AR-10 y Gepard como candidatos)
- [ ] Escopeta de doble caño o recortada
- [ ] Bate de madera (el juego tiene `spiked_bat`; hay bastones y mazas, no bate)
- [ ] Machete (hay espada y cuchillos, pero no machete)
- [ ] Tubo o caño de metal
- [ ] Munición suelta (cajas de balas, cartuchos, virotes de ballesta)

### Equipo del personaje (12 piezas definidas en `data/equipment/`)
- [ ] Gorra
- [ ] Casco antidisturbios (hay cascos militares, no riot)
- [ ] Campera / chaqueta
- [ ] Chaleco táctico (hay `military_armor`, falta confirmar que sirva)
- [ ] Armadura pesada
- [ ] Pantalón cargo, jean y antidisturbios
- [ ] Botas, zapatillas y calzado sigiloso
- [ ] Mochilas (solo hay `raider_backpack`)

### Ítems de inventario y botín
- [ ] Botiquín, vendas y analgésicos (en `assets/models/props` ya hay `medkit_case`, versión anterior)
- [ ] Chatarra y aleación (materiales de crafteo)
- [ ] Comida y agua (solo hay `long_life_food` y `military_ration`)
- [ ] Cofre de base (hay cajas militares y `weapon_crate` que pueden servir)

### Base del jugador (piezas de `data/base/`)
- [ ] Muro, medio muro, muro alto
- [ ] Puerta de base
- [ ] Trampa de pinchos
- [ ] Trampa de fuego
- [ ] Foso / pozo
- [ ] Reja de base (hay cercas sueltas que pueden servir)

### Mutados
- [ ] Mutados humanoides **riggeados** (esqueleto humanoide + animaciones): los de esta carpeta son estáticos o no humanoides
- [ ] Variantes de los 4 arquetipos: común, crawler, largo (`long`) y tanque
- [ ] Jefes o mutados especiales

### Vehículos
- [ ] Ambulancia
- [ ] Patrulla de policía
- [ ] Camioneta pickup
- [ ] Furgoneta / van
- [ ] Colectivo o bus escolar
- [ ] Moto
- [ ] Tractor o maquinaria

### Entorno y edificios
- [ ] Edificios modulares individuales (casa, tienda, estación de servicio, hospital, comisaría)
- [ ] Ruinas y edificios dañados
- [ ] Vegetación (árboles, arbustos, pasto)
- [ ] Rocas y terreno
- [ ] Postes, cables, semáforos y carteles de ruta (hay `psx_street_lights` y un cartel)
- [ ] Contenedores de basura, bancos, heladeras y estanterías

### Otros
- [ ] Cadáveres y restos
- [ ] Fogatas, carpas y camastros (campamentos)
- [ ] Animaciones de armas y de mutados (aparte; no son modelos)

### A confirmar
- [ ] ¿Los ítems del inventario necesitan modelo 3D propio o alcanza con íconos 2D?
- [ ] ¿Las piezas de la base se quedan con cajas de prueba o querés modelos definitivos?
- [ ] ¿Querés personajes sobrevivientes nuevos o alcanzan los de `assets/models_v3/characters`?
"""


def main() -> None:
    rows = list(csv.DictReader(open(sys.argv[1], encoding="utf-8")))
    by_cat = defaultdict(list)
    for r in rows:
        by_cat[r["categoria"]].append(r)

    total_mb = sum(float(r["mb"]) for r in rows)
    out = []
    out.append("# Inventario de assets 3D\n")
    out.append(f"Origen: `Descargas/assets 3D` · **{len(rows)} archivos GLB · {total_mb:,.0f} MB**.\n")
    out.append("Generado con `tools/assets/` (`inventory_glb.py`, `classify_glb.py`, `make_inventory_md.py`).\n")
    out.append("## Cómo leer las tablas\n")
    out.append("- 🟢 **ok**: dentro del presupuesto, se usa tal cual.")
    out.append("- 🟡 **reducible**: pasa el presupuesto pero lo puedo achicar yo (texturas o geometría).")
    out.append("- 🔴 **muy pesado**: **conviene volver a bajar otra versión** más liviana.")
    out.append("- ⚪ **duplicado**: mismo modelo repetido, se descarta el más pesado.\n")
    out.append("Presupuestos (MB / tris): arma 4 / 40k · accesorio 2 / 10k · melee 2 / 10k · equipo 3 / 25k · "
               "vehículo 8 / 60k · mutado 4 / 25k · barrera 2 / 10k · prop 3 / 15k · ciudad 10 / 60k.\n")

    out.append("## Resumen\n")
    out.append("| Categoría | Total | 🟢 | 🟡 | 🔴 | ⚪ | MB |")
    out.append("|---|---:|---:|---:|---:|---:|---:|")
    for key, title in CATEGORIAS:
        g = by_cat.get(key, [])
        c = lambda e: sum(1 for r in g if r["estado"] == e)  # noqa: E731
        out.append(f"| {title.split(' (')[0]} | {len(g)} | {c('ok')} | {c('optimizar')} | {c('muy_pesado')} | "
                   f"{c('duplicado')} | {sum(float(r['mb']) for r in g):,.0f} |")
    out.append("")

    heavy = sorted((r for r in rows if r["estado"] == "muy_pesado"), key=lambda r: -float(r["mb"]))
    out.append(f"## Para volver a bajar ({len(heavy)} archivos, {sum(float(r['mb']) for r in heavy):,.0f} MB)\n")
    out.append("| Archivo | MB | Tris | Categoría |")
    out.append("|---|---:|---:|---|")
    for r in heavy:
        out.append(f"| `{r['ruta']}` | {float(r['mb']):.1f} | {int(r['tris']):,} | {r['categoria']} |")
    out.append("")

    out.append("## Lo que tenemos, por categoría\n")
    order = {"muy_pesado": 0, "optimizar": 1, "ok": 2, "duplicado": 3}
    for key, title in CATEGORIAS:
        g = sorted(by_cat.get(key, []), key=lambda r: (order[r["estado"]], -float(r["mb"])))
        if not g:
            continue
        out.append(f"### {title} ({len(g)})\n")
        out.append("| Archivo | MB | Tris | Estado | Acción |")
        out.append("|---|---:|---:|---|---|")
        for r in g:
            out.append(f"| `{r['ruta']}` | {float(r['mb']):.2f} | {int(r['tris']):,} | "
                       f"{ESTADO_TXT[r['estado']]} | {accion(r)} |")
        out.append("")

    out.append(FALTANTES_TEXT)
    Path(sys.argv[2]).write_text("\n".join(out), encoding="utf-8")
    print(f"escrito {sys.argv[2]}")


if __name__ == "__main__":
    main()
