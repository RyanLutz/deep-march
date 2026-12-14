"""Variation sheet of Luminary front crescents (point math, no booleans).
Run:  Blender -b --python crescents.py      Writes journal/crescents_sheet.png and crescents_sheet.json (seeds)."""
import json, math, os, random
import bmesh, bpy, mathutils
import numpy as np
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
CORE_R = 2.0
NU, NV = 120, 240          # rings from the nose pole, points around it
CUTTER = (128, 64)         # segments of the core cutter sphere
SMALL, MEDIUM = 1.0, 1.5   # weapon mount widths
FLARE_HEIGHT, FLARE_WIDTH = 0.25, 1.0  # lip around the core
CORE_GAP = 0.1
CORE_CLEAR = 2.35                      # m from the centre: glow lines stay outside this
PORT = 0.75                            # width of each of the four ports in the quad layout


def radius(d, a, b, c, n):
    """Distance to a half superellipsoid along d. n = plan outline: <2 pointed, 2 round, >2 blunt."""
    plan = (abs(d.x / a) ** n + abs(d.y / b) ** n) ** (2 / n)
    return (plan + (d.z / c) ** 2) ** -0.5


def smooth_max(r1, r2, k=9.0):
    return (r1 ** k + r2 ** k) ** (1 / k)


def soft(edge_distance, w=0.07):
    """1 inside (distance > 0), 0 outside, with a ramp so the grid draws a clean edge."""
    t = min(1.0, max(0.0, edge_distance / w + 0.5))
    return t * t * (3 - 2 * t)


def smooth_step_off(x, half):
    """1 inside the keel, falling to 0 over 0.4 m outside it."""
    return 1.0 - soft(abs(x) - half - 0.2, 0.4)


# Glow decorations: the Zenith nose style (zenith.py), but they start at the leading edge and run back.
GLOW_RISE, RIM_RISE = 0.07, 0.12        # m above the surface
LIP = (0.032, 0.096, 0.4)               # m out from the glow edge: wall top, end of the flat rim, foot of the slope
FILLET = 0.15                           # m rounding where shapes meet
# per column: centre line, pairs, dot, circle
MIXES = ((True, 1, False, False), (True, 1, True, False), (True, 1, False, True),
         (False, 2, False, False), (True, 0, True, True), (True, 2, False, False))


def smooth_min(a, b):
    h = np.maximum(FILLET - np.abs(a - b), 0.0) / FILLET
    return np.minimum(a, b) - h * h * FILLET * 0.25


def reach(p, x0, y0, dx, dy, core_clear):
    """How far a line can run from (x0, y0) before the outline, the back edge, a port or the core."""
    r = 0.0
    while r < 9.0:
        x, y = x0 + dx * r, y0 + dy * r
        u = (abs(x / p["a"]) ** p["n"] + abs(y / p["b"]) ** p["n"]) ** (1 / p["n"])
        port = p["layout"] in ("twin", "quad") and abs(abs(x) - 0.62 * p["a"]) < 0.65 and \
            y > p["b"] * (1 - 0.62 ** p["n"]) ** (1 / p["n"]) - 0.6
        if (r > 0.6 and u > 0.9) or y < 0.45 or port or (core_clear and math.hypot(x, y) < CORE_CLEAR):
            break
        r += 0.03
    return r


