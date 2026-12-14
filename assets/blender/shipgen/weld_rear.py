"""Luminary engines as one mesh: each glow pod is welded (boolean union) onto the cap. Low polygon count.
Run:  Blender -b --python weld_rear.py    Writes journal/weld_rear_tests.png."""
import math, os
import bmesh, bpy, mathutils
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
exec(open(D + "thrusters_rear.py").read().replace("\nmain()\n", "\n").replace('D = os.path.dirname(os.path.abspath(__file__)) + "/"\n', ""))
SEGMENTS, ROWS, CUP_RINGS = 32, 10, 3
HALF, STEP = 8, 0.45            # points on a half circle, m between points on a straight side
HIGH_MESH, LOW_MESH = (96, 32, 3, 24, 0.12), (24, 6, 2, 6, 0.6)   # SEGMENTS, ROWS, CUP_RINGS, HALF, STEP: bake source, game mesh
TESTS = ("1.2b", "2.1c", "1.5d")
FOOT_WIDE, FOOT_HIGH = 0.22, 0.26  # m. The flare at the base of a nozzle


def solid(name, loops, materials, lit, closed_band, first_cap=True):
    """Loops joined in order into a closed solid. lit: indices of the glow faces."""
    n = len(loops[0])
    faces = []
    for i in range(len(loops) - 1):
        for k in range(n):
            a, b, j = i * n, (i + 1) * n, (k + 1) % n
            faces.append((a + k, a + j, b + j, b + k))
    if closed_band:                     # a ring: the last loop joins the first
        a, b = (len(loops) - 1) * n, 0
        faces += [(a + k, a + (k + 1) % n, b + (k + 1) % n, b + k) for k in range(n)]
    else:
        if first_cap:
            faces.append(tuple(range(n)))
        faces.append(tuple(range((len(loops) - 1) * n, len(loops) * n)))
    me = bpy.data.meshes.new(name)
    me.from_pydata([v for loop in loops for v in loop], [], faces)
    for m in materials:
        me.materials.append(m)
    for i, poly in enumerate(me.polygons):
        poly.material_index = int(i in lit)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def path_of(shape):
    """(point, outward direction) around a circle or a bar."""
    a, b = V(shape[:2]), V(shape[2:4])
    along = b - a
    heading = math.atan2(along.y, along.x) if along.length > 1e-6 else 0.0
    out = []
    for end, first, other in ((b, -90, a), (a, 90, b)):
        for i in range(HALF + 1 if along.length > 1e-6 else HALF):
            h = heading + math.radians(first + 180 * i / HALF)
            out.append((end, V((math.cos(h), math.sin(h)))))
        steps = math.ceil(along.length / STEP)
        for i in range(1, steps):
            h = heading + math.radians(first + 180)
            out.append((end.lerp(other, i / steps), V((math.cos(h), math.sin(h)))))
    return out


