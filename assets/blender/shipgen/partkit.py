"""partkit.py: shared helpers for every faction's part kit (the template). Point math only: no booleans, no modifiers.
Blender makes PARTS and places hardpoint mounts. Godot assembles ships from a seed (system-shipgen.md, "General part-kit method").

The part contract (the same for every faction):
  * +Y is forward, +Z is up, 1 unit = 1 m. A part has a local origin (hull parts: at the joint face).
  * A hull part that joins another has a flat JOINT face (`collar`) that stands out of the part. Side parts have a round attach flange.
  * Mounts (`mount`) are empty sockets: no weapon barrels. Nozzles are empty openings: no glow. The game maps weapons and draws glow.
  * Variants are labelled by id (A01, B02) and a name. Pictures are grey wireframe, never faction colour.
A part is a list of (mesh, tag). A mesh is (verts, faces). A tag is False (grey), True (dark opening), "accent" or "glow".
See kit_template.py for a skeleton script."""
import json, math, os, random
import bpy, mathutils

D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
SMALL, MEDIUM = 1.0, 1.5      # default hardpoint mount widths, m. A faction may set its own (weapons are mapped in the game)
W, H = 9.0, 10.0              # default sheet cell, m
PLATE = 0.05                  # scrap plate thickness, m


def loft(sections):
    """Chamfered rectangles along y. A section is (y, half width, z bottom, z top, chamfer)."""
    verts, faces = [], []
    for y, w, lo, hi, c in sections:
        c = min(c, w * 0.9, (hi - lo) * 0.45)
        for x, z in ((-w + c, hi), (w - c, hi), (w, hi - c), (w, lo + c),
                     (w - c, lo), (-w + c, lo), (-w, lo + c), (-w, hi - c)):
            verts.append((x, y, z))
    for s in range(len(sections) - 1):
        for i in range(8):
            a, b = s * 8 + i, s * 8 + (i + 1) % 8
            faces.append((a, b, b + 8, a + 8))
    faces.append(tuple(range(7, -1, -1)))
    faces.append(tuple(range(len(verts) - 8, len(verts))))
    return verts, faces


def box(x, y0, y1, half, lo, hi, c=0.08):
    verts, faces = loft([(y0, half, lo, hi, c), (y1, half, lo, hi, c)])
    return [(vx + x, vy, vz) for vx, vy, vz in verts], faces


def collar(joint, y0, y1):
    """The flat joint face every joining part carries. joint = (half width, bottom, top, chamfer) of the faction."""
    half, lo, hi, c = joint
    return loft([(y0, half, lo, hi, c), (y1, half, lo, hi, c)]), False


def mount(x, y, z, width):
    """Empty hardpoint seat: a flat octagon with its top at z and a dark centre. No weapon."""
    def disc(radius, lo, hi):
        ring = [(x + radius * math.cos(a), y + radius * math.sin(a))
                for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))]
        verts = [(vx, vy, h) for h in (lo, hi) for vx, vy in ring]
        faces = [(i, (i + 1) % 8, (i + 1) % 8 + 8, i + 8) for i in range(8)]
        return verts, faces + [tuple(range(7, -1, -1)), tuple(range(8, 16))]
    return [(disc(width / 2, -0.1, z), False), (disc(width * 0.22, z - 0.05, z + 0.03), True)]


def shift(part, dx=0.0, dy=0.0, dz=0.0):
    (verts, faces), dark = part
    return ([(x + dx, y + dy, z + dz) for x, y, z in verts], faces), dark


def tube(pts, r, sides=6, bend=0.2):
    """Round pipe along a polyline. Corners are cut at 45 degrees so elbows look bent."""
    pts = [V(q) for q in pts]
    path = [pts[0]]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        d1, d2 = (b - a).normalized(), (c - b).normalized()
        k = min(bend, (b - a).length * 0.4, (c - b).length * 0.4)
        path += [b - d1 * k, b + d2 * k]
    path.append(pts[-1])
    verts, faces = [], []
    for i, q in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        up = V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0))
        u = d.cross(up).normalized()
        v = d.cross(u)
        for j in range(sides):
            a = 6.2832 * j / sides
            verts.append(tuple(q + u * (r * math.cos(a)) + v * (r * math.sin(a))))
    for i in range(len(path) - 1):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(range(sides - 1, -1, -1)))
    faces.append(tuple(range(len(verts) - sides, len(verts))))
    return (verts, faces), False


def wrap(cx, w, lo, hi, c, y0, y1, s, rng, flip=False, down=0.7):
    """A scrap plate bent round the top edge of a frame (half width w, centred at cx) onto its side.
    Three stations along y, each pushed a little off, so the plate looks hammered on. s picks the side."""
    zb = hi - (hi - lo) * down
    n = 4
    ys = [y0 + (y1 - y0) * i / (n - 1) + (rng.uniform(-0.1, 0.1) * (y1 - y0) if 0 < i < n - 1 else 0) for i in range(n)]
    verts, faces = [], []
    for y in ys:
        g, bump = rng.uniform(0.03, 0.12), rng.uniform(-0.06, 0.1)
        top0 = rng.uniform(0.0, 0.35) * w                  # where on the top the plate starts
        outer = [(top0, hi + g * 0.6), (w - c, hi + g + bump), (w + g + bump * 0.5, hi - c), (w + g, zb)]
        inner = [(px - (PLATE if i > 1 else 0), pz - (PLATE if i < 3 else 0)) for i, (px, pz) in enumerate(outer)]
        for px, pz in outer + inner[::-1]:
            verts.append((cx + s * px, y + rng.uniform(-0.02, 0.02), -pz if flip else pz))
    m = 8
    for i in range(n - 1):
        for j in range(m):
            a, b = i * m + j, i * m + (j + 1) % m
            faces.append((a, b, b + m, a + m))
    faces.append(tuple(range(m - 1, -1, -1)))
    faces.append(tuple(range(len(verts) - m, len(verts))))
    if flip != (s < 0):
        faces = [f[::-1] for f in faces]
    return (verts, faces), "accent"


