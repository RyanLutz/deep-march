"""Steppe Horde Vanguard (pirate scout raider, fighter). Builds content/ships/steppe_vanguard/kit.blend from nothing
and writes ship.tres. Safe to run again.
    Blender -b --python pirate_steppe_vanguard.py
Slots: hull, engine, ribs_l/r (forked prow on thick ribs), dorsal (deck house with the turret). One shape and tier (A01).
Frame: +Y forward, +Z up, metres. Colours: RED = grey-brown primary, GREEN = rust-red lamellae.
Extra closed shells set into a body (audit exceptions): lamellar plates, rib bars, struts, nozzle drums, barbettes,
gun ports, fins, masts.
The mesh helpers and the writer (`build`) are shared with pirate_steppe_horde.py, which imports this file.
"""
import json, math, os, sys
import bpy, bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
# turret per size (metres): ring radius, barrel height, mantlet face y, roof height, gun model scale
GUNS = {"small": (1.05, .72, 1.15, 1.3, 1.0), "medium": (1.75, 1.15, 1.9, 2.0, 1.6)}
WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium"}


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
    bmesh.ops.inset_individual(bm, faces=faces, thickness=0.01, depth=-depth, use_even_offset=True)
    paint(color, faces, pane)


def tube(bm, color, path, radii, n=6, col=RED, painter=None):
    """A closed tapered tube along a path. radii = one radius per point (or a single number)."""
    pts = [Vector(p) for p in path]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = d.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
        w = u.cross(d).normalized()
        r = radii[i]
        rings.append([p + u * r * math.cos(a) + w * r * math.sin(a)
                      for a in (math.pi / n + j * 2 * math.pi / n for j in range(n))])
    return loft(bm, color, rings, col, painter)


def octo(z, hx, y0, y1, c):
    """Octagon at height z: half width hx, from y0 (aft) to y1 (fore), corners cut by c."""
    return [(hx, y0 + c, z), (hx, y1 - c, z), (hx - c, y1, z), (-hx + c, y1, z), (-hx, y1 - c, z), (-hx, y0 + c, z),
            (-hx + c, y0, z), (hx - c, y0, z)]


def scale(bm, color, xa, xb, y0, y1, z_of, col=GREEN, lift=.3, xa1=None, xb1=None, sink=.25, sweep=0.0):
    """One armour lamella: fore edge (y0) low, pointed rear edge (tip at y1) lifted over the next one. xa..xb = sides
    at the fore edge, xa1..xb1 = at the rear. sweep = how far the outer side trails."""
    xa1, xb1 = xa if xa1 is None else xa1, xb if xb1 is None else xb1
    tail = y1 + (y0 - y1) * .3
    corners = [(xa, y0), (xb, y0 - sweep), (xb1, tail - sweep), ((xa1 + xb1) / 2, y1 - sweep / 2), (xa1, tail)]
    lifts = [lift * .3, lift * .3, lift, lift * 1.05, lift]
    cx = sum(c[0] for c in corners) / 5
    cy = sum(c[1] for c in corners) / 5
    top = [(x + (cx - x) * .12, y + (cy - y) * .12) for x, y in corners]
    loft(bm, color, [[(x, y, z_of(x, y) - sink) for x, y in corners],
                     [(x, y, z_of(x, y) + h) for (x, y), h in zip(top, lifts)]], col,
         lambda r, i: RED if i in (2, 3) else None)      # worn bare metal along the lifted rear edge


def drum(bm, color, x, z, y0, y1, r, n=10, col=RED):
    """A closed nozzle running aft from y0 (inside the body) to y1: ribbed casing, red band, lip, sunk throat."""
    L = y0 - y1
    st = [(0, .75), (L * .15, .88), (L * .4, .88), (L * .4 + .08, 1.0), (L * .58, 1.0), (L * .58 + .08, .86),
          (L * .84, .9), (L * .88, 1.1), (L, 1.1), (L, .8), (L - min(r, L * .35), .55)]
    rings = [[(x + r * k * math.cos(a), y0 - t, z + r * k * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for t, k in st]
    inner = len(st) - 2
    loft(bm, color, rings, col, lambda s, i: BLUE if s == inner else (GREEN if s == 3 else None), cap1=BLUE)


def barbette(bm, color, x, y, z, size, depth):
    """The raised drum under a turret: a rust-red collar (contrast under the grey gun house), flat top at z."""
    r = GUNS[size][0]
    def ring(k, h):
        return [(x + r * k * math.cos(a), y + r * k * math.sin(a), z + h) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.15, -depth), ring(1.3, -.22), ring(1.12, 0)], RED, lambda s, i: GREEN if s == 1 else None,
         cap1=RED)


