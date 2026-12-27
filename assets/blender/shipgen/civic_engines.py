"""Union (civic) engine mouths (user 2026-12-26): smooth oval, flush slot bar, concentric ring.
A mouth is extruded out of one face of the stern wall that looks aft (-Y). The throat floor is BLUE (the engine
point); the ring has a plug in its middle, so its BLUE floor is an annulus (still one island, one trail)."""
import math
import bmesh
from mathutils import Vector

RED, GREEN, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (0, 0, 1, 1)
POWER = {"oval": 1.0, "ring": 1.0, "slot": 0.35}       # superellipse exponent: 1 = ellipse, small = bar


def point(t, a, b, p):
    c, s = math.cos(t), math.sin(t)
    return a * math.copysign(abs(c) ** p, c), b * math.copysign(abs(s) ** p, s)


def mouth(bm, color, face, shape, a, b, cx=None, cz=None, cowl=0.0, depth=0.5, lip=0.12, flare=1.06, n=16, yfun=None):
    """a, b = half width and height of the outer rim (kept inside the face). cowl = how far the rim stands aft of
    the wall (0 = flush, hidden in the tail). yfun(x, z) = the wall surface for a slanted or bowed face."""
    while len(face.verts) < n:          # enough points for a smooth outline
        e = max(face.edges, key=lambda e: e.calc_length())
        bmesh.utils.edge_split(e, e.verts[0], 0.5)
    bm.normal_update()
    verts = list(face.verts)
    centre = sum((v.co for v in verts), Vector()) / len(verts)
    xs, zs = [v.co.x for v in verts], [v.co.z for v in verts]
    cx = (min(xs) + max(xs)) / 2 if cx is None else cx
    cz = (min(zs) + max(zs)) / 2 if cz is None else cz
    a = min(a, (max(xs) - min(xs)) * 0.47)
    b = min(b, (max(zs) - min(zs)) * 0.47)
    if yfun is None:
        nor = face.normal.copy()
        yfun = lambda x, z: centre.y - (nor.x * (x - centre.x) + nor.z * (z - centre.z)) / nor.y
    count = len(verts)
    angles = [math.atan2(v.co.z - centre.z, v.co.x - centre.x) for v in verts]
    turn = 1 if sum((angles[(k + 1) % count] - angles[k] + math.pi) % (2 * math.pi) - math.pi
                    for k in range(count)) > 0 else -1
    steps = [turn * k * 2 * math.pi / count for k in range(count)]
    start = math.atan2(sum(math.sin(t - s) for t, s in zip(angles, steps)),
                       sum(math.cos(t - s) for t, s in zip(angles, steps)))
    start = math.pi / count + round((start - math.pi / count) * count / (2 * math.pi)) * 2 * math.pi / count
    power = POWER[shape]

    def ring(face, ha, hb, y, col):
        """Extrude the face to the next outline; y(x, z) places each point. col paints the new walls."""
        new = bmesh.ops.extrude_discrete_faces(bm, faces=[face])["faces"][0]
        for v, s in zip(new.verts, steps):
            x, z = point(start + s, ha, hb, power)
            v.co = (cx + x, y(cx + x, cz + z), cz + z)
        for f in {f for v in new.verts for f in v.link_faces if f != new}:
            for loop in f.loops:
                loop[color] = col
        return new

    depth /= 3                          # shallow bells (user 2026-12-26): the BLUE floor sits near the lip
    lip_a, lip_b = a - lip, b - min(lip, b * 0.3)
    f = ring(face, a, b, yfun, RED)                                             # flat rim on the wall
    if cowl:
        f = ring(f, a * flare, b * flare, lambda x, z: yfun(x, z) - cowl, RED)
        lip_a, lip_b = a * flare - lip, b * flare - min(lip, b * 0.3)
    f = ring(f, lip_a, lip_b, lambda x, z: yfun(x, z) - cowl, GREEN)            # the lip
    floor = max(yfun(cx + x, cz + z) for x, z in (point(start + s, lip_a, lip_b, power) for s in steps)) - cowl + depth
    f = ring(f, lip_a * 0.86, lip_b * 0.82, lambda x, z: floor, GREEN)          # throat down to the floor
    if shape == "ring":
        f = ring(f, lip_a * 0.48, lip_b * 0.46, lambda x, z: floor, BLUE)       # the BLUE annulus
        f = ring(f, lip_a * 0.36, lip_b * 0.34, lambda x, z: floor - depth * 0.85, GREEN)   # the centre plug
        col = RED
    else:
        col = BLUE
    for loop in f.loops:
        loop[color] = col
    return f


def one_face(bm, faces):
    """A region of the stern wall as one face."""
    return bmesh.ops.dissolve_faces(bm, faces=faces)["region"][0] if len(faces) > 1 else faces[0]
