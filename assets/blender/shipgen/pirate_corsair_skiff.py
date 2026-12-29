"""Corsair Fleet Skiff (pirate swarm fighter, about 10 m). Builds content/ships/corsair_skiff/kit.blend and ship.tres.
Safe to run again.
    Blender -b --python pirate_corsair_skiff.py
Look: a patched dart with a bubble canopy, one big octagon drive, swept wings with a gun pod on each, a tail fin.
The helpers and the writer (`build`) are shared with the other pirate_corsair_<class>.py files.
Frame: +Y forward, +Z up, metres. RED rust plate, GREEN dark bare steel, YELLOW lit, BLUE throat. Parts are drawn in
ship coordinates. Audit exceptions (closed shells set into a body): spikes, spars, sails, gun ports, gun seats,
nozzles, struts, pads.
"""
import json, math, os, re, sys
import bpy, bmesh
from mathutils import Vector
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

ROOT = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships")
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
COL = {"R": RED, "G": GREEN, "Y": YELLOW}
GUN_K = {"small": 1.0, "medium": 1.6, "large": 2.4}
WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def side_axes(d):
    """Cross axes of a bar along d; mirrored bars get mirrored faces."""
    u = d.cross(Vector((0, 0, 1)))
    u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
    return u, d.cross(u)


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
    o = vs[0][0].co     # recalc can pick the wrong side on a thin nose: the signed volume decides
    if sum((f.verts[0].co - o).dot((a.co - o).cross(b.co - o)) for f in faces for a, b in zip(f.verts[1:], f.verts[2:])) < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)
    return seg, caps


def pull(bm, color, faces, col, move):
    """Extrude faces as one region; move(co) places the new vertices. Returns the new cap faces."""
    faces = [f for f in faces if f.is_valid]
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces}, col)
    bm.normal_update()
    return caps


def plate(bm, color, face, col, inset=.15, out=.15):
    """A patch plate standing out of the skin."""
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=[face], thickness=inset, depth=0.0, use_even_offset=True)
    n = face.normal.copy()
    pull(bm, color, [face], col, lambda c: c + n * out)


def window(bm, color, faces, frame=.12, depth=.1, pane=YELLOW):
    faces = [f for f in faces if f.is_valid]
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=frame, depth=0.0, use_even_offset=True)
    bmesh.ops.inset_individual(bm, faces=faces, thickness=.02, depth=-depth, use_even_offset=True)
    paint(color, faces, pane)


def ring(y, w, T, B):
    """Hull cross section: flat deck, shoulder, side, bilge, keel. Segments 0..9, i and 9 - i mirror."""
    h = T - B
    right = [(.55 * w, T), (w, T - .25 * h), (w, T - .65 * h), (.55 * w, B)]
    return [(x, y, z) for x, z in [(0, T)] + right + [(0, B)] + [(-x, z) for x, z in right[::-1]]]


def hull_loft(bm, color, stations, chunks, cap0="R", cap1="G"):
    """stations = (y, half width, top, bottom), aft to fore. chunks = one string per row, a colour letter for each of
    deck, shoulder, side, bilge, keel: the salvaged hull pieces."""
    return loft(bm, color, [ring(*s) for s in stations], painter=lambda s, i: COL[chunks[s][min(i, 9 - i)]],
                cap0=COL[cap0], cap1=COL[cap1])


def plates(bm, color, seg, picks, inset=.2, out=.15):
    """picks = (row, k, colour letter): the same plate on both sides."""
    for r, k, c in picks:
        for i in (k, 9 - k):
            plate(bm, color, seg[r, i], COL[c], inset, out)


def rod(bm, color, a, b, r0, r1=None, col=RED, n=6, cap1=None):
    a, b = Vector(a), Vector(b)
    r1 = r0 if r1 is None else r1
    d = (b - a).normalized()
    u, w = side_axes(d)
    at = lambda p, r: [p + (u * math.cos(t) + w * math.sin(t)) * r for t in (2 * math.pi * (i + .5) / n for i in range(n))]
    return loft(bm, color, [at(a, r0), at(b, r1)], col, cap1=cap1)


def box(bm, color, x0, x1, y0, y1, z0, z1, col=RED, top=0.0):
    r = lambda z, k: [(x0 + k, y0 + k, z), (x1 - k, y0 + k, z), (x1 - k, y1 - k, z), (x0 + k, y1 - k, z)]
    return loft(bm, color, [r(z0, 0), r(z1, top)], col)


def spike(bm, color, base, direction, length, radius, hook=(0, 0, 0), col=GREEN):
    """A hooked blade spike, its root sunk into the hull."""
    base, d = Vector(base), Vector(direction).normalized()
    u, w = side_axes(d)
    at = lambda p, r: [p + u * r, p + w * r * .55, p - u * r, p - w * r * .55]
    mid = base + d * length * .5 + Vector(hook) * .35
    loft(bm, color, [at(base - d * radius * .5, radius), at(mid, radius * .65),
                     at(base + d * length + Vector(hook), radius * .1)], col)