def cyl(x, z, y0, y1, r):
    return loft([(y0, r, z - r, z + r, r * 0.586), (y1, r, z - r, z + r, r * 0.586)]), False, x


def put(c):
    (verts, faces), dark, x = c
    return ([(vx + x, vy, vz) for vx, vy, vz in verts], faces), dark


def C(x, z, y0, y1, r):
    return put(cyl(x, z, y0, y1, r))


def spike(x, y0, y1, r, z=0.0):
    (verts, faces) = loft([(y0, r, -r, r, r * 0.5), (y1, r * 0.08, -r * 0.08, r * 0.08, 0.004)])
    return ([(vx + x, vy, vz + z) for vx, vy, vz in verts], faces), False


def band(x, z, y, r):
    return C(x, z, y - 0.05, y + 0.05, r * 1.14)


def shear(part, k):
    (verts, faces), dark = part
    return ([(x + k * y, y, z) for x, y, z in verts], faces), dark


def to_x(part):
    """Swap x and y: a part built along y now runs along x."""
    (verts, faces), dark = part
    return ([(y, x, z) for x, y, z in verts], [f[::-1] for f in faces]), dark


def flange(x, y, z, s, r=0.32):
    return tube([(x, y, z), (x + s * 0.12, y, z)], r, sides=8)[0], "accent"


def pipe(route, r, clamps=2):
    out = [tube(route, r)]
    a, b = V(route[0]), V(route[1])
    for i in range(clamps):
        at = a.lerp(b, (i + 1) / (clamps + 1))
        out.append((tube([at - V((0, 0.06, 0)), at + V((0, 0.06, 0))], r * 1.7, sides=8)[0], False))
    end = V(route[-1])
    out.append((tube([end, end + (end - V(route[-2])).normalized() * 0.08], r * 1.8, sides=8)[0], False))
    return out


def material(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


def sheet(prefix, families, make_params, make_parts, angle=(-0.55, 0.45, 0.7), cell_size=(W, H), cols=4, label=None, label_size=0.9, label_drop=0.45):
    """4 x 4 variants, rendered from an angle and from the top, plus their seeds as json."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    grey, dark, wire = material("grey", (0.45, 0.45, 0.47)), material("dark", (0.07, 0.06, 0.06)), \
        material("wire", (0.02, 0.02, 0.02))
    picks, cells, labels = {}, {}, {}
    for letter, family in families:
        for col in range(cols):
            vid = f"{letter}{col + 1:02d}"
            picks[vid] = make_params(family, random.Random(vid))
            cell = cells[vid] = []
            for (verts, faces), is_dark in make_parts(picks[vid]):
                me = bpy.data.meshes.new(vid)
                me.from_pydata(verts, [], faces)
                me.materials.append(dark if is_dark and is_dark != "accent" else grey)
                me.materials.append(wire)
                ob = bpy.data.objects.new(vid, me)
                sc.collection.objects.link(ob)
                mod = ob.modifiers.new("wire", "WIREFRAME")
                mod.thickness, mod.use_replace, mod.material_offset = 0.035, False, 1
                cell.append(ob)
            text = bpy.data.curves.new(vid, "FONT")
            text.body, text.size, text.align_x = label(vid, picks[vid]) if label else vid, label_size, "CENTER"
            labels[vid] = bpy.data.objects.new(vid + "_t", text)
            labels[vid].data.materials.append(material(vid + "_t", (1, 1, 1)))
            sc.collection.objects.link(labels[vid])
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.view_settings.view_transform = "Standard"
    shading = sc.display.shading
    shading.light, shading.color_type, shading.show_cavity = "STUDIO", "MATERIAL", True
    shading.background_type, shading.background_color = "VIEWPORT", (0.12, 0.13, 0.16)
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.12, 0.13, 0.16)
    for name, view in (("angle", V(angle)), ("top", V((0, 0, 1)))):
        view = view.normalized()
        x_axis = V((0, 1, 0)).cross(view).normalized()
        rot = mathutils.Matrix((x_axis, view.cross(x_axis), view)).transposed().to_quaternion()
        right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
        (cw, ch), rows = cell_size, len(families)
        for row, (letter, _) in enumerate(families):
            for col in range(cols):
                vid = f"{letter}{col + 1:02d}"
                at = right * (col * cw) - up * (row * ch)
                for ob in cells[vid]:
                    ob.location = at - V((0, picks[vid]["length"] / 2, 0))
                labels[vid].location, labels[vid].rotation_euler = at - up * (ch * label_drop) + view * 6, rot.to_euler()
        cam.ortho_scale = max(ch * rows, cw * cols)
        co.location = right * (cw * (cols - 1) / 2) - up * (ch * (rows - 1) / 2) + view * 200
        co.rotation_euler = rot.to_euler()
        sc.render.resolution_x, sc.render.resolution_y = int(2000 * cw * cols / (ch * rows)), 2000
        sc.render.filepath = D + f"journal/{prefix}_{name}.png"
        bpy.ops.render.render(write_still=True)
    json.dump(picks, open(D + prefix + ".json", "w"), indent=1)
