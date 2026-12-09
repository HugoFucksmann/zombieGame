"""Inventario de GLB: lee solo el JSON del cabezal (no importa nada).

Uso: python -I inventory_glb.py <carpeta_origen> <salida.csv>
Columnas: ruta, MB, tris, verts, materiales, imagenes, MB_texturas, skins, animaciones,
bbox (aprox., sin transformaciones de nodos), extensiones, md5.
"""
import csv
import hashlib
import json
import struct
import sys
from pathlib import Path


def read_glb_json(path: Path) -> dict:
    with path.open("rb") as f:
        magic, _ver, _length = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF":
            raise ValueError("no es GLB")
        chunk_len, chunk_type = struct.unpack("<I4s", f.read(8))
        if chunk_type != b"JSON":
            raise ValueError("primer chunk no es JSON")
        return json.loads(f.read(chunk_len))


def analyze(path: Path) -> dict:
    j = read_glb_json(path)
    acc = j.get("accessors", [])
    views = j.get("bufferViews", [])
    tris = verts = 0
    mins, maxs = [1e18] * 3, [-1e18] * 3
    for mesh in j.get("meshes", []):
        for p in mesh.get("primitives", []):
            if p.get("mode", 4) != 4:
                continue
            pos = p.get("attributes", {}).get("POSITION")
            if pos is None:
                continue
            a = acc[pos]
            verts += a["count"]
            tris += (acc[p["indices"]]["count"] if "indices" in p else a["count"]) // 3
            if "min" in a and "max" in a:
                for i in range(3):
                    mins[i] = min(mins[i], a["min"][i])
                    maxs[i] = max(maxs[i], a["max"][i])
    img_bytes = sum(views[i["bufferView"]]["byteLength"] for i in j.get("images", []) if "bufferView" in i)
    size = [round(maxs[i] - mins[i], 2) for i in range(3)] if tris else [0, 0, 0]
    return {
        "mb": round(path.stat().st_size / 1048576, 2),
        "tris": tris,
        "verts": verts,
        "materiales": len(j.get("materials", [])),
        "imagenes": len(j.get("images", [])),
        "mb_texturas": round(img_bytes / 1048576, 2),
        "skins": len(j.get("skins", [])),
        "animaciones": len(j.get("animations", [])),
        "bbox_xyz": "x".join(map(str, size)),
        "extensiones": ";".join(j.get("extensionsUsed", [])),
    }


def md5(path: Path) -> str:
    h = hashlib.md5()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    rows = []
    for p in sorted(src.rglob("*.glb")):
        row = {"ruta": str(p.relative_to(src)).replace("\\", "/")}
        try:
            row.update(analyze(p))
        except Exception as e:  # noqa: BLE001
            row["error"] = str(e)
        row["md5"] = md5(p)
        rows.append(row)
    cols = ["ruta", "mb", "tris", "verts", "materiales", "imagenes", "mb_texturas", "skins",
            "animaciones", "bbox_xyz", "extensiones", "md5", "error"]
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    print(f"{len(rows)} GLB -> {out}")


if __name__ == "__main__":
    main()
