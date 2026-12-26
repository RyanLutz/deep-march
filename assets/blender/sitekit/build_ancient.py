"""Collapsed ancient gate (system-sites_ancient_gate.md §6.4): pieces of a perfect sphere (radius 300 m), shards,
a stopped explosion and a stopped shot. mirror_* parts take the gate mirror in the game, so only their shape counts."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *

R = 300.0


def sheet(p, grid_pts, t, centre):
    """A closed shell on a grid of points of a sphere round `centre`: outer face, inner face (t closer), clean edges."""
    n, m = len(grid_pts), len(grid_pts[0])
    c = V(centre)
    out = [V(q) for row in grid_pts for q in row]
    vs = out + [q - (q - c).normalized() * t for q in out]
    k = n * m
    faces = []
    for i in range(n - 1):
        for j in range(m - 1):
            a, b, d, e = i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j
            faces += [(a, b, d, e), (k + e, k + d, k + b, k + a)]
    edge = [j for j in range(m)] + [i * m + m - 1 for i in range(1, n)] + [(n - 1) * m + j for j in range(m - 2, -1, -1)] + [i * m for i in range(n - 2, 0, -1)]
    faces += [(a, b, k + b, k + a) for a, b in zip(edge, edge[1:] + edge[:1])]
    p.solid(vs, faces, PAINT2)
    for f in p.bm.faces:
        f.smooth = True
    for e in p.bm.edges:
        if len(e.link_faces) == 2 and e.calc_face_angle() > .6:
            e.smooth = False


def sph(az, el, r=R):
    a, e = math.radians(az), math.radians(el)
    return (r * math.cos(e) * math.cos(a), r * math.cos(e) * math.sin(a), r * math.sin(e))


def piece(name, az0, az1, el0, el1, move, rot, skew=0.0, t=7.0):
    def f():
        p = Part(name, 1)
        p.at(move, rot)
        n, m = max(4, round((az1 - az0) / 3.5)), max(5, round((el1 - el0) / 3.5))
        sheet(p, [[sph(az0 + (az1 - az0) * i / n + skew * j / m, el0 + (el1 - el0) * j / m) for j in range(m + 1)] for i in range(n + 1)], t, (0, 0, 0))
        return p
    return f


def shard(name, seed, r, long):
    """A curved splinter about 2 r wide: a patch of a small sphere with straight, clean cuts."""
    def f():
        p = Part(name, seed)
        q = p.rng
        S = r * 1.35
        co = [(-long * q.uniform(.8, 1), -q.uniform(.5, .8)), (long * q.uniform(.7, 1), -q.uniform(.15, .5)),
              (long * q.uniform(.5, .9), q.uniform(.5, .8)), (-long * q.uniform(.2, .6), q.uniform(.6, .9))]
        n = 14
        g = []
        for i in range(n + 1):
            row = []
            for j in range(n + 1):
                u, v = i / n, j / n
                x = (co[0][0] * (1 - u) + co[1][0] * u) * (1 - v) + (co[3][0] * (1 - u) + co[2][0] * u) * v
                y = (co[0][1] * (1 - u) + co[1][1] * u) * (1 - v) + (co[3][1] * (1 - u) + co[2][1] * u) * v
                d = V((x * .8, y * .8, 1)).normalized() * S
                row.append((d.x, d.y, d.z - S * .8))
            g.append(row)
        sheet(p, g, 2.2, (0, 0, -S * .8))
        return p
    return f


def burst():
    """An explosion stopped halfway: hot core, tongues of fire, torn plates on their way out."""
    p = Part("burst", 8)
    r = p.rng
    for i in range(46):
        z = 1 - 2 * (i + .5) / 46
        a = i * 2.39996
        d = V((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        L = r.uniform(8, 19)
        p.tube([d * 1, d * L * .55, d * L * .8, d * L], [1.5, L * .2, L * .13, .1], LIGHT, 6)
    for i in range(40):
        d = V((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
        p.at(d * r.uniform(17, 32), (r.uniform(0, 360), r.uniform(0, 360), 0))
        p.box((0, 0, 0), (r.uniform(1, 4), r.uniform(1, 3), .4), r.choice((METAL, PAINT, DARK)))
    p.at()
    return p


def shot():
    p = Part("shot", 1)
    p.tube([(0, -5, 0), (0, 3, 0), (0, 5, 0)], [.15, .6, .1], LIGHT, 6)
    return p


def relic():
    """The ancient mystery: a perfect sphere in a perfect ring that does not touch it."""
    p = Part("mirror_relic", 1)
    n, m, a = 96, 16, math.tau
    ball = [[sph(360 * i / 48, -90 + 180 * j / 24, 15) for j in range(25)] for i in range(49)]
    ring = [V(((30 + 2.2 * math.cos(a * j / m)) * math.cos(a * i / n), (30 + 2.2 * math.cos(a * j / m)) * math.sin(a * i / n), 2.2 * math.sin(a * j / m)))
            for i in range(n) for j in range(m)]
    p.solid([V(q) for row in ball for q in row], [(i * 25 + j, (i + 1) * 25 + j, (i + 1) * 25 + j + 1, i * 25 + j + 1) for i in range(48) for j in range(1, 23)]
            + [(i * 25 + 1, i * 25, (i + 1) * 25 + 1) for i in range(48)] + [(i * 25 + 23, (i + 1) * 25 + 23, i * 25 + 24) for i in range(48)], PAINT2)
    p.solid(ring, [(i * m + j, ((i + 1) % n) * m + j, ((i + 1) % n) * m + (j + 1) % m, i * m + (j + 1) % m) for i in range(n) for j in range(m)], PAINT2)
    for f in p.bm.faces:
        f.smooth = True
    return p


PARTS = [piece("mirror_bowl_0", 10, 122, -84, -16, (10, 14, -8), (3, -2, 0), 8), piece("mirror_bowl_1", 134, 226, -84, -20, (-22, 4, -20), (-2, 5, 0), -6),
         piece("mirror_bowl_2", 240, 356, -84, -14, (6, -20, -14), (-5, -2, 0), 5),
         piece("mirror_rim_0", 20, 62, -9, 10, (14, 10, 0), (0, 0, 0), 5), piece("mirror_rim_1", 84, 112, -8, 11, (0, 26, -3), (4, 0, 0), -4),
         piece("mirror_rim_2", 140, 188, -10, 8, (-24, 6, 2), (0, 5, 0), 6), piece("mirror_rim_3", 214, 246, -9, 11, (-10, -18, 0), (-5, 3, 0), -5),
         piece("mirror_rim_4", 278, 330, -9, 9, (12, -22, -2), (-3, -4, 0), 4),
         shard("mirror_shard_a", 3, 27, 1.15), shard("mirror_shard_b", 6, 25, .95), shard("mirror_shard_c", 9, 30, 1.25), burst, shot, relic]
if __name__ == "__main__":
    run("ancient", PARTS, cols=4, gap=30, res=(1800, 1200), elev=50)
