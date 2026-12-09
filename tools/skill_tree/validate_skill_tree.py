#!/usr/bin/env python3
"""Validador offline del árbol compartido modularizado (Centro -> Afuera en 3 anillos, 318 nodos).

Comprueba:
1. Carga del árbol raíz `data/progression/shared_skill_tree.tres` y sus 15 secciones `.tres` (fuente de verdad).
2. Conteos exactos, IDs únicos, simetría bidireccional de aristas y estructura de los 18 clusters.
3. Topología Centro -> Afuera: 6 START centrales desconectados entre sí, cero nodos pendientes/bloqueados,
   claves de bono implementadas, separación mínima >= 84 px y presupuesto máximo (1 final arma = 17 pts, cualquier par arma + zona utilidad <= 30 pts).
4. Equivalencia 1:1 campo por campo contra `tools/skill_tree/golden_skill_tree_snapshot.json`.
5. Parámetros de `data/progression/progression_config.tres` (incluido max_level = 30) y `data/progression/tree_layout_config.tres`.
"""

from __future__ import annotations

import json
import math
import re
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TREE_PATH = ROOT / "data" / "progression" / "shared_skill_tree.tres"
SNAPSHOT_PATH = Path(__file__).resolve().parent / "golden_skill_tree_snapshot.json"
PROG_CFG_PATH = ROOT / "data" / "progression" / "progression_config.tres"
LAYOUT_CFG_PATH = ROOT / "data" / "progression" / "tree_layout_config.tres"

EXPECTED_SECTION_COUNT = 15
EXPECTED_NODE_COUNT = 318
EXPECTED_CLUSTER_COUNT = 18
EXPECTED_MAX_LEVEL = 30
MIN_NODE_DISTANCE_PX = 84.0

IMPLEMENTED_BONUS_KEYS = {
    "stat_pts_max_hp",
    "stat_pts_max_stamina",
    "stat_pts_stamina_regen",
    "stat_pts_mobility",
    "stat_pts_dodge_cooldown",
    "stat_pts_carry_capacity",
    "max_hp_mult",
    "max_stamina_mult",
    "stamina_regen_mult",
    "mobility_mult",
    "dodge_cooldown_reduction",
    "damage_reduction_pct",
    "carry_grid_rows",
    "melee_stamina_cost_mult",
    "spread_reduction_mult",
    "recoil_reduction_mult",
    "noise_reduction_mult",
    "ranged_damage_mult",
    "reload_speed_mult",
    "fire_rate_mult",
    "magazine_size_mult",
    "max_range_mult",
    "pellets_bonus",
    "headshot_damage_mult",
    "ranged_pierce_count",
    "melee_damage_mult",
    "melee_speed_mult",
    "melee_arc_mult",
    "extra_ammo_mult",
    "healing_efficiency_mult",
    "heal_speed_mult",
    "stamina_on_own_kill",
    "dismember_bonus",
    "knockdown_bonus",
    "instant_kill_bonus",
    "base_heal_power",
    "interruption_resistance",
    "post_reload_damage_mult",
    "not_sprinting_dr_pct",
    "full_hp_target_headshot_mult",
    "stationary_damage_mult",
    "unalerted_damage_mult",
    "on_kill_mobility_boost",
    "close_range_damage_mult",
    "sprint_dodge_dr_pct",
    "point_blank_damage_mult",
    "melee_incoming_dr_pct",
    "low_mag_damage_mult",
    "post_dodge_damage_mult",
    "post_reload_empower_shots",
    "post_dodge_empower_shots",
    "body_damage_mult",
    "spread_cone_mult",
}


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
            elif key in ("skill_id", "cluster_id"):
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


def _bfs_path(by_id: dict[str, dict], src: str, dst: str) -> list[str]:
    q: deque[list[str]] = deque([[src]])
    seen = {src}
    while q:
        path = q.popleft()
        if path[-1] == dst:
            return path
        for nb in by_id[path[-1]]["neighbor_ids"]:
            if nb not in seen:
                seen.add(nb)
                q.append(path + [nb])
    return []


