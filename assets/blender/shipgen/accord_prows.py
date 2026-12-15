"""Variation sheet of Iron Accord prows: flat bevelled armour blocks (point math, no booleans).
Run:  Blender -b --python accord_prows.py
Writes journal/accord_prows_angle.png, accord_prows_top.png and accord_prows.json (the picks, with seeds).
Parts overlap and are not welded: this is a shape sheet, not a kit."""
import json, math, os, random
import bpy, mathutils

D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
W, H = 9.0, 10.0           # sheet cell, m
SMALL, MEDIUM = 1.0, 1.5   # hardpoint mount widths, m (weapons are mapped to hardpoints in the game)
JOINT = (1.6, -0.85, 0.85, 0.35)   # half width, bottom, top, chamfer: every Accord part joins with this face
COLLAR = 0.3               # m the joint face stands out of a part
FAMILIES = (("A", "block"), ("B", "hammer"), ("C", "wedge"), ("D", "jaws"))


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


def collar(y0, y1):
    half, lo, hi, c = JOINT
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


def params(family, rng):
    p = dict(family=family, length=rng.uniform(5.0, 7.0), width=rng.uniform(2.0, 2.6),
             top=rng.uniform(0.8, 1.2), bottom=rng.uniform(0.9, 1.3), chamfer=rng.uniform(0.3, 0.7),
             nose_w=rng.uniform(0.5, 0.75), nose_h=rng.uniform(0.45, 0.8), shoulder=rng.uniform(0.45, 0.7),
             bridge=rng.choice(("block", "stepped", "tower")), cheeks=rng.random() < 0.6,
             chin=rng.random() < 0.6, plates=rng.randint(1, 3))
    rng.random()                                        # keeps the seeds of the first sheet
    if family == "hammer":
        p.update(width=rng.uniform(1.4, 1.8), head_w=rng.uniform(2.7, 3.5), head_l=rng.uniform(1.4, 2.4))
    if family == "wedge":
        p.update(nose_w=rng.uniform(0.12, 0.3), nose_h=rng.uniform(0.25, 0.45), shoulder=rng.uniform(0.2, 0.4))
    if family == "jaws":
        p.update(jaw_l=rng.uniform(1.8, 2.8), jaw_w=rng.uniform(0.4, 0.55))
    return p


def parts(p):
    """List of (mesh, dark) for one prow. +Y is the nose, the flat aft face sits at y = 0."""
    L, w, t, b, c = p["length"], p["width"], p["top"], p["bottom"], p["chamfer"]
    ys, nw, nh = L * p["shoulder"], w * p["nose_w"], p["nose_h"]
    end = L - p.get("jaw_l", 0.0)                       # jaws: the hull stops short, two jaws go on
    ys = min(ys, end - 0.5)
    out = [(loft([(0, w, -b, t, c), (0.5, w, -b, t, c), (ys, w, -b, t, c),
                  (end, nw, -b * nh, t * nh, c)]), False)]
    if p["family"] == "jaws":
        nw = MEDIUM / 2 + 0.05 + 2 * p["jaw_w"]         # the gap between the jaws holds a medium mount
        out = [(loft([(0, w, -b, t, c), (0.5, w, -b, t, c), (ys, w, -b, t, c),
                      (end, nw, -b * nh, t * nh, c)]), False)]
    out.append(collar(-COLLAR, 0.1))
    front_w = nw
    if p["family"] == "hammer":
        hw, hl = p["head_w"], p["head_l"]
        out.append((loft([(L - hl, hw * 0.8, -b * 0.7, t * 0.7, c), (L - hl * 0.6, hw, -b * 0.8, t * 0.8, c),
                          (L - 0.1, hw, -b * 0.6, t * 0.6, c), (L + 0.4, hw * 0.75, -b * 0.35, t * 0.35, c)]), False))
        front_w, end = hw * 0.75, L + 0.4
    if p["family"] == "jaws":
        jw = p["jaw_w"]
        for s in (-1, 1):
            x = s * (nw - jw)
            verts, faces = loft([(end - 0.4, jw, -b * nh, t * nh, 0.25), (L - 0.6, jw, -b * nh, t * nh, 0.25),
                                 (L, jw * 0.6, -b * nh * 0.6, t * nh * 0.6, 0.2)])
            out.append((([(vx + x, vy, vz) for vx, vy, vz in verts], faces), False))
    # bridge: one to three blocks on the deck, and a dark view slit under the front edge
    y0, y1, bw = 0.6, ys * 0.9, w * 0.55
    tiers = {"block": [(y0, y1, bw, 0.55)], "stepped": [(y0, y1, bw, 0.35), (y0, y1 * 0.7, bw * 0.7, 0.75)],
             "tower": [(y0, y1 * 0.8, bw * 0.8, 0.35), (y0 + 0.2, y0 + 1.3, bw * 0.45, 1.3)]}[p["bridge"]]
    for a0, a1, half, height in tiers:
        out.append((loft([(a0, half, t - 0.1, t + height, 0.15), (a1 - 0.3, half, t - 0.1, t + height, 0.15),
                          (a1 + 0.2, half * 0.8, t - 0.1, t + height * 0.45, 0.1)]), False))
    a0, a1, half, height = tiers[-1]
    out.append((box(0, a1 - 0.25, a1 + 0.08, half * 0.6, t + height * 0.52, t + height * 0.68, 0.02), "glow"))
    if p["cheeks"]:
        for s in (-1, 1):
            out.append((box(s * w, 0.8, ys - 0.2, 0.28, -b * 0.55, t * 0.45, 0.16), False))
    if p["chin"]:
        out.append((loft([(0.8, w * 0.6, -b - 0.5, -b + 0.2, 0.25), (ys, w * 0.6, -b - 0.5, -b + 0.2, 0.25),
                          (end - 0.3, nw * 0.7, -b * nh - 0.25, -b * nh + 0.2, 0.2)]), False))
    # add-on armour plates along the two deck edges
    step = (ys - 0.6) / p["plates"]
    for i in range(p["plates"]):
        for s in (-1, 1):
            out.append((box(s * w * 0.72, 0.6 + i * step, 0.6 + (i + 1) * step - 0.15,
                            w * 0.14, t - 0.05, t + 0.12, 0.05), "accent"))
    # attachment sockets on both sides of the aft end
    for s in (-1, 1):
        out.append((box(s * (w * 0.97), 0.15, 0.75, 0.12, -0.3, 0.3, 0.1), True))
    if p["family"] != "jaws":                           # a second slit across the blunt nose
        out.append((box(0, end - 0.05, end + 0.02, front_w * 0.7, -0.06, 0.06, 0.02), "glow"))
    # hardpoint mounts
    if p["family"] == "block":
        y = ys + (end - ys) * 0.4
        out += mount(0, y, t * (1 - 0.4 * (1 - nh)) + 0.3, MEDIUM)
    if p["family"] == "wedge":
        out += mount(0, ys + 0.9, t + 0.1, MEDIUM)
    if p["family"] == "hammer":
        for side in (-1, 1):
            out += mount(side * (p["head_w"] - 0.8), L - p["head_l"] * 0.45, t * 0.8 + 0.12, SMALL)
    if p["family"] == "jaws":
        out += mount(0, end + 0.55, 0.15, MEDIUM)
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


if __name__ == "__main__":
    sheet("accord_prows", FAMILIES, params, parts)
