"""Hollow asteroid gate (system-hollow_asteroid.md §6): a frame across a ring entry with two sliding doors.
Shared by every faction (the faction colours come from the station). Godot scales it to the entry.

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_hollow_gate.py -- [--force]

Module space (Godot): x 0..200 across the entry, z 0..20 through it (+Z faces the cavity), y -50..50 the
opening. Objects: `hollow_gate` (frame) with the children `hollow_gate_door_l` (x 6..100) and
`hollow_gate_door_r` (x 100..194). A door slides 94 m outward along x into its pillar (HollowGate.gd).
Low poly, smooth shading with sharp edges (build_rust_station finish).
"""
import bpy, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rust_station  # noqa: F401  sets the smooth finish with sharp edges on kit.finish
import build_pirate_station as kit
from build_pirate_station import P, S, GL

OUT = os.path.join(kit.ROOT, 'content', 'station_modules', 'shared', 'hollow_gate', 'hollow_gate')
W, D, H = 200.0, 20.0, 50.0                # width, depth, half the opening


def frame():
    m = kit.Mesh()
    for x0, x1 in ((-8, 8), (192, 208)):                     # pillars, sunk into the entry walls
        m.box(((x0 + x1) / 2, D / 2, 0), (x1 - x0, D + 6, 2 * H + 26), P)
        m.box(((x0 + x1) / 2, D + 4, 0), (x1 - x0 - 6, 3, 2 * H - 6), S)        # inner face plate
        for h in (-34, 0, 34):                               # door rail housings
            m.box(((x0 + x1) / 2, D / 2, h), (x1 - x0 + 4, 8, 6), S)
    m.box((W / 2, D / 2, H + 7), (W + 16, D + 4, 14), P)      # lintel
    m.box((W / 2, D / 2, -H - 7), (W + 16, D + 4, 14), P)     # sill
    for z in (2.0, D - 2.0):                                 # door tracks
        m.box((W / 2, z, H + 1), (W, 2.0, 2.0), S)
        m.box((W / 2, z, -H - 1), (W, 2.0, 2.0), S)
    for x in (30, 70, 130, 170):                             # stripes on the lintel face
        m.box((x, D + 2.2, H + 7), (14, 0.8, 6), GL)
    for x in (4, 196):                                       # warning lamps on the pillar tops
        m.lamp((x, D / 2, H + 18), 2.6)
    return m


def door(x0, x1, side):
    """One leaf: a slab with ribs; the meeting edge (inner) has interlocking teeth."""
    m = kit.Mesh()
    t = 6.0
    m.box(((x0 + x1) / 2, D / 2, 0), (x1 - x0, t, 2 * H), P)
    for h in (-36, -12, 12, 36):                             # ribs on both faces
        for z in (D / 2 - t / 2 - 1, D / 2 + t / 2 + 1):
            m.box(((x0 + x1) / 2, z, h), (x1 - x0 - 8, 2.0, 4.0), S)
    edge = x1 if side < 0 else x0
    for i, h in enumerate(range(-42, 43, 14)):               # teeth at the meeting edge
        off = 3.0 if (i % 2 == 0) == (side < 0) else -3.0
        m.box((edge + off, D / 2, h), (6.0, t - 1, 7.0), S)
    for h in (-20, 20):                                      # a glow strip near the seam
        m.box((edge - side * 9, D / 2 + t / 2 + 0.6, h), (3.0, 0.8, 26), GL)
    return m


def main():
    force = '--force' in kit.ARGV
    for ext in ('.blend', '.glb'):
        if os.path.exists(OUT + ext) and not force:
            raise RuntimeError(f'REFUSED: {OUT + ext} exists (use --force)')
    bpy.ops.wm.read_factory_settings(use_empty=True)
    coll = bpy.data.collections.new('Hollow Gate Parts')
    bpy.context.scene.collection.children.link(coll)
    fr = kit.finish(frame(), 'hollow_gate', True)
    coll.objects.link(fr)
    tris = 0
    for name, m in (('hollow_gate_door_l', door(6, 100, -1)), ('hollow_gate_door_r', door(100, 194, 1))):
        ob = kit.finish(m, name, True)
        coll.objects.link(ob)
        ob.parent = fr
        ob.data.calc_loop_triangles()
        tris += len(ob.data.loop_triangles)
    fr.data.calc_loop_triangles()
    tris += len(fr.data.loop_triangles)
    assert tris < 4000, ('triangles', tris)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=OUT + '.blend')
    bpy.ops.export_scene.gltf(filepath=OUT + '.glb', export_format='GLB', export_yup=True)
    print(f'MADE hollow_gate tris={tris}')


main()
