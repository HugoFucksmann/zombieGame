"""Genera data/world_generation.tres: temas de distrito y recetas de manzana del generador del mundo.

Los ids salen del manifest del pack (assets/models/city/manifest.json) y se validan contra él. Editar aquí y
volver a correr (python tools/world_gen/build_world_generation_tres.py), o retocar el .tres en el Inspector.
"""
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "assets", "models", "city", "manifest.json")
OUT = os.path.join(ROOT, "data", "world_generation.tres")

manifest = json.load(open(MANIFEST, encoding="utf-8"))
IDS = {e["id"] for e in manifest}
TREES_ALL = [e["id"] for e in manifest if e["family"] == "tree" and e["id"] != "tree_v3"]
# Copas compactas (≤ 5 m) para alamedas, huertos y aceras; las grandes para bosque.
TREES_SMALL = [e["id"] for e in manifest if e["family"] == "tree" and max(e["size"][0], e["size"][2]) <= 5.0]
TREES_BIG = [e["id"] for e in manifest if e["family"] == "tree" and max(e["size"][0], e["size"][2]) > 4.5]

CARS = ["car_a", "car_b", "car_c", "car_d", "car_e", "car_f", "car_g", "car_h", "car_i", "car_j"]
JEEPS = ["jeep_b", "jeep_c", "jeep_d", "jeep_e", "jeep_f_v1", "jeep_f_v2", "jeep_g_v1", "jeep_g_v2"]
TRUCKS = ["truck_v1", "truck_v2", "truck_v3", "truck_v4"]
YARD = ["barrel_a002", "barrel_a004", "cratebox_a001", "cratebox_a002", "cratebox_a003", "cart_b001", "cart_c002"]
JUNK = ["barrel_b001_v1", "barrel_b001_v3", "barrel_b001_v4", "props_21", "props_40", "props_41", "props_44", "props_50", "props_67"]
STALLS = ["caffeeshop", "cheesemarket", "fruitshop", "vegetables", "milk", "ice-cream", "sport"]
HOUSES = ["house_01", "house_02", "house_03", "house_04", "house_05", "house_06", "house_07_v1", "house_08", "house_09", "house_10", "house_15"]
PARKING = ["parking_area_b_v1", "parking_area_d", "parking_area_f", "parking_area_b_v3"]


def recipe(rid, style, weight=1.0, dmin=0.0, dmax=1.0, **kw):
    r = {"id": rid, "style": style, "weight": weight, "min_density": dmin, "max_density": dmax}
    r.update(kw)
    return r


