"""Nose parts A-D for the test hull, from the user's Gemini sheet, without its flared base plate.
Frame: +Y forward, +Z up, metres. The origin is Mount_nose, on the nose face. Each part forms out from the opening outline; there is no plate or plug.
Roles (approved 2026-12-29): A exploration (sensor dome), B transport (shield deflector),
C trade and hauling (cargo scanner), D combat (two OMF60 fixed hardpoints).
Run: Blender -b --python build_nose.py
"""
import math, os
import bpy, bmesh

HERE = os.path.dirname(os.path.abspath(__file__))

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for name, col in (("hull", (.62, .64, .66, 1)), ("secondary", (.34, .38, .46, 1)), ("dark", (.08, .09, .11, 1))):
    m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)
GREY, LENS, DARK = 0, 1, 2


def shell(bm, rings, mat=GREY, caps=None):
    """A closed shell through rings of points, with its faces turned outward."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    faces = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for a, b in zip(vs, vs[1:]) for i in range(n)]
    ends = [bm.faces.new(vs[0]), bm.faces.new(list(reversed(vs[-1])))]
    bmesh.ops.recalc_face_normals(bm, faces=faces + ends)
    for f in faces + ends:
        f.material_index = mat
    for f, m in zip(ends, caps or (mat, mat)):
        f.material_index = m


def oct_(y, w, h, cut=.3, z=0.0, x=0.0):
    """A chamfered rectangle of half width w and half height h, facing forward."""
    c = min(w, h) * cut * 2
    return [(x + a, y, z + b) for a, b in ((-w + c, h), (w - c, h), (w, h - c), (w, c - h),
                                            (w - c, -h), (c - w, -h), (-w, c - h), (-w, h - c))]


def round_(y, r, n=12):
    return [(r * math.cos((i + .5) * 2 * math.pi / n), y, r * math.sin((i + .5) * 2 * math.pi / n)) for i in range(n)]


# the nose opening, seen from Mount_nose (read from hull_test.blend): 1.70 x 1.20 m
OPENING = [(-.568, .611), (.568, .611), (.85, .317), (.85, -.287), (.55, -.585), (-.55, -.585), (-.85, -.287), (-.85, .317)]


def flare(bm, *ends, caps=None):
    """The part's own body: it starts as the opening outline and forms out to the 8-point rings in `ends`."""
    rings = [[(x, y, z) for x, z in OPENING] for y in (-.28, 0)] + list(ends)
    order = lambda r: sorted(r, key=lambda p: math.atan2(p[2], p[0]))
    shell(bm, [order(r) for r in rings], caps=caps)


def sensor(bm):                 # a camera dome: a ring collar and a dark half sphere
    flare(bm, round_(.26, .66, 8))
    shell(bm, [round_(y, r) for y, r in ((.22, .66), (.52, .66), (.6, .56))])
    shell(bm, [round_(.6 + .52 * math.sin(a), .5 * math.cos(a)) for a in (math.radians(d) for d in (0, 22, 45, 67, 84))], LENS)


def deflector(bm):              # a neck and a shallow dish with an emitter in the middle
    flare(bm, round_(.36, .40, 8))
    shell(bm, [round_(y, r) for y, r in ((.32, .40), (.45, .34), (.6, .42))])
    shell(bm, [round_(y, r) for y, r in ((.6, .42), (1.0, .84), (1.16, .84), (1.16, .72), (.9, .2))])
    shell(bm, [round_(y, r) for y, r in ((.85, .16), (1.12, .13), (1.2, .06))], LENS)


def scanner(bm):                # a wide flat head with a row of lenses in a front slot
    flare(bm, oct_(.45, .82, .48))
    shell(bm, [oct_(.45, .82, .48), oct_(1.25, .98, .32, .25)])
    for x, w in ((-.98, .09), (.98, .09)):                                      # slot ends
        shell(bm, [oct_(y, w * .9, .32, .2, x=x * .92) for y in (1.2, 1.45)])
    for z in (.26, -.26):                                                       # slot roof and floor
        shell(bm, [oct_(y, .98, .07, .2, z) for y in (1.2, 1.45)])
    for x, r in ((-.66, .09), (-.33, .16), (.06, .16), (.45, .16), (.74, .08)):
        shell(bm, [[(x + r * k * math.cos((i + .5) * math.pi / 4), y, r * k * math.sin((i + .5) * math.pi / 4))
                    for i in range(8)] for y, k in ((1.2, 1), (1.34, 1), (1.42, .55))], LENS)


def gun(bm):
    """A flat faceted cone with a chunk cut out of each side. The centre blade stays (0.4 m). Each notch has a
    forward face with a clear 0.6 m square for an OMF60 weapon, 0.1 m inside the outer edge."""
    flare(bm, oct_(.35, .9, .4, .1), oct_(.55, .9, .4, .1))
    shell(bm, [oct_(y, w, h, .2) for y, w, h in ((.55, .2, .4), (1.05, .2, .33), (1.75, .05, .07))])
    for x in (-.5, .5):
        f = bm.faces.new([bm.verts.new((x + a, .555, b)) for a, b in ((-.3, -.3), (-.3, .3), (.3, .3), (.3, -.3))])
        f.normal_update()
        if f.normal.y < 0:
            f.normal_flip()
        f.material_index = LENS


parts = []
for pid, build in (("A", sensor), ("B", deflector), ("C", scanner), ("D", gun)):
    bm = bmesh.new()
    build(bm)
    me = bpy.data.meshes.new(pid); bm.to_mesh(me); bm.free()
    for m in mats:
        me.materials.append(m)
    # colour codes (system-shipgen.md): lenses secondary (green), the rest primary (red)
    col = me.color_attributes.new("Attribute", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        for i in poly.loop_indices:
            col.data[i].color = (0, 1, 0, 1) if poly.material_index == LENS else (1, 0, 0, 1)
    me.color_attributes.render_color_index = me.color_attributes.active_color_index = 0
    ob = bpy.data.objects.new(f"Nose_{pid}", me); bpy.context.collection.objects.link(ob)
    e = bpy.data.objects.new(f"Mount_nose__{pid}", None); bpy.context.collection.objects.link(e); e.parent = ob
    if pid == "D":
        for side, x in (("l", -.5), ("r", .5)):
            hp = bpy.data.objects.new(f"HardpointEmpty_nose_{side}_OMF60__D", None)
            bpy.context.collection.objects.link(hp); hp.parent = ob
            hp.location = (x, .555, 0)
    parts.append(ob)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "nose.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "nose.glb"), export_vertex_color="ACTIVE")
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts})
