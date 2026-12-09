"""Clasifica el inventario: categoria + estado segun presupuestos + duplicados.

Uso: python -I classify_glb.py <inventario.csv> <clasificacion.csv>
Estados: ok | optimizar (supera presupuesto) | muy_pesado (supera el maximo) | duplicado
"""
import csv
import re
import sys
from pathlib import Path

# (mb_ok, tris_ok, mb_max, tris_max)
BUDGET = {
    "arma_fuego": (4, 40_000, 15, 100_000),
    "accesorio_arma": (2, 10_000, 8, 50_000),
    "explosivo": (3, 15_000, 10, 40_000),
    "melee": (2, 10_000, 6, 30_000),
    "equipo_cuerpo": (3, 25_000, 8, 80_000),
    "vehiculo": (8, 60_000, 25, 200_000),
    "vehiculo_destruido": (8, 60_000, 25, 200_000),
    "mutado": (4, 25_000, 12, 80_000),
    "barrera_cerca": (2, 10_000, 8, 40_000),
    "prop": (3, 15_000, 10, 50_000),
    "entorno_ciudad": (10, 60_000, 40, 200_000),
}

KW = [  # orden = prioridad
    ("explosivo", r"grenade"),
    ("melee", r"baton|cleaver|sword|katana|tomahawk|\baxe\b|crowbar|hammer|knife|shovel|wrench|bolt_cutter|screwdriver|spade|sw_3_w|ka-bar"),
    ("equipo_cuerpo", r"helmet|mask|gloves|headset|armor|apparel|backpack|visor"),
    ("barrera_cerca", r"fence|barrier|barricade|barbed|gate_|wall|guard|brocken|jersey|road_border|conus|road_sign|street_barrier"),
    ("vehiculo", r"truck|apache|stryker|jltv|kornet|frigate|train"),
    ("arma_fuego", r"ar10|fg_42|g17|m4_modular|mp5|g3|mp40|m1a1|tec-9|blaster|rpg7|percussion|benelli|mp9|p99|suggan|colt|scorpion|p90|g36|vityaz|negev|kalash|aa_|as_vulcan|cz_bren|desert_eagle|gepard|hk_mp7|sig_sauer|toz|uar|urg|vhs|low_poly_guns|m1911|holosun|ak_"),
    ("accesorio_arma", r"scope|sight|suppress|silencer|flash|muzzle|stock|handguard|magazine|mount|laser|collimator|drum|peq|eotech|deltapoint|surefire|attachment|charging_handle|pmag|dot|iron_sight"),
]


def categoria(ruta: str) -> str:
    low = ruta.lower()
    if low.startswith("enemy/") or "licker" in low:
        return "mutado"
    if low.startswith("car/destruidos"):
        return "vehiculo_destruido"
    if low.startswith("car/"):
        return "prop" if "battery" in low else "vehiculo"
    if low.startswith("city/cosas") or "battery" in low:
        return "prop"
    if low.startswith("city/"):
        return "entorno_ciudad"
    if low.startswith("mods/") and "spade" in low:
        return "melee"
    if low.startswith("mods/"):
        return "accesorio_arma"
    if low.startswith("mele/"):
        return "melee"
    if low.startswith("guns/low pack/") and re.search(r"iron_sight|muzzle", low):
        return "accesorio_arma"
    if low.startswith("guns/"):
        return "arma_fuego"
    for cat, rx in KW:
        if re.search(rx, low):
            return cat
    return "prop"


def base_name(ruta: str) -> str:
    n = Path(ruta).stem.lower()
    n = re.sub(r"\s*\(\d+\)|\s*\(copia\)", "", n)
    return n


def estado(cat: str, mb: float, tris: int) -> str:
    mb_ok, t_ok, mb_max, t_max = BUDGET[cat]
    if mb > mb_max or tris > t_max:
        return "muy_pesado"
    if mb > mb_ok or tris > t_ok:
        return "optimizar"
    return "ok"


def main() -> None:
    rows = list(csv.DictReader(open(sys.argv[1], encoding="utf-8")))
    groups: dict[str, list[dict]] = {}
    for r in rows:
        r["categoria"] = categoria(r["ruta"])
        r["estado"] = estado(r["categoria"], float(r["mb"]), int(r["tris"]))
        r["nota"] = ""
        groups.setdefault((r["ruta"].split("/")[0], base_name(r["ruta"])), []).append(r)
    for g in groups.values():
        if len(g) < 2:
            continue
        by_tris: dict[str, list[dict]] = {}
        for r in g:
            by_tris.setdefault(r["tris"], []).append(r)
        for same in by_tris.values():  # mismos tris = mismo modelo: queda el mas liviano
            same.sort(key=lambda r: float(r["mb"]))
            for r in same[1:]:
                r["estado"] = "duplicado"
                r["nota"] = f"se queda {same[0]['ruta']}"
        if len(by_tris) > 1:  # mismo nombre, distinta geometria: variantes a comparar visualmente
            for r in g:
                r["nota"] = (r["nota"] + " ").lstrip() + "variante: comparar en visor"
    cols = ["ruta", "categoria", "estado", "mb", "tris", "mb_texturas", "skins", "animaciones", "bbox_xyz", "nota"]
    with open(sys.argv[2], "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols, extrasaction="ignore")
        w.writeheader()
        w.writerows(sorted(rows, key=lambda r: (r["categoria"], r["estado"], r["ruta"])))
    print(f"{len(rows)} filas -> {sys.argv[2]}")


if __name__ == "__main__":
    main()