def glow_shapes(x, y, p):
    """Each glow shape as (signed distance to it, lip scale). Lines taper to a point as on the Zenith."""
    ax, w = np.abs(x), p["width"] / 2
    front = p["b"]
    single, keel = p["layout"] == "single", p["layout"] in ("keel", "quad")
    hub = front - (1.2 if single else 0.0)          # behind the medium port
    one = np.ones(x.shape)

    def tapered(distance, t):                        # t: 0 = full width, 1 = the point
        taper = np.maximum(np.cos(math.pi / 2 * t), 0.0) ** 0.8
        return distance - w * taper, np.clip(taper * 3, 0.04, 1.0)

    def line(x0, y0, x1, y1, both=False):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((ax - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy), 0.0, 1.0)
        return tapered(np.hypot(ax - x0 - t * dx, y - y0 - t * dy), np.abs(2 * t - 1) if both else t)

    if p["line"]:
        start = hub - 0.3
        length = reach(p, 0.0, start, 0.0, -1.0, not keel)      # on the keel it runs over the core
        if length > 0.6:
            yield line(0.0, start, 0.0, start - length, both=single)
    tip = front * 0.9
    clear = math.degrees(math.asin(min(0.95, (CORE_CLEAR + 0.1) / tip)))    # the pairs pass beside the core
    for k in range(max(p["pairs"], 1) if single else p["pairs"]):
        ang = math.radians(max(p["angles"][k], clear + 13 * k))
        dx, dy = math.sin(ang), -math.cos(ang)
        length = reach(p, 0.0, tip, dx, dy, False)
        yield line(0.0, tip, dx * length, tip + dy * length)
    if p["dot"] and not single:
        yield np.hypot(ax, y - (front - 0.85)) - p["dot"] / 2, one
    radius = min(p["circle"], hub - CORE_CLEAR) if p["circle"] else 0.0
    if radius > 0.6:                                 # the back part of a circle, pointed at both ends
        half = 0.02
        while half < math.pi * 0.8:
            cx, cy = radius * math.sin(half), hub - radius * math.cos(half)
            if cy < 0.45 or (abs(cx / p["a"]) ** p["n"] + abs(cy / p["b"]) ** p["n"]) ** (1 / p["n"]) > 0.9:
                break
            half += 0.02
        theta = np.clip(np.arctan2(ax, hub - y), 0.0, half)
        yield tapered(np.hypot(ax - radius * np.sin(theta), y - hub + radius * np.cos(theta)), theta / half)


def glow_distance(x, y, p):
    """Signed distance in the top view to the glow (below 0 is inside), and the lip scale there."""
    d, scale = np.full(x.shape, 9.0), np.ones(x.shape)
    for di, si in glow_shapes(x, y, p):
        scale = np.where(di < d, si, scale)
        d = smooth_min(d, di)
    return d, scale


def relief(d):
    """Height above the shell at distance d from the glow edge: flat glow, raised rim, slope."""
    return np.interp(d, (0.0, LIP[0], LIP[1], (LIP[1] + LIP[2]) / 2, LIP[2]),
                     (GLOW_RISE, RIM_RISE, RIM_RISE, RIM_RISE / 2, 0.0))


# The maps are a top view of the whole part; faces that do not face up use the blank corner.
MAP_X, MAP_Y, MAP_SIZE = (-6.0, 6.0), (-4.0, 7.0), 1024


def image(name, rgb, data):
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    img = bpy.data.images.new(name, MAP_SIZE, MAP_SIZE, alpha=True)
    if data:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.dstack((rgb, np.ones(rgb.shape[:2]))).astype(np.float32).ravel())
    img.pack()
    return img


