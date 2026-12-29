"""Steppe Horde Warlord (pirate heavy boarding raider, corvette). Builds content/ships/steppe_warlord/kit.blend from
nothing and writes ship.tres. Safe to run again. pirate_steppe_khanate.py imports the helpers from this file.
    Blender -b --python pirate_steppe_warlord.py
Slots: hull, bridge, engine, ram, boarding_l/r (walkways). One shape and tier (A01).
Silhouette: blunt armoured barrel, a broad horned ram plate, railed boarding walkways out of both sides.
Frame: +Y forward, +Z up, metres. Colours: RED = bare grey-brown, GREEN = rust-red lamellae and horns.
Turrets are bare grey on a rust base ring, so they stand out from the armour.
Extra closed shells set into a body (audit exceptions): ram collar, horns, braces, rails, barbettes, nozzle drums,
gun ports, pipes, masts.
"""
import json, math, os, sys
import bpy, bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

SHIPS = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
DEFAULT_EXTRAS = 8
# turret per size (metres): ring radius, gun height, gun x offsets, mantlet face y, roof height, gun model scale
GUNS = {"small": (1.05, .8, (0,), 1.2, 1.3, 1.0), "medium": (1.75, 1.2, (0,), 1.9, 1.95, 1.6),
        "large": (2.7, 1.8, (-1.0, 1.0), 2.8, 2.9, 2.4)}
WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}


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
    bmesh.ops.recalc_face_normals(bm, faces=list(seg.values()) + list(caps))
    return seg, caps


def recess(bm, color, faces, frame, depth, pane, rim=RED):
    """One sunk pane per face."""
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=frame, use_even_offset=True)
    paint(color, faces, rim)
    bmesh.ops.inset_individual(bm, faces=faces, thickness=0.02, depth=-depth, use_even_offset=True)
    paint(color, faces, pane)


def tube(bm, color, path, radii, n=4, col=RED, painter=None):
    """A closed tapered tube along a path. radii = one radius, or one per point."""
    pts = [Vector(p) for p in path]
    radii = radii if isinstance(radii, (list, tuple)) else [radii] * len(pts)
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = d.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
        w = u.cross(d).normalized()
        rings.append([p + u * radii[i] * math.cos(a) + w * radii[i] * math.sin(a)
                      for a in (math.pi / n + j * 2 * math.pi / n for j in range(n))])
    return loft(bm, color, rings, col, painter)


def octo(y, x0, x1, z0, z1, c):
    """Eight-sided section in the XZ plane at y."""
    return [(x0, y, z0 + c), (x0, y, z1 - c), (x0 + c, y, z1), (x1 - c, y, z1), (x1, y, z1 - c), (x1, y, z0 + c),
            (x1 - c, y, z0), (x0 + c, y, z0)]


def deck_octo(z, hx, y0, y1, c):
    """Eight-sided section in the XY plane at height z."""
    return [(hx, y0 + c, z), (hx, y1 - c, z), (hx - c, y1, z), (-hx + c, y1, z), (-hx, y1 - c, z), (-hx, y0 + c, z),
            (-hx + c, y0, z), (hx - c, y0, z)]


