"""Sol "Zenith" class template. Run inside Blender. Rebuilds the open file from the numbers below."""
import bisect, bmesh, bpy, math
from mathutils import Matrix, Vector

# ---- parameters ----
CORE_RADIUS = 3.0     # m. Set by class.
CORE_SEGMENTS = 32
CORE_RINGS = 16

NOSE_RADIUS = 4.0     # m. Length and height, before narrowing.
CORE_SHOWING = 1.0    # m of core visible on each side of the nose, from above
# variance 1: nose profile
BODY_LENGTH = 3.0     # m of straight body, core centre to where the point starts. range 2.6 .. 3 .. 4.5
NOSE_POINT = 0.0      # -1 almost flat .. 0 round (hero) .. 1 pointed
POINT_DEPTH = (0.8, 4.0, 6.0)    # m the front reaches past the body, at -1, 0, 1
POINT_CURVE = (0.5, 0.5, 1.0)    # profile (1 - u^2)^k: 0.5 round, 1 gentle point. Always joins the body smoothly.
NOSE_TAIL = 1.2       # m the rounded top and bottom ends reach back past the core centre
SHELL_THICKNESS = 0.1
SHELL_GAP = 0.1       # m between the shell and the core
NOSE_FLARE = 0.3      # m the back ends bend outward at their tips
NOSE_FLARE_START = 1.2  # y where the bend begins
NOSE_FLARE_ROWS = 4   # cuts along the bent part
NOSE_AROUND = 48      # points around the shell (multiple of 4)
NOSE_DOME_ROWS = 8    # cuts along the curved front
NOSE_LIP_DEPTH = 0.8  # m of inside wall behind the back lip. The rest is never seen, so it is not built.

# decoration: Sol glow band (primary parts only)
BAND_WIDTH = 1.9      # m at the front, the widest place, including the slopes
BAND_RISE = 0.12      # m the rim stands above the surface at the middle line
BAND_GLOW_RISE = 0.07 # m the glow stands above the surface (below the rim)
BAND_GLOW_SHARE = 0.38  # part of the width that glows
BAND_END_GAP = 0.15   # m the points stop short of the tail ends
BAND_STATIONS = 64    # cuts along the band
BAND_SLOPE_STEPS = 4  # cuts across each outer slope

# face colour codes the game reads
PRIMARY, SECONDARY, GLOW, ENGINE = (1,0,0,1), (0,1,0,1), (1,1,0,1), (0,0,1,1)
# Sol colours for screens only
PREVIEW = {PRIMARY: (0.07,0.033,0.014,1), SECONDARY: (0.74,0.41,0.036,1),
           GLOW: (1,0.75,0.03,1), ENGINE: (1,0.39,0.013,1)}

DIR = "/Users/ryan/Projects/deep-march-shipgen/assets/blender/shipgen/"


def paint(obj, code):
    a = obj.data.color_attributes.new("Attribute", 'FLOAT_COLOR', 'CORNER')
    for d in a.data:
        d.color = code


def point_shape():
    """(depth, curve) of the nose front for NOSE_POINT."""
    i0, mix = (1, NOSE_POINT) if NOSE_POINT >= 0 else (0, NOSE_POINT + 1)
    return (POINT_DEPTH[i0] + (POINT_DEPTH[i0 + 1] - POINT_DEPTH[i0]) * mix,
            POINT_CURVE[i0] + (POINT_CURVE[i0 + 1] - POINT_CURVE[i0]) * mix)


def nose_slice(x, samples=600):
    """Outline of the nose cut at side offset x: top tail end -> front -> bottom tail end.
    Returns a function t (0..1, by distance) -> point on the outer surface."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    off = min(abs(x) / a, 0.999)
    rear = -NOSE_TAIL + BAND_END_GAP
    top = [Vector((x, rear, h * math.sqrt(1 - off ** 2))), Vector((x, BODY_LENGTH, h * math.sqrt(1 - off ** 2)))]
    f_front = math.asin(off ** (1 / (2 * curve)))      # where the dome gets as narrow as x
    for k in range(1, samples + 1):
        f = math.pi / 2 + (f_front - math.pi / 2) * k / samples
        across = math.sin(f) ** (2 * curve)
        top.append(Vector((x, BODY_LENGTH + depth * math.cos(f), h * math.sqrt(max(across ** 2 - off ** 2, 0)))))
    line = top + [Vector((p.x, p.y, -p.z)) for p in top[-2::-1]]
    dist = [0.0]
    for p0, p1 in zip(line, line[1:]):
        dist.append(dist[-1] + (p1 - p0).length)

    def at(t):
        d = t * dist[-1]
        i = min(max(bisect.bisect_left(dist, d), 1), len(line) - 1)
        w = (d - dist[i - 1]) / max(dist[i] - dist[i - 1], 1e-9)
        return line[i - 1].lerp(line[i], w)
    return at


def nose_normal(p):
    """Outward direction of the nose surface at p."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    u = min(max((p.y - BODY_LENGTH) / depth, 0.0), 0.9999)
    ny = 4 * curve * u * max(1 - u * u, 0) ** (2 * curve - 1) / depth
    n = Vector((2 * p.x / a ** 2, ny, 2 * p.z / h ** 2))
    return n.normalized() if n.length > 1e-6 else Vector((0, 1, 0))