def baked_material(name, p):
    """Normal map and glow map of one variant, computed per pixel from the glow shape."""
    x = np.linspace(*MAP_X, MAP_SIZE)
    y = np.linspace(*MAP_Y, MAP_SIZE)
    x, y = np.meshgrid(x, y)
    flat_y = y + p["sweep"] * np.minimum(1.0, np.abs(x) / p["a"]) ** 2.5     # undo the horn sweep
    d, lip = glow_distance(x, flat_y, p)
    dy, dx = np.gradient(relief(np.where(d > 0, d / lip, d)), (MAP_Y[1] - MAP_Y[0]) / MAP_SIZE, (MAP_X[1] - MAP_X[0]) / MAP_SIZE)
    n = np.dstack((-dx, -dy, np.ones_like(dx)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    px = (MAP_X[1] - MAP_X[0]) / MAP_SIZE
    glow = np.clip(0.5 - d / px, 0.0, 1.0)          # one pixel of soft edge
    n[:8, :8] = (0, 0, 1)
    glow[:8, :8] = 0

    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (0.5, 0.5, 0.52, 1)
    m.use_nodes = True
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    nodes.clear()
    out, bsdf = nodes.new("ShaderNodeOutputMaterial"), nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.5
    ntex, gtex, nmap, mix = (nodes.new(t) for t in
                             ("ShaderNodeTexImage", "ShaderNodeTexImage", "ShaderNodeNormalMap", "ShaderNodeMix"))
    ntex.image = image(name + "_normal", n * 0.5 + 0.5, True)
    gtex.image = image(name + "_glow", np.dstack((glow, glow, glow)), True)
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (0.22, 0.22, 0.24, 1)
    mix.inputs["B"].default_value = (1.0, 0.5, 0.02, 1)
    bsdf.inputs["Emission Color"].default_value = (1.0, 0.5, 0.02, 1)
    link(ntex.outputs["Color"], nmap.inputs["Color"])
    link(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    link(gtex.outputs["Color"], mix.inputs["Factor"])
    link(mix.outputs["Result"], bsdf.inputs["Base Color"])
    link(gtex.outputs["Color"], bsdf.inputs["Emission Strength"])
    link(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def plain_material():
    m = bpy.data.materials.get("crescent_plain") or bpy.data.materials.new("crescent_plain")
    m.diffuse_color = (0.5, 0.5, 0.52, 1)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.22, 0.22, 0.24, 1)
    b.inputs["Roughness"].default_value = 0.5
    return m


def shape(p):
    verts = []
    for i in range(NU + 1):
        th = (i / NU) * math.pi / 2           # 0 = straight ahead, 90 = back plane
        for j in range(NV):
            ph = 2 * math.pi * j / NV
            d = V((math.sin(th) * math.cos(ph), math.cos(th), math.sin(th) * math.sin(ph)))
            r = radius(d, p["a"], p["b"], p["c"], p["n"])
            if p["layout"] in ("keel", "quad"):
                r = smooth_max(r, radius(d, p["kt"], p["kb"], p["kh"], 2.0))
            q = d * r
            u = math.hypot(q.x / p["a"], q.y / p["b"])
            if p["step"] and u > 0.7:
                keel = smooth_step_off(q.x, p["kt"]) if p["layout"] in ("keel", "quad") else 0.0
                q.z *= 1 - 0.45 * (1 - keel) * soft(u - 0.82, 0.08)
            q.y -= p["sweep"] * min(1.0, abs(q.x) / p["a"]) ** 2.5     # horns trail back
            verts.append(q)
    faces = []
    for i in range(NU):
        for j in range(NV):
            a, b = i * NV + j, i * NV + (j + 1) % NV
            faces.append((a, a + NV, b + NV, b))
    # back cap: the rim is swept, so one polygon over it is not flat. Strips join the top and bottom at the same x.
    ring = lambda j: NU * NV + j % NV
    for j in range(NV // 2):
        face = [ring(j), ring(j + 1), ring(NV - j - 1), ring(NV - j)]
        faces.append(tuple(dict.fromkeys(face)))           # triangles at the two tips
    return verts, faces


# user picks of another decoration for one variant
OVERRIDES = {"A05": dict(line=False, pairs=1, dot=0.9, circle=0, width=0.45, angles=(30, 55))}


def params(layout, i, rng):
    p = dict(layout=layout, a=rng.uniform(3.4, 4.6), b=rng.uniform(3.4, 4.8), c=rng.uniform(0.8, 1.3),
             n=rng.choice((1.5, 2.0, 2.0, 2.8)), sweep=rng.choice((0.0, 0.8, 1.6)), step=rng.random() < 0.35)
    line, pairs, dot, circle = MIXES[i % 6]
    p.update(kt=rng.uniform(0.75, 1.1), kh=rng.uniform(2.6, 3.3), kb=p["b"] * rng.uniform(0.9, 1.05))
    p.update(line=line, pairs=pairs, width=rng.uniform(0.36, 0.55),
             angles=(rng.uniform(24, 40), rng.uniform(48, 62)),
             dot=rng.uniform(0.7, 1.1) if dot else 0, circle=rng.uniform(1.5, 2.1) if circle else 0)
    return p


def cut(ob, bm):
    """Boolean-difference the closed bmesh (in the part's own coordinates) from the part."""
    me = bpy.data.meshes.new("cutter")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    cutter = bpy.data.objects.new("cutter", me)
    cutter.location = ob.location
    bpy.context.scene.collection.objects.link(cutter)
    mod = ob.modifiers.new("cut", "BOOLEAN")
    mod.operation, mod.object, mod.solver = "DIFFERENCE", cutter, "EXACT"
    bpy.context.view_layer.update()
    result = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    ob.data = result
    bpy.data.objects.remove(cutter)


def port_cutter(centre, width, floor, half, vertical):
    """U-shaped prism, open to the front. Flat ports cut through z, keel ports cut through x."""
    outline = [(centre - width / 2 + width * i / 24,
                floor - 0.3 * width * math.sqrt(max(0.0, 1 - (i / 12 - 1) ** 2))) for i in range(25)]
    outline += [(centre + width / 2, floor + 4), (centre - width / 2, floor + 4)]
    bm = bmesh.new()
    rings = [[bm.verts.new((h, y, u) if vertical else (u, y, h)) for u, y in outline] for h in (-half, half)]
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[1])
    return bm


def ports(p):
    """(id, width, centre across the port, port floor, vertical). Flat ports sit at x = centre, keel ports at z."""
    a, b, n = p["a"], p["b"], p["n"]
    out = []
    if p["layout"] in ("twin", "quad"):
        width = SMALL if p["layout"] == "twin" else PORT
        floor = b * (1 - 0.62 ** n) ** (1 / n) - 0.35 - p["sweep"] * 0.62 ** 2.5
        out += [("r1", width, a * 0.62, floor, False), ("l1", width, -a * 0.62, floor, False)]
    if p["layout"] == "single":
        out.append(("c1", MEDIUM, 0.0, b - 0.6, False))
    if p["layout"] in ("keel", "quad"):
        width = SMALL if p["layout"] == "keel" else PORT
        floor = p["kb"] * math.sqrt(1 - 0.68 ** 2) - 0.35
        out += [("t1", width, p["kh"] * 0.68, floor, True), ("b1", width, -p["kh"] * 0.68, floor, True)]
    return out


def cut_ports(ob, p):
    for _, width, centre, floor, vertical in ports(p):
        cut(ob, port_cutter(centre, width, floor, p["kt"] + 0.3 if vertical else 3.0, vertical))


def cut_core(ob):
    """Remove everything closer to the core than CORE_GAP, so the gap shows all round."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=CUTTER[0], v_segments=CUTTER[1], radius=CORE_R + CORE_GAP)
    cut(ob, bm)


def make(name, p, loc):
    """One variant: coarse smooth shell, core cut out, decorations only in the maps."""
    me = bpy.data.meshes.new(name)
    verts, faces = shape(p)
    me.from_pydata(verts, [], faces)
    me.update()
    for poly in me.polygons:
        poly.use_smooth = poly.index < NU * NV            # the back cap stays flat
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()                       # outward normals first: the UVs depend on which faces look up
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for i in poly.loop_indices:
            co = me.vertices[me.loops[i].vertex_index].co
            up = poly.normal.z > 0.15
            uv.data[i].uv = (((co.x - MAP_X[0]) / (MAP_X[1] - MAP_X[0]), (co.y - MAP_Y[0]) / (MAP_Y[1] - MAP_Y[0]))
                             if up else (0.0, 0.0))
    cut_core(ob)
    cut_ports(ob, p)
    me = ob.data
    me.set_sharp_from_angle(angle=math.radians(40))
    me.materials.clear()
    me.materials.append(baked_material(name, p))
    for poly in me.polygons:
        poly.material_index = 0
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    view = V((0.34, -0.2, 0.92)).normalized()
    up_hint = V((0, 1, 0))                      # nose points up the sheet
    x_axis = up_hint.cross(view).normalized()
    rot = mathutils.Matrix((x_axis, view.cross(x_axis), view)).transposed().to_quaternion()
    right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
    W, H, picks = 10.5, 8.4, {}
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=CORE_R)
    core = bpy.context.object
    core.data.materials.append(plain_material())
    core.data.polygons.foreach_set("use_smooth", [True] * len(core.data.polygons))
    for row, (letter, layout) in enumerate((("A", "twin"), ("B", "single"), ("C", "keel"), ("D", "quad"))):
        for col in range(6):
            vid = f"{letter}{col + 1:02d}"
            # D is C with four ports: same seed, same shape
            p = params(layout, col, random.Random(vid.replace("D", "C")))
            p.update(OVERRIDES.get(vid, {}))
            picks[vid] = p
            at = right * (col * W) - up * (row * H)
            make(vid, p, at)
            c = core.copy()
            c.location = at
            sc.collection.objects.link(c)
            text = bpy.data.curves.new(vid, "FONT")
            text.body, text.size, text.align_x = vid, 1.1, "CENTER"
            t = bpy.data.objects.new(vid + "_t", text)
            t.location, t.rotation_euler = at - up * 2.9 + view * 4, rot.to_euler()
            sc.collection.objects.link(t)
    bpy.data.objects.remove(core)
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", W * 6
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    co.location = right * (W * 2.5) - up * (H * 1.5 - 1.0) + view * 200
    co.rotation_euler = rot.to_euler()
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.12, 0.13, 0.16, 1)
    sc.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.0
    sun.use_shadow = False
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(-35), math.radians(-35), 0)
    sc.collection.objects.link(so)
    sc.render.resolution_x, sc.render.resolution_y = 2400, int(2400 * (H * 4) / (W * 6))
    sc.render.filepath = D + "journal/crescents_sheet.png"
    bpy.ops.render.render(write_still=True)
    json.dump(picks, open(D + "crescents_sheet.json", "w"), indent=1)


main()
