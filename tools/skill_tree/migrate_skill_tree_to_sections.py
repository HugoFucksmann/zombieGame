#!/usr/bin/env python3
"""Migración inicial de res://data/progression/shared_skill_tree.tres a secciones .tres.

Uso único de migración:
1. Extrae un snapshot dorado JSON (tools/skill_tree/golden_skill_tree_snapshot.json)
   con todos los 174 nodos del archivo monolítico original.
2. Divide los nodos en 14 recursos SkillTreeSectionData (.tres) bajo
   data/progression/sections/ (fuente de verdad editable en el Inspector).
3. Genera data/progression/tree_layout_config.tres y actualiza
   data/progression/shared_skill_tree.tres para ensamblar las 14 secciones.
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TREE_PATH = ROOT / "data" / "progression" / "shared_skill_tree.tres"
SECTIONS_DIR = ROOT / "data" / "progression" / "sections"
LAYOUT_PATH = ROOT / "data" / "progression" / "tree_layout_config.tres"
SNAPSHOT_PATH = Path(__file__).resolve().parent / "golden_skill_tree_snapshot.json"

# Definición de las 14 secciones (SectionKind: 0=CENTER_RING, 1=OUTER_RING, 2=CLASS_SECTOR, 3=UTILITY_ZONE)
SECTION_SPECS = [
    {
        "file": "center_hex1.tres",
        "section_id": "center_hex1",
        "section_title": "Hexágono Central",
        "section_kind": 0,
        "label_text": "",
        "label_pos": (0.0, 0.0),
        "prefixes": ("hex1_",),
    },
    {
        "file": "outer_hex2.tres",
        "section_id": "outer_hex2",
        "section_title": "2.º Hexágono Conector",
        "section_kind": 1,
        "label_text": "",
        "label_pos": (0.0, 0.0),
        "prefixes": ("hex2_",),
    },
    {
        "file": "class_soldier.tres",
        "section_id": "class_soldier",
        "section_title": "Sector Soldado",
        "section_kind": 2,
        "label_text": "SOLDADO (RIFLES)",
        "label_pos": (0.0, -1755.0),
        "prefixes": ("start_soldier", "soldier_"),
    },
    {
        "file": "class_sniper.tres",
        "section_id": "class_sniper",
        "section_title": "Sector Francotirador",
        "section_kind": 2,
        "label_text": "FRANCOTIRADOR",
        "label_pos": (1520.0, -878.0),
        "prefixes": ("start_sniper", "sniper_"),
    },
    {
        "file": "class_hunter.tres",
        "section_id": "class_hunter",
        "section_title": "Sector Cazador",
        "section_kind": 2,
        "label_text": "CAZADOR (ARCOS)",
        "label_pos": (1520.0, 878.0),
        "prefixes": ("start_hunter", "hunter_"),
    },
    {
        "file": "class_raider.tres",
        "section_id": "class_raider",
        "section_title": "Sector Asaltante",
        "section_kind": 2,
        "label_text": "ASALTANTE (SUBFUSIL)",
        "label_pos": (0.0, 1758.0),
        "prefixes": ("start_raider", "raider_"),
    },
    {
        "file": "class_breacher.tres",
        "section_id": "class_breacher",
        "section_title": "Sector Breacher",
        "section_kind": 2,
        "label_text": "BREACHER (ESCOPETAS)",
        "label_pos": (-1520.0, 878.0),
        "prefixes": ("start_breacher", "breacher_"),
    },
    {
        "file": "class_gunslinger.tres",
        "section_id": "class_gunslinger",
        "section_title": "Sector Pistolero",
        "section_kind": 2,
        "label_text": "PISTOLERO",
        "label_pos": (-1520.0, -878.0),
        "prefixes": ("start_gunslinger", "gunslinger_"),
    },
    {
        "file": "zone_distancia.tres",
        "section_id": "zone_distancia",
        "section_title": "Zona Distancia",
        "section_kind": 3,
        "label_text": "DISTANCIA",
        "label_pos": (96.0, -383.0),
        "prefixes": ("zone_dist_",),
    },
    {
        "file": "zone_movilidad.tres",
        "section_id": "zone_movilidad",
        "section_title": "Zona Movilidad",
        "section_kind": 3,
        "label_text": "MOVILIDAD",
        "label_pos": (383.0, -96.0),
        "prefixes": ("zone_mob_",),
    },
    {
        "file": "zone_medico.tres",
        "section_id": "zone_medico",
        "section_title": "Zona Médico",
        "section_kind": 3,
        "label_text": "MÉDICO",
        "label_pos": (288.0, 272.0),
        "prefixes": ("zone_med_",),
    },
    {
        "file": "zone_melee.tres",
        "section_id": "zone_melee",
        "section_title": "Zona Melee",
        "section_kind": 3,
        "label_text": "MELEE",
        "label_pos": (-96.0, 383.0),
        "prefixes": ("zone_mel_",),
    },
    {
        "file": "zone_resistencia.tres",
        "section_id": "zone_resistencia",
        "section_title": "Zona Resistencia",
        "section_kind": 3,
        "label_text": "RESISTENCIA",
        "label_pos": (-383.0, 96.0),
        "prefixes": ("zone_res_",),
    },
    {
        "file": "zone_mecanico.tres",
        "section_id": "zone_mecanico",
        "section_title": "Zona Mecánico",
        "section_kind": 3,
        "label_text": "MECÁNICO",
        "label_pos": (-288.0, -272.0),
        "prefixes": ("zone_mec_",),
    },
]


def parse_vec2(raw: str) -> list[float]:
    m = re.match(r"Vector2\(\s*([^,]+)\s*,\s*([^)]+)\s*\)", raw.strip())
    if not m:
        raise ValueError(f"Vector2 inválido: {raw}")
    return [float(m.group(1)), float(m.group(2))]


def parse_stringname_array(raw: str) -> list[str]:
    return re.findall(r'&"([^"]*)"', raw)


def parse_string_value(raw: str) -> str:
    raw = raw.strip()
    if raw.startswith('"') and raw.endswith('"'):
        return json.loads(raw)
    return raw


def parse_bonuses(lines: list[str], start_idx: int) -> tuple[dict[str, float | int], int]:
    first = lines[start_idx].split("=", 1)[1].strip()
    if first == "{}":
        return {}, start_idx + 1
    buf = [first]
    idx = start_idx + 1
    while idx < len(lines):
        buf.append(lines[idx])
        if lines[idx].strip() == "}":
            idx += 1
            break
        idx += 1
    body = "\n".join(buf)
    result: dict[str, float | int] = {}
    for m in re.finditer(r'"([^"]+)":\s*([-+]?\d+(?:\.\d+)?)', body):
        k = m.group(1)
        v_str = m.group(2)
        result[k] = float(v_str) if "." in v_str else int(v_str)
    return result, idx


def parse_monolithic_tree(text: str) -> list[dict]:
    parts = text.split('[sub_resource type="Resource"')
    if len(parts) < 2:
        raise RuntimeError("No se encontraron sub_resources en shared_skill_tree.tres")

    nodes: list[dict] = []
    for chunk in parts[1:]:
        # Recortar si incluye [resource] al final
        if "\n[resource]" in chunk:
            chunk = chunk.split("\n[resource]", 1)[0]
        raw_lines = chunk.splitlines()
        header = raw_lines[0]
        id_m = re.search(r'id="([^"]+)"', header)
        sub_id = id_m.group(1) if id_m else ""
        body_lines = [ln for ln in raw_lines[1:] if ln.strip() != ""]

        node: dict = {"_sub_id": sub_id, "_raw_body": "\n".join(body_lines)}
        i = 0
        while i < len(body_lines):
            ln = body_lines[i]
            if ln.startswith("script ="):
                i += 1
                continue
            key, val = ln.split("=", 1)
            key = key.strip()
            val = val.strip()
            if key == "bonuses_per_rank":
                node[key], i = parse_bonuses(body_lines, i)
                continue
            elif key in ("skill_id", "cluster_id", "starting_class_id"):
                m = re.match(r'&"([^"]*)"', val)
                node[key] = m.group(1) if m else ""
            elif key in ("display_name", "branch_name", "description", "pending_note"):
                node[key] = parse_string_value(val)
            elif key in ("tier", "max_rank", "node_type", "node_scope", "cluster_theme", "weapon_category"):
                node[key] = int(val)
            elif key == "cluster_radius":
                node[key] = float(val)
            elif key in ("cluster_center", "graph_pos"):
                node[key] = parse_vec2(val)
            elif key in ("neighbor_ids", "unlocked_blueprints"):
                node[key] = parse_stringname_array(val)
            elif key in ("is_starting_node", "is_pending", "pending_blocks_purchase"):
                node[key] = val == "true"
            i += 1
        nodes.append(node)
    return nodes


def assign_section(skill_id: str) -> dict:
    matches = []
    for spec in SECTION_SPECS:
        for pref in spec["prefixes"]:
            if skill_id == pref or skill_id.startswith(pref):
                matches.append(spec)
                break
    if len(matches) != 1:
        raise ValueError(f"El nodo {skill_id} coincidió con {len(matches)} secciones: {[m['section_id'] for m in matches]}")
    return matches[0]


def write_section_tres(spec: dict, sec_nodes: list[dict]) -> None:
    SECTIONS_DIR.mkdir(parents=True, exist_ok=True)
    out_path = SECTIONS_DIR / spec["file"]
    load_steps = len(sec_nodes) + 3
    lines: list[str] = [
        f'[gd_resource type="Resource" script_class="SkillTreeSectionData" load_steps={load_steps} format=3]',
        "",
        '[ext_resource type="Script" path="res://data/resources/skill_tree_section_data.gd" id="1_sec"]',
        '[ext_resource type="Script" path="res://data/resources/skill_node_data.gd" id="2_node"]',
        "",
    ]
    sub_ids: list[str] = []
    for idx, node in enumerate(sec_nodes, start=1):
        sub_id = f"Skill_{idx}"
        sub_ids.append(sub_id)
        lines.append(f'[sub_resource type="Resource" id="{sub_id}"]')
        for raw_ln in node["_raw_body"].splitlines():
            lines.append(raw_ln)
        lines.append("")

    lx, ly = spec["label_pos"]
    lines.extend([
        "[resource]",
        'script = ExtResource("1_sec")',
        f'section_id = &"{spec["section_id"]}"',
        f'section_title = {json.dumps(spec["section_title"], ensure_ascii=False)}',
        f'section_kind = {spec["section_kind"]}',
        f'label_text = {json.dumps(spec["label_text"], ensure_ascii=False)}',
        f"label_pos = Vector2({lx}, {ly})",
        'nodes = Array[ExtResource("2_node")]([',
    ])
    for i, sid in enumerate(sub_ids):
        comma = "," if i < len(sub_ids) - 1 else ""
        lines.append(f'SubResource("{sid}"){comma}')
    lines.append("])")
    lines.append("")
    out_path.write_text("\n".join(lines), encoding="utf-8")


def write_layout_config_tres() -> None:
    content = """[gd_resource type="Resource" script_class="SkillTreeLayoutConfig" load_steps=2 format=3]