def band_section(t):
    """Points across the band at station t (0..1), left to right, and which strips glow.
    The glow is flat from left to right. The outside of the rim eases down until it runs into the body."""
    g = BAND_GLOW_SHARE
    crest, outer = g + 0.04, g + 0.12          # rim: short wall up from the glow, then a flat top
    taper = max(math.sin(math.pi * t), 0.0) ** 0.8
    half, lift = BAND_WIDTH / 2 * taper, min(taper * 3, 1)
    mid = nose_slice(0)(t)
    up = nose_normal(mid)

    def surface(v):
        return nose_slice(v * half)(t)

    def level(v, rise):                        # on a flat plane `rise` above the middle line
        p = surface(v)
        return p + up * ((mid - p).dot(up) + rise * lift)

    # the glow is flat, so it needs only its two edges
    side = [(g, level, BAND_GLOW_RISE), (crest, level, BAND_RISE), (outer, level, BAND_RISE)]
    right = [(v, fn(v, rise)) for v, fn, rise in side]
    left = [(-v, fn(-v, rise)) for v, fn, rise in side]
    for sign, half_row in ((1, right), (-1, left)):
        # the rim's offset from the body fades out as a curve, so it stays above the body and ends flat on it
        off = half_row[-1][1] - surface(sign * outer)
        for k in range(1, BAND_SLOPE_STEPS + 1):
            w = k / BAND_SLOPE_STEPS
            v = sign * (outer + (1 - outer) * w)
            p = surface(v)
            half_row.append((v, p + off * (1 - w) ** 2.2 + nose_normal(p) * 0.008 * w))  # a hair above, never crossing
    return left[::-1] + right


def glow_band(obj, stations=BAND_STATIONS):
    """Raised band over the nose, pointed at both ends, widest at the front, with a flat inset glow."""
    g = BAND_GLOW_SHARE
    rows = [band_section(i / stations) for i in range(stations + 1)]
    section = [v for v, _ in rows[0]]
    cols = [[row[j][1] for row in rows] for j in range(len(section))]
    bm = bmesh.new(); bm.from_mesh(obj.data)
    layer = bm.loops.layers.float_color["Attribute"]
    verts = [[bm.verts.new(p) for p in col] for col in cols]
    new_faces = {}
    for j in range(len(section) - 1):
        code = GLOW if max(abs(section[j]), abs(section[j + 1])) <= g + 1e-6 else PRIMARY
        for i in range(stations):
            quad = (verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i])
            f = bm.faces.new(quad)
            f.normal_update()
            if f.normal.dot(nose_normal(f.calc_center_median())) < 0:
                f.normal_flip()
            f.smooth = True
            for loop in f.loops:
                loop[layer] = code
            new_faces[f] = code
    # hard edges on the band: only where glow meets primary
    for e in {e for f in new_faces for e in f.edges}:
        e.smooth = len({new_faces[f] for f in e.link_faces if f in new_faces}) < 2
    bm.to_mesh(obj.data); bm.free()


