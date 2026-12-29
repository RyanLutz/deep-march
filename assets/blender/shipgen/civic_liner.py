"""Civic heavy liner (traffic ship; numbers are placeholders from the Sovereign): an exact copy of journal/civic_liner_views.jpg (user, 2026-12-28).
Writes content/ships/civic_liner/{kit.blend,ship.tres}. Parts: hull, deck, engine, pod_l/r. Shape A, tier 1 only.
    Blender -b --python civic_liner.py
Sizes are read from the drawing's pixels (15.6 px = 1 m): Y from the top view, Z from the side view."""
import json, math, os
import bpy, bmesh
from mathutils import Vector

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_liner") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
DECK_Z = 5.6                                  # deck seat: the upper body roof
Y = lambda px: (410 - px) / 15.6
AFT = Y(675)                                  # engine seat: the hull's aft face


def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def loft(bm, color, rings, painter=lambda s, i: RED, cap0=RED, cap1=RED):
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg = len(vs[0]), {}
    for s in range(len(vs) - 1):
        for i in range(n):
            a, b = vs[s], vs[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], painter(s, i))
    caps = bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])
    paint(color, [caps[0]], cap0)
    paint(color, [caps[1]], cap1)
    bmesh.ops.recalc_face_normals(bm, faces=list(seg.values()) + list(caps))
    return seg, caps


def pane(bm, color, faces, col=YELLOW, frame=0.14, depth=0.12):
    """Inset each face and sink it: a window or an intake."""
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=frame, depth=-depth, use_even_offset=True)
    paint(color, faces, col)


def oval(cx, cz, y, rx, rz, n=12):
    return [(cx + rx * math.cos(a), y, cz + rz * math.sin(a)) for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))]


def tube(bm, color, stations, n=12, **kw):
    """stations = (y, cx, cz, rx, rz)."""
    return loft(bm, color, [oval(x, z, y, rx, rz, n) for y, x, z, rx, rz in stations], **kw)


def slab(bm, color, pts, half, col=RED):
    """A thin plate from a 3D outline; half = the offset vector to each face. The outer faces are pulled in 6 %."""
    pts, half = [Vector(p) for p in pts], Vector(half)
    mid = sum(pts, Vector()) / len(pts)
    seg, caps = loft(bm, color, [[mid + (p - mid) * k + half * w for p in pts] for w, k in ((-1, .94), (0, 1), (1, .94))],
                     painter=lambda s, i: col, cap0=col, cap1=col)
    for f in list(seg.values()) + list(caps):
        f.material_index = 1                          # marks a flat plate: part() keeps its edges hard


def nozzle(bm, color, x, z, y0, y1, r):
    """Thin neck at y0, a collar, then a bell that narrows aft to y1. Stepped rings inside; BLUE flat floor."""
    st = [(y0, .78), (y0 - .4, .78), (y0 - .4, .96), (y0 - .6, 1.0), (y0 - .75, .97), (y1 + .2, .84), (y1, .81),
          (y1, .66), (y1 + .3, .58), (y1 + .3, .46), (y1 + .65, .4)]
    tube(bm, color, [(y, x, z, r * k, r * k) for y, k in st], n=10, painter=lambda s, i: GREEN, cap0=RED, cap1=BLUE)


# ── hull: two bodies, one on the other ───────────────────────────────────────
# Each body is a stack of flat plan outlines, so a window row runs round the nose without a break.
PX = (270, 325, 365, 382, 420, 440, 500, 600, 675)          # straight-side stations
TAPER = (1.0, .98, .93, .91, .89, .89, .91, .93, .89)       # width factor at each
# level: (z, nose tip px, half width, px where the nose arc reaches full width)
LOWER = [(-3.5, 205, 2.6, 265), (-2.75, 150, 4.2, 262), (-1.6, 92, 5.1, 258), (-.1, 58, 5.45, 255), (.5, 55, 5.5, 255),
         (1.15, 66, 5.45, 255), (2.1, 90, 5.2, 255), (2.75, 112, 4.6, 255), (3.15, 134, 3.7, 255)]