[ext_resource type="Script" path="res://data/resources/skill_tree_layout_config.gd" id="1_layout"]

[resource]
script = ExtResource("1_layout")
ring_radii = Array[float]([150.0, 810.0, 1230.0, 1670.0])
hex_ring_radii = Array[float]([150.0, 810.0])
arm_count = 6
arm_start_deg = -90.0
arm_radius = 1690.0
start_focus_height_ref = 1480.0
start_focus_world_scale = 0.72
min_label_zoom = 0.15
"""
    LAYOUT_PATH.write_text(content, encoding="utf-8")


def write_root_tree_tres() -> None:
    load_steps = len(SECTION_SPECS) + 4
    lines: list[str] = [
        f'[gd_resource type="Resource" script_class="SkillTreeData" load_steps={load_steps} format=3]',
        "",
        '[ext_resource type="Script" path="res://data/resources/skill_tree_data.gd" id="1_tree"]',
        '[ext_resource type="Script" path="res://data/resources/skill_tree_section_data.gd" id="2_sec_script"]',
        '[ext_resource type="Resource" path="res://data/progression/tree_layout_config.tres" id="3_layout"]',
    ]
    sec_ext_ids: list[str] = []
    for idx, spec in enumerate(SECTION_SPECS, start=4):
        ext_id = f'{idx}_{spec["section_id"]}'
        sec_ext_ids.append(ext_id)
        lines.append(f'[ext_resource type="Resource" path="res://data/progression/sections/{spec["file"]}" id="{ext_id}"]')

    lines.extend([
        "",
        "[resource]",
        'script = ExtResource("1_tree")',
        'tree_id = &"shared_sanctuary_tree"',
        'layout_config = ExtResource("3_layout")',
        'sections = Array[ExtResource("2_sec_script")]([',
    ])
    for i, ext_id in enumerate(sec_ext_ids):
        comma = "," if i < len(sec_ext_ids) - 1 else ""
        lines.append(f'ExtResource("{ext_id}"){comma}')
    lines.append("])")
    lines.append("")
    TREE_PATH.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    text = TREE_PATH.read_text(encoding="utf-8")
    if '[ext_resource type="Script" path="res://data/resources/skill_tree_section_data.gd"' in text:
        print("shared_skill_tree.tres ya fue migrado a secciones. Abortando para no sobrescribir.", file=sys.stderr)
        return 1

    nodes = parse_monolithic_tree(text)
    if len(nodes) != 174:
        raise RuntimeError(f"Se esperaban 174 nodos, encontrados {len(nodes)}")

    # 1. Guardar snapshot dorado limpio (sin campos internos _*)
    snapshot_nodes = []
    for n in nodes:
        clean = {k: v for k, v in n.items() if not k.startswith("_")}
        snapshot_nodes.append(clean)

    snapshot_payload = {
        "tree_id": "shared_sanctuary_tree",
        "node_count": len(snapshot_nodes),
        "nodes": snapshot_nodes,
    }
    SNAPSHOT_PATH.write_text(json.dumps(snapshot_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Snapshot dorado guardado: {SNAPSHOT_PATH} ({len(snapshot_nodes)} nodos)")

    # 2. Agrupar por sección y escribir .tres por sección
    grouped: dict[str, list[dict]] = {s["section_id"]: [] for s in SECTION_SPECS}
    for n in nodes:
        spec = assign_section(n["skill_id"])
        grouped[spec["section_id"]].append(n)

    for spec in SECTION_SPECS:
        sec_nodes = grouped[spec["section_id"]]
        write_section_tres(spec, sec_nodes)
        print(f"  Sección escrita: {spec['file']} ({len(sec_nodes)} nodos)")

    # 3. Escribir layout config y árbol raíz modularizado
    write_layout_config_tres()
    write_root_tree_tres()
    print(f"Árbol raíz actualizado: {TREE_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