def rect(hw, hh):
    return lambda t: [(hw - t, hh - t), (-hw + t, hh - t), (-hw + t, -hh + t), (hw - t, -hh + t)]


def octagon(r):
    return lambda t: [((r - t) * 1.08 * math.cos(math.pi * (i + .5) / 4), (r - t) * 1.08 * math.sin(math.pi * (i + .5) / 4))
                      for i in range(8)]


def nozzle(bm, color, shape, size, x, z, y0, y1, col=RED, band=GREEN):
    """An open engine from y0 aft to y1 with a collar band and a shallow bell; only the flat throat face is BLUE.
    size = the shape's smallest half size."""
    L, wall, deep = y0 - y1, size * .22, size * .3
    st = [(y0, size * .15), (y0 - L * .4, size * .15), (y0 - L * .45, 0), (y1 + L * .22, 0), (y1 + L * .2, -size * .12),
          (y1, -size * .12), (y1, wall), (y1 + deep, wall + size * .08)]
    loft(bm, color, [[(x + a, y, z + c) for a, c in shape(t)] for y, t in st], col,
         painter=lambda s, i: band if s in (2, 4, 5) else GREEN if s == 6 else None, cap1=BLUE)


def port(bm, color, at, direction, r, back, col=RED, lip=GREEN, n=8):
    """A gun port: casemate body, raised lip, dark bore. `at` is the muzzle face point."""
    at, d = Vector(at), Vector(direction).normalized()
    u, w = side_axes(d)
    st = [(-back, r), (-r * .5, r), (-r * .1, r * .8), (r * .2, r * .8), (r * .2, r * .5), (-r * .3, r * .5)]
    loft(bm, color, [[at + d * t + (u * math.cos(a) + w * math.sin(a)) * k
                      for a in (2 * math.pi * (i + .5) / n for i in range(n))] for t, k in st], col,
         painter=lambda s, i: lip if s >= 2 else None, cap1=lip)


def seat(bm, color, x, y, z, size, depth, col=GREEN):
    """The gun seat under a turret: a collar with its flat top at z."""
    r = 1.22 * GUN_K[size]
    at = lambda k, h: [(x + r * k * math.cos(a), y + r * k * math.sin(a), z + h) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [at(1.05, -depth), at(1.15, -.15), at(1.0, 0)], col, cap1=RED)


def sail(bm, color, pts, frame=RED, cloth=GREEN, patch=(), thick=.3, inset=.2):
    """A sail: a thin triangle (root fore, tip, root aft) cut into panels between battens; a spar on the fore edge and
    a boom on the aft edge. patch = panels painted with the frame colour (repairs)."""
    a, t, b = (Vector(p) for p in pts)
    n = 2
    up = Vector((0, 0, max(thick, (t - a).length * .028) / 2))
    edge = lambda p, i: p.lerp(t, i / n * .88)     # stop short of the tip: no needle panel
    top = [[bm.verts.new(edge(p, i) + up) for p in (a, b)] for i in range(n + 1)]
    bot = [[bm.verts.new(edge(p, i) - up) for p in (a, b)] for i in range(n + 1)]
    cells, faces = [], []
    for i in range(n):
        cells.append(bm.faces.new((top[i][0], top[i][1], top[i + 1][1], top[i + 1][0])))
        faces.append(bm.faces.new((bot[i][0], bot[i + 1][0], bot[i + 1][1], bot[i][1])))
        for j in (0, 1):
            faces.append(bm.faces.new((top[i][j], top[i + 1][j], bot[i + 1][j], bot[i][j])))
    faces.append(bm.faces.new((top[0][0], bot[0][0], bot[0][1], top[0][1])))
    faces.append(bm.faces.new((top[n][0], top[n][1], bot[n][1], bot[n][0])))
    bmesh.ops.recalc_face_normals(bm, faces=cells + faces)
    paint(color, cells + faces, frame)
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=cells, thickness=inset, depth=0.0, use_even_offset=True)
    for i, f in enumerate(cells):
        paint(color, [f], frame if i in patch else cloth)
    r = max(inset * .7, (t - a).length * .036)     # thinner than this gives needle triangles
    rod(bm, color, a, t, r * 1.2, r * .8, frame)
    rod(bm, color, b, t, r, r * .8, frame)


