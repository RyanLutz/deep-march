"""Variation sheet of Luminary rear halos: one halo behind the core, split in the middle for the engine.
Cross-sections, blades and glow as on the Zenith halos (zenith.py halos()).
Run:  Blender -b --python halos_rear.py    Writes journal/halos_rear_sheet.png and halos_rear_sheet.json."""
import bisect, json, math, os, random
import bpy, mathutils
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
CORE_R = 2.0
ARC_CUTS = 24
# cross-sections from zenith.py: (outward, up) in units of width / height
PROFILE = [(0.5, 0), (0.22, 0.38), (-0.18, 0.5), (-0.5, 0.42), (-0.41, 0.31),
           (-0.41, -0.31), (-0.5, -0.42), (-0.18, -0.5), (0.22, -0.38)]
LENS = [(0.5, 0), (0.22, 0.46), (-0.22, 0.46), (-0.5, 0), (-0.22, -0.46), (0.22, -0.46)]
GLOW_EDGE = 4                  # the inner face
FRONT = math.radians(100)      # the arch ends hide in the crescent, just past the side
LAST_TIP = math.radians(68)    # no spike aims farther forward: a plain buffer arc meets the body


def direction(phi):
    """0 = straight back, 90 degrees = out to the side (x >= 0; the other half is mirrored)."""
    return V((math.sin(phi), -math.cos(phi)))


def tips(p, start):
    """Blade tips on a target ellipse, evenly spaced along it."""
    arc = []
    for i in range(361):
        phi = start + (LAST_TIP - start) * i / 360
        arc.append(V((p["out"] * math.sin(phi), -p["back"] * math.cos(phi))))
    run = [0.0]
    for a, b in zip(arc, arc[1:]):
        run.append(run[-1] + (b - a).length)
    return [arc[min(bisect.bisect_left(run, run[-1] * k / (p["blades"] - 1) - 1e-9), 360)] for k in range(p["blades"])]


def halo(p):
    verts, faces, glow = [], [], []

    def loft(rings, lit=False):
        n = len(rings[0])
        for mirror in (1, -1):
            first = len(verts)
            for ring in rings:
                verts.extend((mirror * x, y, z) for x, y, z in ring)
            for i in range(len(rings) - 1):
                a, b = first + i * n, first + (i + 1) * n
                for k in range(n):
                    j = (k + 1) % n
                    face = (a + k, a + j, b + j, b + k)
                    faces.append(face if mirror > 0 else face[::-1])
                    glow.append(lit and k == GLOW_EDGE)

    radius, w, h = p["radius"], p["thick"], p["thick"] / 3
    split = math.asin(p["gap"] / radius)
    rings = []
    for i in range(ARC_CUTS + 1):
        phi = split + (FRONT - split) * i / ARC_CUTS
        size = min(1.0, (phi - split) / math.radians(28)) ** 0.8      # a point at the split
        d = direction(phi)
        rings.append([(d.x * (radius + r * w * size), d.y * (radius + r * w * size), z * h * size) for r, z in PROFILE])
    loft(rings, lit=True)

    for tip in tips(p, split + math.radians(17)):
        d = tip.normalized()
        n = V((-d.y, d.x))
        base = d * (radius - 0.18 * w)
        loft([[(base.x + n.x * a * w * p["fat"], base.y + n.y * a * w * p["fat"], z * h) for a, z in LENS],
              [(tip.x, tip.y, 0)] * len(LENS)])
    return verts, faces, glow


def params(rng, stretch):
    """stretch: the target arc pulled out "back", "side" or not at all."""
    radius = rng.uniform(2.6, 3.3)
    pull = rng.uniform(1.2, 2.2)
    return dict(radius=radius, blades=rng.choice((2, 3, 4)), stretch=stretch,
                out=radius + rng.uniform(0.9, 1.5) + (pull if stretch == "side" else 0),
                back=radius + rng.uniform(1.0, 1.7) + (pull if stretch == "back" else 0),
                fat=rng.uniform(1.5, 2.1), thick=rng.uniform(0.7, 0.95), gap=rng.uniform(0.9, 1.25))


def material(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


def add(name, verts, faces, glow, at):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    me.materials.append(material("hull", (0.55, 0.55, 0.58)))
    me.materials.append(material("glow", (1.0, 0.62, 0.05)))
    for poly, lit in zip(me.polygons, glow):
        poly.use_smooth, poly.material_index = True, int(lit)
    me.set_sharp_from_angle(angle=math.radians(35))
    ob = bpy.data.objects.new(name, me)
    ob.location = at
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    view = V((0.3, -0.42, 0.86)).normalized()
    x_axis = V((0, 1, 0)).cross(view).normalized()
    rot = mathutils.Matrix((x_axis, view.cross(x_axis), view)).transposed().to_quaternion()
    right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
    with bpy.data.libraries.load(D + "kit/sol/kit_crescents.blend") as (src, dst):
        dst.objects = ["crescent_A01"]
    crescent = dst.objects[0].data
    crescent.materials.clear()
    crescent.materials.append(material("hull", (0.55, 0.55, 0.58)))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=CORE_R)
    core = bpy.context.object
    core.data.materials.append(material("core", (0.35, 0.36, 0.4)))
    bpy.ops.object.shade_smooth()
    W, H, picks = 16.0, 14.0, {}
    for i in range(16):
        vid = f"H{i + 1:02d}"
        row_stretch = ("none", "back", "side", ("none", "back", "side", "back")[i % 4])[i // 4]
        p = picks[vid] = params(random.Random(vid), row_stretch)
        at = right * (i % 4 * W) - up * (i // 4 * H)
        add(vid, *halo(p), at)
        for data, name in ((crescent, "c"), (core.data, "o")):
            o = bpy.data.objects.new(vid + name, data)
            o.location = at
            sc.collection.objects.link(o)
        text = bpy.data.curves.new(vid, "FONT")
        text.body, text.size, text.align_x = vid, 1.4, "CENTER"
        t = bpy.data.objects.new(vid + "t", text)
        t.location, t.rotation_euler = at + right * 6.2 + up * 4.5 + view * 6, rot.to_euler()
        sc.collection.objects.link(t)
    bpy.data.objects.remove(core)
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", W * 4 + 2
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    c.location = right * (W * 1.5) - up * (H * 1.5 + 0.8) + view * 300
    c.rotation_euler = rot.to_euler()
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    sc.render.resolution_x, sc.render.resolution_y = 2400, int(2400 * (H * 4) / (W * 4 + 2))
    sc.render.filepath = D + "journal/halos_rear_sheet.png"
    bpy.ops.render.render(write_still=True)
    json.dump(picks, open(D + "halos_rear_sheet.json", "w"), indent=1)


main()