def gunport(bm, color, x, y0, y1, z, size):
    """Flush fixed socket: an octagonal armoured sleeve from y0 (in the body) to the face at y1 with a lip collar;
    the gun's breech hides behind the face."""
    r = .52 * GUNS[size][4] + .08
    st = [(y0, 1.0), (y1 - .55 * r, 1.0), (y1 - .5 * r, 1.18), (y1 - .08, 1.18), (y1, 1.0)]
    loft(bm, color, [[(x + r * k * math.cos(a), y, z + r * k * math.sin(a))
                      for a in (math.pi / 8 + i * math.tau / 8 for i in range(8))] for y, k in st], RED,
         lambda s, i: GREEN if s == 2 else None)


def surf_of(stations):
    """stations = (y, half beam, deck height). Returns at(y) and surf(x, y), the height of the upper hull."""
    def at(y):
        if y <= stations[0][0]:
            return stations[0][1], stations[0][2]
        for (ya, wa, ta), (yb, wb, tb) in zip(stations, stations[1:]):
            if y <= yb:
                k = (y - ya) / (yb - ya)
                return wa + (wb - wa) * k, ta + (tb - ta) * k
        return stations[-1][1], stations[-1][2]

    def surf(x, y):
        w, T = at(y)
        x, w = abs(x), max(w, .1)
        pts = [(0, T), (.35 * w, T), (.75 * w, T - .14 * w), (w, T - .4 * w)]
        for (xa, za), (xb, zb) in zip(pts, pts[1:]):
            if x <= xb or xb == w:
                return za + (zb - za) * max(0, x - xa) / (xb - xa)
    return at, surf


def hull_ring(y, w, T, keel, ch):
    """Cross section: deck with a centre channel (half width ch), two slopes, chine, belly."""
    right = [(ch, T), (max(.35 * w, ch * 1.05), T), (.75 * w, T - .14 * w), (w, T - .4 * w), (.85 * w, -.5 * keel),
             (.45 * w, -keel)]
    return [(x, y, z) for x, z in right] + [(-x, y, z) for x, z in right[::-1]]


# ── turrets ──────────────────────────────────────────────────────────────────
def turret_mesh(size, material):
    """Steppe gun house: ring, faceted grey body, mantlet, one collar, two curved horns beside the gun, one
    lamella on the back and each side. Front is +Y; the gun is the weapon model on the empty."""
    R, gz, f, H, k = GUNS[size]
    br = .4 * k                                   # half width of the weapon's breech
    wf = br + .14
    bm, color = new_bm()
    def ring(r, z):
        return [(R * r * math.cos(a), R * r * math.sin(a), z) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.0, 0), ring(1.0, .2), ring(.9, .32)], RED)
    W = max(R * .85, wf + .15)
    loft(bm, color, [octo(.2, W, -R * .95, f - .45, R * .38), octo(H * .6, W * .95, -R * .9, f - .6, R * .38),
                     octo(H, W * .62, -R * .62, f - 1.05 * k, R * .26)], RED)
    z0, z1 = max(.2, gz - br - .12), gz + br + .12
    def slab(y, i):
        return [(-wf + i, y, z0 + i), (wf - i, y, z0 + i), (wf - i, y, z1 - i), (-wf + i, y, z1 - i)]
    loft(bm, color, [slab(f - .9, 0), slab(f - .12, 0), slab(f, .12)], RED)
    loft(bm, color, [[(r * math.cos(a), y, gz + r * math.sin(a)) for a in (i * math.tau / 8 for i in range(8))]
                     for y, r in ((f - .1, br * .95), (f + .12 * k, br * .95), (f + .18 * k, br * .72))], GREEN)
    # horns beside the gun
    r0 = .2 * k
    for s in (1, -1):
        pts = [(wf - .12, f - .9, gz), (wf + .32 * k, f - .2, gz + .1 * k), (wf + .38 * k, f + .55 * k, gz + .35 * k),
               (wf + .12 * k, f + 1.0 * k, gz + .85 * k)]
        tube(bm, color, [(s * x, y, z) for x, y, z in pts], [r0, r0 * .85, r0 * .55, .03], 4, GREEN)
    # a single roof lamella, narrow, so the gun house stays grey
    scale(bm, color, -R * .22, R * .22, f - 1.1 * k, -R * .95, lambda x, y: H, GREEN, .12 * k, sink=.2)
    return mesh_of("turret_" + size, bm, material)


