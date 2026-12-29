"""Iron Accord kit file: every picked part once, with its mounts, turrets and hull (system-shipgen.md, Kit assembly
in the game). Godot puts the parts together. Meshes come from the part scripts and their seeds."""
import json, math, os, random, re
import bpy
import build_parts
from accord_prows import loft
import accord_engines, accord_iron, accord_pods, accord_prows, accord_spines, accord_turrets
import kit_hulls
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf

PICKS = {"prow": ("A01", "B03", "C01", "D04"), "spine": ("A01", "B04", "C01", "D03"),
         "engine_block": ("A01", "B01", "C03", "D02"),
         "pod": ("A01", "A04", "B02", "B04", "C01", "C04", "D01", "D03"),
         "turret": ("A03", "B03", "C03", "D03", "E03")}
MODULES = {"prow": accord_prows, "spine": accord_spines, "engine_block": accord_engines, "pod": accord_pods}
# face colour codes (system-shipgen.md §7)
CODES = {False: (1, 0, 0), True: (0, 1, 0), "accent": (0, 1, 0), "rivets": (0, 1, 0), "ring": (0, 1, 0), "glow": (1, 1, 0), "engine": (0, 0, 1)}


SCALE = 1.5                    # size of the hull parts; the part scripts draw at 1.0. Weapons are never scaled.


JOINT_SECTION = (2.25, -1.05, 1.1, 0.5)     # half width, z bottom, z top, chamfer of every joint face
# turret place: (rest facing in degrees from the nose, arc in degrees)
ARCS = {"spine": (0, 360), "prow": (0, 270), "side": (60, 180), "engine": (180, 240)}


def turret_place(part, x):
    if abs(x) > 0.5:
        return "side"                       # off the centre line, on any part
    return "spine" if part.startswith("spine") else "engine" if part.startswith("engine") else "prow"


def variant(kind, vid):
    module = MODULES[kind]
    return module.params(dict(module.FAMILIES)[vid[0]], random.Random(vid))


def adapter(y0, y1, section0, section1):
    """A 45 degree transition between two cross sections."""
    (w0, lo0, hi0, c0), (w1, lo1, hi1, c1) = section0, section1
    return loft([(y0, w0, lo0, hi0, c0), (y1, w1, lo1, hi1, c1)]), False


def part_pieces(kind, vid):
    """(pieces, mounts {name: (x, y, z)}) of one part in its own frame, before SCALE."""
    p = variant("pod" if kind.startswith("pod") else kind, vid)
    length = p["length"]
    if kind == "spine":
        pieces = accord_spines.parts(p, JOINT_SECTION, JOINT_SECTION)
        side = p["width"] + p.get("wing", 0.0) - 0.15
        marks = dict(Mount_aft=(0, 0, 0), Mount_fore=(0, length, 0), Mount_pod_l=(-side, length / 2, 0),
                     Mount_pod_r=(side, length / 2, 0))
    else:
        pieces = (accord_pods if kind.startswith("pod") else MODULES[kind]).parts(p)
    pieces += accord_iron.dress("pod" if kind.startswith("pod") else kind, vid, p, pieces)
    if kind in ("prow", "engine_block"):
        own = (p["width"], -(p["bottom"] if kind == "prow" else p["top"]), p["top"], p["chamfer"])
        d = max(0.15, max(abs(a - b) for a, b in zip(own[:3], JOINT_SECTION[:3])))
        if kind == "prow":
            pieces.append(adapter(-d, 0.02, JOINT_SECTION, own))
            marks = dict(Mount_aft=(0, -d, 0))
        else:
            pieces.append(adapter(length - 0.02, length + d, own, JOINT_SECTION))
            marks = dict(Mount_fore=(0, length + d, 0))
    elif kind.startswith("pod"):
        marks = dict(Mount_hull=(0, length / 2, 0))
        if kind == "pod_L":
            pieces = [(([(-x, y, z) for x, y, z in v], [face[::-1] for face in f]), tag) for (v, f), tag in pieces]
    return pieces, marks


def mounts(pieces):
    """(x, y, top z, size) of every hardpoint seat: the only dark pieces that are round seen from above."""
    for (verts, _), tag in pieces:
        if tag is True and len({round(v[1], 3) for v in verts}) > 2:
            width = (max(v[0] for v in verts) - min(v[0] for v in verts)) / (0.44 * math.cos(math.pi / 8))
            yield (sum(v[0] for v in verts) / len(verts), sum(v[1] for v in verts) / len(verts),
                   max(v[2] for v in verts), "medium" if width > 1.25 * SCALE else "small")


def turret(vid):
    """(turret params, pieces without the stand-in barrels) of one turret model. Never scaled."""
    accord_turrets.params.n = int(vid[1:]) - 1            # the column is the body style
    p = accord_turrets.params(dict(accord_turrets.FAMILIES)[vid[0]], random.Random(vid))
    return p, accord_turrets.parts(p, guns=False)


