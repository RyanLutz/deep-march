"""Maelstrom Syndicate Spark (swarm fighter, about 10 m). Builds content/ships/maelstrom_spark/kit.blend from nothing
and writes ship.tres. Safe to run again.
    Blender -b --python pirate_maelstrom_spark.py
Look: a forked dagger. Slots: hull (two gun pods, blind optic hump), engine (two thin slits, two tail blades), prow
(serrated fork), wing_l/r. Frame: +Y forward, +Z up, metres. Pair parts are drawn on the right and mirrored.
Colours: RED = gunmetal, GREEN = dark gunmetal, YELLOW = red glow, BLUE = engine throat. No windows (user, 2026-12-26).
Audit exceptions (closed shells set into a body): plates, spikes, pipes, beams, lenses, glow lines, barbettes, gun
ports, nozzles.
The helpers and the writer (`build`) are shared with the other pirate_maelstrom_* fleet scripts, which import this
file. Sizes, stats, prices and cores follow the Draugr ship of the same size position.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
TURRET_W = {"small": 1.9, "medium": 3.4, "large": 5.2}
PORT_R = {"small": .5, "medium": .8, "large": 1.2}
GUN_SCALE = {"small": 1.0, "medium": 1.6, "large": 2.4}
WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}
GUN_Y, GUN_Z, GUN_X = 0.74, 0.55, 0.36      # muzzle-model origin in turret half widths


# ── mesh helpers (every one makes a closed shell) ────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(bm, color, rings, col=RED, painter=None, cap0=None, cap1=None):
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, faces = len(vs[0]), []
    for s in range(len(vs) - 1):
        for i in range(n):
            f = bm.faces.new((vs[s][i], vs[s][(i + 1) % n], vs[s + 1][(i + 1) % n], vs[s + 1][i]))
            paint(color, [f], (painter and painter(s, i)) or col)
            faces.append(f)
    for ring, c in ((vs[0][::-1], cap0), (vs[-1], cap1)):
        f = bm.faces.new(ring)
        paint(color, [f], c or col)
        faces.append(f)
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    return faces


def octa(y, w, lo, hi, cx=0.0, c=0.4):
    """Chamfered rectangle across Y. Segments: 7 = top, 0 and 6 = top chamfers, 1 and 5 = sides."""
    k = c * min(w, (hi - lo) / 2)
    return [(cx + x, y, z) for x, z in ((w - k, hi), (w, hi - k), (w, lo + k), (w - k, lo), (-w + k, lo), (-w, lo + k),
                                        (-w, hi - k), (-w + k, hi))]


def body(bm, color, stations, col=RED, painter=None, cx=0.0, c=0.4):
    """stations = (y, half width, bottom z, top z)."""
    return loft(bm, color, [octa(y, w, lo, hi, cx, c) for y, w, lo, hi in stations], col, painter)


def tier(bm, color, stations, col=RED, c=0.4, painter=None):
    """Upright stack. stations = (z, half width, y back, y front)."""
    rings = []
    for z, w, y0, y1 in stations:
        k = c * min(w, (y1 - y0) / 2)
        rings.append([(x, y, z) for x, y in ((w - k, y1), (w, y1 - k), (w, y0 + k), (w - k, y0), (-w + k, y0),
                                             (-w, y0 + k), (-w, y1 - k), (-w + k, y1))])
    return loft(bm, color, rings, col, painter)


def blade(bm, color, stations, col=RED, painter=None):
    """A knife along Y. stations = (y, x in, x out, z, half thickness). Segments 0,1 = top, 2 = outer edge,
    3,4 = belly, 5 = inner edge."""
    rings = []
    for y, a, b, z, t in stations:
        m, q = (a + b) / 2, (b - a) * .22
        rings.append([(a, y, z + t * .45), (m - q, y, z + t), (b, y, z + t * .2), (b, y, z - t * .2),
                      (m - q, y, z - t), (a, y, z - t * .45)])
    return loft(bm, color, rings, col, painter)


def plate(bm, color, outline, z0, z1, col=RED, bevel=0.2, top=None):
    """An armour plate from a top view outline, its top edge bevelled."""
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)

    def ring(z, b):
        out = []
        for x, y in outline:
            d = math.hypot(x - cx, y - cy)
            k = 1 - b / d if d > b else 1
            out.append((cx + (x - cx) * k, cy + (y - cy) * k, z))
        return out
    mid = z1 - min(bevel * .7, (z1 - z0) * .5)
    return loft(bm, color, [ring(z0, 0), ring(mid, 0), ring(z1, bevel)], col, cap1=top or col)


def box(bm, color, x0, x1, y0, y1, z0, z1, col=RED):
    return loft(bm, color, [[(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)] for y in (y0, y1)], col)


def frame_of(d):
    d = d.normalized()
    u = (d.cross(Vector((0, 0, 1))) if abs(d.z) < 0.99 else Vector((1, 0, 0))).normalized()
    return u, d.cross(u)


def beam(bm, color, a, b, r, col=RED, r1=None):
    a, b = Vector(a), Vector(b)
    u, w = frame_of(b - a)
    return loft(bm, color, [[p + u * q, p + w * q, p - u * q, p - w * q] for p, q in ((a, r), (b, r1 or r))], col)


def spike(bm, color, base, tip, r, col=RED, n=4):
    base, tip = Vector(base), Vector(tip)
    u, w = frame_of(tip - base)
    vs = [bm.verts.new(base + u * r * math.cos(2 * math.pi * i / n) + w * r * math.sin(2 * math.pi * i / n))
          for i in range(n)]
    apex = bm.verts.new(tip)
    faces = [bm.faces.new((vs[i], vs[(i + 1) % n], apex)) for i in range(n)] + [bm.faces.new(vs[::-1])]
    paint(color, faces, col)
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def pipe(bm, color, pts, r, col=RED, n=6, bands=()):
    pts = [Vector(p) for p in pts]
    u, rings = None, []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = frame_of(d)[0] if u is None else (u - d * u.dot(d)).normalized()
        w = d.cross(u)
        rings.append([p + u * r * math.cos(2 * math.pi * k / n) + w * r * math.sin(2 * math.pi * k / n)
                      for k in range(n)])
    return loft(bm, color, rings, col, lambda s, i: GREEN if s in bands else None)


def ycyl(bm, color, x, z, stations, n=8, col=RED, painter=None, cap0=None, cap1=None):
    """Cylinder along Y. stations = (y, radius)."""
    return loft(bm, color, [[(x + r * math.cos(2 * math.pi * (i + .5) / n), y, z + r * math.sin(2 * math.pi * (i + .5) / n))
                             for i in range(n)] for y, r in stations], col, painter, cap0, cap1)


# Syndicate engine shapes: X cross, diamond, thin slit. An outline is f(inset) -> [(x, z)].
def cross(reach, half):
    def f(t):
        r, a = reach - t, half - t
        pts = ((a, a), (r, a), (r, -a), (a, -a), (a, -r), (-a, -r), (-a, -a), (-r, -a), (-r, a), (-a, a), (-a, r), (a, r))
        c = math.cos(math.pi / 4)
        return [((x - z) * c, (x + z) * c) for x, z in pts]
    return f


def diamond(hw, hh):
    return lambda t: [((hw - t) * x, (hh - t * hh / hw) * z) for x, z in ((1, 0), (0, 1), (-1, 0), (0, -1))]


def slit(hw, hh):
    """A tall thin slot with pointed ends."""
    return lambda t: [(hw - t, hh - hw - t), (0, hh - t * 2), (-hw + t, hh - hw - t), (-hw + t, -hh + hw + t),
                      (0, -hh + t * 2), (hw - t, -hh + hw + t)]


def nozzle(bm, color, shape, x, z, y0, y1, wall):
    """A drive from y0 (in the body) aft to y1: casing, dark flared lip, shallow throat with a blue back face."""
    L = y0 - y1
    st = [(y0, wall * .7), (y0 - L * .3, 0), (y1 + L * .28, 0), (y1 + L * .22, -wall * .5), (y1, -wall * .5),
          (y1, wall * .8), (y1 + L * .1, wall)]
    loft(bm, color, [[(x + a, y, z + c) for a, c in shape(t)] for y, t in st], RED,
         lambda s, i: GREEN if s in (2, 3, 4, 5) else None, cap1=BLUE)


def lens(bm, color, centre, out, r, n=8):
    """A round camera: a dark raised collar with a small glowing disc."""
    c, d = Vector(centre), Vector(out).normalized()
    u, w = frame_of(d)
    loft(bm, color, [[c + d * t * r + (u * math.cos(2 * math.pi * (i + .5) / n) + w * math.sin(2 * math.pi * (i + .5) / n)) * rr * r
                      for i in range(n)] for t, rr in ((-0.6, 1.7), (0.3, 1.5), (0.4, 1.0))], GREEN, cap1=YELLOW)


def glow(bm, color, pts, r):
    """A thin glowing cable run."""
    pipe(bm, color, pts, r, YELLOW, 4)


def trace(bm, color, path, r):
    """A glow line laid on the surface under a top view path (call it after the surface is built)."""
    tree = BVHTree.FromBMesh(bm)
    pts = []
    for (x0, y0), (x1, y1) in zip(path, path[1:]):
        steps = max(1, int(math.hypot(x1 - x0, y1 - y0) / 0.5))
        for i in range(steps + (1 if (x1, y1) == path[-1] else 0)):
            x, y = x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps
            hit = tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0]
            pts.append(Vector((x, y, hit.z + r * .3)))
    keep = [pts[0]]
    for a, b in zip(pts[1:], pts[2:]):
        if (a - keep[-1]).normalized().dot((b - a).normalized()) < 0.999:
            keep.append(a)
    glow(bm, color, keep + [pts[-1]], r)


def port(bm, color, x, y0, y1, z, size):
    """Flush fixed socket: an octagonal sleeve from y0 (in the body) to the face at y1, dark lip and sunk bore."""
    r = PORT_R[size]
    ycyl(bm, color, x, z, [(y0, r), (y1 - r * .6, r), (y1 - r * .55, r * 1.25), (y1, r * 1.25), (y1, r * .7),
                           (y1 - r * .4, r * .6)], 8, RED, lambda s, i: GREEN if s >= 1 else None, cap1=GREEN)


def barbette(bm, color, x, y, top, foot, size):
    """The turret seat: a dark-topped octagon pedestal from `foot` to `top`."""
    r = TURRET_W[size] / 2 * 1.08
    ring = lambda z, m: [(x + r * m * math.cos(math.pi / 8 + i * math.pi / 4), y + r * m * math.sin(math.pi / 8 + i * math.pi / 4), z)
                         for i in range(8)]
    loft(bm, color, [ring(foot, 1.12), ring(top - (top - foot) * .25, 1.12), ring(top, .98)], GREEN)


# ── turrets ──────────────────────────────────────────────────────────────────
def turret_mesh(size, twin, material):
    """The Syndicate gun house (as on the Blackwall): dark ring, pointed-back wedge, mantlet, two swept blades, one
    red camera and a glow spine on the roof. Front is +Y."""
    h = TURRET_W[size] / 2
    bm, color = new_bm()
    ring = lambda z, r: [(r * h * math.cos(math.pi / 8 + i * math.pi / 4), r * h * math.sin(math.pi / 8 + i * math.pi / 4), z * h)
                         for i in range(8)]
    loft(bm, color, [ring(0, 1.02), ring(.16, 1.02), ring(.26, .9)], GREEN)
    plan = [(.72, .56), (.98, .05), (.82, -.66), (.34, -1.04), (-.34, -1.04), (-.82, -.66), (-.98, .05), (-.72, .56)]
    loft(bm, color, [[(x * k * h, (y * k + dy) * h, z * h) for x, y in plan]
                     for z, k, dy in ((.22, .94, 0), (.62, 1.0, 0), (1.0, .66, -.08))])
    w = (GUN_X + .25 if twin else .4) * h
    loft(bm, color, [[(x, y * h, z * h) for x, z in ((-w, lo), (w, lo), (w, hi), (-w, hi))]
                     for y, lo, hi in ((.4, .22, .96), (.7, .24, .9), (.84, .32, .8))], GREEN)
    for s in (1, -1):
        spike(bm, color, (s * .84 * h, -.2 * h, .58 * h), (s * 1.4 * h, -.75 * h, .66 * h), .18 * h)
    lens(bm, color, (0, .34 * h, 1.02 * h), (0, .6, 1), .14 * h, 6)
    glow(bm, color, [(0, .12 * h, 1.0 * h + .02), (0, -.62 * h, 1.0 * h + .02)], .06 * h)
    return mesh_of("turret_" + size + ("_twin" if twin else ""), bm, material, crease=18)


# ── Blender objects and ship.tres ────────────────────────────────────────────
def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, material, mirror=False, origin=(0, 0, 0), crease=31):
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
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < math.radians(crease)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0), yaw=0.0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    ob.rotation_euler.z = yaw
    return ob


def slot(name, category):
    return {"id": name, "categories": category.split()}


def build(cid, spec):
    """spec: display, class_type, role, core, price-free description, scale, order (part names, hull first), pairs,
    make {part: fn(bm, color) in ship coordinates, pairs: right side}, seat {part: point where its Mount_ pair meets},
    mounts {part: [(id with {s}, size, x, y, z, yaw)]} (a "fixed" id is a port face point; a turret z is found on the
    deck), parts {part: (hp, mass, power, price, stats, module slots)} (pairs: per side), base_stats, arcs {id: deg}."""
    out = os.path.abspath(os.path.dirname(__file__) + f"/../../../content/ships/{cid}") + "/"
    pairs, mounts, seats = spec["pairs"], spec["mounts"], spec["seat"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    material = bpy.data.materials.new("pirate_vertex_colour")
    material.use_nodes = True
    attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    material.node_tree.links.new(attr.outputs["Color"], material.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    turrets, stats, weapons, types = {}, {}, {}, {}
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)

    for part in spec["order"]:
        for side in ("R", "L") if part in pairs else ("",):
            key = f"{part}_{side}" if side else part
            name = key + "_A01"
            origin = Vector(seats.get(part, (0, 0, 0)))
            bm, color = new_bm()
            spec["make"][part](bm, color)
            tree = BVHTree.FromBMesh(bm)     # ship coordinates, right side
            for v in bm.verts:
                lo, hi = Vector(map(min, lo, v.co)), Vector(map(max, hi, v.co))
            ob = link(name, mesh_of(name, bm, material, side == "L", origin))
            if part == "hull":
                for child, seat in seats.items():
                    for mark, sx in ((child + "_r", 1), (child + "_l", -1)) if child in pairs else ((child, 1),):
                        link(f"Mount_{mark}__{name}", None, ob, (sx * seat[0], seat[1], seat[2]))
            else:
                link(f"Mount_hull__{name}", None, ob)
            hard = {}
            mine = mounts.get(part, [])
            ids = [m[0].format(s=side.lower()) for m in mine]
            sgn = -1 if side == "L" else 1
            for (mid, size, x, y, z, yaw), mid in zip(mine, ids):
                hard[mid] = size
                if "fixed" in mid:
                    pos = Vector((x, y - PORT_R[size] * .6, z)) - origin
                    pos.x *= sgn
                    link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, pos)
                    continue
                if mid.endswith("_b"):
                    continue
                twin = mid + "_b" in ids
                h = TURRET_W[size] / 2
                if (size, twin) not in turrets:
                    turrets[size, twin] = turret_mesh(size, twin, material)
                deck = tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0].z
                pos = Vector((x, y, deck - 0.03)) - origin
                pos.x *= sgn
                t = link(f"turret_{mid}__{name}", turrets[size, twin], ob, pos, math.radians(yaw * sgn))
                for gid, gx in zip([mid, mid + "_b"], (-GUN_X * h, GUN_X * h) if twin else (0,)):
                    link(f"HardpointEmpty_{gid}_{omf(size)}__{name}", None, t, (gx, GUN_Y * h, GUN_Z * h))
            hp, mass, power, price, extra, slots = spec["parts"][part]
            e = {"kind": "raider", "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **extra}
            if slots and side != "R":
                e["module_slots"] = slots
            if hard:
                e["hardpoints"] = hard
                weapons.update({g: WEAPON[z] for g, z in hard.items()})
                for g in hard:
                    types[g] = next(t for k, t in (("full", "full_turret"), ("partial", "partial_turret"),
                                                   ("fixed", "fixed")) if k in g.split("_"))
            stats[name] = e
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out + "kit.blend")

    kit_slots = [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"} if p in pairs else {p: p + "_%s"},
                  "ids": ["A01"]} for p in spec["order"]]
    joins = [[c, "hull", "Mount_" + c, "Mount_hull"] for s in kit_slots for c in s["parts"] if c != "hull"]
    data = {"base_stats": spec["base_stats"], "part_stats": omf_parts(stats)}
    tail = {
        "hardpoint_types": types,
        "turret_arcs": {w: spec["arcs"][w.removesuffix("_b")] for w, t in types.items() if t.endswith("turret")},
        "default_loadout": {"weapons": weapons, "fire_groups": {w: [1] for w in weapons},
                            "core": spec["core"], "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "slots": kit_slots, "joins": joins, "centre": True},
        "variants": {cid + "_a": {"display_name": spec["display"], "rarity": spec.get("rarity", "uncommon"),
                                  "kit_id": "kit:" + "-".join(["A01"] * len(kit_slots))}},
        "assets": {},
        "effects": {"explosion": {"id": "explosion", "scale": spec["scale"]}, "shield_hit": "shield_ripple"},
    }
    price = sum(e["price"] for e in stats.values())
    dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
    open(out + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{cid}"
display_name = "{spec["display"]}"
class_type = "{spec["class_type"]}"
size_class = &"{spec["class_type"]}"
roles = Array[StringName]([&"{spec["role"]}"])
base_value = {price}
description = "{spec["description"]}"
{dump(data)}core_size = "{spec["core"].split("_")[-1]}"
{dump(tail)}''')
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    wide = 2 * max(hi.x, -lo.x)
    print(f"BUILT {cid} size x {wide:.1f} y {hi.y - lo.y:.1f} z {hi.z - lo.z:.1f}, tris {tris}, price {price}")


# ── Spark ────────────────────────────────────────────────────────────────────
SEATS = {"engine": (0, -2.6, 0), "prow": (0, 2.3, 0), "wing": (1.1, -1.0, 0)}


def hull(bm, color):
    body(bm, color, [(2.4, .7, -.42, .42), (.8, 1.05, -.65, .68), (-1.4, 1.15, -.7, .72), (-2.65, .95, -.6, .6)])
    # the blind optic hump: a faceted wedge with one red slit across its face
    tier(bm, color, [(.55, .8, -1.9, 1.35), (1.1, .68, -1.8, 1.0)], RED, c=.25)
    plate(bm, color, [(-.16, .7), (.16, .7), (.3, -1.8), (-.3, -1.8)], 1.0, 1.4, GREEN, .12)
    glow(bm, color, [(-.5, 1.24, .82), (-.2, 1.36, .82)], .09)
    glow(bm, color, [(.5, 1.24, .82), (.2, 1.36, .82)], .09)
    for s in (1, -1):
        ycyl(bm, color, s * 1.2, -.12, [(-2.0, .2), (-1.4, .42), (1.0, .42)], 8, GREEN)
        port(bm, color, s * 1.2, .9, 2.05, -.12, "small")
        lens(bm, color, (s * 1.02, .1, .35), (s, .3, .8), .14)
        pipe(bm, color, [(s * .9, -1.6, .5), (s * 1.35, -2.0, .55), (s * 1.0, -2.7, .35)], .12, GREEN)


def prow(bm, color):
    body(bm, color, [(2.15, .74, -.45, .45), (2.75, .62, -.36, .36)], GREEN)
    for s in (1, -1):
        blade(bm, color, [(y, s * a, s * b, z, t) for y, a, b, z, t in
                          ((2.5, .12, .72, 0, .3), (3.9, .2, .7, -.02, .22), (5.9, .26, .34, -.04, .04))],
              RED, lambda r, i: GREEN if i == 5 else None)
        spike(bm, color, (s * .62, 3.3, 0), (s * 1.15, 2.6, .05), .16, GREEN)
        spike(bm, color, (s * .5, 4.4, 0), (s * .92, 3.8, .05), .12, GREEN)
    glow(bm, color, [(0, 2.6, .0), (0, 3.2, .0)], .09)


def wing(bm, color):
    plate(bm, color, [(.95, .1), (3.3, -1.9), (3.5, -2.7), (.95, -2.3)], -.14, .14, GREEN, .25)
    plate(bm, color, [(1.5, -.85), (2.9, -2.02), (2.95, -2.35), (1.5, -2.1)], 0, .24, RED, .1)
    spike(bm, color, (3.3, -2.3, 0), (3.55, -.5, 0), .2)


def engine(bm, color):
    body(bm, color, [(-2.5, 1.0, -.62, .62), (-3.0, 1.1, -.55, .55)], GREEN)
    for s in (1, -1):
        nozzle(bm, color, slit(.3, .78), s * .52, 0, -2.9, -3.9, .09)
        # raked tail blades
        rings = []
        for x, k in ((-.07, .94), (0, 1.0), (.07, .94)):
            pts = [(-1.9, .45), (-3.2, .5), (-4.3, 2.0), (-3.5, 1.9)]
            c = (-3.2, 1.2)
            rings.append([(s * (.62 + (z - .45) * .45) + x, c[0] + (y - c[0]) * k, c[1] + (z - c[1]) * k) for y, z in pts])
        loft(bm, color, rings, RED)


SPARK = {
    "display": "Spark", "class_type": "fighter", "role": "screen", "core": "core_civic_small", "scale": 0.6,
    "rarity": "common",
    "description": "Maelstrom Syndicate swarm fighter: a forked dagger with a blind optic hump. Numbers from assets/blender/shipgen/pirate_maelstrom_spark.py.",
    "order": ("hull", "engine", "prow", "wing"), "pairs": ("wing",),
    "make": {"hull": hull, "engine": engine, "prow": prow, "wing": wing}, "seat": SEATS,
    "mounts": {"hull": [("hull_fixed_1", "small", -1.2, 2.05, -.12, 0), ("hull_fixed_2", "small", 1.2, 2.05, -.12, 0)]},
    "arcs": {},
    "parts": {
        "hull": (22, 150, 2, 900, {}, [slot("hull_shield", "shield")]),
        "engine": (10, 80, 5, 600, {"thruster_force": 9000, "max_speed": 15}, [slot("engine_boost", "boost engine")]),
        "prow": (8, 20, 0, 200, {}, []),
        "wing": (10, 20, 0, 150, {}, []),
    },
    "base_stats": {"cargo_volume": 3, "hp": 12, "mass": 90, "max_speed": 370, "linear_drag": 0.25, "angular_drag": 0.6,
                   "steering_brake": 0.95, "alignment_drag_base": 0.3, "thruster_force": 62000,
                   "torque_thrust_ratio": 0.32, "gyration_radius": 1.0, "max_torque": 4800, "power_capacity": 110,
                   "power_regen": 30},
}

if __name__ == "__main__":
    build("maelstrom_spark", SPARK)
