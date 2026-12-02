#!/usr/bin/env python3
"""Imagen -> GLB usando un ComfyUI local (Hunyuan3D 2.1).

Uso:
  python tools/img2glb.py assets/3d_refs/props/ammo_crate.jpg
  python tools/img2glb.py assets/3d_refs/props --faces 20000      # carpeta entera
  python tools/img2glb.py assets/3d_refs --out assets/models      # todo, espeja subcarpetas

Motores (--engine):
  trellis        Trellis.2 int8, 1 imagen (por defecto, textura PBR)
  trellis-bf16   Trellis.2 sin cuantizar (más pesado, usa más RAM)
  pixal          Pixal3D int8, 1 imagen (alineado a píxel con la imagen)
  pixal-mv       Pixal3D multivista: usa frente + espalda/laterales si existen
  pixal-mv-bf16  igual, sin cuantizar (límite de VRAM: puede ser lento)
  hunyuan        Hunyuan 2.1, solo forma (sin textura)
Vistas extra (pixal-mv): junto a medic_front_apose.jpg se buscan medic_back_apose.jpg,
medic_left_apose.jpg y medic_right_apose.jpg (también medic_back.jpg, etc.).
Salida: <out>/<subcarpeta>/<nombre_sin_sufijo>.glb  (ej. ammo_crate.jpg -> ammo_crate.glb).
Sufijos como _front_apose / _side / _turnaround se quitan del nombre.
Solo usa la stdlib. ComfyUI debe estar corriendo (por defecto 127.0.0.1:8188).
"""
from __future__ import annotations

import argparse
import json
import mimetypes
import re
import sys
import time
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

IMG_EXT = {".jpg", ".jpeg", ".png", ".webp"}
FACES_BY_DIR = {"characters": 12000, "zombies": 8000, "weapons_melee": 8000,
                "weapons_ranged": 8000, "props": 6000}
FACES_BY_PREFIX = {"eq_head_": 3000, "eq_feet_": 3500, "eq_body_": 7000, "eq_legs_": 6000}
VIEW_RE = re.compile(r"_(back|left|right)$")
SUFFIX_RE = re.compile(r"_(front_apose|turnaround|side|front)$")


def http_json(url: str, data: dict | None = None) -> dict:
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req) as r:
        return json.load(r)


