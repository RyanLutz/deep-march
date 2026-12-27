"""Steppe Horde engine shapes (user, 2026-12-26): mirrored trapezoid pair, ring, flat wide slot, stacked slits.
Used by the pirate_steppe_*.py kit scripts. Frame: +Y forward, so a nozzle runs from y0 (inside the body) aft to y1.
BLUE (engine colour) goes only on the flat throat face that looks aft, never on the walls."""
import math
from pirate_steppe_scout import RED, GREEN, BLUE, loft


def port(bm, color, x, z, y0, y1, wb, wt, h, throat=True):
    """One closed nozzle: chamfered four-sided section (half width wb at the bottom, wt at the top, half height h),
    rust collar, lip and sunk throat. throat=False gives a plain closed housing."""
    L, c = y0 - y1, h * .3

    def ring(t, g):
        a, b, v = wb + g * h, wt + g * h, h + g * h
        k = c * (1 + g)
        return [(x + dx, y0 - t, z + dz) for dx, dz in ((a - k, -v), (a, -v + k), (b, v - k), (b - k, v),
                                                        (k - b, v), (-b, v - k), (-a, -v + k), (k - a, -v))]
    if not throat:
        loft(bm, color, [ring(0, -.2), ring(L * .2, 0), ring(L * .8, 0), ring(L, -.15)])
        return
    st = [(0, -.22), (L * .15, -.08), (L * .66, -.08), (L * .70, 0), (L * .84, 0), (L * .86, .1), (L, .1),
          (L, -.16), (L - min(L * .4, h * 1.3) / 3, -.21)]
    loft(bm, color, [ring(*s) for s in st], RED, lambda s, i: GREEN if s in (4, 5) else None, cap1=BLUE)


def pair(bm, color, x, z, y0, y1, wb, wt, h):
    """Two trapezoids, the lower one the vertical mirror of the upper; h = half height of each."""
    port(bm, color, x, z + h * 1.13, y0, y1, wb, wt, h)
    port(bm, color, x, z - h * 1.13, y0, y1, wt, wb, h)


def ring(bm, color, x, z, y0, y1, r, n=16):
    """A round nozzle with a centre plug: the throat is a flat ring."""
    L = y0 - y1
    d = min(L * .4, r * .9) / 3
    st = [(0, .75), (L * .15, .9), (L * .66, .9), (L * .70, 1.0), (L * .84, 1.0), (L * .86, 1.1), (L, 1.1),
          (L, .86), (L - d, .82), (L - d, .42), (L - d * .25, .3)]
    loft(bm, color, [[(x + r * k * math.cos(a), y0 - t, z + r * k * math.sin(a))
                      for a in (math.pi / n + i * math.tau / n for i in range(n))] for t, k in st], RED,
         lambda s, i: BLUE if s == 8 else (GREEN if s in (4, 5) else None))


def slits(bm, color, x, z, y0, y1, w, h, n):
    """n wide slits, one on top of the other; together half width w, half height h."""
    each = h / n
    for k in range(n):
        port(bm, color, x, z - h + each * (2 * k + 1), y0, y1, w, w, each * .94)