def turret_mesh(size, material):
    """Scrap gun house (as on the Man-o'-War): base ring, faceted house with patch plates, mantlet, one gun sleeve.
    Built at small-gun size and scaled with the gun. +Y is the front."""
    k = GUN_K[size]
    bm, color = new_bm()
    V = lambda x, y, z: (x * k, y * k, z * k)
    circle = lambda r, z: [V(r * math.cos(2 * math.pi * (i + .5) / 12), r * math.sin(2 * math.pi * (i + .5) / 12), z)
                           for i in range(12)]
    loft(bm, color, [circle(1.22, 0), circle(1.22, .14), circle(1.05, .28)], GREEN)
    prof = [(1.0, 0), (1.0, .45), (.82, .85), (.55, 1.0), (-.55, 1.0), (-.82, .85), (-1.0, .45), (-1.0, 0)]
    st = [(-1.35, .65, .85), (-.95, 1.05, 1.14), (.45, 1.05, 1.12), (.9, .9, 1.04)]        # y, half width, roof
    seg, _ = loft(bm, color, [[V(w * px, y, .2 + (top - .2) * pz) for px, pz in prof] for y, w, top in st])
    plate(bm, color, seg[1, 3], GREEN, .14 * k, .08 * k)
    plate(bm, color, seg[1, 1], GREEN, .1 * k, .09 * k)
    face = lambda y, x, z0, z1, c: [V(-x + c, y, z0), V(x - c, y, z0), V(x, y, z0 + c), V(x, y, z1 - c),
                                    V(x - c, y, z1), V(-x + c, y, z1), V(-x, y, z1 - c), V(-x, y, z0 + c)]
    loft(bm, color, [face(.65, .65, .24, 1.3, .16), face(1.05, .65, .24, 1.3, .16), face(1.15, .53, .34, 1.2, .14)], GREEN)
    port(bm, color, V(0, 1.3, .76), (0, 1, 0), .48 * k, .2 * k, col=RED, lip=RED)
    return mesh_of("turret_" + size, bm, material)


# ── Blender objects and ship.tres ────────────────────────────────────────────
def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, material, mirror=False, origin=(0, 0, 0)):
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
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle(0.0) < math.radians(37)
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