def pod(shape, tree, verts, end, materials, curved, low=False, skin=None):
    """A closed thruster: flat glow, rim and a wall that ends inside the cap."""
    r, hoop = shape[4], len(shape) == 6
    curved = curved and not hoop and shape[:2] != shape[2:4]    # a bar that bends with the body
    if hoop:
        R = shape[5]
        path = [(V((0, 0)), V((math.cos(a), math.sin(a)))) for a in (2 * math.pi * i / (3 * HALF) for i in range(3 * HALF))]
        rims = [(R - r - FLAT, -RIM), (R - r - WALL, -RIM), (R - r, -RISE), (R + r, -RISE), (R + r + WALL, -RIM),
                (R + r + FLAT, -RIM)]
        inner, outer, reach = R - r - SKIRT, R + r + SKIRT, R + r + FLAT
    else:
        path = path_of(shape)
        rims = [(r, -RISE), (r + WALL, -RIM), (r + FLAT, -RIM)]
        if curved:
            rims = [(0, -RISE)] + rims             # the glow is cut across, so it can bend
        inner, outer, reach = None, r + SKIRT, r + FLAT
    cover = reach                     # the depth of the glow is the same for both meshes

    def surface(p, on=tree):
        hit = on.ray_cast(V((p.x, -40, p.y)), V((0, 1, 0)))[0]
        return hit.y if hit else None

    def covered(x, z):
        if hoop:
            return math.hypot(x, z) <= cover
        return between((x, z, x, z, 0), shape) <= cover
    probes = [rims[0][0] if hoop else 0, rims[-1][0]]
    hits = [y for y in (surface(c + d * o) for c, d in path for o in probes) if y is not None]
    face = min(hits + [y for x, y, z in verts if covered(x, z)] or [-end])
    faces = [face] * len(path)
    if curved:              # one depth per point of the middle line, so both sides of the bar agree
        def under(c):
            spots = [c] + [c + V((math.cos(a), math.sin(a))) * (r + FLAT) for a in (math.pi * i / 4 for i in range(8))]
            return min([y for y in map(surface, spots) if y is not None] or [face])
        faces = [under(c) for c, d in path]
    wall = [y for y in (surface(c + d * o) for c, d in path for o in (outer, outer + FOOT_WIDE)) if y is not None]
    deep = max(wall + [max(faces) + 0.4])

    def body_y(p):
        y = surface(p, skin or tree)     # the flare lands on the mesh it joins
        return deep if y is None else y

    def at(base, way, out, y_of):
        """A loop out m beyond base. Where the nozzle barely leaves the body, the flare shrinks to nothing."""
        loop = []
        for (c, d), f in zip(path, faces):
            room = body_y(c + d * base) - (f - RIM)
            p = c + d * (base + way * out * max(0.15, min(1.0, room / FOOT_HIGH)))
            loop.append((p.x, y_of(body_y(p), f), p.y))
        return loop

    def foot(base, way, wide=FOOT_WIDE):
        """A quarter round from the nozzle wall down to the body, then a short step into it."""
        out = []
        for deg in ((0, 45, 90) if low else range(0, 91, 15)):     # the game mesh has a coarse copy of the flare
            a = math.radians(deg)
            lift = FOOT_HIGH * (1 - math.sin(a)) - ((0.09 if low else 0.045) if deg == 90 else 0)
            out.append(at(base, way, wide * (1 - math.cos(a)), lambda y, f: max(y - lift, f - RIM + 0.02)))
        out.append(at(base, way, wide + 0.04, lambda y, f: max(y + 0.14, f - RIM + 0.1)))
        return out
    loops = [[((c + d * o).x, f + lift, (c + d * o).y) for (c, d), f in zip(path, faces)] for o, lift in rims] + foot(outer, 1)
    n = len(path)
    if hoop:
        inside = foot(inner, -1, 0.1)[::-1]
        loops = inside + loops
        lit = set(range((len(inside) + 2) * n, (len(inside) + 3) * n))     # between the two glow rims
    elif curved:
        lit = set(range(n))
    else:
        lit = {(len(loops) - 1) * n}                             # the first closing face is the glow
    return solid("pod", loops, materials, lit, hoop, not curved)


def resolution(mesh):
    global SEGMENTS, ROWS, CUP_RINGS, HALF, STEP
    SEGMENTS, ROWS, CUP_RINGS, HALF, STEP = mesh