def drum(bm, color, x, z, y0, y1, r, throat=True, n=10):
    """A closed nozzle running from y0 (inside the body) to y1: ribbed casing, lip, sunk throat."""
    d = 1 if y1 > y0 else -1
    L = abs(y1 - y0)
    st = [(0, .8), (L * .15, .9)]
    for t in (.4, .65):
        st += [(L * t, .9), (L * t + .1, 1.02), (L * (t + .1), 1.02), (L * (t + .1) + .1, .9)]
    st += [(L - L * .14, .9), (L - L * .1, 1.14), (L, 1.14), (L, .82), (L - min(1.4, L * .3), .6)]
    rings = [[(x + r * k * math.cos(a), y0 + d * t, z + r * k * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for t, k in st]
    inner = len(st) - 2
    loft(bm, color, rings, RED, lambda s, i: (BLUE if throat else None) if s == inner else
         (GREEN if s == len(st) - 4 else None), cap1=BLUE if throat else RED)


# ── lamellar hull: one continuous loft, each armour strip lifts over the one behind it ─────────────────────────────
def interp(table, y):
    """table rows = (y, value, ...), ascending y."""
    if y <= table[0][0]:
        return table[0][1:]
    for a, b in zip(table, table[1:]):
        if y <= b[0]:
            k = (y - a[0]) / (b[0] - a[0])
            return tuple(u + (v - u) * k for u, v in zip(a[1:], b[1:]))
    return table[-1][1:]


def section(table, y, lift=0.0, tip=0.0):
    """Hull section at y. table = (y, deck half width, half beam, deck z, side bottom z, keel z). 14 points:
    deck edge, armour inner / middle / outer, lip, side, keel, then the mirror."""
    d, w, T, lo, B = interp(table, y)
    m = (d + w) * .55
    k = min(1.0, (T - lo) / 5.0)      # a thin section (a sponson tip) keeps the same shape, flatter
    right = [(d, y, T), (d + .25, y, T - .35 * k + lift), (m, y - tip, T - .7 * k + lift),
             (w + lift * .25, y, T - 2.0 * k + lift), (w - .45, y, T - 2.55 * k), (.86 * w, y, lo), (.5 * w, y, B)]
    return right + [(-x, yy, z) for x, yy, z in right[::-1]]


ARMOUR = {1, 2, 10, 11}


def lamellar(bm, color, table, ys, lift, tip, bare=()):
    """ys = strip edges from stern to bow. Returns {(strip, segment): face}. bare = strips in bare metal."""
    rings = [section(table, ys[0])]
    for i, (a, b) in enumerate(zip(ys, ys[1:])):
        rings.append(section(table, a + .35, lift, tip if i else 0))
        rings.append(section(table, b, 0.0, tip if i < len(ys) - 2 else 0))

    def painter(s, i):
        return GREEN if i in ARMOUR and s % 2 == 1 and s // 2 not in bare else None
    seg, _ = loft(bm, color, rings, RED, painter)
    return {(s // 2, i): f for (s, i), f in seg.items() if s % 2 == 1}


def bracing(bm, color, table, ys, r=.22):
    """Exposed zigzag bracing over the sunk side panels."""
    for s in (1, -1):
        pts = []
        for i, y in enumerate(ys):
            d, w, T, lo, B = interp(table, y)
            top = i % 2 == 0
            x, z = (w - .4, T - 2.6) if top else (.86 * w + .05, lo + .1)
            pts.append((s * x, y, z))
        for a, b in zip(pts, pts[1:]):
            tube(bm, color, [a, b], r, 4)


def spike(bm, color, base, tip, r, col=GREEN):
    a, b = Vector(base), Vector(tip)
    tube(bm, color, [a, a.lerp(b, .45), b], [r, r * .65, .03], 4, col)


def barbette(bm, color, x, y, z, size, depth):
    """The drum under a turret: grey sides, a rust top ring; its flat top at z is the turret base."""
    r = GUNS[size][0]

    def ring(k, h):
        return [(x + r * k * math.cos(a), y + r * k * math.sin(a), z + h) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.15, -depth), ring(1.15, -.3), ring(1.22, -.22), ring(1.14, 0)], RED,
         lambda s, i: GREEN if s >= 1 else None, cap1=GREEN)


def gunport(bm, color, x, y1, z, r, y0):
    """Armoured port for a fixed gun: octagonal sleeve from y0 (in the body) to the face at y1 with a rust collar.
    The gun's own body hides behind the face; its empty sits just inside."""
    st = [(y0, 1.0), (y1 - 1.0, 1.0), (y1 - .85, 1.22), (y1 - .15, 1.22), (y1, 1.0)]
    loft(bm, color, [[(x + r * k * math.cos(a), y, z + r * k * math.sin(a))
                      for a in (math.pi / 8 + i * math.tau / 8 for i in range(8))] for y, k in st], RED,
         lambda s, i: GREEN if s == 2 else None)


# ── Blender objects ──────────────────────────────────────────────────────────
MATERIAL = None


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, mirror=False):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    if mirror:
        for v in bm.verts:
            v.co.x = -v.co.x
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
        e.smooth = e.calc_face_angle() < math.radians(34)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0), yaw=0.0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    ob.rotation_euler.z = yaw
    return ob


