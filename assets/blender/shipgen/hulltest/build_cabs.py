"""Cab parts A-D for the test hull's cockpit opening. +Y forward, +Z up, metres.
Built in hull coordinates on the sloped deck, then moved so the origin is Mount_cab.
Roles (approved 2026-12-29): A exploration (sensor range), B combat (hull), C trade and hauling (cargo),
D transport (crew).
Run: Blender -b --python build_cabs.py
"""
import math, os
import bpy, bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PX = 75.25
Y = lambda x: (800 - x) / PX            # drawing pixels, as in build_hull.py
Z = lambda y: (250 - y) / PX
LIFT = .2                              # the cabs ride this high over the deck, clear of the nose slot
MOUNT = Vector((0, Y(225), Z(185) - LIFT))     # Mount_cab in build_hull.py, seen from the part
FOOT = .45                              # depth of the foot under the deck (the cockpit floor is lower)

# the deck around the opening: (drawing x, half width covering the rim, deck height)
DECK = [(66, .70, .15), (80, .80, .22), (230, 1.26, .86), (345, 1.43, 1.40), (410, 1.40, 1.40)]   # flat aft, into the step

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for name, col in (("secondary", (.34, .38, .46, 1)), ("glow", (1.0, .78, .3, 1))):
    m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)


def deck(x):
    for (a, wa, za), (b, wb, zb) in zip(DECK, DECK[1:]):
        if x <= b:
            t = (x - a) / (b - a)
            return wa + (wb - wa) * t, za + (zb - za) * t


def cab(pid, sections, glass, pucks=(), shoulder_z=.6):
    """sections = [(drawing x, height over the deck, top width, shoulder width)] as parts of the deck width.
    glass = [(frame width, [(segment, edge), ...])]: each entry is one window. Edges 1 and 5 are the lower
    sides, 2 and 4 the upper chamfers, 3 the top. pucks = [(drawing x, height, radius)]: sensor domes.
    Colour codes (system-shipgen.md): windows glow, the rest secondary."""
    bm = bmesh.new()
    rings = []
    for x, h, top, shoulder in sections:
        w, z = deck(x)
        rings.append([bm.verts.new(Vector((px, Y(x), z + pz)) - MOUNT)
                      for px, pz in ((-w * .95, -FOOT), (-w, .02), (-w * shoulder, h * shoulder_z), (-w * top, h),
                                     (w * top, h), (w * shoulder, h * shoulder_z), (w, .02), (w * .95, -FOOT))])
    faces = {(s, e): bm.faces.new((a[e], a[(e + 1) % 8], b[(e + 1) % 8], b[e]))
             for s, (a, b) in enumerate(zip(rings, rings[1:])) for e in range(8)}
    bm.faces.new(rings[0]); bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for frame, keys in glass:
        panes = [faces[k] for k in keys]
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=panes, thickness=frame, depth=-.04, use_even_offset=True)
        for f in panes:
            f.material_index = 1
    for x, h, r in pucks:
        z = deck(x)[1] + h
        layers = [[bm.verts.new(Vector((r * k * math.cos((i + .5) * math.pi / 4), Y(x) + r * k * math.sin((i + .5) * math.pi / 4),
                                        z + dz)) - MOUNT) for i in range(8)] for k, dz in ((1, -.15), (1, .12), (.6, .28))]
        new = [bm.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i])) for a, b in zip(layers, layers[1:]) for i in range(8)]
        new += [bm.faces.new(layers[0]), bm.faces.new(list(reversed(layers[-1])))]
        bmesh.ops.recalc_face_normals(bm, faces=new)
    me = bpy.data.meshes.new(pid); bm.to_mesh(me); bm.free()
    for m in mats:
        me.materials.append(m)
    col = me.color_attributes.new("Attribute", "FLOAT_COLOR", "CORNER")      # green secondary, yellow glow
    for poly in me.polygons:
        for i in poly.loop_indices:
            col.data[i].color = (1, 1, 0, 1) if poly.material_index == 1 else (0, 1, 0, 1)
    ob = bpy.data.objects.new("Cab_" + pid, me); bpy.context.collection.objects.link(ob)
    e = bpy.data.objects.new("Mount_cab__" + pid, None); bpy.context.collection.objects.link(e); e.parent = ob


# Every cab runs aft to x 405, into the roof step, so no notch shows behind its windows.
# A exploration: long panes between wide fore-aft pillars, and a sensor dome behind them
cab("A", [(66, .05, .5, .85), (110, .28, .45, .85), (170, .55, .42, .82), (250, .68, .45, .82), (345, .50, .55, .86),
          (405, .50, .55, .86)],
    [(.14, [(s, e) for s in (1, 2, 3)]) for e in (2, 3, 4)], pucks=[(318, .55, .42)])
# B combat: armoured and closed, with a flat roof, a visor at the front and a slit each side
COMBAT = [(66, .08, .7, .9), (120, .26, .7, .9), (175, .36, .68, .9), (200, .86, .62, .9), (345, .52, .72, .92),
          (405, .52, .72, .92)]
cab("B", COMBAT, [(.09, [k]) for k in ((2, 3), (3, 2), (3, 4))])
# C trade and hauling: flat foredeck, then a tall cabin with a windscreen, pillar windows and long side windows
cab("C", [(66, .06, .8, .92), (184, .14, .8, .92), (232, .90, .55, .78), (345, .84, .60, .80), (405, .84, .60, .80)],
    [(.09, [(1, 3)]), (.04, [(1, 2)]), (.04, [(1, 4)]), (.08, [(2, 2)]), (.08, [(2, 4)])])
# D transport: the combat shape with deeper, wider windows and a roof window for the passengers
cab("D", COMBAT, [(.05, [(2, 3)]), (.05, [(3, 2)]), (.05, [(3, 4)]), (.14, [(3, 3)])], shoulder_z=.25)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "cabs.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "cabs.glb"), export_vertex_color="ACTIVE")