def engine(name, materials, low=False):
    vid, letter = name[:3], name[3]
    resolution(HIGH_MESH)
    verts, faces = cap(vid)
    trim = None
    shapes, _ = fitted(layouts(vid)["abcde".index(letter)])
    if vid in TAPERED and all(len(s) == 5 and between((0, 0, 0, 0, 0), s) > s[4] for s in shapes):
        trim = 0.3 - SIDE[vid][1]                        # no nozzle on the tip: end it inside them
        verts = [(x, max(y, trim), z) for x, y, z in verts]
    ob = solid_cap(name, cap(vid)[0], faces, materials, trim)
    tree = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])
    if low:                 # depths come from the fine cap above; only the mesh is coarse
        bpy.data.objects.remove(ob)
        resolution(LOW_MESH)
        ob = solid_cap(name, *cap(vid), materials, trim)
    skin = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])
    pods = [pod(s, tree, verts, SIDE[vid][1], materials, vid not in TAPERED, low, skin) for s in shapes]
    bpy.context.view_layer.objects.active = ob
    for other in pods:
        mod = ob.modifiers.new("weld", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "UNION", "MANIFOLD", other
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(other)
    for dist in ((0.001, 0.0005, 0.0002, 0.002) if low else (0.0005,)):    # the merge that leaves the fewest holes
        trial = bmesh.new()
        trial.from_mesh(ob.data)
        bmesh.ops.remove_doubles(trial, verts=trial.verts, dist=dist)
        holes = sum(len(e.link_faces) != 2 for e in trial.edges)
        if dist == (0.001 if low else 0.0005) or holes < best:
            best, merge = holes, dist
        trial.free()
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:                  # hard where the surface turns, and around each glow
        two = len(e.link_faces) == 2
        e.smooth = two and e.calc_face_angle(0) < math.radians(35) and \
            e.link_faces[0].material_index == e.link_faces[1].material_index
    seen, islands = set(), []
    for v in bm.verts:
        if v not in seen:
            island, todo = [], [v]
            seen.add(v)
            while todo:
                x = todo.pop()
                island.append(x)
                for e in x.link_edges:
                    y = e.other_vert(x)
                    if y not in seen:
                        seen.add(y)
                        todo.append(y)
            islands.append(island)
    bmesh.ops.delete(bm, geom=[v for i in sorted(islands, key=len)[:-1] for v in i], context="VERTS")     # loose scraps
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def solid_cap(name, verts, faces, materials, trim):
    me = bpy.data.meshes.new("cap" + name)
    me.from_pydata(verts, [], faces + [tuple(range(SEGMENTS))])
    for m in materials:
        me.materials.append(m)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    if trim is not None:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, trim, 0),
                               plane_no=(0, -1, 0), clear_outer=True)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if len(e.link_faces) == 1])
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    materials = []
    for name, rgb in (("body", (0.4, 0.42, 0.46, 1)), ("glow", (0.15, 0.75, 1.0, 1))):
        m = bpy.data.materials.new(name)
        m.diffuse_color = rgb
        materials.append(m)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    engines = [engine(name, materials) for name in TESTS]
    black = bpy.data.materials.new("wire")
    black.diffuse_color = (0.02, 0.02, 0.02, 1)
    wires = []
    for ob in engines:
        wire = ob.copy()
        wire.data = ob.data.copy()
        wire.data.materials.clear()
        wire.data.materials.append(black)
        sc.collection.objects.link(wire)
        wire.modifiers.new("w", "WIREFRAME").thickness = 0.012
        wire.modifiers["w"].use_replace = True
        wires.append(wire)
    for ob, name in zip(engines, TESTS):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        print("MESH", name, "open edges", sum(len(e.link_faces) != 2 for e in bm.edges),
              "tris", sum(len(f.verts) - 2 for f in bm.faces))
        islands, seen = 0, set()
        for v in bm.verts:
            if v not in seen:
                islands, todo = islands + 1, [v]
                while todo:
                    x = todo.pop()
                    if x not in seen:
                        seen.add(x)
                        todo += [e.other_vert(x) for e in x.link_edges]
        print("MESH", name, "pieces", islands)
        bm.free()
    views = (V((0.3, -0.9, 0.3)), V((0.85, -0.45, 0.3)), V((0.3, -0.9, 0.3)))
    W, H = 6.5, 6.0
    shots = []
    for row, view in enumerate(views):
        view = view.normalized()
        rot = view.to_track_quat("Z", "Y")
        right = rot @ V((1, 0, 0))
        mid = V((0, -2.8, 0))
        for col, (ob, name) in enumerate(zip(engines, TESTS)):
            for other in engines:
                other.hide_render = other != ob
            for i, wire in enumerate(wires):
                wire.hide_render = not (row == 2 and i == col)
            cam.ortho_scale = W
            c.location, c.rotation_euler = mid + view * 100, rot.to_euler()
            sc.render.resolution_x, sc.render.resolution_y = 800, int(800 * H / W)
            sc.render.filepath = D + f"journal/_weld_{row}{col}.png"
            bpy.ops.render.render(write_still=True)
            shots.append((row, col, sc.render.filepath))
    w, h = 800, int(800 * H / W)
    sheet = bpy.data.images.new("sheet", w * 3, h * 3, alpha=True)
    buf = [0.0] * (w * 3 * h * 3 * 4)
    for row, col, path in shots:
        img = bpy.data.images.load(path)
        px = list(img.pixels)
        for y in range(h):
            at = ((2 - row) * h + y) * w * 3 * 4 + col * w * 4
            buf[at:at + w * 4] = px[y * w * 4:(y + 1) * w * 4]
        os.remove(path)
    sheet.pixels = buf
    sheet.filepath_raw, sheet.file_format = D + "journal/weld_rear_tests.png", "PNG"
    sheet.save()


main()