def validate_all() -> list[str]:
    errors: list[str] = []

    if not LAYOUT_CFG_PATH.exists():
        errors.append(f"Falta {LAYOUT_CFG_PATH}")
    else:
        l_txt = LAYOUT_CFG_PATH.read_text(encoding="utf-8")
        if "arm_radius = 1742.3" not in l_txt:
            errors.append("tree_layout_config.tres: se esperaba arm_radius = 1742.3")

    if not PROG_CFG_PATH.exists():
        errors.append(f"Falta {PROG_CFG_PATH}")
    else:
        cfg_txt = PROG_CFG_PATH.read_text(encoding="utf-8")
        req_keys = (
            "xp_quad_per_level",
            "stat_roll_min",
            "stat_roll_max",
            "stat_roll_dice_count",
            "stat_roll_dice_sides",
            "stat_roll_dice_offset",
            "stat_roll_high_threshold",
            "stat_roll_low_threshold",
            "stat_roll_tier_veteran_total",
            "stat_roll_tier_elite_total",
            "mobility_per_roll_point",
            "dodge_per_roll_point",
            "min_reload_mult",
            "max_reload_mult",
            "min_spread_mult",
        )
        for req_key in req_keys:
            if req_key not in cfg_txt:
                errors.append(f"Falta '{req_key}' en progression_config.tres")
        ml_m = re.search(r"max_level\s*=\s*(\d+)", cfg_txt)
        if not ml_m or int(ml_m.group(1)) != EXPECTED_MAX_LEVEL:
            errors.append(f"progression_config.tres: max_level esperado {EXPECTED_MAX_LEVEL}, encontrado {ml_m.group(1) if ml_m else 'N/A'}")

    sections_meta, nodes = load_tree_from_sections()
    if len(sections_meta) != EXPECTED_SECTION_COUNT:
        errors.append(f"Se esperaban {EXPECTED_SECTION_COUNT} secciones, encontradas {len(sections_meta)}")

    # Validar conteos por section_kind (Centro -> Afuera 3 anillos: 6, 12/18, 40, 7)
    for sm in sections_meta:
        k = sm["section_kind"]
        c = sm["node_count"]
        if k == 1:
            expected = 18 if sm["section_id"] == "outer_hex3" else 12
        else:
            expected = {0: 6, 2: 40, 3: 7}.get(k, -1)
        if c != expected:
            errors.append(f"Sección {sm['section_id']} (kind={k}): se esperaban {expected} nodos, hay {c}")

    if len(nodes) != EXPECTED_NODE_COUNT:
        errors.append(f"Total de nodos esperado {EXPECTED_NODE_COUNT}, encontrado {len(nodes)}")

    by_id: dict[str, dict] = {}
    for n in nodes:
        sid = n.get("skill_id", "")
        if not sid:
            errors.append("Nodo con skill_id vacío.")
            continue
        if sid in by_id:
            errors.append(f"skill_id duplicado: {sid}")
        by_id[sid] = n

    # Simetría de aristas, conteos, claves de bono y cero pendientes
    type_counts: dict[int, int] = {}
    scope_counts: dict[int, int] = {}
    clusters: dict[str, list[dict]] = {}
    start_ids: set[str] = set()
    for sid, n in by_id.items():
        nt = n["node_type"]
        ns = n["node_scope"]
        type_counts[nt] = type_counts.get(nt, 0) + 1
        scope_counts[ns] = scope_counts.get(ns, 0) + 1
        if n.get("is_starting_node"):
            start_ids.add(sid)
        if n.get("is_pending") or n.get("pending_blocks_purchase"):
            errors.append(f"Nodo marcado pendiente/bloqueado inesperadamente: {sid}")
        for bkey in n.get("bonuses_per_rank", {}).keys():
            if bkey not in IMPLEMENTED_BONUS_KEYS:
                errors.append(f"Clave de bono no implementada en {sid}: {bkey}")
        if n["cluster_id"]:
            clusters.setdefault(n["cluster_id"], []).append(n)
        for nb_id in n["neighbor_ids"]:
            nb = by_id.get(nb_id)
            if nb is None:
                errors.append(f"Vecino inexistente: {sid} -> {nb_id}")
            elif sid not in nb["neighbor_ids"]:
                errors.append(f"Arista asimétrica: {sid} -> {nb_id}")

    # Los 6 START centrales deben estar desconectados entre sí
    for sid in sorted(start_ids):
        for nb_id in by_id[sid]["neighbor_ids"]:
            if nb_id in start_ids:
                errors.append(f"Los nodos START centrales deben estar desconectados entre sí: {sid} -> {nb_id}")

    expected_types = {0: 222, 1: 72, 2: 18, 3: 6}
    if type_counts != expected_types:
        errors.append(f"Conteo por node_type distinto: actual={type_counts}, esperado={expected_types}")
    expected_scopes = {0: 192, 1: 126}
    if scope_counts != expected_scopes:
        errors.append(f"Conteo por node_scope distinto: actual={scope_counts}, esperado={expected_scopes}")
    if len(clusters) != EXPECTED_CLUSTER_COUNT:
        errors.append(f"Clusters esperados {EXPECTED_CLUSTER_COUNT}, encontrados {len(clusters)}")
    for cid, cnodes in clusters.items():
        if len(cnodes) != 5:
            errors.append(f"Cluster {cid} tiene {len(cnodes)} nodos (esperado 5)")
        lats = [cn for cn in cnodes if cn["skill_id"].endswith("2") or cn["skill_id"].endswith("3")]
        if len(lats) != 2 or set(lats[0]["bonuses_per_rank"].keys()) == set(lats[1]["bonuses_per_rank"].keys()):
            errors.append(f"Cluster {cid} no tiene 2 laterales con bonos distintos")

    # Distancia mínima entre cualquier par de nodos
    node_list = list(by_id.values())
    for i in range(len(node_list)):
        px, py = node_list[i]["graph_pos"]
        for j in range(i + 1, len(node_list)):
            qx, qy = node_list[j]["graph_pos"]
            dist = math.hypot(px - qx, py - qy)
            if dist < MIN_NODE_DISTANCE_PX:
                errors.append(
                    f"Nodos demasiado cercanos ({dist:.1f} px < {MIN_NODE_DISTANCE_PX:.0f} px): "
                    f"{node_list[i]['skill_id']} y {node_list[j]['skill_id']}"
                )

    # Presupuesto: 1 final por 16 pts, cualquier par de keystones de arma > 24 max pts
    branches = ("soldier", "raider", "breacher", "gunslinger", "hunter", "sniper")
    for branch_key in branches:
        s_id = f"start_{branch_key}"
        ka_id = f"{branch_key}_ka"
        kb_id = f"{branch_key}_kb"
        pa = _bfs_path(by_id, s_id, ka_id)
        pb = _bfs_path(by_id, s_id, kb_id)
        if len(pa) != 17 or len(pb) != 17:
            errors.append(f"Sector {branch_key}: distancia BFS a finales esperada (17, 17), actual ({len(pa)}, {len(pb)})")

    # Verificar coste Steiner mínimo para combinar cualquier keystone de arma (12) con cualquier keystone de zona de utilidad (6)
    def _bfs_dists(src: str) -> dict[str, int]:
        dist = {src: 0}
        q = deque([src])
        while q:
            u = q.popleft()
            for nb in by_id[u]["neighbor_ids"]:
                if nb not in dist:
                    dist[nb] = dist[u] + 1
                    q.append(nb)
        return dist

    all_dists = {sid: _bfs_dists(sid) for sid in by_id}
    weapon_finals = [f"{b}_k{arm}" for b in branches for arm in ("a", "b")]
    utility_finals = sorted(
        sid for sid, n in by_id.items()
        if sid.startswith("zone_") and n.get("node_type") == 2
    )
    if len(utility_finals) != 6:
        errors.append(f"Se esperaban 6 keystones de zona de utilidad, encontrados {len(utility_finals)}")
    for wf in weapon_finals:
        for uf in utility_finals:
            best_cost = min(
                all_dists[s][m] + all_dists[m][wf] + all_dists[m][uf] + 1
                for s in start_ids
                for m in by_id
            )
            if best_cost > EXPECTED_MAX_LEVEL:
                errors.append(
                    f"Combinación arma + zona utilidad excede presupuesto {EXPECTED_MAX_LEVEL}: "
                    f"{wf} + {uf} = {best_cost}"
                )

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
                "is_starting_node", "weapon_category",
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
    print(
        f"[OK] Árbol modularizado validado: {EXPECTED_SECTION_COUNT} secciones, {EXPECTED_NODE_COUNT} nodos, "
        f"{EXPECTED_CLUSTER_COUNT} clusters, simetría 100%, presupuesto (17 pts / <= {EXPECTED_MAX_LEVEL} arma+zona) "
        f"y paridad exacta contra golden_skill_tree_snapshot.json."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
