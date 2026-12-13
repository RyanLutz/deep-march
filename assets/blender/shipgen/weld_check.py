# builds many random engines, reports any weld with a gap
import bpy, random
D = "/Users/ryan/Projects/deep-march-blender/assets/blender/shipgen/"
cur = open(D + "zenith.py").read()
def run(count, clear):
    bad, n = [], 0
    for seed in range(count):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.orphans_purge(do_recursive=True)
        ns = {}; exec(cur, ns)
        style = "ABCD"[seed % 4]
        pointy = (-1.0, 0.0, 0.5, 1.0)[(seed // 4) % 4]
        ns["ENGINE_ROUND"] = pointy
        ns["HOLE_CLEAR"] = clear
        try:
            t = ns["random_thrusters"](random.Random(1000 + seed), style, pointy)
        except RuntimeError:
            continue
        n += 1
        ns["MOUNTS"], ns["ENGINE_ARMS"] = ns["ENGINE_STYLES"][style]
        try:
            shell = ns["engine_shell"](); ns["paint"](shell, ns["PRIMARY"]); ns["thrusters"](shell)
            if shell["weld_open_edges"]:
                bad.append([seed, style, pointy, shell["weld_open_edges"]])
        except Exception as e:
            bad.append([seed, style, pointy, repr(e)])
    return {"tested": n, "bad": len(bad), "list": bad[:8]}
