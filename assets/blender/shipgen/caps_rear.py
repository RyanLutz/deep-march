"""Luminary engine bases from the user's profile drawing: 4 back shapes, 13 side shapes, cupped on the core.
Run:  Blender -b --python caps_rear.py    Writes journal/caps_rear_sheet.png, caps_rear_top.png, caps_rear_sheet.json."""
import json, math, os, random
import bmesh, bpy, mathutils
from mathutils.bvhtree import BVHTree
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
CUP = 2.1              # the core (radius 2) plus the 0.1 m gap
SEGMENTS = 96
ROWS, CUP_RINGS = 40, 8      # along the body, across the cup
PICKS = "H02 H04 H05 H07 H08 H12".split()


# back shape: stadiums (half width, half height), joined smoothly. Sizes are read from the drawing.
BACK = {"1": [(1.47, 1.47)], "2": [(0.96, 1.9)], "3": [(1.83, 1.0)], "4": [(0.65, 1.83), (1.83, 0.65)]}
# side shape: (kind, rear end in m from the core centre, end size or straight part)
SIDE = {"1.1": ("dome", 2.45, 0), "1.2": ("dome", 2.9, 0), "1.3": ("nozzle", 2.55, 0.53), "1.4": ("nozzle", 3.65, 0.31),
        "1.5": ("nozzle", 5.8, 0.15), "2.1": ("capsule", 2.7, 0.35), "2.2": ("capsule", 3.8, 0.6), "2.3": ("dome", 2.9, 0),
        "2.4": ("edge", 4.6, 0.55), "3.1": ("dome", 3.25, 0), "3.2": ("point", 4.6, 0), "4.1": ("dome", 3.25, 0),
        "4.2": ("waist", 4.45, 0.27)}


def size(kind, k, t):
    """Cross-section scale, t from the rim (0) to the rear end (1)."""
    if kind == "dome":
        return math.sqrt(max(0.0, 1 - t ** 2.3))
    if kind == "capsule":
        return 1.0 if t < k else math.sqrt(max(0.0, 1 - ((t - k) / (1 - k)) ** 2))
    if kind == "nozzle":
        return k + (1 - k) * (1 - t) ** 2
    if kind == "point":
        return max(0.0, 1 - t) ** 1.6 * (1 + 1.6 * t)
    return k + (1 - k) * (1 - t) ** 2 * (1 + 2 * t)


def reach(c, s, w, h):
    """Distance from the axis to a stadium outline in direction (c, s)."""
    r, flat = min(w, h), abs(w - h)
    ax, ay = (abs(c), abs(s)) if w >= h else (abs(s), abs(c))
    if ay > 1e-9 and r / ay * ax <= flat:
        return r / ay
    return flat * ax + math.sqrt(max(0.0, r * r - (flat * ay) ** 2))


def outline(back, a):
    d = [reach(math.cos(a), math.sin(a), w, h) for w, h in BACK[back]]
    if len(d) == 1:
        return d[0]
    k = 1.3                                             # wide blend: no crease between the lobes
    mix = max(0.0, k - abs(d[0] - d[1])) / k
    return max(d) + mix * mix * k / 4


