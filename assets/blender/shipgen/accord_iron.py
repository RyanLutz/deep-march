"""Heavy iron dressing of the Accord parts (system-shipgen.md, Iron Accord kit): domes, ram teeth, boiler pipes,
armour belts, periscope, pod bands, and the rivets, which are a shared normal map and not geometry."""
import math, os
import bpy
from accord_prows import box

PITCH, STRIP = 0.45, 0.21                    # rivet spacing and strip width on the built (scaled) ship, m
SIZE, COUNT = 1024, 32                       # normal map pixels; rivets across its strip
STRIP_PX, RING_PX = (1000, 1019), (0, 700, 256)   # strip rows; ring tile x, y, side
RING_RIVETS, RING_AT = 16, 0.91              # rivets round a turret ring, at this part of its radius


def ring(x, y, z, r, length, axis="y", sides=12, tag=False):
    """A faceted cylinder: along y (boilers) or upright (domes, turret rings)."""
    pts = [(r * math.cos(a), r * math.sin(a)) for a in (math.pi / sides + i * 2 * math.pi / sides for i in range(sides))]
    if axis == "y":
        verts = [(x + u, y + d, z + v) for d in (0, length) for u, v in pts]
    else:
        verts = [(x + u, y + v, z + d) for d in (0, length) for u, v in pts]
    faces = [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides) for i in range(sides)]
    return (verts, faces + [tuple(range(sides - 1, -1, -1)), tuple(range(sides, 2 * sides))]), tag


def cone(x, y, z, r, tip, sides=8):
    """A spike from a ring of radius r at (x, y, z) to the point tip."""
    forward = abs(tip[1] - y) > abs(tip[2] - z)
    verts = []
    for i in range(sides):
        a = i * 2 * math.pi / sides
        u, v = r * math.cos(a), r * math.sin(a)
        verts.append((x + u, y, z + v) if forward else (x + u, y + v, z))
    verts.append(tip)
    faces = [(i, (i + 1) % sides, sides) for i in range(sides)] + [tuple(range(sides - 1, -1, -1))]
    return (verts, faces), False


def rivet_strip(x, y0, y1, z):
    """A flat strip just above a plate that carries one row of rivets."""
    h = STRIP / 2
    return ([(x - h, y0, z), (x + h, y0, z), (x + h, y1, z), (x - h, y1, z)], [(0, 1, 2, 3)]), "rivets"


def barbette(x, y, z, half, height):
    """The seat of one turret: a riveted ring as wide as the turret, on a drum when it is raised."""
    out = [ring(x, y, z - 0.3, half * 0.82, height + 0.3, axis="z", sides=16)] if height else []
    return out + [ring(x, y, z + height - 0.08, half + 0.15, 0.1, axis="z", sides=16, tag="ring")]


def uv(verts, faces, tag):
    """One UV per face corner. Rivet faces map onto the rivets, everything else onto a flat area."""
    out = []
    for n, face in enumerate(faces):
        if tag == "rivets":
            length = verts[2][1] - verts[0][1]
            u = min(COUNT, max(1, round(length / PITCH))) / COUNT
            v0, v1 = (px / SIZE for px in STRIP_PX)
            out += [(0, v0), (0, v1), (u, v1), (u, v0)]
        elif tag == "ring" and n == len(faces) - 1:            # the top disc
            cx = sum(verts[i][0] for i in face) / len(face)
            cy = sum(verts[i][1] for i in face) / len(face)
            radius = math.dist(verts[face[0]][:2], (cx, cy))
            x0, y0, side = RING_PX
            out += [((x0 + side / 2 * (1 + (verts[i][0] - cx) / radius)) / SIZE,
                     (y0 + side / 2 * (1 + (verts[i][1] - cy) / radius)) / SIZE) for i in face]
        else:                                                   # a tiny planar map keeps valid tangents
            out += [(0.6 + verts[i][0] * 0.001 + verts[i][2] * 0.00037,
                     0.3 + verts[i][1] * 0.001 + verts[i][2] * 0.00061) for i in face]
    return out