# ── Blender objects and ship.tres ────────────────────────────────────────────
def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, material, mirror=False):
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
    """spec: display, class_type, role, core, description, scale, order (kit slot categories, pairs without _l/_r),
    size (part scale), pairs, make {part: fn}, seat {part: hull position (right side)}, mounts {part: [(id, kind, size, x, y, z, yaw)]},
    parts {part: (hp, mass, power, price, stats, module slots)}, base_stats, arcs {id: degrees}."""
    out = os.path.abspath(os.path.dirname(__file__) + f"/../../../content/ships/{cid}") + "/"
    pairs, mounts = spec["pairs"], spec["mounts"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    material = bpy.data.materials.new("steppe_vertex_colour")
    material.use_nodes = True
    attr = material.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    material.node_tree.links.new(attr.outputs["Color"], material.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    k_ = spec.get("size", 1.0)   # hull and parts only; turrets keep their gun size
    sizes = {m[2] for ms in mounts.values() for m in ms if m[1] == "turret"}
    turrets = {s: turret_mesh(s, material) for s in sorted(sizes)}

    for part in spec["order"]:
        for side in ("R", "L") if part in pairs else ("",):
            name = f"{part}_{side}_A01" if side else f"{part}_A01"
            bm, color = new_bm()
            spec["make"][part](bm, color)
            for v in bm.verts:
                v.co *= k_
            ob = link(name, mesh_of(name, bm, material, side == "L"))
            if part == "hull":
                for child, (x, y, z) in spec["seat"].items():
                    for mark, sx in ((child + "_r", 1), (child + "_l", -1)) if child in pairs else ((child, 1),):
                        link(f"Mount_{mark}__{name}", None, ob, (sx * x * k_, y * k_, z * k_))
            else:
                link(f"Mount_hull__{name}", None, ob)
            sgn = -1 if side == "L" else 1
            for mid, kind, size, x, y, z, yaw in mounts.get(part, []):
                mid = mid.format(s=side.lower())
                x, y, z, yaw = x * sgn * k_, y * k_, z * k_, yaw * sgn
                R, gz, f, H, k = GUNS[size]
                if kind == "turret":
                    t = link(f"turret_{mid}__{name}", turrets[size], ob, (x, y, z - 0.03), math.radians(yaw))
                    link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, t, (0, f - .4 * k - .04, gz))
                else:     # (x, y, z) = the port face; the breech ends behind it
                    link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, (x, y - .3 * k, z))
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out + "kit.blend")

    stats, weapons, total_power = {}, {}, 0
    for part, (hp, mass, power, price, extra, slots) in spec["parts"].items():
        for side in ("L_", "R_") if part in pairs else ("",):
            e = {"kind": "raider", "tier": 1, "hp": hp, "mass": mass, "power_draw": power,
                 "price": price // 2 if side else price, **extra}
            if slots and side != "R_":
                e["module_slots"] = slots
            if part in mounts:
                e["hardpoints"] = {m[0].format(s=side[:1].lower()): m[2] for m in mounts[part]}
                weapons.update({g: WEAPON[z] for g, z in e["hardpoints"].items()})
            total_power += power
            stats[f"{part}_{side}A01"] = e
    type_of = {"full": "full_turret", "partial": "partial_turret", "fixed": "fixed"}
    types = {w: next(type_of[t] for t in w.split("_") if t in type_of) for w in weapons}
    kit_slots = [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"} if p in pairs else {p: p + "_%s"},
                  "ids": ["A01"]} for p in spec["order"]]
    joins = [[c, "hull", "Mount_" + c, "Mount_hull"] for s in kit_slots for c in s["parts"] if c != "hull"]
    data = {"base_stats": spec["base_stats"], "part_stats": omf_parts(stats)}
    tail = {
        "hardpoint_types": types,
        "turret_arcs": {w: spec["arcs"][w] for w, t in types.items() if t.endswith("turret")},
        "default_loadout": {"weapons": weapons, "fire_groups": {w: [1] for w in weapons},
                            "core": spec["core"], "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "slots": kit_slots, "joins": joins, "centre": True},
        "variants": {cid + "_a": {"display_name": spec["display"], "rarity": "uncommon",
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
    dg = bpy.context.evaluated_depsgraph_get()
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]
    print("BUILT", cid, "tris", tris, "power", total_power, "price", price, "(parts at origin)")


# ── hull: a needle longship with a spine channel ─────────────────────────────
# (y, half beam, deck height)
HS = [(-4.5, 1.9, .9), (-2.0, 2.3, 1.0), (1.0, 2.15, 1.0), (3.5, 1.7, .9), (5.6, 1.25, .75), (6.6, .85, .5)]
at, surf = surf_of(HS)


def hull(bm, color):
    seg, caps = loft(bm, color, [hull_ring(y, w, T, min(1.2, w * .7), min(.55, w * .5)) for y, w, T in HS], RED)
    # exposed bracing: sunk panels on the lower flanks
    for k in (3, 7):
        recess(bm, color, [seg[r, k] for r in range(4)], .2, .22, RED, GREEN)
    # spine channel: sunk centre deck (the top segment between the two halves)
    recess(bm, color, [seg[r, 11] for r in range(5)], .12, .25, RED)
    # lamellae: three large plates a side, aligned in rows; the bow stays bare grey
    for y in (5.0, 1.9, -1.2):
        y1 = y - 3.3
        for s in (1, -1):
            wf, wa = at(y)[0], at(y1)[0]
            scale(bm, color, s * .62, s * .98 * wf, y, y1, surf, GREEN, .3, s * .62, s * .98 * wa, sink=.3)
    # flush gun ports on the bow cheeks
    for s in (1, -1):
        gunport(bm, color, s * 1.45, 2.6, 5.5, -.15, "small")
        tube(bm, color, [(s * .6, 3.8, -.35), (s * 1.45, 3.8, -.15)], .3, 6)   # its root into the hull


# ── forked prow on three thick ribs (right side; origin on the hull flank) ──
RIB_SEAT = (2.0, 0.0, -.2)


def ribs(bm, color):
    def rel(p):
        return tuple(a - b for a, b in zip(p, RIB_SEAT))
    # the prong: out of the flank, then straight ahead past the bow, the tip flared outward (an open fork)
    rail = [(1.6, -2.6, -.3), (3.2, -.4, -.25), (3.2, 3.0, -.2), (3.2, 6.0, -.2), (3.0, 9.0, -.15), (3.25, 11.8, 0)]
    tube(bm, color, [rel(p) for p in rail], [.55, .65, .65, .65, .55, .12], 6, RED,
         lambda s, i: GREEN if s == 2 else None)
    # three thick ribs, evenly spaced, under the gun line
    for y in (0.0, 3.0, 6.0):
        w = at(y)[0]
        path = [(w * .5, y, -.75), ((w + 3.2) / 2, y, -1.1), (3.2, y, -.25)]
        tube(bm, color, [rel(p) for p in path], .42, 6, GREEN)


# ── dorsal deck house (origin on the hull deck) ──────────────────────────────
DORSAL_SEAT = (0.0, -1.2, 1.0)


def dorsal(bm, color):
    seg, _ = loft(bm, color, [octo(-.5, 1.45, -2.4, 2.3, .7), octo(.35, 1.35, -2.3, 2.0, .65),
                              octo(.95, 1.05, -2.0, 1.3, .45), octo(1.45, 1.0, -1.6, 1.0, .4)], RED)
    recess(bm, color, [seg[1, k] for k in (0, 1, 2, 3, 4)], .09, .12, YELLOW, RED)
    barbette(bm, color, 0, -.1, 1.75, "small", .6)
    for s in (1, -1):      # swept lamellae off the deck house flanks
        scale(bm, color, s * 1.0, s * 2.0, 1.0, -2.6, lambda x, y: .75 - (abs(x) - 1) * .45, GREEN, .25, sink=.6,
              sweep=.9)


# ── engine (origin on the hull stern, runs aft) ──────────────────────────────
def engine(bm, color):
    front = hull_ring(.15, 1.9, .9, 1.2, .55)
    loft(bm, color, [front, [(x, -1.6, z) for x, _, z in front], [(x * .8, -3.0, z * .8) for x, _, z in front]], RED)
    # a ring at the centre, a flat wide slot on each outboard boom
    from pirate_steppe_nozzles import port, ring
    ring(bm, color, 0.0, -.05, -2.4, -4.9, 1.05)
    for s in (1, -1):
        port(bm, color, s * 3.25, 0.0, .1, -5.5, 1.55, 1.55, .72)
        # exposed bracing from the stern block to the outboard drive
        for y in (-.5, -2.5):
            tube(bm, color, [(s * 1.3, y, .25), (s * 2.6, y - .2, .25)], .26, 4)
        tube(bm, color, [(s * 1.3, -.5, .25), (s * 2.6, -2.7, .25)], .18, 4, GREEN)
        # one armour plate over each drive
        scale(bm, color, s * 2.05, s * 3.95, .5, -3.3, lambda x, yy: 1.2 - abs(abs(x) - 3.0) * .35, GREEN, .28,
              sink=.45)
        # raked horn fin, the drive's blade
        rings = []
        for x, k in ((-.14, 0), (0, 1), (.14, 0)):
            pts = [(-1.6, .6), (-3.8, .65), (-5.9, 3.0), (-4.5, 2.9)]
            c = (-3.6, 1.7)
            rings.append([(s * 3.0 + x, y if k else c[0] + (y - c[0]) * .93, z if k else c[1] + (z - c[1]) * .85)
                          for y, z in pts])
        loft(bm, color, rings, GREEN)


VANGUARD = {
    "display": "Vanguard", "class_type": "fighter", "role": "screen", "core": "core_civic_small", "scale": 1.0,
    "description": "Steppe Horde scout raider built from the kit (hull, engine, bow ribs, dorsal deck). Numbers from assets/blender/shipgen/pirate_steppe_vanguard.py.",
    "order": ("hull", "engine", "ribs", "dorsal"), "pairs": ("ribs",),
    "make": {"hull": hull, "engine": engine, "ribs": ribs, "dorsal": dorsal},
    "seat": {"engine": (0, -4.45, 0), "ribs": RIB_SEAT, "dorsal": DORSAL_SEAT},
    "mounts": {"hull": [("hull_fixed_1", "socket", "small", -1.45, 5.5, -.15, 0),
                        ("hull_fixed_2", "socket", "small", 1.45, 5.5, -.15, 0)],
               "dorsal": [("dorsal_full", "turret", "small", 0, -.1, 1.75, 0)]},
    "arcs": {"dorsal_full": 360},
    "parts": {
        "hull": (90, 600, 3, 4200, {"cargo_volume": 10}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo")]),
        "engine": (50, 300, 10, 3600, {"thruster_force": 50000, "max_torque": 6000}, [slot("engine_boost", "boost")]),
        "ribs": (30, 120, 0, 1200, {}, []),
        "dorsal": (30, 130, 3, 2200, {"power_capacity": 20}, [slot("dorsal_sensor", "sensor")]),
    },
    "base_stats": {"cargo_volume": 10, "hp": 60, "mass": 350, "max_speed": 370, "linear_drag": 0.25,
                   "angular_drag": 0.7, "steering_brake": 0.9, "alignment_drag_base": 0.35, "thruster_force": 135000,
                   "torque_thrust_ratio": 0.32, "gyration_radius": 2.0, "max_torque": 18000, "power_capacity": 160,
                   "power_regen": 40},
}

if __name__ == "__main__":
    build("steppe_vanguard", VANGUARD)