def cap(vid):
    kind, end, extra = SIDE[vid]
    ring = [(math.cos(a), math.sin(a), outline(vid[0], a)) for a in (2 * math.pi * k / SEGMENTS for k in range(SEGMENTS))]
    depth = lambda x, z: -math.sqrt(CUP ** 2 - x * x - z * z)
    loops = [[(c * r * i / CUP_RINGS, depth(c * r * i / CUP_RINGS, s * r * i / CUP_RINGS), s * r * i / CUP_RINGS) for c, s, r in ring] for i in range(1, CUP_RINGS + 1)]
    rim = [depth(c * r, s * r) for c, s, r in ring]
    for grow, back in ((0.09, 0.03), (0.1, 0.11)):                                  # soft lip on the core
        loops.append([(c * (r + grow), y - back, s * (r + grow)) for (c, s, r), y in zip(ring, rim)])
    rows = ROWS
    for i in range(rows + 1):
        t = i / rows
        t = 1 - (1 - t) ** 1.5                                                     # more rows near the rear end
        if kind == "edge":                              # height closes to a line, width stays: a ridge
            fx, fz = extra + (1 - extra) * (1 - t) ** 2, size("point", 0, t)
        else:
            fx = fz = size(kind, extra, t)
        loop = []
        for (c, s, r), y in zip(ring, rim):
            x, z = c * r * fx, s * r * fz
            loop.append((x, min((y - 0.2) * (1 - t) - end * t, depth(x, z) - 0.08), z))
        loops.append(loop)
    last = loops[-1]
    if kind != "edge" and size(kind, extra, 1) > 0:        # a closed end needs no end cap
        loops += [[(x * (1 - i / 4), -end, z * (1 - i / 4)) for x, _, z in last] for i in range(1, 5)]
    verts = [v for loop in loops for v in loop]
    faces = []
    for i in range(len(loops) - 1):
        for k in range(SEGMENTS):
            a, b, j = i * SEGMENTS, (i + 1) * SEGMENTS, (k + 1) % SEGMENTS
            faces.append((a + k, a + j, b + j, b + k))
    return verts, faces


def add(name, verts, faces, at, rgb):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    me.materials.append(m)
    for poly in me.polygons:
        poly.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(35))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.location = at
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    g = {"__file__": D + "halos_rear.py"}
    exec(open(D + "halos_rear.py").read().replace("\nmain()\n", "\n"), g)
    sheet = json.load(open(D + "halos_rear_sheet.json"))
    halos = {h: g["halo"](sheet[h])[:2] for h in PICKS}
    trees = {h: BVHTree.FromPolygons(v, f) for h, (v, f) in halos.items()}
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=2.0)
    core = bpy.context.object
    m = bpy.data.materials.new("core")
    m.diffuse_color = (0.75, 0.75, 0.77, 1)
    core.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    mesh = core.data
    bpy.data.objects.remove(core)

    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True

    W, H = 12.0, 11.0
    report = {}
    for name, view, up_axis, with_halo in (("sheet", V((0.55, -0.6, 0.58)), None, True), ("top", V((0, 0, 1)), "Y", False)):
        for o in list(sc.collection.objects):
            if o != c:
                bpy.data.objects.remove(o)
        view = view.normalized()
        rot = view.to_track_quat("Z", "Y")
        right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
        for vid in SIDE:
            row, col = int(vid[0]) - 1, int(vid[2]) - 1
            at = right * (col * W) - up * (row * H)
            verts, faces = cap(vid)
            add("cap" + vid, verts, faces, at, (0.8, 0.55, 0.15))
            tree = BVHTree.FromPolygons(verts, faces)
            report[vid] = [h for h in PICKS if tree.overlap(trees[h])]
            if with_halo:
                add("halo" + vid, *halos["H07"], at, (0.35, 0.36, 0.4))
            o = bpy.data.objects.new("core" + vid, mesh)
            o.location = at
            sc.collection.objects.link(o)
            text = bpy.data.curves.new(vid, "FONT")
            text.body, text.size, text.align_x = vid, 1.1, "CENTER"
            t = bpy.data.objects.new("text" + vid, text)
            t.location, t.rotation_euler = at - right * 4.4 + up * 3.0 + view * 9, rot.to_euler()
            sc.collection.objects.link(t)
        cam.ortho_scale = W * 5
        c.location = right * (W * 2) - up * (H * 1.5 - 1.5) + view * 300
        c.rotation_euler = rot.to_euler()
        sc.render.resolution_x, sc.render.resolution_y = 2400, int(2400 * (H * 4) / (W * 5))
        sc.render.filepath = D + f"journal/caps_rear_{name}.png"
        bpy.ops.render.render(write_still=True)
    json.dump({"back": BACK, "side": SIDE, "halo_overlap": report}, open(D + "caps_rear_sheet.json", "w"), indent=1)
    print("HALO", report)


main()
