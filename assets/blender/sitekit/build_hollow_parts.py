"""Hollow asteroid ring parts (system-hollow_asteroid.md §4 "Ring layout"): the arm a module stands on and
one sky bridge segment. Shared by every faction (faction colours by the P / S / GL vertex codes).

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_hollow_parts.py -- [--force]

Plan space = Godot space (x, z, height); kit.Mesh maps it to Blender.
  hollow_arm:    origin at the module end, the arm runs along -Z for ARM_LEN m into the rock.
  hollow_bridge: origin at one end, runs along +Z for BRIDGE_LEN m; segments are laid end to end.
Low poly, lofted continuous meshes, smooth shading with sharp edges (build_rust_station finish).
"""
import bpy, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rust_station  # noqa: F401  sets the smooth finish with sharp edges on kit.finish
import build_pirate_station as kit
from build_pirate_station import P, S, GL

OUT = os.path.join(kit.ROOT, 'content', 'station_modules', 'shared', 'hollow_parts', 'hollow_parts')
ARM_LEN = 90.0
BRIDGE_LEN = 50.0


def prof(w, h, c, z, y0=0.0):
    """A chamfered box section (8 points) of width w, height h, chamfer c, at plan z, centred on y0."""
    x, y = w / 2, h / 2
    pts = [(-x + c, -y), (x - c, -y), (x, -y + c), (x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c)]
    return [(px, z, py + y0) for px, py in pts]


def arm():
    m = kit.Mesh()
    # Main beam: one loft from the flange (z = 0) to the buried root, widening into the rock.
    m.loft([prof(16, 12, 3, -2), prof(18, 13, 3, -30), prof(24, 18, 4, -ARM_LEN)], P)
    # Flange plate against the module back and two gussets.
    m.box((0, -1.0, 0), (30, 3.0, 22), S)
    for sx in (-1, 1):
        m.loft([[(sx * 8, -2, -5), (sx * 8, -2, 5), (sx * 13, -2, 0)],
                [(sx * 8, -20, -4), (sx * 8, -20, 4), (sx * 9, -20, 0)]], S)
    # Collars where the arm meets the rock face, and a cable run with a light at the flange.
    for z in (-24.0, -40.0):
        m.loft([prof(21, 16, 4, z + 1.5), prof(21, 16, 4, z - 1.5)], S)
    m.box((0, -16, 7.6), (3.0, 26, 1.6), GL)
    m.lamp((0, -4, 10.5), 1.4)
    return m


def bridge():
    m = kit.Mesh()
    # Enclosed walkway: one continuous loft end to end, so segments join into one tube.
    m.loft([prof(13, 9, 3, 0.0), prof(13, 9, 3, BRIDGE_LEN)], P)
    # Window bands on both sides (continuous) and a keel truss under the floor.
    for sx in (-1, 1):
        m.box((sx * 6.55, BRIDGE_LEN / 2, 1.2), (0.5, BRIDGE_LEN, 2.2), GL)
    m.box((0, BRIDGE_LEN / 2, -5.6), (5.0, BRIDGE_LEN, 2.2), S)
    # One frame ring at the start of each segment: rings fall at even steps along a bridge.
    m.loft([prof(15, 11, 3.5, 0.0), prof(15, 11, 3.5, 2.0)], S)
    return m


def main():
    for ext in ('.blend', '.glb'):
        if os.path.exists(OUT + ext) and '--force' not in kit.ARGV:
            raise RuntimeError(f'REFUSED: {OUT + ext} exists (use --force)')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    coll = bpy.data.collections.new('Hollow Ring Parts')
    bpy.context.scene.collection.children.link(coll)
    tris = {}
    for name, m in (('hollow_arm', arm()), ('hollow_bridge', bridge())):
        ob = kit.finish(m, name, True)
        coll.objects.link(ob)
        ob.data.calc_loop_triangles()
        tris[name] = len(ob.data.loop_triangles)
        assert tris[name] < 1500, (name, tris[name])
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=OUT + '.blend')
    bpy.ops.export_scene.gltf(filepath=OUT + '.glb', export_format='GLB', export_yup=True)
    print(f'MADE hollow_parts {tris}')


main()