def upload_image(host: str, path: Path) -> str:
    boundary = uuid.uuid4().hex
    ctype = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
    name = f"zg_{path.stem}{path.suffix}"
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="image"; filename="{name}"\r\n'
        f"Content-Type: {ctype}\r\n\r\n".encode(),
        path.read_bytes(),
        f'\r\n--{boundary}\r\nContent-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n--{boundary}--\r\n'.encode(),
    ]
    req = urllib.request.Request(
        f"{host}/upload/image",
        data=b"".join(parts),
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    with urllib.request.urlopen(req) as r:
        return json.load(r)["name"]


def build_graph(image_name: str, prefix: str, seed: int, steps: int, faces: int,
                octree: int, preview_prefix: str) -> dict:
    g: dict = {
        # --- preproceso: quitar fondo, recortar al sujeto, centrar sobre blanco ---
        "1": {"class_type": "LoadImage", "inputs": {"image": image_name}},
        "2": {"class_type": "LoadBackgroundRemovalModel",
              "inputs": {"bg_removal_name": "birefnet.safetensors"}},
        "3": {"class_type": "RemoveBackground",
              "inputs": {"bg_removal_model": ["2", 0], "image": ["1", 0]}},
        "4": {"class_type": "ImageCropToMask",
              "inputs": {"images": ["1", 0], "masks": ["3", 0], "width": 1024, "height": 1024,
                         "pad_factor": 1.15, "grow_mask": 0, "background": "#ffffff"}},
        "5": {"class_type": "SaveImage",
              "inputs": {"images": ["4", 0], "filename_prefix": preview_prefix}},
        # --- Hunyuan3D 2.1 (forma) ---
        "10": {"class_type": "ImageOnlyCheckpointLoader",
               "inputs": {"ckpt_name": "hunyuan_3d_v2.1.safetensors"}},
        "11": {"class_type": "ModelSamplingAuraFlow",
               "inputs": {"shift": 1, "sampling": "flow", "model": ["10", 0]}},
        "12": {"class_type": "CLIPVisionEncode",
               "inputs": {"crop": "center", "clip_vision": ["10", 1], "image": ["4", 0]}},
        "13": {"class_type": "Hunyuan3Dv2Conditioning",
               "inputs": {"clip_vision_output": ["12", 0]}},
        "14": {"class_type": "EmptyLatentHunyuan3Dv2",
               "inputs": {"resolution": 4096, "batch_size": 1}},
        "15": {"class_type": "KSampler",
               "inputs": {"seed": seed, "steps": steps, "cfg": 5, "sampler_name": "euler",
                          "scheduler": "normal", "denoise": 1, "model": ["11", 0],
                          "positive": ["13", 0], "negative": ["13", 1], "latent_image": ["14", 0]}},
        "16": {"class_type": "VAEDecodeHunyuan3D",
               "inputs": {"num_chunks": 8000, "octree_resolution": octree,
                          "samples": ["15", 0], "vae": ["10", 2]}},
        "17": {"class_type": "VoxelToMesh",
               "inputs": {"algorithm": "surface net", "threshold": 0.6, "voxel": ["16", 0]}},
    }
    last = ["17", 0]
    if faces > 0:
        g["18"] = {"class_type": "DecimateMesh",
                   "inputs": {"mesh": last, "target_face_count": faces, "placement_mode": "midpoint"}}
        last = ["18", 0]
    g["19"] = {"class_type": "SaveGLB", "inputs": {"mesh": last, "filename_prefix": prefix}}
    return g


def build_graph_trellis(image_name: str, prefix: str, seed: int, faces: int, tex: int,
                        upres: int, preview_prefix: str, remesh_res: int = 768,
                        unet: str = "trellis_2_int8_convrot.safetensors",
                        remesh_mode: str = "solid", ao: bool = True) -> dict:
    """Trellis.2 nativo: forma + textura PBR, malla baja con normal map y AO horneados."""
    if remesh_mode == "udf":  # tolera cáscaras abiertas/huecas (armaduras, cascos finos)
        remesh_extra = {"sign_mode": "udf", "sign_mode.qef": True,
                        "sign_mode.drop_inverted_components": False,
                        "sign_mode.drop_enclosed_components": False}
    else:
        remesh_extra = {"sign_mode": "solid", "sign_mode.fill": 20.0, "sign_mode.qef": False}

    def ks(seed_, steps, cfg, sched, model, pos, neg, lat):
        return {"class_type": "KSampler",
                "inputs": {"seed": seed_, "steps": steps, "cfg": cfg, "sampler_name": "euler",
                           "scheduler": sched, "denoise": 1, "model": model,
                           "positive": pos, "negative": neg, "latent_image": lat}}
    g: dict = {
        "1": {"class_type": "LoadImage", "inputs": {"image": image_name}},
        "2": {"class_type": "LoadBackgroundRemovalModel",
              "inputs": {"bg_removal_name": "birefnet.safetensors"}},
        "3": {"class_type": "RemoveBackground",
              "inputs": {"bg_removal_model": ["2", 0], "image": ["1", 0]}},
        "4": {"class_type": "ImageCropToMask",
              "inputs": {"images": ["1", 0], "masks": ["3", 0], "width": 1024, "height": 1024,
                         "pad_factor": 1.1, "grow_mask": 0, "background": "#000000"}},
        "5": {"class_type": "SaveImage",
              "inputs": {"images": ["4", 0], "filename_prefix": preview_prefix}},
        # modelos
        "10": {"class_type": "UNETLoader",
               "inputs": {"unet_name": unet, "weight_dtype": "default"}},
        "11": {"class_type": "VAELoader", "inputs": {"vae_name": "trellis_2_shape_vae_bf16.safetensors"}},
        "12": {"class_type": "VAELoader", "inputs": {"vae_name": "trellis_2_texture_vae_bf16.safetensors"}},
        "13": {"class_type": "CLIPVisionLoader", "inputs": {"clip_name": "dino_v3_vit_l.safetensors"}},
        # variantes del modelo (igual que la plantilla oficial)
        "20": {"class_type": "CFGOverride",
               "inputs": {"model": ["10", 0], "cfg": 1, "start_percent": 0.667, "end_percent": 1}},
        "21": {"class_type": "RescaleCFG", "inputs": {"model": ["20", 0], "multiplier": 0.7}},
        "22": {"class_type": "ModelSamplingSD3", "inputs": {"model": ["21", 0], "shift": 5}},
        "23": {"class_type": "CFGOverride",
               "inputs": {"model": ["10", 0], "cfg": 1, "start_percent": 0.769, "end_percent": 1}},
        "24": {"class_type": "RescaleCFG", "inputs": {"model": ["23", 0], "multiplier": 0.5}},
        "30": {"class_type": "Trellis2Conditioning",
               "inputs": {"clip_vision_model": ["13", 0], "image": ["4", 0]}},
        # 1) estructura
        "40": {"class_type": "EmptyTrellis2LatentStructure", "inputs": {"batch_size": 1}},
        "41": ks(seed + 14, 12, 7.5, "normal", ["22", 0], ["30", 0], ["30", 1], ["40", 0]),
        "42": {"class_type": "VaeDecodeStructureTrellis2",
               "inputs": {"samples": ["41", 0], "vae": ["11", 0], "resolution": "32"}},
        # 2) forma 512 -> upsample
        "50": {"class_type": "Trellis2ShapeStage",
               "inputs": {"positive": ["30", 0], "negative": ["30", 1], "voxel": ["42", 0]}},
        "51": ks(seed, 20, 7.5, "normal", ["24", 0], ["50", 0], ["50", 1], ["50", 2]),
        "52": {"class_type": "Trellis2UpsampleStage",
               "inputs": {"positive": ["50", 0], "negative": ["50", 1], "shape_latent": ["51", 0],
                          "vae": ["11", 0], "target_resolution": upres}},
        "53": ks(seed, 12, 7.5, "simple", ["24", 0], ["52", 0], ["52", 1], ["52", 2]),
        "54": {"class_type": "VaeDecodeShapeTrellis", "inputs": {"samples": ["53", 0], "vae": ["11", 0]}},
        # 3) textura
        "60": {"class_type": "Trellis2TextureStage",
               "inputs": {"positive": ["52", 0], "negative": ["52", 1], "shape_latent": ["53", 0]}},
        "61": ks(seed + 1, 12, 1, "normal", ["10", 0], ["60", 0], ["60", 1], ["60", 2]),
        "62": {"class_type": "VaeDecodeTextureTrellis",
               "inputs": {"samples": ["61", 0], "vae": ["12", 0], "shape_subdivides": ["54", 1]}},
        # 4) malla densa de referencia -> malla baja + UV + horneado
        "70": {"class_type": "RemeshMesh",
               "inputs": {"mesh": ["54", 0], "resolution": remesh_res, "band": 1.0, "project_back": 0.0,
                          "fix_poles": False, "smooth_iters": 0, "drop_small_components": 0.01,
                          "precluster_max_verts": 20000000, **remesh_extra}},
        "71": {"class_type": "DecimateMesh",
               "inputs": {"mesh": ["70", 0], "target_face_count": faces, "placement_mode": "midpoint"}},
        "72": {"class_type": "MeshSmoothNormals", "inputs": {"mesh": ["71", 0], "crease_angle": 180}},
        "73": {"class_type": "UnwrapMesh",
               "inputs": {"mesh": ["72", 0], "segmenter": "pec", "resolution": tex,
                          "padding": 4, "weld_distance": 0.0002}},
        "74": {"class_type": "BakeTextureFromVoxel",
               "inputs": {"mesh": ["73", 0], "voxel_colors": ["62", 0], "texture_size": tex,
                          "reference_mesh": ["54", 0]}},
        "75": {"class_type": "BakeNormalMapFromMesh",
               "inputs": {"low_poly": ["73", 0], "high_poly": ["70", 0], "resolution": tex,
                          "cage_distance": 0.05, "ignore_backfaces": True}},
        "76": {"class_type": "BakeAmbientOcclusion",
               "inputs": {"low_poly": ["73", 0], "high_poly": ["70", 0], "resolution": tex,
                          "samples": 64, "max_distance": 0.71, "strength": 1, "bias": 0.01}},
        "77": {"class_type": "ApplyTextureToMesh",
               "inputs": {"mesh": ["73", 0], "base_color": ["74", 0], "metallic": ["74", 1],
                          "roughness": ["74", 2], "occlusion": ["76", 0], "normal_map": ["75", 0]}},
        "78": {"class_type": "MeshSmoothNormals", "inputs": {"mesh": ["77", 0], "crease_angle": 180}},
        "79": {"class_type": "MeshToFile3D", "inputs": {"mesh": ["78", 0]}},
        "80": {"class_type": "SaveGLB", "inputs": {"mesh": ["79", 0], "filename_prefix": prefix}},
    }
    if not ao:
        del g["76"]
        del g["77"]["inputs"]["occlusion"]
    return g


PIXAL_UNETS = {
    "pixal": "pixal3d_int8_convrot.safetensors",
    "pixal-mv": "pixal3d_multiview_int8_convrot.safetensors",
    "pixal-mv-bf16": "pixal3d_multiview_bf16.safetensors",
}


def build_graph_pixal(engine: str, image_name: str, view_names: dict[str, str], prefix: str,
                      seed: int, faces: int, tex: int, upres: int, preview_prefix: str,
                      remesh_res: int = 768, fov: float = 20.0,
                      remesh_mode: str = "solid", ao: bool = True) -> dict:
    """Pixal3D (1 imagen o multivista). Reusa el grafo de Trellis y cambia modelo y condicionado."""
    g = build_graph_trellis(image_name, prefix, seed, faces, tex, upres, preview_prefix, remesh_res,
                            remesh_mode=remesh_mode, ao=ao)
    g["10"]["inputs"]["unet_name"] = PIXAL_UNETS[engine]
    g["13"]["inputs"]["clip_name"] = "dino_v3_L_naf_fp32.safetensors"
    if engine == "pixal":
        # campo de visión estimado de la propia imagen (igual que la plantilla oficial)
        g["90"] = {"class_type": "LoadMoGeModel",
                   "inputs": {"model_name": "moge_2_vitl_normal_fp16.safetensors"}}
        g["91"] = {"class_type": "MoGeInference",
                   "inputs": {"moge_model": ["90", 0], "image": ["4", 0], "resolution_level": 9,
                              "fov_x_degrees": 0, "batch_size": 4, "force_projection": True,
                              "apply_mask": True, "refine_steps": 3}}
        g["92"] = {"class_type": "MoGeGeometryToFOV",
                   "inputs": {"moge_geometry": ["91", 0], "axis": "horizontal", "unit": "degrees"}}
        g["30"] = {"class_type": "Pixal3DConditioning",
                   "inputs": {"clip_vision_model": ["13", 0], "image": ["4", 0],
                              "camera_angle_x": ["92", 0]}}
    else:
        cond = {"clip_vision_model": ["13", 0], "fov": fov, "front": ["4", 0]}
        for i, (view, uploaded) in enumerate(view_names.items()):
            b = 100 + i * 10
            g[str(b)] = {"class_type": "LoadImage", "inputs": {"image": uploaded}}
            g[str(b + 1)] = {"class_type": "RemoveBackground",
                             "inputs": {"bg_removal_model": ["2", 0], "image": [str(b), 0]}}
            g[str(b + 2)] = {"class_type": "ImageCropToMask",
                             "inputs": {"images": [str(b), 0], "masks": [str(b + 1), 0],
                                        "width": 1024, "height": 1024, "pad_factor": 1.1,
                                        "grow_mask": 0, "background": "#000000"}}
            g[str(b + 3)] = {"class_type": "SaveImage",
                             "inputs": {"images": [str(b + 2), 0],
                                        "filename_prefix": f"{preview_prefix}_{view}"}}
            cond[view] = [str(b + 2), 0]
        g["30"] = {"class_type": "Pixal3DMultiViewConditioning", "inputs": cond}
    return g


def find_views(img: Path) -> dict[str, Path]:
    """Busca imágenes hermanas back/left/right de una imagen frontal."""
    asset = SUFFIX_RE.sub("", img.stem)
    found: dict[str, Path] = {}
    for v in ("back", "left", "right"):
        for stem in (img.stem.replace("front", v), f"{asset}_{v}", f"{asset}_{v}_apose"):
            if stem == img.stem:
                continue
            hit = next((img.with_name(stem + e) for e in IMG_EXT if img.with_name(stem + e).exists()), None)
            if hit:
                found[v] = hit
                break
    return found


def run_prompt(host: str, graph: dict) -> dict:
    """Envía el trabajo y espera hasta que termine (sin límite de tiempo)."""
    pid = http_json(f"{host}/prompt", {"prompt": graph, "client_id": "img2glb"})["prompt_id"]
    while True:
        try:
            hist = http_json(f"{host}/history/{pid}")
        except Exception:  # noqa: BLE001  (corte momentáneo: seguir esperando)
            time.sleep(5)
            continue
        if pid in hist:
            h = hist[pid]
            st = h.get("status", {})
            if st.get("status_str") == "error":
                msgs = [m for m in st.get("messages", []) if m[0] == "execution_error"]
                raise RuntimeError(json.dumps(msgs[-1][1] if msgs else st, indent=1)[:1500])
            return h["outputs"]
        time.sleep(3)


def free_memory(host: str) -> None:
    try:
        http_json(f"{host}/free", {"unload_models": True, "free_memory": True})
    except Exception:  # noqa: BLE001
        pass


def inspect_glb(path: Path) -> dict:
    """Lee el GLB: caras, vértices, texturas. Lanza excepción si está roto."""
    import struct
    b = path.read_bytes()
    if b[:4] != b"glTF":
        raise ValueError("no es un GLB")
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    acc = j["accessors"]
    faces = verts = 0
    for m in j.get("meshes", []):
        for p in m["primitives"]:
            faces += acc[p["indices"]]["count"] // 3 if "indices" in p else 0
            verts += acc[p["attributes"]["POSITION"]]["count"]
    return {"faces": faces, "verts": verts, "images": len(j.get("images", [])),
            "kb": len(b) // 1024}


def validate(info: dict, budget: int, textured: bool) -> str | None:
    """None si está bien; si no, el motivo."""
    if info["faces"] < 300:
        return f"malla casi vacía ({info['faces']} caras)"
    if budget > 0 and info["faces"] > budget:
        return f"excede el presupuesto ({info['faces']} > {budget})"
    if textured and info["images"] < 1:
        return "sin texturas"
    return None


def download(host: str, f: dict, dest: Path) -> None:
    q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                "type": f.get("type", "output")})
    dest.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(f"{host}/view?{q}") as r:
        dest.write_bytes(r.read())


