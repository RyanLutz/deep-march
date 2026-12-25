"""sitekit.py: shared helpers for the site kits (docs/spec/system-locations/system-sites_kits.md).
Point math only: no booleans, no modifiers. +Y forward (Godot -Z), +Z up, 1 unit = 1 m.
Run a kit:  Blender -b --python build_<kit>.py [-- --sheet <png>]"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector as V

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "../../.."))
PAINT, METAL, LIGHT, DARK, PAINT2 = range(5)
CODE = {PAINT: (1, 0, 0, 1), METAL: (0, 1, 0, 1), LIGHT: (1, 1, 0, 1), DARK: (0, 0, 1, 1), PAINT2: (1, 1, 1, 1)}
SHOW = {PAINT: (.42, .33, .25, 1), METAL: (.33, .35, .38, 1), LIGHT: (1, .82, .4, 1), DARK: (.045, .042, .045, 1), PAINT2: (.72, .7, .64, 1)}
TAU = math.tau


def octo(w, h, c):
    """Chamfered rectangle profile (x, z), half sizes w and h, chamfer c."""
    return [(-w + c, h), (w - c, h), (w, h - c), (w, -h + c), (w - c, -h), (-w + c, -h), (-w, -h + c), (-w, h - c)]


def split(prof, n=2):
    """Each profile edge cut in n, so plates are smaller."""
    out = []
    for a, b in zip(prof, prof[1:] + prof[:1]):
        out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n)]
    return out


def ngon(r, n, ph=0.0, rz=None):
    return [(r * math.cos(TAU * i / n + ph), (rz or r) * math.sin(TAU * i / n + ph)) for i in range(n)]


class Part:
    def __init__(self, name, seed=None):
        self.name, self.bm, self.mounts = name, bmesh.new(), []
        self.lay = self.bm.faces.layers.int.new("code")
        self.rng = random.Random(seed if seed is not None else sum(map(ord, name)))
        self.x = Matrix()

    def at(self, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        """Transform of everything added next. rot = degrees about x, y, z."""
        r = Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
        self.x = Matrix.Translation(loc) @ r @ Matrix.Scale(scale, 4)
        return self

    def solid(self, verts, faces, code):
        """A closed solid. code: one code, or a list per face. Normals are turned outward."""
        vs = [self.bm.verts.new(self.x @ V(v)) for v in verts]
        fs = []
        for i, f in enumerate(faces):
            if len(set(f)) < 3:
                continue
            try:
                fc = self.bm.faces.new([vs[k] for k in f])
            except ValueError:
                continue
            fc[self.lay] = code[i] if isinstance(code, list) else code
            fs.append(fc)
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        return self

    def loft(self, rings, code, caps=None):
        """rings: lists of 3D points, all the same length. Closed at both ends (caps = end code)."""
        n = len(rings[0])
        verts = [p for r in rings for p in r]
        faces = [(s * n + i, s * n + (i + 1) % n, (s + 1) * n + (i + 1) % n, (s + 1) * n + i) for s in range(len(rings) - 1) for i in range(n)]
        codes = [code] * len(faces)
        faces += [tuple(range(n - 1, -1, -1)), tuple(range(len(verts) - n, len(verts)))]
        return self.solid(verts, faces, codes + [code if caps is None else caps] * 2)

    def along(self, secs, code, caps=None):
        """secs: (y, profile) list. A profile may carry an offset by its points."""
        return self.loft([[(px, y, pz) for px, pz in pr] for y, pr in secs], code, caps)

    def box(self, c, s, code, b=0.0):
        w, d, h = s[0] / 2, s[1] / 2, s[2] / 2
        if b <= 0:
            pr = [(-w, h), (w, h), (w, -h), (-w, -h)]
            return self.along([(c[1] - d, [(p[0] + c[0], p[1] + c[2]) for p in pr]), (c[1] + d, [(p[0] + c[0], p[1] + c[2]) for p in pr])], code)
        o = lambda k: [(p[0] + c[0], p[1] + c[2]) for p in octo(w - k, h - k, b)]
        return self.along([(c[1] - d, o(b)), (c[1] - d + b, o(0)), (c[1] + d - b, o(0)), (c[1] + d, o(b))], code)

    def tube(self, pts, r, code=METAL, n=6, caps=None):
        """Pipe along a polyline. r: one radius or one per point."""
        pts = [V(p) for p in pts]
        rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
        rings, up = [], None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if up is None:
                up = V((0, 0, 1)) if abs(d.z) < .9 else V((1, 0, 0))
            u = d.cross(up).normalized()
            up = u.cross(d).normalized()
            rings.append([tuple(p + u * (rs[i] * math.cos(TAU * j / n)) + up * (rs[i] * math.sin(TAU * j / n))) for j in range(n)])
        return self.loft(rings, code, caps)

    def bar(self, a, b, w, code=METAL):
        return self.tube([a, b], w * .7071, code, 4)

    def lathe(self, prof, code, n=16, c=(0, 0, 0), axis="y", caps=None):
        """Body of revolution. prof: (t along the axis, radius)."""
        def pt(t, r, a):
            u, v = r * math.cos(a), r * math.sin(a)
            q = {"y": (u, t, v), "z": (u, v, t), "x": (t, u, v)}[axis]
            return tuple(q[i] + c[i] for i in range(3))
        return self.loft([[pt(t, max(r, .001), TAU * i / n) for i in range(n)] for t, r in prof], code, caps)

    def slab(self, quad, t, code, inset=0.0, back=None):
        """A plate on a quad (outer corners in order), thickness t inward."""
        q = [V(p) for p in quad]
        c = sum(q, V()) / len(q)
        nrm = (q[2] - q[0]).cross(q[3 % len(q)] - q[1])
        if nrm.length < 1e-6:
            return self
        nrm.normalize()
        o = [p + (c - p).normalized() * min(inset * 1.4, (c - p).length * .5) for p in q]
        n = len(o)
        verts = [tuple(p + nrm * t * .5) for p in o] + [tuple(p - nrm * t * .5) for p in o]
        faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
        return self.solid(verts, faces, code)

    def truss(self, y0, y1, w, h, step, r=.18, code=METAL, lose=0.0):
        """Open square girder along y. lose: chance that a brace is missing."""
        n = max(1, round((y1 - y0) / step))
        co = [(-w, -h), (w, -h), (w, h), (-w, h)]
        for x, z in co:
            self.bar((x, y0, z), (x, y1, z), r * 2, code)
        for i in range(n + 1):
            y = y0 + (y1 - y0) * i / n
            for k in range(4):
                a, b = co[k], co[(k + 1) % 4]
                self.bar((a[0], y, a[1]), (b[0], y, b[1]), r * 1.5, code)
                if i < n and self.rng.random() >= lose:
                    y2 = y + (y1 - y0) / n
                    s, e = (a, b) if (i + k) % 2 else (b, a)
                    self.bar((s[0], y, s[1]), (e[0], y2, e[1]), r * 1.1, code)
        return self

    def hull(self, secs, torn=(0, 0), miss=0.04, t=.22, inset=.07, metal=.14, paint2=None, ribs=True, decks=2, core=.86):
        """Plated hull shell. secs: (y, profile) stations, same point count. torn: how many stations are torn at the
        rear and at the front: plates go missing and bend there and ribs, decks and pipes show.
        paint2: set of (station, side) painted in the second paint, or a function(i, j)."""
        rng, S, n = self.rng, len(secs), len(secs[0][1])
        P = [[V((x, y, z)) for x, z in pr] for y, pr in secs]
        mid = [sum(r, V()) / n for r in P]
        def torn_k(i):   # 0 whole .. 1 fully torn, for the cell between stations i and i+1
            a = (torn[0] - i) / torn[0] if torn[0] and i < torn[0] else 0
            b = (i - (S - 2 - torn[1])) / torn[1] if torn[1] and i > S - 2 - torn[1] else 0
            return max(a, b)
        # dark inner body, only where the hull is whole, plus closed ends inside the tear
        lo, hi = torn[0], S - 1 - torn[1]
        if hi > lo:
            self.loft([[tuple(mid[i] + (p - mid[i]) * core) for p in P[i]] for i in range(lo, hi + 1)], DARK)
        side = [rng.uniform(-.25, .25) for _ in range(n)]
        reach = {(e, j): rng.randint(0, max(0, m - 1)) for e, m in ((0, torn[0]), (S - 1, torn[1])) for j in range(0, n, 2)}

        def held(i, j):   # the stringer next to edge j (j or j + 1, the even one) reaches station i
            e = j if j % 2 == 0 else (j + 1) % n
            return not (i < torn[0] and i < reach[(0, e)]) and not (i > S - 1 - torn[1] and i > S - 1 - reach[(S - 1, e)])
        for i in range(S - 1):
            k = torn_k(i)
            for j in range(n):
                j2 = (j + 1) % n
                if rng.random() < miss + (k ** 1.1) * (.92 + side[j]) or not (held(i, j) and held(i + 1, j)):
                    continue
                q = [P[i][j].copy(), P[i][j2].copy(), P[i + 1][j2].copy(), P[i + 1][j].copy()]
                if k > 0:   # bent plate
                    out = ((q[0] + q[1]) / 2 - mid[i]).normalized()
                    far = (2, 3) if torn[1] and i > S // 2 else (0, 1)
                    for f in far:
                        q[f] += out * rng.uniform(-.2, 1.5) * k + V((rng.uniform(-.5, .5), rng.uniform(-.8, .4), 0)) * k
                code = METAL if rng.random() < metal + k * .3 else PAINT
                if paint2 and code == PAINT and (paint2(i, j) if callable(paint2) else (i, j) in paint2):
                    code = PAINT2
                self.slab(q, t * rng.uniform(.8, 1.7), code, inset)
        if ribs:
            for i in range(S):
                k = max(torn_k(i), torn_k(i - 1) if i else 0)
                if k <= 0 and miss < .1:
                    continue
                for j in range(n):
                    if not held(i, j) or rng.random() < k * .2:
                        continue
                    a, b = (mid[i] + (P[i][q % n] - mid[i]) * .93 for q in (j, j + 1))
                    self.bar(a, b, .34, METAL)
            for j in range(0, n, 2):   # stringers reach out of the tear
                for end, step in ((0, 1), (S - 1, -1)):
                    m = torn[0] if end == 0 else torn[1]
                    if m:
                        stop = end + step * reach[(end, j)]
                        rng_i = range(end + step * m, stop - step, -step)
                        pts = [mid[i] + (P[i][j] - mid[i]) * .9 for i in rng_i if 0 <= i < S]
                        if len(pts) > 1:
                            pts[-1] += V((rng.uniform(-.6, .6), 0, rng.uniform(-.6, .6)))
                            self.tube(pts, .17, METAL, 4)
        for end, m in ((0, torn[0]), (S - 1, torn[1])):   # broken decks and loose pipes inside the tear
            if not m:
                continue
            s = 1 if end == 0 else -1
            inner = end + s * m
            w = max(p.x for p in P[inner]) * .8
            z0, z1 = min(p.z for p in P[inner]), max(p.z for p in P[inner])
            yi = mid[inner].y
            for d in range(decks):
                z = z0 + (z1 - z0) * (d + 1) / (decks + 1)
                L = abs(mid[end].y - yi) * rng.uniform(.35, .85)
                m_ = 6
                edge = [(-w + 2 * w * e / m_, yi - s * L * rng.uniform(.4, 1.0), z + rng.uniform(-.25, .1)) for e in range(m_ + 1)]
                top = [(-w, yi + s, z)] + edge + [(w, yi + s, z)]
                N = len(top)
                self.solid(top + [(a, b, c - .25) for a, b, c in top], [tuple(range(N)), tuple(range(2 * N - 1, N - 1, -1))] + [(e, (e + 1) % N, (e + 1) % N + N, e + N) for e in range(N)], METAL if d % 2 else DARK)
            for _ in range(5):
                x, z = rng.uniform(-w, w) * .85, rng.uniform(z0, z1) * .7
                L = abs(mid[end].y - yi) * rng.uniform(.5, 1.05)
                self.tube([(x, yi + s, z), (x, yi - s * L * .6, z), (x + rng.uniform(-1.2, 1.2), yi - s * L, z + rng.uniform(-1.2, 1.2))], rng.uniform(.1, .24), METAL, 5, DARK)
        return self

    def bell(self, c, r, L, code=METAL, n=14, s=-1):
        """Engine bell: opening at y + s * L, thick rim, dark inside, collar and cooling hoops."""
        x, y, z = c
        pr = [(0, r * .42), (s * L * .3, r * .55), (s * L * .7, r * .85), (s * L, r)]
        self.lathe([(y, r * .5), (y + s * L * .12, r * .62)], PAINT, n, (x, 0, z))
        outer = [(y + t, q) for t, q in pr]
        inner = [(y + s * L, r * .9), (y + s * L * .45, r * .55), (y + s * L * .3, r * .1)]
        rings = [[(x + q * math.cos(TAU * i / n), t, z + q * math.sin(TAU * i / n)) for i in range(n)] for t, q in outer + inner]
        verts = [p for g in rings for p in g]
        faces, codes = [], []
        for g in range(len(rings) - 1):
            for i in range(n):
                faces.append((g * n + i, g * n + (i + 1) % n, (g + 1) * n + (i + 1) % n, (g + 1) * n + i))
                codes.append(DARK if g >= len(outer) else code)
        faces += [tuple(range(n)), tuple(range(len(verts) - n, len(verts)))]
        self.solid(verts, faces, codes + [code, DARK])
        for f in (.35, .6, .85):
            q = r * (.42 + .58 * f) * 1.06
            self.lathe([(y + s * L * f - .1, q), (y + s * L * f + .1, q)], METAL, n, (x, 0, z))
        return self

    def dish(self, c, r, depth, code=PAINT2, n=16, back=.12):
        """Bowl that opens upward (+z), with a feed on three legs."""
        x, y, z = c
        rad = [.12, .45, .75, 1.0]
        up = [[(x + r * q * math.cos(TAU * i / n), y + r * q * math.sin(TAU * i / n), z + depth * q * q) for i in range(n)] for q in rad]
        dn = [[(a, b, d - back) for a, b, d in g] for g in reversed(up)]
        self.loft(up + dn, code)
        tip = (x, y, z + depth * 1.9)
        for i in range(3):
            a = TAU * i / 3
            self.tube([(x + r * .8 * math.cos(a), y + r * .8 * math.sin(a), z + depth * .64), tip], r * .025 + .02, METAL, 4)
        self.lathe([(tip[2] - r * .1, r * .09), (tip[2] + r * .08, r * .06)], METAL, 8, (x, y, 0), "z")
        return self

    def mount(self, kind, loc):
        self.mounts.append((kind, loc))
        return self

    def finish(self, coll):
        me = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        codes = [f[self.lay] for f in self.bm.faces]
        self.bm.to_mesh(me)
        for nm, table in (("Col", CODE), ("show", SHOW)):
            at = me.color_attributes.new(nm, "FLOAT_COLOR", "CORNER")
            for p, c in zip(me.polygons, codes):
                for li in p.loop_indices:
                    at.data[li].color = table[c]
        me.color_attributes.active_color = me.color_attributes["Col"]
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        for kind, loc in self.mounts:
            e = bpy.data.objects.new("Mount_%s@%s" % (kind, self.name), None)
            e.empty_display_size = 2
            e.location = loc
            e.parent = ob
            coll.objects.link(e)
        me.calc_loop_triangles()
        d = ob.dimensions
        print("PART %-18s tris %5d  size %.1f x %.1f x %.1f" % (self.name, len(me.loop_triangles), d.x, d.y, d.z))
        return ob


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    c = bpy.data.collections.new("Parts")
    bpy.context.scene.collection.children.link(c)
    return c


def export(kit):
    """parts.glb for the game (only the code colours), .blend beside the script, laid out in a grid for viewing."""
    out = os.path.join(ROOT, "content/site_kits", kit)
    os.makedirs(out, exist_ok=True)
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in obs:
        o.data.color_attributes.remove(o.data.color_attributes["show"])
        o.data.materials.clear()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, "parts.glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_animations=False, export_materials="NONE", export_vertex_color="NAME", export_vertex_color_name="Col",
                              export_texcoords=False, export_all_vertex_colors=False)
    print("GLB", os.path.join(out, "parts.glb"))


def grid(gap=4.0, cols=4):
    """Lays the parts out side by side. Returns the size."""
    obs = [o for o in bpy.data.objects if o.type == "MESH"]
    x = y = row = W = 0.0
    for i, o in enumerate(obs):
        bb = [V(b) for b in o.bound_box]
        lo = V([min(b[k] for b in bb) for k in range(3)]); hi = V([max(b[k] for b in bb) for k in range(3)])
        if i and i % cols == 0:
            x, y, row = 0.0, y - row - gap, 0.0
        o.location = (x - lo.x, y - hi.y, 0)
        x += hi.x - lo.x + gap
        row = max(row, hi.y - lo.y)
        W = max(W, x - gap)
    return W, -y + row


def view(path, cols=4, gap=4.0, res=(1600, 1000), elev=42, azim=-28):
    """Contact sheet picture (workbench, preview colours) and the .blend for viewing."""
    W, H = grid(gap, cols)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_shadows = "STUDIO", "VERTEX", True, "BOTH", True
    sc.display.render_aa = "8"
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.color_attributes.active_color = o.data.color_attributes["show"]
            o.data.color_attributes.render_color_index = list(o.data.color_attributes).index(o.data.color_attributes["show"]) if False else [a.name for a in o.data.color_attributes].index("show")
    w = bpy.data.worlds.new("w"); w.color = (.05, .055, .065); sc.world = w
    sh.background_type = "WORLD"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.clip_end = 20000
    cam.rotation_euler = (math.radians(90 - elev), 0, math.radians(azim))
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ V(b) for o in bpy.data.objects if o.type == "MESH" for b in o.bound_box]
    inv = cam.rotation_euler.to_matrix().inverted()
    q = [inv @ p for p in pts]
    lo = V([min(p[k] for p in q) for k in range(3)]); hi = V([max(p[k] for p in q) for k in range(3)])
    c = (lo + hi) / 2; c.z = hi.z + 500
    cam.location = cam.rotation_euler.to_matrix() @ c
    asp = res[0] / res[1]
    cam.data.ortho_scale = max(hi.x - lo.x, (hi.y - lo.y) * asp) * 1.04
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def run(kit, parts, cols=4, gap=4.0, **kw):
    """parts: list of functions, each returns a Part."""
    coll = reset()
    for f in parts:
        f().finish(coll)
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--sheet" in a:
        view(a[a.index("--sheet") + 1], cols, gap, **kw)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, kit + ".blend"), check_existing=False)
        for o in bpy.data.objects:   # parts at the origin again for the export
            if o.type == "MESH":
                o.location = (0, 0, 0)
                o.data.color_attributes.active_color = o.data.color_attributes["Col"]
        for o in [o for o in bpy.data.objects if o.type == "CAMERA"]:
            bpy.data.objects.remove(o)
    export(kit)
