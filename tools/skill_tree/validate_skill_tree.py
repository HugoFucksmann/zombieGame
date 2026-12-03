#!/usr/bin/env python3
"""Validador offline del árbol compartido modularizado en secciones `.tres`.

Comprueba:
1. Carga del árbol raíz `data/progression/shared_skill_tree.tres` y sus 14 secciones `.tres` (fuente de verdad).
2. Conteos exactos, IDs únicos, simetría bidireccional de aristas y estructura de los 18 clusters.
3. Equivalencia 1:1 campo por campo contra `tools/skill_tree/golden_skill_tree_snapshot.json`.
4. Presencia de parámetros en `data/progression/progression_config.tres` y `data/progression/tree_layout_config.tres`.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TREE_PATH = ROOT / "data" / "progression" / "shared_skill_tree.tres"
SNAPSHOT_PATH = Path(__file__).resolve().parent / "golden_skill_tree_snapshot.json"
PROG_CFG_PATH = ROOT / "data" / "progression" / "progression_config.tres"
LAYOUT_CFG_PATH = ROOT / "data" / "progression" / "tree_layout_config.tres"


def parse_vec2(raw: str) -> list[float]:
    m = re.match(r"Vector2\(\s*([^,]+)\s*,\s*([^)]+)\s*\)", raw.strip())
    if not m:
        raise ValueError(f"Vector2 inválido: {raw}")
    return [float(m.group(1)), float(m.group(2))]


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


def parse_section_tres(sec_path: Path) -> tuple[dict, list[dict]]:
    text = sec_path.read_text(encoding="utf-8")
    parts = text.split('[sub_resource type="Resource"')
    nodes: list[dict] = []
    for chunk in parts[1:]:
        if "\n[resource]" in chunk:
            chunk = chunk.split("\n[resource]", 1)[0]
        raw_lines = [ln for ln in chunk.splitlines()[1:] if ln.strip() != ""]
        node: dict = {}
        i = 0
        while i < len(raw_lines):
            ln = raw_lines[i]
            if ln.startswith("script ="):
                i += 1
                continue
            key, val = ln.split("=", 1)
            key = key.strip()
            val = val.strip()
            if key == "bonuses_per_rank":
                node[key], i = parse_bonuses(raw_lines, i)
                continue
            elif key in ("skill_id", "cluster_id", "starting_class_id"):
                m = re.match(r'&"([^"]*)"', val)
                node[key] = m.group(1) if m else ""
            elif key in ("display_name", "branch_name", "description", "pending_note"):
                node[key] = json.loads(val)
            elif key in ("tier", "max_rank", "node_type", "node_scope", "cluster_theme", "weapon_category"):
                node[key] = int(val)
            elif key == "cluster_radius":
                node[key] = float(val)
            elif key in ("cluster_center", "graph_pos"):
                node[key] = parse_vec2(val)
            elif key in ("neighbor_ids", "unlocked_blueprints"):
                node[key] = re.findall(r'&"([^"]*)"', val)
            elif key in ("is_starting_node", "is_pending", "pending_blocks_purchase"):
                node[key] = val == "true"
            i += 1
        nodes.append(node)

    res_block = text.split("\n[resource]\n", 1)[1]
    sec_id_m = re.search(r'section_id = &"([^"]+)"', res_block)
    sec_kind_m = re.search(r"section_kind = (\d+)", res_block)
    sec_meta = {
        "section_id": sec_id_m.group(1) if sec_id_m else "",
        "section_kind": int(sec_kind_m.group(1)) if sec_kind_m else -1,
        "path": str(sec_path.relative_to(ROOT)),
        "node_count": len(nodes),
    }
    return sec_meta, nodes


def load_tree_from_sections() -> tuple[list[dict], list[dict]]:
    root_text = TREE_PATH.read_text(encoding="utf-8")
    ext_paths: dict[str, str] = {}
    for m in re.finditer(r'\[ext_resource type="Resource" path="([^"]+)" id="([^"]+)"\]', root_text):
        ext_paths[m.group(2)] = m.group(1)

    sec_m = re.search(r'sections = Array\[[^\]]+\]\(\[(.*?)\]\)', root_text, re.S)
    if not sec_m:
        raise RuntimeError("No se encontró propiedad 'sections' en shared_skill_tree.tres")

    sec_ids = re.findall(r'ExtResource\("([^"]+)"\)', sec_m.group(1))
    sections_meta: list[dict] = []
    all_nodes: list[dict] = []
    for eid in sec_ids:
        res_path = ext_paths.get(eid)
        if not res_path or not res_path.startswith("res://"):
            raise RuntimeError(f"ExtResource inválido en shared_skill_tree.tres: {eid}")
        local_path = ROOT / res_path.removeprefix("res://")
        if not local_path.exists():
            raise FileNotFoundError(f"Sección faltante: {local_path}")
        meta, sec_nodes = parse_section_tres(local_path)
        sections_meta.append(meta)
        all_nodes.extend(sec_nodes)
    return sections_meta, all_nodes


def validate_all() -> list[str]:
    errors: list[str] = []

    if not LAYOUT_CFG_PATH.exists():
        errors.append(f"Falta {LAYOUT_CFG_PATH}")
    if not PROG_CFG_PATH.exists():
        errors.append(f"Falta {PROG_CFG_PATH}")
    else:
        cfg_txt = PROG_CFG_PATH.read_text(encoding="utf-8")
        for req_key in ("mobility_per_roll_point", "dodge_per_roll_point", "min_spread_mult", "stat_roll_min", "default_class_id"):
            if req_key not in cfg_txt:
                errors.append(f"Falta '{req_key}' en progression_config.tres")

    sections_meta, nodes = load_tree_from_sections()
    if len(sections_meta) != 14:
        errors.append(f"Se esperaban 14 secciones, encontradas {len(sections_meta)}")

    # Validar conteos por section_kind
    for sm in sections_meta:
        k = sm["section_kind"]
        c = sm["node_count"]
        expected = {0: 6, 1: 12, 2: 18, 3: 8}.get(k, -1)
        if c != expected:
            errors.append(f"Sección {sm['section_id']} (kind={k}): se esperaban {expected} nodos, hay {c}")

    if len(nodes) != 174:
        errors.append(f"Total de nodos esperado 174, encontrado {len(nodes)}")

    by_id: dict[str, dict] = {}
    for n in nodes:
        sid = n.get("skill_id", "")
        if not sid:
            errors.append("Nodo con skill_id vacío.")
            continue
        if sid in by_id:
            errors.append(f"skill_id duplicado: {sid}")
        by_id[sid] = n

    # Simetría de aristas y conteos de tipos/scopes/clusters
    type_counts: dict[int, int] = {}
    scope_counts: dict[int, int] = {}
    clusters: dict[str, list[dict]] = {}
    for sid, n in by_id.items():
        nt = n["node_type"]
        ns = n["node_scope"]
        type_counts[nt] = type_counts.get(nt, 0) + 1
        scope_counts[ns] = scope_counts.get(ns, 0) + 1
        if n["cluster_id"]:
            clusters.setdefault(n["cluster_id"], []).append(n)
        for nb_id in n["neighbor_ids"]:
            nb = by_id.get(nb_id)
            if nb is None:
                errors.append(f"Vecino inexistente: {sid} -> {nb_id}")
            elif sid not in nb["neighbor_ids"]:
                errors.append(f"Arista asimétrica: {sid} -> {nb_id}")

    expected_types = {0: 105, 1: 39, 2: 18, 3: 6, 4: 6}
    if type_counts != expected_types:
        errors.append(f"Conteo por node_type distinto: actual={type_counts}, esperado={expected_types}")
    expected_scopes = {0: 84, 1: 90}
    if scope_counts != expected_scopes:
        errors.append(f"Conteo por node_scope distinto: actual={scope_counts}, esperado={expected_scopes}")
    if len(clusters) != 18:
        errors.append(f"Clusters esperados 18, encontrados {len(clusters)}")
    for cid, cnodes in clusters.items():
        if len(cnodes) != 5:
            errors.append(f"Cluster {cid} tiene {len(cnodes)} nodos (esperado 5)")
        lats = [cn for cn in cnodes if cn["skill_id"].endswith("2") or cn["skill_id"].endswith("3")]
        if len(lats) != 2 or set(lats[0]["bonuses_per_rank"].keys()) == set(lats[1]["bonuses_per_rank"].keys()):
            errors.append(f"Cluster {cid} no tiene 2 laterales con bonos distintos")

    # Comparación 1:1 contra golden_skill_tree_snapshot.json
    if not SNAPSHOT_PATH.exists():
        errors.append(f"Falta snapshot dorado: {SNAPSHOT_PATH}")
    else:
        golden = json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))
        golden_nodes = {gn["skill_id"]: gn for gn in golden["nodes"]}
        if set(by_id.keys()) != set(golden_nodes.keys()):
            missing = sorted(set(golden_nodes.keys()) - set(by_id.keys()))
            extra = sorted(set(by_id.keys()) - set(golden_nodes.keys()))
            errors.append(f"IDs difieren del snapshot dorado: faltantes={missing}, extra={extra}")
        else:
            fields_to_check = [
                "display_name", "branch_name", "description", "tier", "max_rank",
                "node_type", "node_scope", "cluster_id", "cluster_theme",
                "cluster_center", "cluster_radius", "graph_pos", "neighbor_ids",
                "is_starting_node", "starting_class_id", "weapon_category",
                "is_pending", "pending_blocks_purchase", "pending_note",
                "bonuses_per_rank", "unlocked_blueprints",
            ]
            for sid, gn in golden_nodes.items():
                cur = by_id[sid]
                for f in fields_to_check:
                    if cur.get(f) != gn.get(f):
                        errors.append(f"Nodo {sid} campo '{f}' difiere del snapshot: actual={cur.get(f)} vs dorado={gn.get(f)}")

    return errors


def main() -> int:
    errors = validate_all()
    if errors:
        print(f"[FAIL] Validación fallida con {len(errors)} error(es):", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        return 1
    print("[OK] Árbol modularizado validado: 14 secciones, 174 nodos, 18 clusters, simetría 100% y paridad exacta contra golden_skill_tree_snapshot.json.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