def turret_mesh(size):
    """Steppe gun house, bare grey: ring, faceted body, mantlet, two rust horns curving forward beside the guns and a
    rust ridge down the roof. Front is +Y; the guns are the weapon models on the empties."""
    R, gz, xs, f, H, k = GUNS[size]
    br = .4 * k
    wf = max(xs) + br + .12
    W = max(R * .9, wf + .15)
    bm, color = new_bm()

    def ring(r, z):
        return [(R * r * math.cos(a), R * r * math.sin(a), z) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.0, 0), ring(1.0, .25), ring(.88, .4)], RED)
    loft(bm, color, [deck_octo(.28, W, -R * .95, f - .5, R * .35), deck_octo(H * .62, W * .97, -R * .92, f - .7, R * .35),
                     deck_octo(H, W * .62, -R * .62, f - 1.3, R * .22)], RED)
    z0, z1 = max(.25, gz - br - .12), gz + br + .12

    def slab(y, i):
        return [(-wf + i, y, z0 + i), (wf - i, y, z0 + i), (wf - i, y, z1 - i), (-wf + i, y, z1 - i)]
    loft(bm, color, [slab(f - 1.0, 0), slab(f - .14, 0), slab(f, .13)], RED)
    # roof ridge and a short tail crest
    loft(bm, color, [[(x, y, z) for y, z in ((f - 1.5, H - .1), (-R * .6, H - .1), (-R * 1.05, H + .55 * k),
                                              (-R * .35, H + .28 * k), (f - 1.7, H + .16 * k))]
                     for x in (-.11 * k, .11 * k)], GREEN)
    r0 = .23 * k
    for s in (1, -1):
        pts = [(W - .1, -R * .1, H * .45), (W + .42 * k, f * .45, H * .45), (W + .36 * k, f + .35 * k, gz + .35 * k),
               (wf - .05, f + .95 * k, gz + .85 * k)]
        tube(bm, color, [(s * x, y, z) for x, y, z in pts], [r0, r0 * .9, r0 * .6, .03], 5, GREEN)
    return mesh_of("turret_" + size, bm)


def gun_ids(mid, size):
    return [mid + ("" if i == 0 else "_b") for i in range(len(GUNS[size][2]))]


