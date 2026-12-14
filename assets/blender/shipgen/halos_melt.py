"""Rear halo with its spikes melted into the arch: seen from above the inside corners are round, the tips stay
points, and the whole outer outline is still a sharp edge in z.
Run:  Blender -b --python halos_melt.py    Writes journal/halos_melt_test.png (H07: as now, then three corner radii)."""
import json, math, os
import bmesh, bpy, mathutils
import numpy as np
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
g = {"__file__": D + "halos_rear.py"}
exec(open(D + "halos_rear.py").read().replace("\nmain()\n", "\n"), g)
g.update(ARC_CUTS=16)

TEST, RADII = "H07", (0.2, 0.4, 0.7)    # m, radius of the round inside corners
FINE = 2400                              # angles the outline is worked out on
PICKED = 0.4                             # m, the corner radius of the kit halos (user 2026-12-14)
TOLERANCE = 0.06                         # m the low-polygon outline may differ from the fine one


def outline(p, rho):
    """(angles, outer radius of one half): the arch and its radial spikes, inside corners rounded by rho."""
    radius, w, split = p["radius"], p["thick"], math.asin(p["gap"] / p["radius"])
    blades = []
    for tip in g["tips"](p, split + math.radians(17)):
        d = tip.normalized()
        n = V((-d.y, d.x))
        base = d * (radius - 0.18 * w)
        blades.append((base + n * 0.5 * w * p["fat"], tip, base - n * 0.5 * w * p["fat"]))
    angle = lambda q: math.atan2(q.x, -q.y)          # 0 = straight back
    a = np.unique(np.concatenate((np.linspace(split, g["FRONT"], FINE), [angle(b[1]) for b in blades])))
    size = np.minimum(1.0, (a - split) / math.radians(28)) ** 0.8
    r = radius + 0.5 * w * size
    ux, uy = np.sin(a), -np.cos(a)
    for left, tip, right in blades:
        for p0, p1 in ((left, tip), (tip, right)):
            e = p1 - p0
            det = ux * -e.y + uy * e.x
            with np.errstate(divide="ignore", invalid="ignore"):
                t = (p0.x * -e.y + p0.y * e.x) / det                    # along the ray
                s = (ux * p0.y - uy * p0.x) / det                       # along the side
            hit = (np.abs(det) > 1e-9) & (s >= -1e-6) & (s <= 1 + 1e-6)
            r = np.where(hit, np.maximum(r, t), r)

    def ray_disc(centres, far):
        """Where each ray meets a disc of radius rho around each centre."""
        along = np.outer(ux, centres[0]) + np.outer(uy, centres[1])
        miss = rho ** 2 - (centres[0] ** 2 + centres[1] ** 2 - along ** 2)
        root = np.sqrt(np.maximum(miss, 0))
        return np.where(miss >= 0, along + root if far else along - root, -np.inf if far else np.inf)
    # grow by rho, then shrink by rho: only the inside corners change. The ends are continued so they do not round.
    step = (a[-1] - a[0]) / FINE
    pad = np.arange(1, int(1.5 * rho / radius / step) + 2) * step
    wide_a = np.concatenate((a[0] - pad[::-1], a, a[-1] + pad))
    wide_r = np.concatenate((np.full(len(pad), r[0]), r, np.full(len(pad), r[-1])))
    keep = (ux, uy)
    ux, uy = np.sin(wide_a), -np.cos(wide_a)
    grown = np.maximum(wide_r, ray_disc((wide_r * ux, wide_r * uy), True).max(axis=1))
    rim = (grown * ux, grown * uy)
    ux, uy = keep
    shrunk = ray_disc(rim, False).min(axis=1)
    return a, np.maximum(r, np.where(np.isfinite(shrunk), shrunk, r)), split


def thin(a, r, must):
    """The fewest angles whose straight outline stays within TOLERANCE (Douglas-Peucker). must: indices to keep."""
    q = np.stack((r * np.sin(a), -r * np.cos(a)), axis=1)
    keep, todo = set(must), list(zip(sorted(must), sorted(must)[1:]))
    while todo:
        i, j = todo.pop()
        if j - i < 2:
            continue
        line = q[j] - q[i]
        rel = q[i + 1:j] - q[i]
        off = np.abs(rel[:, 0] * line[1] - rel[:, 1] * line[0]) / max(np.linalg.norm(line), 1e-9)
        k = int(off.argmax())
        if off[k] > TOLERANCE:
            m = i + 1 + k
            keep.add(m)
            todo += [(i, m), (m, j)]
    return sorted(keep)


