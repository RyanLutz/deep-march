"""Sun-ray relief for the core, as a tangent-space normal map on the core's own UV sphere.
Run with system python3 (numpy + PIL):  python3 core_rays.py [out.png] [core radius in m]
The core is Blender's UV sphere: u = (longitude + 180) / 360, v = (latitude + 90) / 180, +x side at u = 0.5, nose at u = 0.75.
The rays are wedges along the lines of longitude, fanning from the top and bottom poles and pointing at the equator."""
import math, sys
import numpy as np
from PIL import Image

SIZE = (1024, 512)    # px. 2:1 like the sphere layout.
SUPER = 2             # drawn this many times larger, then shrunk, so the edges are smooth
RADIUS = 3.0          # m, CORE_RADIUS
RAYS = 24             # rays on each pole, long and short in turn. A multiple of 4 keeps the core mirrored.
START = 0.35          # rad from the pole where the rays start
LONG = math.pi / 2    # rad from the pole where a long ray ends (the equator)
SHORT = 1.0           # rad from the pole where a short ray ends
FILL = 0.72           # how much of the room between two neighbours a ray fills at its base
HEIGHT = 0.06         # m the rays stand up
EDGE = 0.05           # m the side of a ray slopes over (smaller = sharper)


def rays(w, h):
    x, y = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    lon = x * 2 * math.pi - math.pi
    lat = math.pi / 2 - y * math.pi
    c = math.pi / 2 - np.abs(lat)                     # distance from the nearer pole
    pitch = 2 * math.pi / RAYS
    shift = np.where(lat > 0, 0, 1)                   # the bottom set sits one ray over, so the tips interlock
    height = np.zeros((h, w))
    for kind, end in ((0, LONG), (1, SHORT)):
        step = 2 * pitch
        centre = (kind + shift) * pitch
        d = (lon - centre + step / 2) % step - step / 2           # angle to the nearest ray of this kind
        half = FILL * pitch / 2 * np.clip(1 - (c - START) / (end - START), 0, None)
        across = (half - np.abs(d)) * RADIUS * np.sin(np.maximum(c, 1e-4))     # m to the side edge, inside > 0
        base = (c - START) * RADIUS                                            # m from the start edge
        inside = np.minimum(across, base)
        inside[c > end] = -1
        t = np.clip(inside / EDGE, 0, 1)
        height = np.maximum(height, t * t * (3 - 2 * t))
    return height * HEIGHT


def normal_map(height, w, h):
    dlon, dlat = 2 * math.pi / w, math.pi / h
    lat = math.pi / 2 - (np.arange(h) + 0.5) / h * math.pi
    east = np.maximum(RADIUS * np.cos(lat) * dlon, 1e-4)[:, None]      # m per pixel, east and north
    north = RADIUS * dlat
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * east)
    dy = np.zeros_like(height)
    dy[1:-1] = (height[:-2] - height[2:]) / (2 * north)                # row 0 is the north pole
    n = np.stack([-dx, -dy, np.ones_like(height)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


if __name__ == "__main__":
    if len(sys.argv) > 2:
        RADIUS = float(sys.argv[2])
    w, h = SIZE[0] * SUPER, SIZE[1] * SUPER
    n = normal_map(rays(w, h), w, h)
    n = n.reshape(SIZE[1], SUPER, SIZE[0], SUPER, 3).mean((1, 3))      # shrink, then back to length 1
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = sys.argv[1] if len(sys.argv) > 1 else "bake/core_normal.png"
    Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).astype(np.uint8)).save(out)
    print(out)