THEMES = [
    dict(
        id="downtown", display_name="Centro", urbanity_min=0.78, urbanity_max=1.0, weight=1.0,
        zone_class="suburb", danger_offset=1, population_mult=1.4, loot_mult=1.3, survivor_mult=0.8, obstacle_mult=0.4,
        street_density=1.0, allow_dead_ends=False, sidewalks=True, road_surface="asphalt",
        parked_cars_per_100m=6.0, wreck_chance=0.35, cars=CARS + JEEPS[:4],
        ground="asphalt", ground_color=(0.50, 0.50, 0.49),
        recipes=[
            recipe("towers", "frontage", 3.0, 0.45, 1.0,
                   buildings=["skyscraper_a", "skyscraper_b", "skyscraper_c", "highlivingbuilding_a_v1", "highlivingbuilding_a_v2",
                              "highlivingbuilding_b", "highlivingbuilding_c_v1", "highlivingbuilding_c_v3", "highlivingbuilding_d"],
                   setback_m=1.0, gap_min_m=0.5, gap_max_m=3.0, vacancy=0.05,
                   front_props=["streetsigns_v5", "streetsigns_v6"], front_prop_chance=0.2,
                   trees=TREES_SMALL, tree_density=0.05),
            recipe("offices", "frontage", 3.0, 0.0, 1.0,
                   buildings=["bank", "businesscenter", "hotel_a_v1", "hotel_a_v2", "hotel_b", "government_a", "policestation",
                              "postoffice", "restaurant", "boutique_v1", "boutique_v2", "highlivingbuilding_b", "highlivingbuilding_d"],
                   setback_m=1.0, gap_min_m=1.0, gap_max_m=5.0, vacancy=0.1,
                   front_props=["streetsigns_v5", "streetsigns_v6", "bench_b002"], front_prop_chance=0.25,
                   props=YARD[:5], prop_min=0, prop_max=2),
            recipe("plaza", "scatter", 0.6, 0.0, 0.7,
                   features=["park_a", "park_b", "park_c"], trees=TREES_SMALL, tree_density=0.5, tree_rows=True,
                   props=["bench_b002", "table.chair_001", "plants"], prop_min=2, prop_max=5),
            recipe("landmark", "single", 0.8, 0.0, 1.0,
                   buildings=["hospital_a_v1", "hospital_a_v2", "school_a", "skyscraper_b", "government_a"],
                   setback_m=2.0, features=PARKING, vehicles=CARS, vehicle_min=2, vehicle_max=5,
                   trees=TREES_SMALL, tree_density=0.08),
        ],
    ),
    dict(
        id="commercial", display_name="Comercial", urbanity_min=0.6, urbanity_max=0.85, weight=1.0,
        zone_class="suburb", danger_offset=0, population_mult=1.1, loot_mult=1.4, survivor_mult=1.0, obstacle_mult=0.5,
        street_density=0.85, allow_dead_ends=False, sidewalks=True, road_surface="asphalt",
        parked_cars_per_100m=4.0, wreck_chance=0.3, cars=CARS + JEEPS,
        ground="asphalt", ground_color=(0.53, 0.53, 0.51),
        recipes=[
            recipe("shops", "frontage", 4.0,
                   buildings=["antiques", "boutique_v1", "boutique_v2", "flowers_v1", "flowers_v2", "musicshop", "restaurant",
                              "travel_agency", "watches_v1", "watches_v2", "hotel_a_v1", "postoffice", "bank"],
                   setback_m=1.2, gap_min_m=1.0, gap_max_m=6.0, vacancy=0.12,
                   front_props=["streetsigns_v5", "streetsigns_v6", "bench_b002"], front_prop_chance=0.25,
                   trees=TREES_SMALL, tree_density=0.06, props=YARD, prop_min=0, prop_max=3),
            recipe("supermarket", "single", 2.0,
                   buildings=["supermarket_a", "supermarket_b", "gasstation_a", "gasstation_b"],
                   setback_m=2.0, features=PARKING, vehicles=CARS + JEEPS, vehicle_min=3, vehicle_max=7,
                   trees=TREES_SMALL, tree_density=0.05, props=YARD, prop_min=1, prop_max=3),
            recipe("market", "scatter", 1.0, 0.0, 0.7,
                   features=["park_b", "park_c"], trees=TREES_SMALL, tree_density=0.15,
                   props=STALLS + ["bench_b002", "table.chair_001"], prop_min=5, prop_max=10),
        ],
    ),
    dict(
        id="residential", display_name="Residencial", urbanity_min=0.35, urbanity_max=0.7, weight=1.2,
        zone_class="suburb", danger_offset=0, population_mult=0.9, loot_mult=1.0, survivor_mult=1.3, obstacle_mult=0.35,
        street_density=0.7, allow_dead_ends=True, sidewalks=True, road_surface="asphalt",
        parked_cars_per_100m=2.5, wreck_chance=0.15, cars=CARS + JEEPS,
        ground="grass", ground_color=(0.36, 0.42, 0.27),
        recipes=[
            recipe("houses", "frontage", 5.0,
                   buildings=HOUSES, setback_m=4.0, gap_min_m=3.0, gap_max_m=9.0, vacancy=0.18,
                   front_props=["mailbox_a003"], front_prop_chance=0.6,
                   trees=TREES_ALL, tree_density=0.22, props=["lawn_mower_a002", "bench_b002", "barrel_a002", "cart_b001"],
                   prop_min=0, prop_max=3, fences=["fence_o001", "fence_g001"], fence_chance=0.7),
            recipe("park", "scatter", 1.0,
                   features=["park_a", "park_b", "park_c", "park_e"], trees=TREES_ALL, tree_density=0.45,
                   props=["bench_b002", "table.chair_001", "plants"], prop_min=2, prop_max=5),
            recipe("school", "single", 0.35, 0.3, 1.0,
                   buildings=["school_a"], setback_m=3.0,
                   features=["basketballcourt_a", "basketballcourt_b", "parking_area_d"],
                   vehicles=CARS, vehicle_min=1, vehicle_max=3, trees=TREES_SMALL, tree_density=0.12),
        ],
    ),
    dict(
        id="industrial", display_name="Polígono", urbanity_min=0.4, urbanity_max=0.75, weight=0.8,
        zone_class="industrial", danger_offset=1, population_mult=1.2, loot_mult=1.5, survivor_mult=0.7, obstacle_mult=0.8,
        street_density=0.6, allow_dead_ends=False, sidewalks=False, road_surface="asphalt",
        parked_cars_per_100m=1.5, wreck_chance=0.3, cars=TRUCKS + JEEPS,
        ground="asphalt", ground_color=(0.45, 0.44, 0.42),
        recipes=[
            recipe("factories", "cluster", 4.0,
                   buildings=["factorybuilding_a", "factorybuilding_b", "factorybuilding_c", "factorystructure_a", "factorystructure_b"],
                   cluster_min=1, cluster_max=3, vehicles=TRUCKS + JEEPS, vehicle_min=1, vehicle_max=4,
                   props=YARD + JUNK + ["logs_a001", "timber_a002"], prop_min=3, prop_max=8,
                   fences=["fence_g001"], fence_chance=0.6),
            recipe("depot", "scatter", 1.5,
                   features=["parking_area_b_v1", "parking_area_d", "parking_area_f"], vehicles=TRUCKS, vehicle_min=3, vehicle_max=6,
                   props=YARD + JUNK, prop_min=4, prop_max=9),
            recipe("fuel", "single", 0.5,
                   buildings=["gasstation_a", "gasstation_b"], setback_m=2.0, features=["parking_area_d"],
                   vehicles=TRUCKS + CARS, vehicle_min=1, vehicle_max=4, props=JUNK, prop_min=1, prop_max=3),
        ],
    ),
    dict(
        id="farmland", display_name="Granjas", urbanity_min=0.1, urbanity_max=0.4, weight=1.5,
        zone_class="wilderness", danger_offset=0, population_mult=0.7, loot_mult=0.8, survivor_mult=1.2, obstacle_mult=0.3,
        street_density=0.35, allow_dead_ends=True, sidewalks=False, road_surface="dirt",
        parked_cars_per_100m=0.0, wreck_chance=0.1, cars=JEEPS,
        ground="grass", ground_color=(0.42, 0.45, 0.27),
        recipes=[
            recipe("farm", "cluster", 4.0,
                   buildings=["farmbuilding_05", "farmbuilding_08", "farmstractures_05", "farmstractures_11", "farmstractures_20",
                              "farmstractures_26_v1", "farmstractures_26_v2", "farmstractures_27"],
                   cluster_min=2, cluster_max=4, vehicles=["tractor_a", "tractor_b"], vehicle_min=0, vehicle_max=2,
                   trees=TREES_ALL, tree_density=0.04, props=["logs_a001", "timber_a002", "barrel_a002", "cart_b001", "cart_c002"],
                   prop_min=2, prop_max=5, fences=["fence_o001"], fence_chance=0.8),
            recipe("orchard", "scatter", 2.5,
                   trees=TREES_SMALL, tree_density=0.9, tree_rows=True, props=["cart_c002", "logs_a001"], prop_min=0, prop_max=2),
            recipe("field", "scatter", 2.0,
                   trees=TREES_ALL, tree_density=0.03, props=["logs_a001", "timber_a002"], prop_min=0, prop_max=1),
            recipe("farmhouse", "frontage", 1.5,
                   buildings=["house_02", "house_04", "house_05"], setback_m=8.0, gap_min_m=10.0, gap_max_m=25.0, vacancy=0.5,
                   front_props=["mailbox_a003"], front_prop_chance=0.7, trees=TREES_ALL, tree_density=0.12,
                   props=["lawn_mower_a002", "logs_a001"], prop_min=0, prop_max=2, fences=["fence_o001"], fence_chance=0.6),
        ],
    ),
    dict(
        id="forest", display_name="Bosque", urbanity_min=0.0, urbanity_max=0.25, weight=1.4,
        zone_class="wilderness", danger_offset=0, population_mult=1.0, loot_mult=0.6, survivor_mult=0.8, obstacle_mult=0.2,
        street_density=0.1, allow_dead_ends=True, sidewalks=False, road_surface="dirt",
        parked_cars_per_100m=0.0, wreck_chance=0.15, cars=JEEPS,
        ground="grass", ground_color=(0.30, 0.35, 0.22),
        recipes=[
            recipe("woods", "scatter", 5.0, trees=TREES_BIG + TREES_ALL, tree_density=1.6,
                   props=["logs_a001", "timber_a002"], prop_min=0, prop_max=3),
            recipe("clearing", "scatter", 1.0, trees=TREES_ALL, tree_density=0.35, features=["plants"],
                   props=["logs_a001"], prop_min=0, prop_max=2),
            recipe("cabin", "cluster", 0.6, buildings=["farmstractures_11", "farmstractures_20", "house_02"],
                   cluster_min=1, cluster_max=1, trees=TREES_BIG, tree_density=0.9,
                   props=["logs_a001", "timber_a002", "barrel_a002"], prop_min=1, prop_max=3),
        ],
    ),
    dict(
        id="wasteland", display_name="Yermo", urbanity_min=0.0, urbanity_max=0.35, weight=0.8,
        zone_class="wilderness", danger_offset=1, population_mult=1.3, loot_mult=0.9, survivor_mult=0.6, obstacle_mult=1.0,
        street_density=0.25, allow_dead_ends=True, sidewalks=False, road_surface="asphalt",
        parked_cars_per_100m=0.6, wreck_chance=0.6, cars=CARS + JEEPS + TRUCKS,
        ground="dirt", ground_color=(0.40, 0.37, 0.27),
        recipes=[
            recipe("wrecks", "scatter", 3.0, trees=TREES_ALL, tree_density=0.06,
                   vehicles=CARS + JEEPS + TRUCKS, vehicle_min=1, vehicle_max=4, props=JUNK + YARD, prop_min=1, prop_max=4),
            recipe("ruins", "cluster", 1.5, buildings=["factorystructure_b", "farmstractures_11", "house_10", "farmstractures_20"],
                   cluster_min=1, cluster_max=2, props=JUNK, prop_min=2, prop_max=5, trees=TREES_ALL, tree_density=0.05),
            recipe("empty", "scatter", 2.0, trees=TREES_ALL, tree_density=0.05, props=JUNK, prop_min=0, prop_max=2),
        ],
    ),
]