def melted(p, rho):
    """Both halves as (verts, faces, lit flags). Same cross-section as the plain arch; only the outer point moves."""
    a, r, split = outline(p, rho)
    radius, w, h = p["radius"], p["thick"], p["thick"] / 3
    tip_i = [int(np.abs(a - math.atan2(t.x, -t.y)).argmin()) for t in g["tips"](p, split + math.radians(17))]
    arch = [int(np.abs(a - (split + (g["FRONT"] - split) * i / 16)).argmin()) for i in range(17)]
    stations = thin(a, r, set(tip_i + arch))
    verts, faces, glow = [], [], []
    for mirror in (1, -1):
        first = len(verts)
        for i in stations:
            d = g["direction"](float(a[i]))
            size = min(1.0, (a[i] - split) / math.radians(28)) ** 0.8
            for out, z in g["PROFILE"]:
                at = float(r[i]) if (out, z) == (0.5, 0) else radius + out * w * size
                verts.append((mirror * d.x * at, d.y * at, z * h * size))
        n = len(g["PROFILE"])
        for s in range(len(stations) - 1):
            for k in range(n):
                b, c, j = first + s * n, first + (s + 1) * n, (k + 1) % n
                face = (b + k, b + j, c + j, c + k)
                faces.append(face if mirror > 0 else face[::-1])
                glow.append(k == g["GLOW_EDGE"])
    return verts, faces, glow


def build(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    for poly in me.polygons:
        poly.use_smooth = True
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me)
    bm.free()
    me.set_sharp_from_angle(angle=math.radians(35))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def test():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p = json.load(open(D + "kit/sol/halo_rear_params.json"))[TEST]
    sc = bpy.context.scene
    grey = bpy.data.materials.new("body")
    grey.diffuse_color = (0.45, 0.47, 0.5, 1)
    black = bpy.data.materials.new("wire")
    black.diffuse_color = (0.01, 0.01, 0.01, 1)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    shots = []
    variants = [("as now", g["halo"](p))] + [(f"corner {rho} m", melted(p, rho)) for rho in RADII]
    for col, (label, (verts, faces, _)) in enumerate(variants):
        ob = build(label, verts, faces)
        ob.data.materials.append(grey)
        wire = ob.copy()
        wire.data = ob.data.copy()
        sc.collection.objects.link(wire)
        wire.data.materials[0] = black
        mod = wire.modifiers.new("w", "WIREFRAME")
        mod.thickness, mod.use_replace = 0.012, True
        xs = [v.co for v in ob.data.vertices if v.co.x > 0]
        mid = V(((min(q.x for q in xs) + max(q.x for q in xs)) / 2, (min(q.y for q in xs) + max(q.y for q in xs)) / 2, 0))
        span = 1.1 * max(max(q.x for q in xs) - min(q.x for q in xs), max(q.y for q in xs) - min(q.y for q in xs))
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        print("HALO", label, "tris", sum(len(f.verts) - 2 for f in bm.faces), "open edges", sum(len(e.link_faces) != 2 for e in bm.edges))
        bm.free()
        for row, (view, wired) in enumerate(((V((0, 0, 1)), False), (V((0, 0, 1)), True), (V((0.75, -0.5, 0.45)), False))):
            view = view.normalized()
            wire.hide_render = not wired
            cam.ortho_scale = span * (1.4 if row == 2 else 1.0)
            rot = view.to_track_quat("Z", "Y")
            c.location, c.rotation_euler = mid + view * 60, rot.to_euler()
            sc.render.resolution_x = sc.render.resolution_y = 600
            sc.render.filepath = D + f"journal/_melt_{row}{col}.png"
            bpy.ops.render.render(write_still=True)
            shots.append((row, col, sc.render.filepath))
        bpy.data.objects.remove(wire)
        bpy.data.objects.remove(ob)
    w = h = 600
    sheet = bpy.data.images.new("sheet", w * 4, h * 3, alpha=True)
    buf = np.zeros((h * 3, w * 4, 4), dtype=np.float32)
    for row, col, path in shots:
        img = bpy.data.images.load(path)
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        buf[(2 - row) * h:(3 - row) * h, col * w:(col + 1) * w] = px.reshape(h, w, 4)
        bpy.data.images.remove(img)
        os.remove(path)
    sheet.pixels.foreach_set(buf.ravel())
    sheet.filepath_raw, sheet.file_format = D + "journal/halos_melt_test.png", "PNG"
    sheet.save()


if __name__ == "__main__":
    test()
