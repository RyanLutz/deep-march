"""Build the picked kit engines (kit/<faction>/engine_params.json): the engine shell with its thrusters welded in, plus the halo
attach empties as children. No halos, nose or core. Use through the Blender MCP:  run(ns)  with ns = zenith.py exec'd.
Then save_kit() writes kit/<faction>/kit_engines.blend. Changes the open scene; reload ship.blend afterwards."""
import json, os, bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
D = os.path.dirname(os.path.abspath(__file__)) + "/"
FACTION = "sol"          # kit folder: kit/<faction>/
K = D + "kit/" + FACTION + "/"
PICKS = json.load(open(K + "engine_params.json"))


HALO_MOUNTS = {"forward": -1.0, "middle": -2.5, "back": -4.0}   # y of the halo empties; matches `mount_y` on the halo parts


def hardpoint_size(size):
    return "small" if size <= 1.0 else "medium"


def attach(ns, shell, name):
    """Halo empties (3 mounts x 2 sides) on the surface at z = 0, and the weapon hardpoint empties on the face.
    Empties are children of the engine. The hardpoints face +Y (nose), no rotation. Object names are global in Blender,
    so a hardpoint carries `@<engine id>` after its size; the script that builds a ship's parts.blend strips it."""
    bvh = BVHTree.FromPolygons([v.co for v in shell.data.vertices], [p.vertices for p in shell.data.polygons])
    out = {"halo": {}, "hardpoints": []}
    for mount, y in HALO_MOUNTS.items():
        hit = bvh.ray_cast(Vector((40, y, 0)), Vector((-1, 0, 0)))[0]
        out["halo"][mount] = round(hit.x, 3) if hit else None
        if not hit:
            continue          # the engine ends before this mount: no halo can sit here
        for side, sign in (("r", 1), ("l", -1)):
            e = bpy.data.objects.new(f"AttachEmpty_halo_{side}_{mount}_{name}", None)
            e.empty_display_type = 'ARROWS'; e.location = (sign * hit.x, y, 0); e.parent = shell
            bpy.context.scene.collection.objects.link(e)
    for i, (x, z, size, tilt) in enumerate(ns["mounts"](), 1):
        for side, sign in (("r", 1), ("l", -1)):
            e = bpy.data.objects.new(f"HardpointEmpty_engine_hp_{side}{i}_{hardpoint_size(size)}@{name}", None)
            e.empty_display_type = 'SINGLE_ARROW'; e.location = (sign * x, ns["WALL_FRONT"], z); e.parent = shell
            bpy.context.scene.collection.objects.link(e)
            out["hardpoints"].append([e.name, round(sign * x, 2), round(z, 2)])
    return out


def run(ns):
    report = {}
    for name, p in PICKS.items():
        ns["ENGINE_STYLE"], ns["ENGINE_ROUND"] = p["style"], p["ENGINE_ROUND"]
        ns["THRUSTERS"] = [tuple(s) for s in p["THRUSTERS"]]
        ns["MOUNTS"], ns["ENGINE_ARMS"] = ns["ENGINE_STYLES"][p["style"]]
        before = set(bpy.data.objects)
        shell = ns["engine_shell"](); ns["paint"](shell, ns["PRIMARY"]); ns["thrusters"](shell)
        shell.name = shell.data.name = f"engine_{name}"
        points = attach(ns, shell, name)
        import kit_hulls; h = kit_hulls.hull(shell)
        report[name] = {"tris": sum(len(q.vertices) - 2 for q in shell.data.polygons), "open": shell["weld_open_edges"],
                        "points": points, "hull": [len(h.data.vertices), len(h.data.polygons)]}
    return report
