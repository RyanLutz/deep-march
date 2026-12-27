"""Draugr Raiders engine shapes (user, 2026-12-26): hexagon, tall oval, small round "oar port". Every port is one
open nozzle; only the flat aft-facing
bottom of its sunk throat is BLUE (one engine trail; user, 2026-12-26). Used by every pirate_draugr_*.py.
Frame: +Y forward; a port starts at y0 inside the body and runs aft to y1."""
import math
import bmesh

RED, GREEN, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (0, 0, 1, 1)


def shell(bm, color, rings, painter, cap1=RED):
    """A closed shell through rings of equal size. painter(row) -> colour."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs[0])
    faces = []
    for s, (a, b) in enumerate(zip(vs, vs[1:])):
        for i in range(n):
            f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            faces.append((f, painter(s)))
    faces += [(bm.faces.new(vs[0][::-1]), RED), (bm.faces.new(vs[-1]), cap1)]
    for f, col in faces:
        for loop in f.loops:
            loop[color] = col
    bmesh.ops.recalc_face_normals(bm, faces=[f for f, _ in faces])


def port(bm, color, kind, x, z, y0, y1, rx, rz=None):
    """kind "hex" (flat top and bottom), "oval" (rz > rx) or "oar" (round, with a flared shield rim)."""
    rz = rz or rx
    n = 6 if kind == "hex" else 12
    tall = 1 / math.sin(math.pi / 3) if kind == "hex" else 1.0
    unit = [(math.cos(i * math.tau / n), math.sin(i * math.tau / n) * tall) for i in range(n)]
    lip = 1.24 if kind == "oar" else 1.14
    L = y0 - y1
    deep = min(max(rx, rz), L * .4) / 3
    st = [(0, .84), (L * .42, .9), (L * .46, 1.0), (L * .84, 1.0), (L * .88, lip), (L, lip), (L, .82), (L - deep, .76)]
    rings = [[(x + rx * k * u, y0 - t, z + rz * k * v) for u, v in unit] for t, k in st]
    shell(bm, color, rings, lambda s: GREEN if s in (1, 4) else RED, BLUE)


def oar_bank(bm, color, x_in, xs, ends, z, r, y_front, out=.5):
    """A row of oar ports along each flank: a stepped fairing from x_in (inside the body) and one port per step.
    xs = port centres, inner to outer; ends = aft face of each step (inner furthest aft); out = port length past it."""
    hh, edge = r * 1.45, r * 1.4
    steps = [(y_front, x_in + hh)]
    for x, y in zip(xs[::-1], ends[::-1]):
        steps += [(y + .45, x + edge), (y, x + edge)]
    for s in (1, -1):
        rings = [[(s * px, y, z + pz) for px, pz in ((x_in, hh), (xo - hh * .5, hh), (xo, hh * .5), (xo, -hh * .5),
                                                     (xo - hh * .5, -hh), (x_in, -hh))] for y, xo in steps]
        shell(bm, color, rings, lambda i: GREEN if i % 2 == 0 and i else RED)
        for x, y in zip(xs, ends):
            port(bm, color, "oar", s * x, z, y + .5, y - out, r)