def find_files(outputs: dict, ext: str) -> list[dict]:
    res = []
    for o in outputs.values():
        for key in ("images", "3d", "files"):
            for f in o.get(key, []) or []:
                if isinstance(f, dict) and f.get("filename", "").lower().endswith(ext):
                    res.append(f)
    return res


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input", type=Path, help="imagen o carpeta de imágenes")
    ap.add_argument("--out", type=Path, default=Path("assets/models"))
    ap.add_argument("--host", default="http://127.0.0.1:8188")
    ap.add_argument("--engine", default="trellis",
                    choices=["trellis", "trellis-bf16", "pixal", "pixal-mv", "pixal-mv-bf16", "hunyuan"],
                    help="ver la lista de motores en la cabecera del archivo")
    ap.add_argument("--fov", type=float, default=20.0, help="campo de visión (pixal-mv)")
    ap.add_argument("--remesh-mode", choices=["solid", "udf"], default="solid",
                    help="udf = tolera piezas huecas/abiertas (armaduras, cascos finos)")
    ap.add_argument("--no-ao", action="store_true", help="no hornear oclusión ambiental")
    ap.add_argument("--back", type=Path, help="imagen trasera (solo con una imagen de entrada)")
    ap.add_argument("--left", type=Path)
    ap.add_argument("--right", type=Path)
    ap.add_argument("--faces", type=int, default=None,
                    help="caras objetivo (0 = sin simplificar). Por defecto según carpeta: "
                         "characters 12000, zombies 8000, weapons 8000, props 6000, otro 10000")
    ap.add_argument("--only", default="", help="solo imágenes cuyo nombre contenga este texto")
    ap.add_argument("--tex", type=int, default=1024, help="tamaño de textura (trellis): 512/1024/2048")
    ap.add_argument("--upres", type=int, default=1024, help="resolución de forma trellis (1024..2048)")
    ap.add_argument("--steps", type=int, default=55)
    ap.add_argument("--octree", type=int, default=256, help="resolución de malla (256 o 384)")
    ap.add_argument("--seed", type=int, default=1234)
    ap.add_argument("--force", action="store_true", help="regenerar aunque el .glb exista")
    a = ap.parse_args()

    if a.input.is_dir():
        root = a.input
        files = sorted(p for p in root.rglob("*") if p.suffix.lower() in IMG_EXT)
    else:
        root = a.input.parent
        files = [a.input]
    if a.input.is_dir():  # en una carpeta, back/left/right son vistas de otro modelo, no modelos propios
        files = [f for f in files if not VIEW_RE.search(f.stem)]
    if a.only:
        files = [f for f in files if a.only.lower() in f.stem.lower()]
    if not files:
        print("No hay imágenes.")
        return 1

    a.out.mkdir(parents=True, exist_ok=True)
    (a.out / "_prep").mkdir(parents=True, exist_ok=True)
    (a.out / "_prep" / ".gdignore").touch()  # que Godot no importe las previews
    textured = a.engine != "hunyuan"
    results: list[str] = []
    ok = fails = 0
    t_all = time.time()
    for i, img in enumerate(files, 1):
        asset = SUFFIX_RE.sub("", img.stem)
        rel = img.parent.relative_to(root) if a.input.is_dir() else Path()
        dest = a.out / rel / f"{asset}.glb"
        tag = f"[{i}/{len(files)}] {asset}"
        if dest.exists() and not a.force:
            print(f"{tag}: ya existe, salto", flush=True)
            continue
        faces = a.faces
        if faces is None:
            faces = next((v for k, v in FACES_BY_PREFIX.items() if img.stem.startswith(k)), None)
        if faces is None:
            faces = FACES_BY_DIR.get(img.parent.name.removesuffix("_v2"), 10000)
        attempts = [(a.seed, 768)]  # un solo intento: si falla, se salta
        done = False
        last_err = ""
        t0 = time.time()
        for n, (seed, remesh) in enumerate(attempts, 1):
            print(f"{tag} (caras<={faces}) ...", flush=True)
            try:
                free_memory(a.host)
                name = upload_image(a.host, img)
                if a.engine in ("trellis", "trellis-bf16"):
                    unet = ("trellis_2_bf16.safetensors" if a.engine == "trellis-bf16"
                            else "trellis_2_int8_convrot.safetensors")
                    graph = build_graph_trellis(name, f"3d/{asset}", seed, faces, a.tex, a.upres,
                                                f"3d/_prep_{asset}", remesh, unet,
                                                a.remesh_mode, not a.no_ao)
                elif a.engine.startswith("pixal"):
                    views = find_views(img)
                    if not a.input.is_dir():
                        for k in ("back", "left", "right"):
                            if getattr(a, k):
                                views[k] = getattr(a, k)
                    if a.engine == "pixal":
                        views = {}
                    print(f"    vistas: front" + "".join(f", {k}" for k in views), flush=True)
                    vnames = {k: upload_image(a.host, pth) for k, pth in views.items()}
                    graph = build_graph_pixal(a.engine, name, vnames, f"3d/{asset}", seed, faces,
                                              a.tex, a.upres, f"3d/_prep_{asset}", remesh, a.fov,
                                              a.remesh_mode, not a.no_ao)
                else:
                    graph = build_graph(name, f"3d/{asset}", seed, a.steps, faces, a.octree,
                                        f"3d/_prep_{asset}")
                outs = run_prompt(a.host, graph)
                glbs = find_files(outs, ".glb")
                if not glbs:
                    raise RuntimeError("sin GLB en la salida")
                tmp = dest.with_suffix(".glb.tmp")
                download(a.host, glbs[0], tmp)
                info = inspect_glb(tmp)
                why = validate(info, faces, textured)
                if why:
                    tmp.unlink(missing_ok=True)
                    raise RuntimeError(why)
                tmp.replace(dest)
                prep = [f for f in find_files(outs, ".png") if "_prep_" in f["filename"]]
                if prep:
                    download(a.host, prep[0], a.out / "_prep" / f"{asset}.png")
                msg = (f"OK   {rel / asset}  {info['faces']} caras, {info['kb']} KB, "
                       f"{time.time() - t0:.0f}s")
                print("    " + msg, flush=True)
                results.append(msg)
                ok += 1
                done = True
                break
            except Exception as e:  # noqa: BLE001
                last_err = str(e).replace("\n", " ")[:300]
                print(f"    falló: {last_err}", flush=True)
                free_memory(a.host)
                time.sleep(5)
        if not done:
            fails += 1
            msg = f"FALLO {rel / asset}: {last_err}"
            print("    " + msg, flush=True)
            results.append(msg)
        # reporte parcial en cada paso (por si cortan la corrida)
        (a.out / "_report.txt").write_text("\n".join(results), encoding="utf-8")
    mins = (time.time() - t_all) / 60
    print(f"\nTerminado en {mins:.1f} min. OK: {ok}  Fallos: {fails}")
    if fails:
        print("Fallaron:\n  " + "\n  ".join(r for r in results if r.startswith("FALLO")))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
