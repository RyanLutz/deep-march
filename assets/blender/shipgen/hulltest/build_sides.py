"""Side socket parts A-D for the test hull, from the user's Gemini sheet, without its base plates.
Frame: +X outboard (right side), +Y forward, +Z up, metres. The origin is Mount_side, on the socket floor.
Roles (approved 2026-12-29): A exploration (sensor range, turning), B transport (crew), C trade and
hauling (cargo), D combat (one forward fixed hardpoint a side).
Each part is built for the right side and mirrored for the left (the kit join only moves parts).
Run: Blender -b --python build_sides.py
"""
import math, os
import bpy, bmesh
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
PPM = 65.0       # sheet pixels per metre (my choice: parts in proportion to a 20 m hull)
SIZE = 2.0       # user: 2x the sheet size
GUN_X = 1.25     # outboard line of the sponson hardpoint, before SIZE
FACE = .42       # just under the hull face around the socket, from the origin

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for name, col in (("hull", (.62, .64, .66, 1)), ("dark", (.08, .09, .11, 1)), ("glow", (1.0, .78, .3, 1))):
    m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)
GREY, DARK, GLOW = 0, 1, 2


def shell(bm, rings, caps=(GREY, GREY)):
    """A closed shell through rings of points, with its faces turned outward."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    faces = [bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for a, b in zip(vs, vs[1:]) for i in range(n)]
    ends = [bm.faces.new(vs[0]), bm.faces.new(list(reversed(vs[-1])))]
    for f, m in zip(ends, caps):
        f.material_index = m
    bmesh.ops.recalc_face_normals(bm, faces=faces + ends)


def lathe(bm, x, profile, caps=(GREY, GREY), n=12):
    """n-sided body along Y at outboard distance x. profile = [(forward, radius)]."""
    shell(bm, [[(x + r * math.cos((i + .5) * 2 * math.pi / n), y, r * math.sin((i + .5) * 2 * math.pi / n))
                for i in range(n)] for y, r in profile], caps)


def box(bm, x0, x1, y0, y1, z):
    shell(bm, [[(x, y0, -z), (x, y1, -z), (x, y1, z), (x, y0, z)] for x in (x0, x1)])


def plug(bm):
    """The foot: fills the socket flush, so no dark gap shows around the root."""
    side = [(-.5, 1.46), (.2, 1.46), (FACE, 1.2), (FACE, -1.2), (.2, -1.44), (-.5, -1.44)]
    shell(bm, [[(x, y, z) for x, z in side] for y in (-.93, .93)])


def wing(bm):
    """A swept wing with a sensor pod on the tip."""
    st = [(FACE - .1, 1.22, -1.35, .42), (.92, .85, -1.35, .36), (2.66, -.52, -1.96, .15), (2.88, -.80, -1.87, .09)]
    shell(bm, [[(x, le, 0), (x, le - .35, t), (x, te + .4, t), (x, te, t * .3),
                (x, te, -t * .3), (x, te + .4, -t), (x, le - .35, -t)] for x, le, te, t in st])
    lathe(bm, 2.9, [(-2.05, .08), (-1.8, .17), (-.85, .2), (-.6, .15), (-.45, .06)], (GREY, DARK), 8)


def passenger_pod(bm):
    """A long passenger blister that runs into the lobe. Its nose stops short of the lobe's forward port;
    its tail follows the lobe aft, where the lobe gets narrower."""
    # (forward, outboard, half height), before SIZE. y = 1.0 is the port limit.
    st = [(-2.72, -.02, .28), (-2.15, .64, .48), (-1.55, .98, .66), (-.9, 1.14, .74), (.4, 1.14, .74),
          (.75, .92, .60), (1.0, .46, .40)]
    rings = []
    for y, out, h in st:
        inner = min(FACE - .2, out - .3)     # stays inside the hull where the lobe narrows
        mid = inner + (out - inner) * .72
        rings.append([(inner, y, h), (mid, y, h * .92), (out, y, h * .5), (out, y, -h * .5), (mid, y, -h * .92),
                      (inner, y, -h)])
    shell(bm, rings)
    # windows: long raked lozenges on the flat outer face
    outline = ((-.19, -.04), (-.12, -.11), (.14, -.11), (.19, .04), (.12, .11), (-.14, .11))
    for yc in (-.66, -.21, .24):
        n = len(bm.faces)
        shell(bm, [[(x, yc + y + z * .7, z + .04) for y, z in outline] for x in (1.10, 1.165)])
        bm.faces.ensure_lookup_table()
        for face in bm.faces[n:]:
            face.material_index = GLOW


def tank(bm):
    f = lambda px: (839.5 - px) / PPM
    box(bm, FACE - .1, .9, -1.1, 1.1, .55)
    lathe(bm, 1.5, [(f(735), .55), (f(750), .86), (f(773), 1.0), (f(907), 1.0), (f(930), .86), (f(945), .55)])
    for a, b in ((777, 798), (882, 903)):
        lathe(bm, 1.5, [(f(a), 1.08), (f(b), 1.08)])


def sponson(bm):
    """Weapon sponson with one forward-facing fixed hardpoint: a clear 0.9 m square on the front face, no gun."""
    box(bm, FACE - .1, .95, -1.0, .8, .32)
    # square body with chamfered edges; the front face holds the OMF90 square (0.9 m after SIZE)
    def sq(y, h):
        c = h * .28
        return [(GUN_X + x, y, z) for x, z in ((-h + c, h), (h - c, h), (h, h - c), (h, c - h),
                                               (h - c, -h), (c - h, -h), (-h, c - h), (-h, h - c))]
    shell(bm, [sq(*p) for p in ((-1.35, .30), (-1.05, .54), (.85, .54), (1.25, .46))])
    f = bm.faces.new([bm.verts.new((GUN_X + x, 1.253, z)) for x, z in ((-.225, -.225), (-.225, .225), (.225, .225), (.225, -.225))])
    f.normal_update()
    if f.normal.y < 0:
        f.normal_flip()
    f.material_index = DARK


parts = []
for pid, build in (("A", wing), ("B", passenger_pod), ("C", tank), ("D", sponson)):
    bm = bmesh.new()
    plug(bm)
    foot = len(bm.verts)
    build(bm)
    bm.verts.ensure_lookup_table()
    for v in bm.verts[foot:]:            # grow out from the hull face; the foot keeps the socket size
        v.co.x = FACE + (v.co.x - FACE) * SIZE
        v.co.y *= SIZE
        v.co.z *= SIZE
    right = bpy.data.meshes.new(pid + "r"); bm.to_mesh(right); bm.free()
    for m in mats:
        right.materials.append(m)
    # colour codes (system-shipgen.md): windows glow (yellow), the rest primary (red)
    col = right.color_attributes.new("Attribute", "FLOAT_COLOR", "CORNER")
    for poly in right.polygons:
        for i in poly.loop_indices:
            col.data[i].color = (1, 1, 0, 1) if poly.material_index == GLOW else (1, 0, 0, 1)
    right.color_attributes.render_color_index = right.color_attributes.active_color_index = 0
    left = right.copy(); left.transform(Matrix.Scale(-1, 4, (1, 0, 0))); left.flip_normals()
    for side, me in (("r", right), ("l", left)):
        ob = bpy.data.objects.new(f"Side_{pid}_{side}", me); bpy.context.collection.objects.link(ob)
        e = bpy.data.objects.new(f"Mount_side_{side}__{pid}_{side}", None)
        bpy.context.collection.objects.link(e); e.parent = ob
        parts.append(ob)
        if pid == "D":     # HardpointEmpty_<id>_<size>__<part>; it looks forward (+Y)
            hp = bpy.data.objects.new(f"HardpointEmpty_side_{side}_OMF90__{pid}_{side}", None)
            bpy.context.collection.objects.link(hp); hp.parent = ob
            hp.location = ((1 if side == "r" else -1) * (FACE + (GUN_X - FACE) * SIZE), 1.25 * SIZE, 0)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sides.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "sides.glb"), export_vertex_color="ACTIVE")
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts})