# ── kit and ship.tres ────────────────────────────────────────────────────────
def build(spec):
    """spec: class_id, name, builders {part: fn(bm, color)}, pairs, seat {mount: xyz, right side for pairs},
    mounts {part: [(id, kind, size, x, y, z, yaw, arc)]}, parts {part: (hp, mass, power, price, stats, slots)},
    base_stats, core, fit_power, size_class, class_type, description, centre_parts order."""
    global MATERIAL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    MATERIAL = bpy.data.materials.new("steppe_vertex_colour")
    MATERIAL.use_nodes = True
    attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    cid, builders, pairs, seat, mounts = (spec[k] for k in ("class_id", "builders", "pairs", "seat", "mounts"))
    out = SHIPS + cid + "/"
    turrets = {}
    singles = [p for p in builders if p not in pairs]
    for part, make in builders.items():
        for side in ("R", "L") if part in pairs else ("",):
            name = f"{part}_{side}_A01" if side else f"{part}_A01"
            bm, color = new_bm()
            make(bm, color)
            ob = link(name, mesh_of(name, bm, side == "L"))
            if part == "hull":
                for mark, (x, y, z) in seat.items():
                    for sx, suffix in ((1, "_r"), (-1, "_l")) if mark in pairs else ((1, ""),):
                        link(f"Mount_{mark}{suffix}__{name}", None, ob, (x * sx, y, z))
            else:
                link(f"Mount_hull__{name}", None, ob)
            sgn = -1 if side == "L" else 1
            for mid, kind, size, x, y, z, yaw, _ in mounts.get(part, []):
                mid = mid.format(s=side.lower())
                x, yaw = x * sgn, yaw * sgn if abs(yaw) != 180 else yaw
                if kind == "turret":
                    if size not in turrets:
                        turrets[size] = turret_mesh(size)
                    t = link(f"turret_{mid}__{name}", turrets[size], ob, (x, y, z - 0.03), math.radians(yaw))
                    R, gz, xs, f, H, k = GUNS[size]
                    for gid, gx in zip(gun_ids(mid, size), xs):   # the breech ends just inside the mantlet face
                        link(f"HardpointEmpty_{gid}_{size}__{name}", None, t, (gx, f - .4 * k - .04, gz))
                else:
                    link(f"HardpointEmpty_{mid}_{size}__{name}", None, ob, (x, y, z))
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out + "kit.blend")

    stats, weapons, types, arcs, total_power = {}, {}, {}, {}, 0
    for part, (hp, mass, power, price, extra, slots) in spec["parts"].items():
        for side in ("L", "R") if part in pairs else ("",):
            e = {"kind": "raider", "tier": 1, "hp": hp, "mass": mass, "power_draw": power,
                 "price": price // 2 if side else price, **extra}
            if slots and side != "R":
                e["module_slots"] = [{"id": i, "categories": [c], "size": z} for i, c, z in slots]
            hps = {}
            for mid, kind, size, x, y, z, yaw, arc in mounts.get(part, []):
                mid = mid.format(s=side.lower())
                for g in gun_ids(mid, size) if kind == "turret" else [mid]:
                    hps[g], weapons[g] = size, WEAPON[size]
                    types[g] = "fixed" if kind != "turret" else ("full_turret" if "_full" in g else "partial_turret")
                    if kind == "turret":
                        arcs[g] = arc
            if hps:
                e["hardpoints"] = hps
            total_power += power                      # the autocannons draw no power
            stats[f"{part}_{side}_A01" if side else f"{part}_A01"] = e
    assert total_power + DEFAULT_EXTRAS <= spec["fit_power"], total_power
    kit_slots = [{"parts": {p: p + "_%s"}, "ids": ["A01"]} for p in singles]
    kit_slots += [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"}, "ids": ["A01"]} for p in pairs]
    children = [p for p in singles if p != "hull"] + [p + s for p in pairs for s in ("_l", "_r")]
    data = {"base_stats": spec["base_stats"], "part_stats": stats}
    tail = {
        "hardpoint_types": types,
        "turret_arcs": arcs,
        "default_loadout": {"weapons": weapons, "fire_groups": {w: [1] for w in weapons},
                            "core": spec["core"], "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "slots": kit_slots,
                "joins": [[c, "hull", "Mount_" + c, "Mount_hull"] for c in children], "centre": True},
        "variants": {cid + "_a": {"display_name": spec["name"], "rarity": "uncommon",
                                  "kit_id": "kit:" + "-".join(["A01"] * len(kit_slots))}},
        "assets": {},
        "effects": {"explosion": {"id": "explosion", "scale": spec["boom"]}, "shield_hit": "shield_ripple"},
    }
    price = sum(e["price"] for e in stats.values())
    dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
    open(out + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{cid}"
display_name = "{spec["name"]}"
class_type = "{spec["class_type"]}"
size_class = &"{spec["class_type"]}"
roles = Array[StringName]([&"striker"])
base_value = {price}
description = "{spec["description"]}"
{dump(data)}core_size = "{spec["core_size"]}"
{dump(tail)}''')
    bpy.context.view_layer.update()
    obs = [o for o in bpy.data.objects if o.type == "MESH" and "turret" not in o.name]
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print("BUILT", cid, "tris", tris, "power", total_power, "price", price, "hardpoints", len(weapons))


# ══ Warlord ══════════════════════════════════════════════════════════════════
# (y, deck half width, half beam, deck z, side bottom z, keel z)
HULL = [(-10, 2.8, 6.0, 3.0, -1.8, -3.2), (-4, 3.0, 6.6, 3.2, -2.0, -3.4), (4, 3.0, 6.6, 3.2, -2.0, -3.4),
        (8, 2.8, 6.0, 2.9, -1.9, -3.1), (10, 2.6, 5.2, 2.6, -1.7, -2.7)]
STRIPS = (-10, -6.6, -3.2, .2, 3.6, 7.0, 10)


def hull(bm, color):
    seg = lamellar(bm, color, HULL, STRIPS, .55, .9, bare=(2, 3))
    recess(bm, color, [seg[s, i] for s in range(6) for i in (4, 8)], .25, .4, RED)
    bracing(bm, color, HULL, [-9.5 + i * 2.1 for i in range(10)])
    # deck spine: two round conduits from the bridge to the bow
    for s in (1, -1):
        tube(bm, color, [(s * 2.3, -1.5, 3.25), (s * 2.3, 1.0, 3.55), (s * 2.3, 8.0, 3.2), (s * 1.6, 10.2, 2.5)], .28, 6)
    barbette(bm, color, 0, 5.0, 3.95, "medium", 1.1)


def bridge(bm, color):
    """Armoured command drum on the aft deck; its roof carries the large turret. Origin on the deck."""
    seg, _ = loft(bm, color, [deck_octo(-.6, 3.8, -4.0, 3.6, 1.4), deck_octo(1.0, 3.5, -3.7, 3.2, 1.3),
                              deck_octo(1.5, 2.6, -3.0, 2.2, 1.0), deck_octo(2.7, 2.5, -2.9, 2.1, 1.0),
                              deck_octo(3.1, 3.0, -3.2, 2.9, 1.1), deck_octo(3.7, 2.7, -3.0, 2.5, 1.0)], RED,
                  lambda s, i: GREEN if s in (0, 4) else None)
    recess(bm, color, [seg[2, k] for k in (1, 2, 3)], .18, .25, YELLOW, RED)
    for s in (1, -1):
        tube(bm, color, [(s * 2.4, -2.0, 1.8), (s * 3.4, -3.6, 2.2), (s * 3.2, -5.6, .9), (s * 2.6, -6.4, -.3)], .34, 6)
    for x, h in ((1.0, 8.4), (-1.0, 7.0)):
        tube(bm, color, [(x, -2.8, 3.4), (x, -4.8, h)], [.16, .08], 4)


def engine(bm, color):
    """Origin on the hull stern. A wide bank of rings out of a short armoured block."""
    front = section(HULL, -10)
    front = [(x, 0, z) for x, _, z in front]
    seg, _ = loft(bm, color, [front, [(x * 1.06, -1.2, z * 1.06) for x, _, z in front],
                              [(x * .92, -4.2, z * .9) for x, _, z in front]], RED,
                  lambda s, i: GREEN if s == 1 and i in ARMOUR | {0, 12, 13} and i != 13 else None)
    for s in (1, -1):
        tube(bm, color, [(s * 4.2, -.6, 2.0), (s * 4.3, -2.6, 3.5), (s * 4.3, -5.6, 1.7)], .34, 6, GREEN)
    # one wide bank: three rings, all ending on one line
    from pirate_steppe_nozzles import ring
    for x in (-4.5, 0.0, 4.5):
        ring(bm, color, x, -.1, -2.0, -10.2, 2.02)
    barbette(bm, color, 0, -2.6, 3.5, "small", 1.4)


def ram(bm, color):
    """Origin on the hull bow. A collar, a broad blunt ram plate and two short horns curling out sideways."""
    loft(bm, color, [octo(-.3, -5.0, 5.0, -2.8, 2.3, 1.5), octo(2.2, -5.4, 5.4, -3.0, 2.5, 1.6)], RED,
         lambda s, i: None)
    seg, caps = loft(bm, color, [octo(1.9, -6.0, 6.0, -3.0, 2.5, 1.4), octo(2.5, -6.6, 6.6, -3.4, 2.9, 1.5),
                                 octo(3.9, -6.6, 6.6, -3.4, 2.9, 1.5), octo(4.8, -5.9, 5.9, -2.9, 2.4, 1.3)], RED,
                     lambda s, i: GREEN if s == 1 else None)
    recess(bm, color, [caps[1]], .55, .35, RED, GREEN)
    for s in (1, -1):
        pts = [(6.0, 3.2, 1.0), (8.4, 4.4, 1.3), (10.0, 3.4, 1.5), (10.2, 1.2, 1.7), (9.2, -.4, 1.8)]
        tube(bm, color, [(s * x, y, z) for x, y, z in pts], [1.25, 1.15, .85, .5, .05], 6, GREEN,
             lambda a, i: RED if a == 3 else None)
        gunport(bm, color, s * 1.7, 6.0, -.5, .9, 2.0)


def boarding(bm, color):
    """Right side; origin on the hull side. Boarding hatch, railed walkway on two struts, a small turret on a sponson."""
    seg, caps = loft(bm, color, [octo(-3.4, -1.4, 1.2, -1.6, 1.8, .6), octo(-2.6, -1.4, 2.0, -2.0, 2.3, .7),
                                 octo(2.8, -1.4, 2.0, -2.0, 2.3, .7), octo(3.6, -1.4, 1.2, -1.6, 1.8, .6)], RED,
                     lambda s, i: GREEN if s == 1 and i in (2, 3) else None)
    recess(bm, color, [seg[1, 4]], .5, .6, RED, GREEN)
    # walkway deck: a long gantry well outside the hull line, rust edge
    loft(bm, color, [[(x + 4.2, y, zz) for x, y, zz in deck_octo(z, hx, -4.2, 4.2, .7)]
                     for z, hx in ((-1.75, 2.4), (-1.45, 2.6), (-1.15, 2.6))], RED,
         lambda s, i: GREEN if s == 1 else None)
    for y in (-2.6, 0, 2.6):      # grip ribs across the gantry
        tube(bm, color, [(3.6, y, -1.12), (6.4, y, -1.12)], .2, 4, GREEN)
    for y in (-3.8, -1.9, 0, 1.9, 3.8):
        tube(bm, color, [(6.6, y, -1.3), (6.6, y, .5)], .18, 4, GREEN)
    tube(bm, color, [(6.6, -4.0, .5), (6.6, 4.0, .5)], .22, 4, GREEN)
    for y in (-2.8, 2.8):
        tube(bm, color, [(6.0, y, -1.6), (1.0, y, -3.0)], .3, 4)
    # sponson forward of the walkway, for the gun port
    gunport(bm, color, 1.2, 7.2, -.6, .9, 2.4)
    barbette(bm, color, 1.3, -.2, 3.3, "small", 1.2)


WARLORD = {
    "class_id": "steppe_warlord", "name": "Warlord", "class_type": "corvette", "core_size": "medium",
    "core": "core_civic_medium", "fit_power": 120, "boom": 1.8,
    "description": "Steppe Horde heavy boarding raider built from the kit (hull, bridge, engine, ram plate, boarding walkways). Numbers from assets/blender/shipgen/pirate_steppe_warlord.py.",
    "builders": {"hull": hull, "bridge": bridge, "engine": engine, "ram": ram, "boarding": boarding},
    "pairs": ("boarding",),
    "seat": {"bridge": (0, -4.2, 3.2), "engine": (0, -10.0, 0), "ram": (0, 10.0, 0), "boarding": (6.2, -1.6, 0)},
    "mounts": {   # id, kind, size, x, y, z, yaw, arc
        "hull": [("hull_full", "turret", "medium", 0, 5.0, 3.95, 0, 270)],
        "bridge": [("bridge_full", "turret", "large", 0, -.3, 4.3, 0, 360)],
        "engine": [("engine_partial", "turret", "small", 0, -2.6, 3.5, 180, 180)],
        "ram": [("ram_fixed_1", "socket", "medium", 1.7, 5.3, -.5, 0, 0), ("ram_fixed_2", "socket", "medium", -1.7, 5.3, -.5, 0, 0)],
        "boarding": [("boarding_{s}_partial", "turret", "small", 1.3, -.2, 3.3, -90, 150),
                     ("boarding_{s}_fixed", "socket", "medium", 1.2, 6.5, -.6, 0, 0)],
    },
    "parts": {   # hp, mass, power, price, stats, module slots; pairs: one side, the price is for the pair
        "hull": (320, 1700, 10, 15000, {"cargo_volume": 40, "power_capacity": 30},
                 [("hull_shield", "shield", "medium"), ("hull_cargo", "cargo", "medium"), ("hull_utility", "utility", "small")]),
        "bridge": (110, 450, 8, 8000, {"power_regen": 6}, [("bridge_sensor", "sensor", "small")]),
        "engine": (140, 700, 20, 11000, {"thruster_force": 130000, "max_torque": 14000}, [("engine_boost", "boost", "medium")]),
        "ram": (180, 600, 4, 6000, {}, []),
        "boarding": (60, 250, 5, 8000, {"thruster_force": 12000, "max_torque": 3000}, []),
    },
    "base_stats": {"cargo_volume": 40, "hp": 150, "mass": 1000, "max_speed": 270, "linear_drag": 0.4, "angular_drag": 2,
                   "steering_brake": 0.6, "alignment_drag_base": 0.3, "thruster_force": 190000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 34000, "power_capacity": 220,
                   "power_regen": 45},
}

if __name__ == "__main__":
    build(WARLORD)