def mesh_object(name, pieces, me=None):
    """A linked scene object with colour codes and UVs; `me` reuses a mesh (turrets of one model)."""
    if me is None:
        verts, faces, colors, uvs = [], [], [], []
        for (v, f), tag in pieces:
            faces += [[i + len(verts) for i in face] for face in f]
            verts += v
            colors += [CODES[tag]] * sum(len(face) for face in f)
            uvs += accord_iron.uv(v, f, tag)
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        layer = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
        for d, rgb in zip(layer.data, colors):
            d.color = (*rgb, 1.0)
        for d, uv in zip(me.uv_layers.new(name="UVMap").data, uvs):
            d.uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def empty(name, location, parent):
    ob = bpy.data.objects.new(name, None)
    ob.location, ob.parent = location, parent
    bpy.context.scene.collection.objects.link(ob)


def build_part(kind, vid, entry, at, meshes, data):
    """One part object at `at` with mounts, turrets, hardpoints and hull; hardpoint data goes into `data`."""
    name = f"{kind}_{vid}"
    pieces, marks = part_pieces(kind, vid)
    pieces = [(([(x * SCALE, y * SCALE, z * SCALE) for x, y, z in v], f), tag) for (v, f), tag in pieces]
    found = sorted(mounts(pieces), key=lambda m: (-round(m[1], 1), m[0]))      # front seat first, then port
    seats = []
    for n, (x, y, z, size) in enumerate(found):
        pick = lambda key, other: entry[key][n] if n < len(entry.get(key, [])) else other
        vid_t = pick("turrets", "E03" if size == "small" else "B03")
        assert vid_t in PICKS["turret"], f"{vid_t} is not a pick"
        side = 1 if kind == "pod_R" else -1 if kind == "pod_L" else (1 if x > 0 else -1)
        place = "side" if kind.startswith("pod") else turret_place(name, x)
        facing, arc = pick("aim", ARCS[place]) or ARCS[place]
        seats.append((x, y, z, vid_t, -facing * side, arc, pick("raise", 0.0)))
    for x, y, z, vid_t, _, _, high in seats:                                   # the seat is built to its turret
        xs = [v[0] for (verts, _), _ in turret(vid_t)[1] for v in verts]
        pieces += accord_iron.barbette(x, y, z, max(xs), high)
    ob = mesh_object(name, pieces)
    for mount, (x, y, z) in marks.items():
        empty(f"{mount}__{name}", (x * SCALE, y * SCALE, z * SCALE), ob)
    for n, (x, y, z, vid_t, yaw, arc, high) in enumerate(seats, 1):
        p, shape = turret(vid_t)
        t = mesh_object(f"turret_{name}_{n}", shape, meshes.get(vid_t))
        meshes[vid_t] = t.data
        t.location, t.parent, t.rotation_euler = (x, y, z + high), ob, (0, 0, math.radians(yaw))
        height = accord_turrets.GUN_Z * accord_turrets.GUN_SCALE[p["gun"]]
        for i, gx in enumerate(p["xs"], 1):
            empty(f"HardpointEmpty_{t.name}_hp_{i}_{omf(p['gun'])}", (gx, 0.0, height), t)
            data[f"{t.name}_hp_{i}"] = arc
    ob.location = at
    kit_hulls.hull(ob)


def build_kit(folder, layout):
    """Every part of the kit, laid out in rows (the game places them by their mounts). Writes ship.tres data."""
    arcs, meshes = {}, {}
    rows = (("prow", "prow"), ("spine", "spine"), ("engine_block", "engine_block"), ("pod_L", "pod"), ("pod_R", "pod"))
    for row, (kind, picks) in enumerate(rows):
        for column, vid in enumerate(PICKS[picks]):
            entry = layout.get(f"{picks}_{vid}", {})
            build_part(kind, vid, entry, (column * 16.0, -row * 20.0, 0.0), meshes, arcs)
    kinds = dict(nose="prow", core="spine", engine="engine_block")
    slots = [dict(parts={category: kind + "_%s"}, ids=list(PICKS[kind])) for category, kind in kinds.items()]
    slots.append(dict(parts=dict(pod_l="pod_L_%s", pod_r="pod_R_%s"), ids=list(PICKS["pod"])))
    stats = dict(prow=dict(hp=150, mass=600), spine=dict(hp=200, mass=800),
                 engine_block=dict(hp=100, mass=500, thruster_force=10000), pod=dict(hp=40, mass=200))
    part_stats = {name % v: stats[re.sub(r"_(L|R)?_?%s$", "", name)] for slot in slots
                  for name in slot["parts"].values() for v in slot["ids"]}
    joins = [["nose", "core", "Mount_fore", "Mount_aft"], ["engine", "core", "Mount_aft", "Mount_fore"],
             ["pod_l", "core", "Mount_pod_l", "Mount_hull"], ["pod_r", "core", "Mount_pod_r", "Mount_hull"]]
    kit = dict(parts_file="kit.blend", slots=slots, joins=joins, centre=True,
               detail_normals={part: "shared/rivets_normal.png" for part in part_stats})
    build_parts.write_class_data(folder + "ship.tres", arcs, kit, part_stats)


