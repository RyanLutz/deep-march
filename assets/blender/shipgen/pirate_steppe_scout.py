"""Steppe Horde Scout (pirate swarm fighter, about 11 m). Builds content/ships/steppe_scout/kit.blend from nothing and
writes ship.tres. Safe to run again.
    Blender -b --python pirate_steppe_scout.py
Look: a horned beetle. Slots: hull (two gun cheeks, canopy, lamellar deck), engine (three mirrored trapezoid pairs in a staggered V),
horn_l/r (pincer rams), fin_l/r (short swept fins). Frame: +Y forward, +Z up, metres.
Colours: RED = grey-brown primary, GREEN = rust-red lamellae, YELLOW canopy, BLUE engine throat.
The helpers at the top are shared with pirate_steppe_outrider.py.
"""
import json, math, os, sys
import bpy, bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf_parts

RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(bm, color, rings, col=RED, painter=None, cap0=None, cap1=None):
    """A closed shell through rings of equal size. Returns ({(row, segment): face}, (cap0, cap1))."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg = len(vs[0]), {}
    for s in range(len(vs) - 1):
        for i in range(n):
            a, b = vs[s], vs[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], (painter and painter(s, i)) or col)
    caps = bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])
    paint(color, [caps[0]], cap0 or col)
    paint(color, [caps[1]], cap1 or col)
    faces = list(seg.values()) + list(caps)
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    o = vs[0][0].co     # recalc can pick the wrong side on a needle nose: the signed volume decides
    if sum((f.verts[0].co - o).dot((a.co - o).cross(b.co - o)) for f in faces for a, b in zip(f.verts[1:], f.verts[2:])) < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)
    return seg, caps


def pull(bm, color, faces, col, move):
    """Extrude faces as one region; move(co) places the new vertices. Returns the new cap faces."""
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces}, col)
    bm.normal_update()
    return caps


def recess(bm, color, faces, frame, depth, pane, rim=RED):
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=faces, thickness=frame, use_even_offset=True)
    paint(color, faces, rim)
    bmesh.ops.inset_region(bm, faces=faces, thickness=0.02, depth=-depth, use_even_offset=True)
    paint(color, faces, pane)


def tube(bm, color, path, radii, n=6, col=RED, painter=None):
    """A closed tapered tube along a path. radii = one radius per point."""
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = d.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
        w = u.cross(d).normalized()
        r = radii[i]
        rings.append([p + (u * math.cos(a) + w * math.sin(a)) * r
                      for a in (math.pi / n + j * 2 * math.pi / n for j in range(n))])
    return loft(bm, color, rings, col, painter)


def drum(bm, color, x, z, y0, y1, r, n=10, bands=2):
    """A nozzle running aft from y0 (inside the body) to y1: banded casing, rust lip, sunk throat."""
    L = y0 - y1
    st = [(0, .8), (L * .15, .88)]
    for t in (.35, .6)[:bands]:
        st += [(L * t, .88), (L * t + .05, 1.0), (L * (t + .1), 1.0), (L * (t + .1) + .05, .88)]
    st += [(L * .82, .9), (L * .86, 1.12), (L, 1.12), (L, .8), (L * .65, .55)]
    rings = [[(x + r * k * math.cos(a), y0 - t, z + r * k * math.sin(a))
              for a in (math.pi / n + i * math.tau / n for i in range(n))] for t, k in st]
    lip, inner = len(st) - 4, len(st) - 2
    loft(bm, color, rings, RED, lambda s, i: GREEN if s in (lip, lip + 1) else (BLUE if s == inner else None),
         cap1=BLUE)


def casemate(bm, color, x, z, y0, y1, r=.5):
    """A gun cheek: eight-sided sleeve from y0 (aft) to the face at y1, rust muzzle collar, sunk socket."""
    st = [(y0, .25), (y0 + .9, .92), (y1 - .8, 1.0), (y1 - .72, 1.14), (y1, 1.14), (y1, .62), (y1 - .25, .5)]
    loft(bm, color, [[(x + r * k * math.cos(a), y, z + r * k * math.sin(a))
                      for a in (math.pi / 8 + i * math.tau / 8 for i in range(8))] for y, k in st], RED,
         lambda s, i: GREEN if s in (2, 3) else None)


def at(keys, y):
    """Interpolate a station table (y falling) of tuples (y, v1, v2, ...)."""
    if y >= keys[0][0]:
        return keys[0][1:]
    for a, b in zip(keys, keys[1:]):
        if y >= b[0]:
            k = (a[0] - y) / (a[0] - b[0])
            return tuple(p + (q - p) * k for p, q in zip(a[1:], b[1:]))
    return keys[-1][1:]


def section(keys, y, lift=0.0, tip=0.0):
    """Ring of the fuselage at y, from the station table (y, half width, top, chine z, bottom).
    0 top centre, 1-3 right side down, 4-5 belly, 7-9 left side up. lift raises the armour, tip draws the lamella
    points aft."""
    w, T, c, B = at(keys, y)
    right = [(0.48 * w, T - .1 + lift, -tip), (0.82 * w, T - .34 + lift, 0), (w, c, 0), (0.66 * w, B, 0)]
    pts = [(0, T + lift, 0)] + right + [(0, B - .05, 0)] + [(-x, z, dy) for x, z, dy in right[::-1]]
    return [(x, y + dy, z) for x, z, dy in pts]


def fuselage(bm, color, keys, strips, lift=.16, tip=.35, plain=(), bare=(), steps=()):
    """The body as one loft with overlapping lamella strips on top. strips = y of each strip's fore edge, falling;
    the last value is the end of the last strip. A strip rises aft and drops with a step over the next one.
    plain = strip indices with no step; bare = (strip, side) patches of bare metal; steps = extra ring y's."""
    rings, owner = [], []
    for k, (a, b) in enumerate(zip(strips, strips[1:])):
        flat = k in plain
        rows = [y for y in [a] + [s for s in steps if b < s < a]]
        for y in rows:
            rings.append(section(keys, y, 0, 0 if (flat or k == 0 or k - 1 in plain) else (tip if y == a else 0)))
            owner.append((k, "deck"))
        if flat:
            continue
        end = tip if k < len(strips) - 2 else 0.0
        rings.append(section(keys, b + .1, lift, end))     # just fore of the step: no doubled points
        owner.append((k, "riser"))
    rings.append(section(keys, strips[-1]))
    owner.append((None, None))

    def painter(s, i):
        k, kind = owner[s]
        if i not in (0, 1, 8, 9):
            return RED
        if kind == "riser":
            return RED
        if k in plain or (k, 1 if i < 5 else -1) in bare:
            return RED
        return GREEN
    seg, caps = loft(bm, color, rings, RED, painter)
    rows = {}
    for s, (k, kind) in enumerate(owner[:-1]):
        if kind == "deck":
            rows.setdefault(k, []).append(s)
    return seg, rows