RECIPE_FIELDS = [
    "id", "style", "weight", "min_density", "max_density", "buildings", "setback_m", "gap_min_m", "gap_max_m", "vacancy",
    "cluster_min", "cluster_max", "front_props", "front_prop_chance", "features", "trees", "tree_density", "tree_rows",
    "props", "prop_min", "prop_max", "vehicles", "vehicle_min", "vehicle_max", "fences", "fence_chance",
]
THEME_FIELDS = [
    "id", "display_name", "urbanity_min", "urbanity_max", "weight", "zone_class", "danger_offset", "population_mult",
    "loot_mult", "survivor_mult", "obstacle_mult", "street_density", "allow_dead_ends", "sidewalks", "road_surface",
    "parked_cars_per_100m", "wreck_chance", "cars", "ground", "ground_color",
]
STRING_NAME_FIELDS = {"id"}


def fmt(key, value):
    if key in STRING_NAME_FIELDS:
        return '&"%s"' % value
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(float(value)) if isinstance(value, float) else str(value)
    if isinstance(value, str):
        return '"%s"' % value
    if isinstance(value, tuple):
        return "Color(%s, 1)" % ", ".join(repr(float(v)) for v in value)
    if isinstance(value, list):
        missing = [v for v in value if v not in IDS]
        if missing:
            sys.exit("ids que no están en el manifest (%s): %s" % (key, missing))
        seen = list(dict.fromkeys(value))
        return "PackedStringArray(%s)" % ", ".join('"%s"' % v for v in seen)
    raise TypeError(key)