def build(cid, display, like, description, parts, seats, mounts, stats_from, scale):
    """parts = {part: make(bm, color)} in ship coordinates, hull first (pairs: the right side). seats = {part: (x, y, z)
    where the join is; x != 0 = a left and right pair}. mounts = {part: [(id with {s}, size, x, y, z, yaw, arc)]}:
    arc 0 = fixed socket at the muzzle face, else a turret with its seat top at (x, y, z).
    Numbers follow the Draugr ship `like`; stats_from = {my part: Draugr part, or a dict of numbers}."""
    ref = open(f"{ROOT}/{like}/ship.tres").read()
    field = lambda key: re.search(rf"^{key} = (.*)$", ref, re.M).group(1)
    ref_stats = json.loads(field("part_stats"))
    out = f"{ROOT}/{cid}/"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    material = bpy.data.materials.new("corsair_vertex_colour")
    material.use_nodes = True
    attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    material.node_tree.links.new(attr.outputs["Color"], material.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    turrets = {s: turret_mesh(s, material) for s in sorted({m[1] for ms in mounts.values() for m in ms if m[6]})}
    pairs = [p for p in parts if p != "hull" and seats[p][0] != 0]
    stats, weapons, types, arcs, tris = {}, {}, {}, {}, 0
    for part, make in parts.items():
        for side in ("R", "L") if part in pairs else ("",):
            key = f"{part}_{side}" if side else part
            name = key + "_A01"
            origin = Vector(seats.get(part, (0, 0, 0)))
            bm, color = new_bm()
            make(bm, color, side) if part in pairs else make(bm, color)
            ob = link(name, mesh_of(name, bm, material, side == "L", origin))
            if part == "hull":
                for other in parts:
                    if other in pairs:
                        x, y, z = seats[other]
                        link(f"Mount_{other}_r__{name}", None, ob, (x, y, z))
                        link(f"Mount_{other}_l__{name}", None, ob, (-x, y, z))
                    elif other != "hull":
                        link(f"Mount_{other}__{name}", None, ob, seats[other])
            else:
                link(f"Mount_hull__{name}", None, ob)
            src = stats_from[part]
            if isinstance(src, str):
                src = ref_stats.get(f"{src}_{side}_A01" if f"{src}_{side}_A01" in ref_stats else f"{src}_A01")
            entry = {k: v for k, v in src.items() if k != "hardpoints"} | {"kind": "corsair"}
            for mid, size, x, y, z, yaw, arc in mounts.get(part, []):
                mid = mid.format(s=side.lower())
                pos = Vector((x, y, z)) - origin
                if side == "L":
                    pos.x, yaw = -pos.x, -yaw
                k, a = GUN_K[size], math.radians(yaw)
                if arc:
                    t = link(f"turret_{mid}__{name}", turrets[size], ob, pos - Vector((0, 0, .02)), a)
                    link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, t, (0, 1.3 * k, .76 * k))
                    types[mid] = "full_turret" if "full" in mid else "partial_turret"
                    arcs[mid] = arc
                else:
                    link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob,
                         pos - Vector((-math.sin(a), math.cos(a), 0)) * .3 * k, a)
                    types[mid] = "fixed"
                entry.setdefault("hardpoints", {})[mid] = size
                weapons[mid] = WEAPON[size]
            stats[key + "_A01"] = entry
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out + "kit.blend")

    slots = [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"} if p in pairs else {p: p + "_%s"}, "ids": ["A01"]}
             for p in parts]
    joins = [[c, "hull", "Mount_" + c, "Mount_hull"] for s in slots for c in s["parts"] if c != "hull"]
    core = json.loads(field("default_loadout"))["core"]
    price = sum(e["price"] for e in stats.values())
    data = {"color_scheme": {"primary": "#8a4636", "secondary": "#6c7480"}, "base_stats": json.loads(field("base_stats")),
            "part_stats": omf_parts(stats)}
    tail = {
        "hardpoint_types": types, "turret_arcs": arcs,
        "default_loadout": {"weapons": weapons, "fire_groups": {w: [1] for w in weapons}, "core": core,
                            "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "slots": slots, "joins": joins, "centre": True},
        "variants": {cid + "_a": {"display_name": display, "rarity": "uncommon",
                                  "kit_id": "kit:" + "-".join(["A01"] * len(slots))}},
        "assets": {}, "effects": {"explosion": {"id": "explosion", "scale": scale}, "shield_hit": "shield_ripple"},
    }
    dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
    cls = field("class_type").strip('"')
    open(out + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{cid}"
display_name = "{display}"
class_type = "{cls}"
size_class = &"{cls}"
roles = {field("roles")}
base_value = {price}
description = "{description} Numbers follow {like}; model from assets/blender/shipgen/pirate_{cid}.py."
{dump(data)}core_size = "{core.split("_")[-1]}"
{dump(tail)}''')
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print("BUILT", cid, "tris", tris, "price", price, "mounts", list(weapons))


# ── Skiff ────────────────────────────────────────────────────────────────────
AFT = -2.4
# (y, half width, top, bottom)
ST = [(AFT, 1.25, .75, -.75), (-.6, 1.3, .9, -.8), (1.2, 1.0, .7, -.65), (3.4, .6, .35, -.45), (4.6, .25, .05, -.25)]
WING = (1.0, -.5, 0.0)


def hull(bm, color):
    seg, _ = hull_loft(bm, color, ST, ["RRGRG", "RGRRG", "GRRGG", "GGGGG"])
    canopy = pull(bm, color, [seg[1, 0], seg[1, 9]], GREEN, lambda c: Vector((c.x * .85, c.y - (.3 if c.y > 0 else -.1), c.z + .65)))
    window(bm, color, canopy, .14, .06)
    plates(bm, color, seg, [(0, 1, "G"), (2, 1, "R")], .14, .1)
    spike(bm, color, (0, 4.4, -.1), (0, 1, 0), 1.7, .3, col=GREEN)
    rod(bm, color, (0, -1.0, .6), (0, -2.0, .8), .25, .2, RED)        # tail fin on a root
    loft(bm, color, [[(x, y, z) for y, z in ((-.7, .7), (-2.2, .7), (-3.0, 2.4), (-2.3, 2.4))] for x in (-.1, .1)], RED)


def engine(bm, color):
    front = ring(AFT, 1.25, .75, -.75)
    loft(bm, color, [front, [(x * .8, AFT - .7, z * .9) for x, _, z in front]], GREEN)
    nozzle(bm, color, octagon(1.0), .9, 0, 0, AFT - .2, AFT - 2.3, RED, GREEN)


def wings(bm, color, side):
    seg, _ = loft(bm, color, [[(x, f, z), (x, a, z + t), (x, a, z - t)] for x, f, a, z, t in
                              ((1.0, .8, -1.9, 0, .25), (2.9, -.9, -2.6, -.15, .14), (3.8, -1.7, -3.0, -.2, .09))],
                  RED, lambda s, i: GREEN if (s == 1) == (side == "R") else None)
    port(bm, color, (2.9, 1.6, -.15), (0, 1, 0), .42, 3.6, col=GREEN if side == "R" else RED,
         lip=RED if side == "R" else GREEN)


if __name__ == "__main__":
    build("corsair_skiff", "Skiff", "draugr_thrall", "Corsair Fleet swarm fighter: a patched dart with winged gun pods.",
          {"hull": hull, "engine": engine, "wing": wings}, {"engine": (0, AFT, 0), "wing": WING},
          {"wing": [("wing_fixed_{s}", "small", 2.9, 1.6, -.15, 0, 0)]},
          {"hull": "hull", "engine": "engine", "wing": "shield_L"}, .6)