# ── Blender objects ──────────────────────────────────────────────────────────
MATERIAL = None


def start():
    global MATERIAL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    MATERIAL = bpy.data.materials.new("steppe_vertex_colour")
    MATERIAL.use_nodes = True
    attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    MATERIAL.node_tree.links.new(attr.outputs["Color"],
                                 MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, mirror=False, origin=(0, 0, 0)):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    for v in bm.verts:
        v.co -= Vector(origin)
        if mirror:
            v.co.x = -v.co.x
    if mirror:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) > 3 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.02]
    if bent:
        bmesh.ops.triangulate(bm, faces=bent, quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < math.radians(34)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0)):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    return ob


def build(cls, display, description, parts, seats, mounts, part_stats, base_stats, turrets=None, arcs=None):
    """parts = {part: make(bm, color)} drawn in ship coordinates (pair parts: the right side); seats = {part: point
    where its Mount_ pair meets}; mounts = {part: [(id with {s}, type, x, y, z)]} (small only)."""
    out = os.path.abspath(os.path.dirname(__file__) + f"/../../../content/ships/{cls}") + "/"
    pairs = [p for p in seats if seats[p][0] != 0]
    names, hardpoints = [], {}
    for part, make in parts.items():
        for side in ("R", "L") if part in pairs else ("",):
            key = f"{part}_{side}" if side else part
            name = key + "_A01"
            names.append(name)
            origin = Vector(seats.get(part, (0, 0, 0)))
            bm, color = new_bm()
            make(bm, color)
            ob = link(name, mesh_of(name, bm, side == "L", origin))
            if part == "hull":
                for other, seat in seats.items():
                    if other in pairs:
                        link(f"Mount_{other}_r__{name}", None, ob, seat)
                        link(f"Mount_{other}_l__{name}", None, ob, (-seat[0], seat[1], seat[2]))
                    else:
                        link(f"Mount_{other}__{name}", None, ob, seat)
            else:
                link(f"Mount_hull__{name}", None, ob)
            for mid, kind, x, y, z in mounts.get(part, []):
                mid = mid.format(s=side.lower())
                pos = Vector((x, y, z)) - origin
                if side == "L":
                    pos.x = -pos.x
                if kind.endswith("turret"):
                    mesh, socket = turrets[mid]
                    t = link(f"turret_{mid}__{name}", mesh, ob, pos)
                    link(f"HardpointEmpty_{mid}_OMF120__{name}", None, t, socket)
                else:
                    link(f"HardpointEmpty_{mid}_OMF120__{name}", None, ob, pos)
                hardpoints.setdefault(key, {})[mid] = kind
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out + "kit.blend")

    stats, types = {}, {}
    for key, entry in part_stats.items():
        e = {"kind": "raider", "tier": 1, **entry}
        if key in hardpoints:
            e["hardpoints"] = {h: "OMF120" for h in hardpoints[key]}
            types.update(hardpoints[key])
        stats[key + "_A01"] = e
    assert set(stats) == set(names), (sorted(stats), sorted(names))
    slots = []
    for part in parts:
        fmt = {f"{part}_l": part + "_L_%s", f"{part}_r": part + "_R_%s"} if part in pairs else {part: part + "_%s"}
        slots.append({"parts": fmt, "ids": ["A01"]})
    joins = [[c, "hull", "Mount_" + c, "Mount_hull"] for s in slots for c in s["parts"] if c != "hull"]
    data = {
        "base_stats": base_stats, "part_stats": omf_parts(stats), "core_size": "small",
        "hardpoint_types": types, "turret_arcs": arcs or {},
        "default_loadout": {"weapons": {h: "autocannon-small" for h in types}, "fire_groups": {h: [1] for h in types},
                            "core": "core_civic_small", "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "slots": slots, "joins": joins, "centre": True},
        "variants": {cls + "_a": {"display_name": display, "rarity": "common",
                                  "kit_id": "kit:" + "-".join(["A01"] * len(slots))}},
        "assets": {}, "effects": {"explosion": {"id": "explosion", "scale": 0.6}, "shield_hit": "shield_ripple"},
    }
    price = sum(e["price"] for e in stats.values())
    open(out + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{cls}"
display_name = "{display}"
class_type = "fighter"
size_class = &"fighter"
roles = Array[StringName]([&"screen"])
base_value = {price}
description = "{description}"
''' + "".join(f"{k} = {json.dumps(v)}\n" for k, v in data.items()))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in meshes)
    print("BUILT", cls, "tris", tris, "price", price)


# ── Scout ────────────────────────────────────────────────────────────────────
AFT = -1.6
# (y, half width, top, chine z, bottom)
KEYS = [(3.5, .42, .2, -.14, -.38), (2.4, .9, .55, -.1, -.62), (.9, 1.3, .8, -.05, -.8), (-.5, 1.4, .86, -.05, -.82),
        (AFT, 1.2, .72, -.05, -.7)]
SEATS = {"engine": (0, AFT, 0), "horn": (1.45, .7, -.2), "fin": (1.05, -.7, .1)}
CHEEK = (1.2, -.18)      # x, z of the gun cheeks
FACE = 3.0               # y of their muzzle face


def hull(bm, color):
    seg, rows = fuselage(bm, color, KEYS, [3.5, 2.5, .2, -.7, AFT], lift=.17, tip=.34, plain=(1,), bare={(2, -1)},
                         steps=(.9,))
    # canopy: the centre of the unplated strip, pulled up and raked, one pane each side
    faces = [seg[s, i] for s in rows[1] for i in (0, 9)]
    top = pull(bm, color, faces, RED, lambda c: Vector((c.x * .8, c.y - (.45 if c.y > 2 else 0), c.z + (.12 if c.y > 2 else .4))))
    for s in (1, -1):
        side = [f for f in top if f.calc_center_median().x * s > 0]
        recess(bm, color, side, .09, .05, YELLOW, RED)
    for s in (1, -1):
        casemate(bm, color, s * CHEEK[0], CHEEK[1], -.5, FACE, .5)


def engine(bm, color):
    front = section(KEYS, AFT)
    mid = [(x * 1.04, AFT - .7, z * 1.02) for x, _, z in front]
    rear = [(x * .8, AFT - 1.25, z * .78) for x, _, z in front]
    loft(bm, color, [front, mid, rear], RED, lambda s, i: GREEN if s == 0 and i in (0, 1, 8, 9) else None)
    # staggered V of mirrored trapezoid pairs: the centre drive reaches far aft, the side drives stay short
    from pirate_steppe_nozzles import pair
    pair(bm, color, 0, -.02, AFT - .7, AFT - 3.3, 1.02, .6, .43)
    for s in (1, -1):
        pair(bm, color, s * 1.55, -.2, AFT - .1, AFT - 1.8, .66, .38, .31)


def horn(bm, color):
    """A pincer ram: out from the cheek, then forward and in past the nose. Rust sleeve with two lamella steps."""
    path = [(1.3, .5, -.2), (2.05, 1.2, -.24), (2.4, 2.3, -.25), (2.45, 2.36, -.25), (2.32, 3.7, -.2),
            (1.82, 4.85, -.1), (1.0, 5.6, .05)]
    tube(bm, color, path, [.36, .5, .46, .34, .3, .2, .02], 6, RED, lambda s, i: GREEN if s in (1, 2) else None)


def fin(bm, color):
    """A short swept fin with a rust leading strip."""
    def ring(x, lead, trail, z, t):
        c = lead - trail
        return [(x, lead, z), (x, lead - c * .34, z + t), (x, trail + c * .2, z + t * .7), (x, trail, z),
                (x, trail + c * .2, z - t * .5), (x, lead - c * .34, z - t * .6)]
    loft(bm, color, [ring(.8, -.1, -2.0, .1, .2), ring(2.0, -1.0, -2.45, .3, .15), ring(2.08, -1.2, -2.5, .31, .1),
                     ring(3.05, -2.4, -3.3, .5, .05)],
         RED, lambda s, i: GREEN if i == 0 or (s == 0 and i == 1) or s == 2 else None)


if __name__ == "__main__":
    start()
    build("steppe_scout", "Scout",
          "Steppe Horde swarm fighter built from the kit (hull, engine, pincer horns, fins). Numbers from assets/blender/shipgen/pirate_steppe_scout.py.",
          {"hull": hull, "engine": engine, "horn": horn, "fin": fin}, SEATS,
          {"hull": [("hull_fixed_1", "fixed", -CHEEK[0], FACE - 2.4, CHEEK[1]),
                    ("hull_fixed_2", "fixed", CHEEK[0], FACE - 2.4, CHEEK[1])]},
          {"hull": {"hp": 30, "mass": 220, "power_draw": 2, "price": 1400,
                    "module_slots": [{"id": "hull_shield", "categories": ["shield"]}]},
           "engine": {"hp": 16, "mass": 120, "power_draw": 6, "price": 900, "thruster_force": 12000, "max_speed": 15,
                      "module_slots": [{"id": "engine_boost", "categories": ["boost", "engine"]}]},
           "horn_L": {"hp": 8, "mass": 20, "power_draw": 0, "price": 200},
           "horn_R": {"hp": 8, "mass": 20, "power_draw": 0, "price": 200},
           "fin_L": {"hp": 5, "mass": 15, "power_draw": 0, "price": 150, "max_torque": 300},
           "fin_R": {"hp": 5, "mass": 15, "power_draw": 0, "price": 150, "max_torque": 300}},
          {"cargo_volume": 4, "hp": 20, "mass": 150, "max_speed": 355, "linear_drag": 0.25, "angular_drag": 0.6,
           "steering_brake": 0.95, "alignment_drag_base": 0.3, "thruster_force": 78000, "torque_thrust_ratio": 0.32,
           "gyration_radius": 1.1, "max_torque": 6000, "power_capacity": 130, "power_regen": 34})