lines = ['[gd_resource type="Resource" script_class="WorldGenerationData" format=3]', ""]
lines.append('[ext_resource type="Script" path="res://data/resources/world_generation_data.gd" id="1_gen"]')
lines.append('[ext_resource type="Script" path="res://data/resources/world_district_theme_data.gd" id="2_theme"]')
lines.append('[ext_resource type="Script" path="res://data/resources/world_block_recipe_data.gd" id="3_recipe"]')
lines.append("")
theme_ids = []
for theme in THEMES:
    recipe_ids = []
    for rc in theme["recipes"]:
        sid = "recipe_%s_%s" % (theme["id"], rc["id"])
        recipe_ids.append(sid)
        lines.append('[sub_resource type="Resource" id="%s"]' % sid)
        lines.append('script = ExtResource("3_recipe")')
        for key in RECIPE_FIELDS:
            if key in rc:
                lines.append("%s = %s" % (key, fmt(key, rc[key])))
        lines.append("")
    tid = "theme_%s" % theme["id"]
    theme_ids.append(tid)
    lines.append('[sub_resource type="Resource" id="%s"]' % tid)
    lines.append('script = ExtResource("2_theme")')
    for key in THEME_FIELDS:
        lines.append("%s = %s" % (key, fmt(key, theme[key])))
    lines.append('recipes = Array[ExtResource("3_recipe")]([%s])' % ", ".join('SubResource("%s")' % r for r in recipe_ids))
    lines.append("")
lines.append("[resource]")
lines.append('script = ExtResource("1_gen")')
lines.append('themes = Array[ExtResource("2_theme")]([%s])' % ", ".join('SubResource("%s")' % t for t in theme_ids))
lines.append("")
open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(lines))
print("escrito", OUT, len(THEMES), "temas", sum(len(t["recipes"]) for t in THEMES), "recetas")