UPPER = [(3.05, 142, 3.5, 235), (3.5, 133, 4.25, 235), (3.7, 138, 4.3, 235), (4.45, 161, 3.9, 240),
         (4.95, 180, 3.3, 250), (5.6, 218, 2.5, 265)]


def body(bm, color, levels, angles, painter):
    """angles = right half of the nose arc in degrees from dead ahead; the first pane straddles the centre."""
    ts = [math.radians(a) for a in [-v for v in angles[::-1]] + list(angles)]
    rings = []
    for z, nose, w, sh in levels:
        arc = [(w * math.sin(t), Y(sh - (sh - nose) * math.cos(t)), z) for t in ts]
        side = [(w * k, Y(px), z) for px, k in zip(PX, TAPER)]
        rings.append(arc + side + [(-x, y, z) for x, y, z in side[::-1]])
    seg, _ = loft(bm, color, rings, painter=painter)
    n, arcs = len(rings[0]), len(ts)
    nose_faces = lambda r, panes: [seg[r, i] for i in range(arcs // 2 - panes, arcs // 2 + panes - 1)]
    sides = lambda r, j: [seg[r, arcs - 1 + j], seg[r, n - 1 - j]]      # the bay that ends at PX[j]
    return nose_faces, sides


def hull(bm, color):
    nose, side = body(bm, color, LOWER, (6, 18, 30, 41, 52, 62, 76, 90),
                      lambda s, i: GREEN if s < 3 else RED)              # dark belly
    pane(bm, color, nose(5, 6), frame=.11)                              # lower window band
    pane(bm, color, [f for j in (2, 4, 6) for f in side(5, j)], frame=.18)
    pane(bm, color, side(2, 3) + side(3, 3) + side(4, 3) , GREEN, .08, .35)   # door
    nose, side = body(bm, color, UPPER, (8, 22, 37, 52, 66, 80, 90),
                      lambda s, i: GREEN if s == 0 else RED)             # dark joint line
    pane(bm, color, nose(2, 6), frame=.1)                               # upper window band
    pane(bm, color, [f for j in (2, 4, 6) for f in side(2, j)], frame=.2)     # second row of side windows
    for s in (1, -1):
        tube(bm, color, [(Y(185), s * 5.2, .75, .1, .1), (Y(205), s * 5.45, .75, .7, .75), (Y(285), s * 5.45, .75, .75, .8),
                         (Y(312), s * 5.2, .75, .1, .1)])         # nose blister
        a, b = Y(372), Y(412)                                     # open door step
        slab(bm, color, [(s * 3.6, a, -2.6), (s * 7.0, a, -3.0), (s * 7.0, b, -3.0), (s * 3.6, b, -2.6)], (0, 0, .18), GREEN)


# ── deck (origin on the hull roof) ───────────────────────────────────────────
# (px, half width, height above the seat)
DECK = [(215, .5, .1), (245, 2.0, .45), (350, 1.7, .5), (430, 1.9, .7), (475, 2.4, 2.2), (520, 2.7, 2.75),
        (625, 2.6, 2.55), (660, 2.2, 1.8), (675, 2.0, 1.1), (700, 1.6, .45, -1.4)]


def deck(bm, color):
    rings = []
    for px, w, h, *drop in DECK:
        base = drop[0] if drop else 0.0
        r = [(.35 * w, h), (.78 * w, h * .9), (w, h * .45), (w * 1.05, -.3)]
        rings.append([(x, Y(px), base + z) for x, z in r] + [(-x, Y(px), base + z) for x, z in r[::-1]])
    seg, _ = loft(bm, color, rings, painter=lambda s, i: GREEN if i in (1, 5) and s >= 3 else RED)
    pane(bm, color, [seg[r, k] for r in (5,) for k in (2, 4)], frame=.25)
    tube(bm, color, [(Y(535), 0, 2.7, .25, .2), (Y(548), 0, 2.85, .65, .55), (Y(568), 0, 2.7, .35, .25)])   # dome
    slab(bm, color, [(0, Y(615), 2.3), (0, Y(690), 5.3), (0, Y(718), 5.3), (0, Y(692), -.8), (0, Y(640), 1.2)], (.2, 0, 0))


# ── engine (origin on the hull aft face) ─────────────────────────────────────
def engine(bm, color):
    # first ring = the hull's aft outline, so the seam lines up; second ring = the stern's own outline
    front = [(w * TAPER[-1], z) for z, w in [l[::2] for l in LOWER + UPPER]]     # 9 lower + 6 upper, waist included
    back = [(1.5, -1.85), (2.9, -1.85), (4.2, -1.3), (4.75, 0), (4.75, .2), (4.75, .4), (4.2, 1.7), (2.9, 2.25),
            (3.3, 2.35), (3.3, 2.6), (3.3, 3.0), (3.3, 3.4), (3.0, 3.75), (2.6, 4.0), (2.1, 4.1)]       # low vent house
    rings = [[(x, y, z) for x, z in r] + [(-x, y, z) for x, z in r[::-1]] for y, r in ((0, front), (-1.2, back), (-2.0, back))]
    n = len(rings[0])                                # segment i and its mirror n - 2 - i; one skin from hull to vent
    loft(bm, color, rings, painter=lambda s, i: GREEN if min(i, n - 2 - i) % (n - 1) in (0, 1, 2) or i == n - 1 else RED)
    def skirt(y, w, h):                                                   # rounded box round the nozzles
        r = h - .2
        return [(cx + r * math.cos(a), y, .2 + cz + r * math.sin(a))
                for cx, cz, q in ((w - r, .2, 0), (r - w, .2, 1), (r - w, -.2, 2), (w - r, -.2, 3))
                for a in ((q + i / 2) * math.pi / 2 for i in range(3))]
    loft(bm, color, [skirt(-1.2, 4.75, 2.05), skirt(-1.95, 4.75, 2.05)])             # base behind the skirt
    loft(bm, color, [skirt(-1.9, 4.75, 2.05), skirt(-3.9, 4.75, 2.05), skirt(-3.9, 4.45, 1.75), skirt(-2.2, 4.45, 1.75)],
         painter=lambda s, i: RED if s < 2 else GREEN, cap1=GREEN)
    frame = [(-3.3, 2.3), (3.3, 2.3), (3.3, 3.4), (3.0, 3.75), (2.6, 4.0), (-2.6, 4.0), (-3.0, 3.75), (-3.3, 3.4)]
    _, caps = loft(bm, color, [[(x, y, z) for x, z in frame] for y in (-1.95, -2.35)])          # the vent: the whole back face
    pane(bm, color, [caps[1]], GREEN, .22, .3)
    for z in (2.9, 3.4):                                                                       # louvres
        slab(bm, color, [(-2.9, -2.0, z), (2.9, -2.0, z), (2.9, -2.3, z), (-2.9, -2.3, z)], (0, 0, .09))
    for x in (-2.95, 0, 2.95):
        nozzle(bm, color, x, .2, -2.2, -4.9, 1.42)


# ── pod (right side; origin on the hull side) ────────────────────────────────
def pod(bm, color):
    """Nacelle with its arm, wing and canted fin. Built in ship space, then moved to the seat (5.0, -10, 0)."""
    cx = 7.5
    seg, caps = tube(bm, color, [(Y(510), cx, .3, 1.75, 2.9), (Y(540), cx, .3, 1.95, 3.0), (Y(640), cx, .3, 1.9, 2.6),
                                 (Y(690), cx, .3, 1.45, 1.7)], n=16)
    bm.normal_update()
    res = bmesh.ops.inset_individual(bm, faces=[caps[0]], thickness=.3, depth=0.0, use_even_offset=True)
    pane(bm, color, [caps[0]], GREEN, .1, .8)                     # tall intake
    nozzle(bm, color, cx, .3, Y(688), Y(732), 1.65)
    st = [(Y(505), 4.2, 7.4, 2.9, 3.9), (Y(560), 4.0, 7.9, 2.2, 3.9), (Y(640), 4.0, 8.0, 1.2, 3.8),
          (Y(690), 4.0, 7.9, .8, 2.8)]                             # shoulder: (y, x in, x out, z low, z high)
    loft(bm, color, [[(i, y, lo), (i, y, hi), ((i + o) / 2 + .5, y, hi), (o, y, hi - .7), (o, y, lo), ((i + o) / 2, y, lo + .2)]
                     for y, i, o, lo, hi in st])
    slab(bm, color, [(8.8, Y(515), .1), (10.2, Y(560), 0), (12.4, Y(612), -.5), (12.4, Y(662), -.5), (9.0, Y(652), 0)],
         (0, 0, .22))                                             # wing
    slab(bm, color, [(7.3, Y(618), 2.7), (9.0, Y(690), 8.0), (9.0, Y(725), 8.0), (7.6, Y(705), 2.3)], (.18, 0, -.06))
    slab(bm, color, [(7.4, Y(640), -1.6), (9.0, Y(685), -4.2), (9.0, Y(710), -4.2), (7.6, Y(700), -1.4)], (.14, 0, .05))


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
MATERIAL = bpy.data.materials.new("civic_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def part(name, make, origin=(0, 0, 0), mirror=False):
    bm, color = new_bm()
    make(bm, color)
    assert all(len(e.link_faces) == 2 for e in bm.edges), name + ": open edges"
    for v in bm.verts:
        v.co -= Vector(origin)
    if mirror:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    plates = {e for e in bm.edges if all(f.material_index for f in e.link_faces)}
    for f in bm.faces:
        f.material_index = 0
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < math.radians(34 if make in (hull, deck) or e in plates else 50)  # 10-sided rounds are 36 and 45
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return link(name, me)


def link(name, data, parent=None, loc=(0, 0, 0)):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    return ob


SEAT = {"deck": (0, 0, DECK_Z), "engine": (0, AFT, 0), "pod_r": (5.0, -10, 0), "pod_l": (-5.0, -10, 0)}
h = part("hull_A01", hull)
for mark, at in SEAT.items():
    link(f"Mount_{mark}__hull_A01", None, h, at)
for name, make, origin, mirror in (("deck_A01", deck, (0, 0, 0), False), ("engine_A01", engine, (0, 0, 0), False),
                                   ("pod_R_A01", pod, (5.0, -10, 0), False), ("pod_L_A01", pod, (5.0, -10, 0), True)):
    link(f"Mount_hull__{name}", None, part(name, make, origin, mirror))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")

# ── ship.tres: placeholder numbers from the Sovereign, no weapons (the drawing has none) ──
src = open(DIR + "../civic_sovereign/ship.tres").read()
get = lambda key: json.loads(next(l for l in src.splitlines() if l.startswith(key + " = ")).split(" = ", 1)[1])
stats = get("part_stats")
picks = {"hull_A01": "hull_B01", "deck_A01": "promenade_B01", "engine_A01": "engine_B01",
         "pod_L_A01": "gallery_L_A01", "pod_R_A01": "gallery_R_A01"}
data = {"base_stats": get("base_stats"),     # no weapons yet, so no hardpoints
        "part_stats": {k: {a: b for a, b in stats[v].items() if a != "hardpoints"} for k, v in picks.items()}}
tail = {"hardpoint_types": {}, "turret_arcs": {},
        "default_loadout": {"weapons": {}, "fire_groups": {}, "core": "core_civic_large",
                            "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend", "centre": True,
                "slots": [{"parts": {p: p + "_%s"}, "ids": ["A01"]} for p in ("hull", "deck", "engine")]
                + [{"parts": {"pod_l": "pod_L_%s", "pod_r": "pod_R_%s"}, "ids": ["A01"]}],
                "joins": [[p, "hull", "Mount_" + p, "Mount_hull"] for p in SEAT]},
        "variants": {"civic_liner_a": {"display_name": "Heavy Liner", "rarity": "uncommon", "kit_id": "kit:A01-A01-A01-A01"}},
        "assets": {}, "effects": {"explosion": {"id": "explosion", "scale": 2.0}, "shield_hit": "shield_ripple"}}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "civic_liner"
display_name = "Heavy Liner"
class_type = "frigate"
size_class = &"frigate"
base_value = 42000
description = "Civic Transit Union heavy liner: two passenger decks and five engines. Unarmed."
{dump(data)}core_size = "large"
{dump(tail)}''')
print("TRIS", sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons))