def write_normal_map(path):
    """Domed rivets as a tangent-space normal map (OpenGL, as Blender bakes)."""
    import numpy as np
    height = np.zeros((SIZE, SIZE))
    yy, xx = np.mgrid[0:SIZE, 0:SIZE] + 0.5

    def dome_at(cx, cy, rx, ry):
        d = 1 - ((xx - cx) / rx) ** 2 - ((yy - cy) / ry) ** 2
        np.maximum(height, np.sqrt(np.clip(d, 0, None)) * min(rx, ry), out=height)

    row = (STRIP_PX[0] + STRIP_PX[1]) / 2
    for i in range(COUNT):                   # the strip is anisotropic: a round rivet is an ellipse here
        dome_at((i + 0.5) * SIZE / COUNT, row, 0.233 * SIZE / COUNT, 0.464 * (STRIP_PX[1] - STRIP_PX[0]))
    x0, y0, side = RING_PX
    for i in range(RING_RIVETS):
        a = i * 2 * math.pi / RING_RIVETS
        dome_at(x0 + side / 2 * (1 + RING_AT * math.cos(a)), y0 + side / 2 * (1 + RING_AT * math.sin(a)), 9, 9)
    dy, dx = np.gradient(height)
    n = np.dstack((-dx, -dy, np.ones_like(dx)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    rgba = np.ones((SIZE, SIZE, 4), np.float32)
    rgba[..., :3] = n * 0.5 + 0.5
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image = bpy.data.images.new("rivets", SIZE, SIZE, alpha=False, is_data=True)
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()
    bpy.data.images.remove(image)


def _bounds(pieces):
    xs, ys, zs = zip(*[v for (verts, _), _ in pieces for v in verts])
    return (min(xs), max(xs)), (min(ys), max(ys)), (min(zs), max(zs))


def _plate_rivets(pieces):
    """Rivet rows along both long edges of every armour plate."""
    out = []
    for (verts, _), tag in pieces:
        if tag != "accent" or len(verts) != 16:
            continue
        (x0, x1), (y0, y1), (_, z) = _bounds([((verts, ()), tag)])
        xs = (x0 + 0.09, x1 - 0.09) if x1 - x0 >= 0.32 else ((x0 + x1) / 2,)
        out += [rivet_strip(x, y0 + 0.04, y1 - 0.04, z + 0.008) for x in xs]
    return out


def _pipe(x, y0, y1, z, r=0.3):
    """A thick pipe with iron bands, an elbow down into the hull at each end."""
    out = [ring(x, y0, z, r, y1 - y0, sides=10)]
    n = max(2, int((y1 - y0) / 0.7))
    for i in range(n + 1):
        out.append(ring(x, y0 + (y1 - y0 - 0.14) * i / n, z, r * 1.22, 0.14, sides=10, tag="accent" if i % n == 0 else False))
    return out + [ring(x, y, z - 0.6, r * 1.05, 0.65, axis="z", sides=10) for y in (y0, y1)]


def _dome(x, y, z, r, spike):
    out = [ring(x, y, z - 0.05, r * 1.25, 0.14, axis="z", tag="accent"), ring(x, y, z, r, r * 0.55, axis="z"),
           ring(x, y, z + r * 0.55, r * 0.72, r * 0.3, axis="z")]
    return out + ([cone(x, y, z + r * 0.85, r * 0.28, (x, y, z + r * 2.3))] if spike else [])


def dress(kind, vid, p, pieces):
    """The extra pieces of one part, in the part's own frame."""
    family = vid[0]
    out = _plate_rivets(pieces)
    if kind == "spine":
        _, (y0, y1), _ = _bounds(pieces)
        mid, length, w, t = (y0 + y1) / 2, p["length"], p["width"], p["top"]
        for s in (-1, 1):
            out += _pipe(s * w * 0.6, mid - length * 0.28, mid + length * 0.28, t + 0.22)
            x, a, b, z = s * (w + 0.1), mid - length * 0.3, mid + length * 0.3, t * 0.45
            out += [(box(x, a, b, 0.16, -0.55, z, 0.07), False), rivet_strip(x, a + 0.05, b - 0.05, z + 0.008)]
    elif kind == "prow":
        _, (y0, y1), _ = _bounds(pieces)
        if family in "AB":                   # ram teeth: the block and the hammer head only
            half = max(abs(v[0]) for (verts, _), _ in pieces for v in verts if v[1] > y1 - 0.45)
            low = -p["bottom"] * (p["nose_h"] if family == "A" else 0.35)
            teeth = max(3, int(half * 2 / 0.55))
            for i in range(teeth):
                x = -half * 0.85 + half * 1.7 * i / (teeth - 1)
                out.append(cone(x, y1 - 0.35, low, 0.19, (x * 1.05, y1 + 0.55, low - 0.12)))
        out += _dome(0, y0 + p["length"] * p["shoulder"] * 0.3, p["top"] + 0.55, 0.45, spike=family in "AC")
    elif kind == "engine_block":
        _, (y0, y1), _ = _bounds([pc for pc in pieces if pc[1] is False and len(pc[0][0]) > 16])
        x, top = p["width"] * 0.25, p["top"]
        out.append(ring(x, y1 - 0.5, top, 0.07, 1.3, axis="z", sides=8))       # periscope
        out.append((box(x, y1 - 0.62, y1 - 0.3, 0.13, top + 1.25, top + 1.5, 0.05), False))
    else:
        (x0, x1), (a, b), (z0, z1) = _bounds([pc for pc in pieces if pc[1] is False])
        for i in range(3):
            y = a + (b - a) * (0.2 + 0.26 * i)
            out.append((box((x0 + x1) / 2, y, y + 0.16, (x1 - x0) / 2 + 0.07, z0 - 0.07, z1 + 0.07, 0.3), "accent"))
    return out