def nose_shell():
    """Half ellipsoid + straight band, cut back to stay SHELL_GAP away from the core. No boolean:
    each lengthwise strip just stops where it would get too close."""
    half_w, r = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    keep = CORE_RADIUS + SHELL_GAP
    n, dome = NOSE_AROUND, NOSE_DOME_ROWS
    verts, faces = [], []

    # where a strip ends, measured on the inner wall so the gap is true there.
    # Sides: stop short of the core. Top and bottom: rounded tail that reaches back past it.
    ia, ih = half_w - SHELL_THICKNESS, r - SHELL_THICKNESS
    tail_half_width = ia * math.sqrt((ih ** 2 - keep ** 2) / (ih ** 2 - ia ** 2))  # where the two meet

    def inner_edge(q):
        ix, iz = ia * math.cos(q), ih * math.sin(q)
        need = keep ** 2 - ix * ix - iz * iz
        if need > 0:
            end = math.sqrt(need)
        else:
            end = -NOSE_TAIL * math.sqrt(max(1 - (ix / tail_half_width) ** 2, 0))
        return Vector((ix, end, iz))

    # space the strips evenly along the cut edge, so the curve stays smooth where it turns fast
    # one quarter is spaced, then mirrored, so left/right and top/bottom match exactly
    dense = [math.pi / 2 * k / 4000 for k in range(4001)]
    length = [0.0]
    for a0, a1 in zip(dense, dense[1:]):
        length.append(length[-1] + (inner_edge(a1) - inner_edge(a0)).length)
    quarter, k, m = [], 0, n // 4
    for i in range(m + 1):
        while k < 4000 and length[k] < length[-1] * i / m - 1e-9:
            k += 1
        quarter.append(dense[k])
    quarter[-1] = math.pi / 2
    half = quarter + [math.pi - q for q in quarter[-2::-1]]
    angles = half + [2 * math.pi - q for q in half[-2:0:-1]]

    def add(p):
        verts.append(p)
        return len(verts) - 1

    t = SHELL_THICKNESS
    tip = add((0, BODY_LENGTH + depth, 0))
    out, inn = [], []
    for q in angles:
        end = inner_edge(q).y
        x, z = half_w * math.cos(q), r * math.sin(q)
        strip = []
        for k in range(1, dome + 1):
            f = math.pi / 2 * k / dome
            across = math.sin(f) ** (2 * curve)
            strip.append(add((x * across, BODY_LENGTH + depth * math.cos(f), z * across)))
        bend = max(end, NOSE_FLARE_START)           # straight to here in one face, then cuts for the flare
        strip += [add((x, bend + (end - bend) * k / NOSE_FLARE_ROWS, z)) for k in range(NOSE_FLARE_ROWS + 1)]
        out.append(strip)
        x, z = (half_w - t) * math.cos(q), (r - t) * math.sin(q)
        front = min(end + NOSE_LIP_DEPTH, BODY_LENGTH)
        bend = max(end, min(front, NOSE_FLARE_START))
        inn.append([add((x, front, z))] +
                   [add((x, bend + (end - bend) * k / NOSE_FLARE_ROWS, z)) for k in range(NOSE_FLARE_ROWS + 1)])
    for i in range(n):
        j = (i + 1) % n
        s0, s1 = out[i], out[j]
        faces.append((tip, s0[0], s1[0]))
        faces += [(s0[k], s0[k + 1], s1[k + 1], s1[k]) for k in range(len(s0) - 1)]
        faces.append((s0[-1], inn[i][-1], inn[j][-1], s1[-1]))      # back lip
        faces += [(inn[i][k + 1], inn[i][k], inn[j][k], inn[j][k + 1])   # short inside wall
                  for k in range(len(inn[i]) - 1)]
    me = bpy.data.meshes.new("appendage_1-nose")
    me.from_pydata(verts, [], faces)
    me.update()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)   # strips that end before the flare
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(me); bm.free()
    me.set_sharp_from_angle(angle=math.radians(35))
    o = bpy.data.objects.new("appendage_1-nose", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def flare(obj):
    """Bend the back ends of the nose (shell and band together) outward, more toward the tips."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    for v in obj.data.vertices:
        if v.co.y < NOSE_FLARE_START:
            w = (NOSE_FLARE_START - v.co.y) / (NOSE_FLARE_START + NOSE_TAIL)
            v.co += Vector((v.co.x / a ** 2, 0, v.co.z / h ** 2)).normalized() * NOSE_FLARE * w ** 2
    obj.data.update()


def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=CORE_RADIUS, segments=CORE_SEGMENTS, ring_count=CORE_RINGS)
    core = bpy.context.object
    core.name = core.data.name = "core_1-orb"
    bpy.ops.object.shade_smooth()
    paint(core, SECONDARY)

    nose = nose_shell()
    paint(nose, PRIMARY)
    glow_band(nose)
    flare(nose)


def render(name, view, wire=True, frame=None):
    """view: 'top' (nose = up), 'side' (nose = right), 'angle' (front) or 'back'."""
    sc = bpy.context.scene
    meshes = [o for o in sc.objects if o.type == 'MESH']
    temp, mats = [], {}

    def mat(color):
        if color not in mats:
            mats[color] = bpy.data.materials.new("preview"); mats[color].diffuse_color = color
        return mats[color]

    grey = (0.55, 0.55, 0.55, 1)
    for o in meshes:
        data = o.data.color_attributes["Attribute"].data
        o.data.materials.clear()
        for p in o.data.polygons:
            code = tuple(round(v) for v in data[p.loop_start].color)
            m = mat((grey if code != GLOW else PREVIEW[GLOW]) if wire else PREVIEW[code])
            if m.name not in o.data.materials:
                o.data.materials.append(m)
            p.material_index = o.data.materials.find(m.name)
        if wire:
            w = o.copy(); w.data = o.data.copy(); sc.collection.objects.link(w)
            w.data.materials.clear(); w.data.materials.append(mat((0.05, 0.05, 0.05, 1)))
            for p in w.data.polygons:
                p.material_index = 0
            mod = w.modifiers.new("w", 'WIREFRAME'); mod.thickness = 0.018; mod.use_even_offset = False
            temp.append(w)
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    size = max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam); temp.append(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = frame[0] if frame else size * 1.35
    d = Vector({'top': (0, 0, 1), 'side': (1, 0, 0), 'angle': (-1, 1, 0.8), 'back': (-0.5, -1, 0.35)}[view]).normalized()
    center = Vector([(max(p[i] for p in pts) + min(p[i] for p in pts)) / 2 for i in range(3)])
    if frame:
        center = Vector(frame[1])   # fixed framing, so variants can be compared
    cam.location = center + d * 100
    cam.rotation_euler = (0, 0, 0) if view == 'top' else (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'MATERIAL'
    sc.render.resolution_x = sc.render.resolution_y = 800
    sc.render.film_transparent = False
    sc.render.filepath = DIR + "journal/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in meshes:
        o.data.materials.clear()
    for m in mats.values():
        bpy.data.materials.remove(m)
    bpy.data.orphans_purge(do_recursive=True)


def render_game(name, view, frame=None):
    """Approximation of the in-game look: Sol materials (data/factions/sol.tres), sun light, dark space."""
    src = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    sc = bpy.data.scenes.new("game_preview")
    made, mats = [], {}
    looks = {PRIMARY: (0.8, 0.45, 0.0, 0.0), SECONDARY: (1.0, 0.15, 0.6, 0.0), GLOW: (0.0, 0.5, 0.0, 1.6),
             ENGINE: (0.0, 0.5, 0.0, 1.6)}   # metallic, roughness, clearcoat, emission
    for code, (metal, rough, coat, glow) in looks.items():
        m = bpy.data.materials.new("game"); m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = PREVIEW[code]
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Emission Color"].default_value = PREVIEW[code]
        b.inputs["Emission Strength"].default_value = glow
        mats[code] = m
    for o in src:
        c = o.copy(); c.data = o.data.copy(); sc.collection.objects.link(c); made.append(c)
        data = c.data.color_attributes["Attribute"].data
        c.data.materials.clear()
        for m in mats.values():
            c.data.materials.append(m)
        for p in c.data.polygons:
            p.material_index = list(mats).index(tuple(round(v) for v in data[p.loop_start].color))
    world = bpy.data.worlds.new("space"); world.use_nodes = True; sc.world = world
    nt = world.node_tree
    out = nt.nodes["World Output"]
    seen, lit = nt.nodes["Background"], nt.nodes.new("ShaderNodeBackground")
    seen.inputs["Color"].default_value = (0.004, 0.005, 0.01, 1)
    lit.inputs["Color"].default_value = (0.25, 0.27, 0.33, 1)   # what the metal reflects
    path, mix = nt.nodes.new("ShaderNodeLightPath"), nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(lit.outputs[0], mix.inputs[1]); nt.links.new(seen.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    for energy, color, d in ((4.0, (1, 0.95, 0.85), (-0.6, 0.4, 0.7)), (1.2, (0.6, 0.7, 1), (0.8, -0.5, 0.3))):
        l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
        l.data.energy = energy; l.data.color = color
        l.rotation_euler = (-Vector(d)).to_track_quat('-Z', 'Y').to_euler()
        sc.collection.objects.link(l); made.append(l)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); made.append(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = frame[0] if frame else 13.0
    d = Vector({'top': (0, 0, 1), 'side': (1, 0, 0), 'angle': (-1, 1, 0.8)}[view]).normalized()
    cam.location = Vector(frame[1] if frame else (0, 2, 0)) + d * 100
    cam.rotation_euler = (0, 0, 0) if view == 'top' else (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'BLENDER_EEVEE'
    sc.view_settings.view_transform = 'Standard'
    sc.render.resolution_x = sc.render.resolution_y = 800
    sc.render.filepath = DIR + "journal/" + name + ".png"
    bpy.ops.render.render(write_still=True, scene=sc.name)
    bpy.data.scenes.remove(sc)
    for o in made:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in mats.values():
        bpy.data.materials.remove(m)
    bpy.data.worlds.remove(world)
    bpy.data.orphans_purge(do_recursive=True)
