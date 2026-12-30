"""Builds the civic shuttle kit (hull with plots) and writes its data in ship.tres.
Run hulltest/build_{hull,nozzles,cabs,sides,nose}.py first; this reads their .glb files.
    Blender -b --factory-startup --python civic_plot_kit.py
Part numbers are tuned here. Kinds: system-loadout.md §5.
"""
import json, math, os, sys
import bpy, bmesh

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
sys.path.insert(0, HERE)
import kit_hulls

DIR = os.path.abspath(HERE + "../../../content/ships/civic_shuttle") + "/"
# test model material -> colour code; openings ("dark") take the secondary colour
CODES = {"hull": (1, 0, 0, 1), "secondary": (0, 1, 0, 1), "dark": (0, 1, 0, 1), "glow": (1, 1, 0, 1), "engine": (0, 0, 1, 1)}

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
for f in ("hull_test", "nozzles", "cabs", "sides", "nose"):
    bpy.ops.import_scene.gltf(filepath=f"{HERE}hulltest/{f}.glb")

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
for o in meshes:
    me = o.data
    codes = [CODES[m.name.split(".")[0]] for m in me.materials]
    colors = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for i in poly.loop_indices:
            colors.data[i].color = codes[poly.material_index]
    me.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)   # glTF splits them
    for face in bm.faces:
        face.smooth = True
    for edge in bm.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(math.pi) < math.radians(30)
    bm.to_mesh(me)
    bm.free()

# the hull model is several objects: one part
pieces = [o for o in meshes if o.name.split("_")[0] in ("Hull", "Pod", "Belly", "Ridge")]
hull = bpy.data.objects["Hull"]
bpy.ops.object.select_all(action="DESELECT")
for o in pieces:
    o.select_set(True)
bpy.context.view_layer.objects.active = hull
bpy.ops.object.join()
hull.name = "hull_A01"
for o in [o for o in bpy.data.objects if o.type == "MESH" and o != hull]:
    kind, letter, *side = o.name.split("_")          # Cab_A, Nozzle_B, Side_C_l, Nose_D
    kind = {"Cab": "cab", "Nozzle": "engine", "Side": "side", "Nose": "nose"}[kind]
    o.name = f"{kind}_{side[0].upper() + '_' if side else ''}{letter}01"
for o in bpy.data.objects:
    if o.type == "EMPTY" and "__" in o.name:
        o.name = o.name.split("__")[0] + "__" + o.parent.name
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    o.data.name = o.name
    kit_hulls.hull(o)


def slot(name, categories):
    return [{"id": name, "categories": categories.split()}]


def part(kind, hp, mass, power, price, **more):
    return {"kind": kind, "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **more}


stats = {
    "hull_A01": part("standard", 80, 700, 4, 2400, module_slots=slot("hull_shield", "shield") + slot("hull_cargo", "cargo")),
    "cab_A01": part("exploration", 30, 150, 4, 900, sensor_range=100, module_slots=slot("cab_sensor", "sensor")),
    "cab_B01": part("combat", 55, 230, 3, 1300, module_slots=slot("cab_sensor", "sensor")),
    "cab_C01": part("trade", 30, 160, 3, 1200, cargo_volume=20, module_slots=slot("cab_sensor", "sensor")),
    "cab_D01": part("transport", 35, 190, 3, 1400, crew_capacity=2, module_slots=slot("cab_sensor", "sensor")),
    "engine_A01": part("exploration", 30, 150, 12, 1500, thruster_force=12000, max_speed=25,
                       module_slots=slot("engine_boost", "boost")),
    "engine_B01": part("transport", 35, 170, 10, 1800, thruster_force=16000, power_regen=4,
                       module_slots=slot("engine_boost", "boost")),
    "engine_C01": part("trade", 30, 210, 13, 2200, thruster_force=30000, module_slots=slot("engine_boost", "boost")),
    "engine_D01": part("combat", 35, 180, 12, 2000, thruster_force=16000, reverse_thrust=10000, left_thrust=8000,
                       right_thrust=8000, module_slots=slot("engine_boost", "boost")),
    "nose_A01": part("sensor", 15, 60, 2, 700, sensor_range=150),
    "nose_B01": part("deflector", 20, 100, 3, 900, shield_max=20),
    "nose_C01": part("scanner", 15, 60, 2, 800, cargo_scan=1),
    "nose_D01": part("gun", 20, 100, 2, 1000, hardpoints={"nose_l": "OMF60", "nose_r": "OMF60"}),
}
# one side each; the price is for the pair, the module slot is on the left
for side in "LR":
    stats[f"side_{side}_A01"] = part("wing", 20, 80, 2, 400, sensor_range=25, max_torque=600)
    stats[f"side_{side}_B01"] = part("passenger", 30, 140, 1, 500, crew_capacity=2)
    stats[f"side_{side}_C01"] = part("tank", 30, 100, 1, 500, cargo_volume=15)
    stats[f"side_{side}_D01"] = part("sponson", 30, 120, 2, 700, hardpoints={f"side_{side.lower()}": "OMF90"})
stats["side_L_C01"]["module_slots"] = slot("side_cargo", "cargo")

names = {o.name for o in bpy.data.objects if o.type == "MESH" and not o.name.endswith("-convcolonly")}
assert names == set(stats), names ^ set(stats)

four = ["A01", "B01", "C01", "D01"]
kit = {"parts_file": "kit.blend", "centre": True, "detail_normals": {}, "slots": [
    {"parts": {"hull": "hull_%s"}, "ids": ["A01"]},
    {"parts": {"cab": "cab_%s"}, "ids": four},
    {"parts": {"engine": "engine_%s"}, "ids": four},
    {"parts": {"side_l": "side_L_%s", "side_r": "side_R_%s"}, "ids": four},
    {"parts": {"nose": "nose_%s"}, "ids": four}],
    "joins": [[c, "hull", m, m] for c, m in (("cab", "Mount_cab"), ("engine", "Mount_skirt"), ("nose", "Mount_nose"),
                                             ("side_l", "Mount_side_l"), ("side_r", "Mount_side_r"))]}
guns = {"nose_l": "pulse_laser-omf60", "nose_r": "pulse_laser-omf60",
        "side_l": "pulse_laser-omf90", "side_r": "pulse_laser-omf90"}
data = {
    "description": '"Civic Transit Union shuttle: one hull with plots for a cab, engines, side parts and a nose. Numbers from assets/blender/shipgen/civic_plot_kit.py."',
    "part_stats": json.dumps(stats),
    "kit": json.dumps(kit),
    "hardpoint_types": json.dumps({k: "fixed" for k in guns}),
    "turret_arcs": None,
    "default_loadout": json.dumps({"weapons": guns, "fire_groups": {k: [1] for k in guns},
                                   "core": "core_civic_small", "modules": {"hull_shield": "shield_standard"}}),
    "variants": json.dumps({"civic_shuttle_a": {"display_name": "Runabout", "rarity": "common",
                                                "kit_id": "kit:A01-A01-A01-C01-D01"}}),
}
lines = []
for line in open(DIR + "ship.tres").read().split("\n"):
    key = line.split(" = ")[0]
    if key not in data:
        lines.append(line)
    elif data[key] is not None:
        lines.append(f"{key} = {data[key]}")
open(DIR + "ship.tres", "w").write("\n".join(lines))
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")
print("BUILT", sorted(names))
