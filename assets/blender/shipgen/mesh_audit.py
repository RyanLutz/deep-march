"""Audit of the part meshes of a kit class: is each part one well formed low poly mesh, and do the parts fit?

blender -b content/ships/<class>/kit.blend --python assets/blender/shipgen/mesh_audit.py
Per part: shells (separate pieces, turrets not counted), open edges, edges with more than 2 faces, doubled points,
needle triangles, bent quads, flat-shaded faces, triangles. Per join: parts that do not touch the parent.
"""
import json, os, re
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

text = open(os.path.join(os.path.dirname(bpy.data.filepath), "ship.tres")).read()
kit = json.loads(re.search(r"^kit = (\{.*\})$", text, re.M).group(1))
names = {cat: [fmt % i for i in slot["ids"]] for slot in kit["slots"] for cat, fmt in slot["parts"].items()}


def shells(bm):
    left, out = set(bm.verts), []
    while left:
        stack, piece = [left.pop()], 1
        while stack:
            for e in stack.pop().link_edges:
                for v in e.verts:
                    if v in left:
                        left.remove(v); stack.append(v); piece += 1
        out.append(piece)
    return sorted(out, reverse=True)


print("AUDIT part            shells open  >2faces doubles needles bent flat tris")
for cat, parts in names.items():
    if cat.endswith("_r"):
        continue   # mirror of _l
    for name in parts:
        ob = bpy.data.objects.get(name)
        if ob is None:
            print("AUDIT", name, "MISSING"); continue
        bm = bmesh.new(); bm.from_mesh(ob.data); bm.normal_update()
        pieces = shells(bm)
        open_e = sum(len(e.link_faces) == 1 for e in bm.edges)
        multi = sum(len(e.link_faces) > 2 for e in bm.edges)
        doubles = len(bmesh.ops.find_doubles(bm, verts=bm.verts, dist=0.001)["targetmap"])
        bent = sum(1 for f in bm.faces if len(f.verts) > 3 and max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.05)
        if bm.calc_volume(signed=True) < 0:
            print("AUDIT", name, "INSIDE OUT")
        if cat + "_r" not in names and not cat.endswith("_l"):   # a centre part: left and right must match, colours too
            layer = ob.data.color_attributes.active_color
            seen = {}
            for f in ob.data.polygons:
                c = tuple(round(x) for x in layer.data[f.loop_start if layer.domain == "CORNER" else f.vertices[0]].color[:3]) if layer else ()
                seen.setdefault((round(f.center.y, 1), round(f.center.z, 1), round(abs(f.center.x), 1), c), []).append(f.center.x)
            odd = sum(1 for xs in seen.values() if abs(xs[0]) > 0.1 and abs(sum(1 if x > 0 else -1 for x in xs)))
            if odd > 16:   # a few are rounding
                print("AUDIT", name, "NOT SYMMETRIC, face groups:", odd)
        flat = sum(not f.smooth for f in bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        needles = 0
        for f in bm.faces:
            longest = max(e.calc_length() for e in f.edges)
            needles += longest > 0 and 2 * f.calc_area() / longest ** 2 < 0.02
        print("AUDIT %-16s %5d %5d %7d %7d %7d %4d %4d %5d  pieces %s" % (name, len(pieces), open_e, multi, doubles, needles, bent, flat, len(bm.faces), pieces[:8]))
        bm.free()


def mount(name, place):
    return next((c for c in bpy.data.objects[name].children if c.name.startswith(place)), None)


def tree(name, shift):
    me = bpy.data.objects[name].data
    return BVHTree.FromPolygons([v.co + shift for v in me.vertices], [p.vertices[:] for p in me.polygons])


for child, parent, there, own in kit["joins"]:
    for p in names[parent]:
        for c in names[child]:
            a, b = mount(p, there), mount(c, own)
            if a is None or b is None:
                print("AUDIT JOIN", p, c, "mount missing", there, own); continue
            hull, part = tree(p, Vector()), tree(c, a.location - b.location)
            if not hull.overlap(part):
                gap = min((hull.find_nearest(v.co + a.location - b.location)[3] for v in bpy.data.objects[c].data.vertices), default=9)
                if gap > 0.02:
                    print("AUDIT JOIN %s / %s: gap %.2f m" % (p, c, gap))
print("AUDIT done")
