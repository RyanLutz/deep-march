"""Build the picked kit halos (kit/<faction>/halo_params.json) as separate left and right parts, origin at the attach point
(the empty on the engine side, level with the core). Arch centre HALO_STANDOFF (1 m) outward, legs sunk into the engine.
Each part carries `mount_y`: the fore-aft place of its empty on the engine (forward -1, middle -2.5, back -4).
Use through the Blender MCP:  run(ns)  with ns = zenith.py exec'd. Changes the open scene; reload ship.blend afterwards."""
import json, os, bpy, bmesh
D = os.path.dirname(os.path.abspath(__file__)) + "/"
FACTION = "sol"          # kit folder: kit/<faction>/
K = D + "kit/" + FACTION + "/"
PICKS = json.load(open(K + "halo_params.json"))
KEYS = ("HALO_ARCH", "HALO_BLADES", "HALO_TARGET", "HALO_LENGTH", "HALO_THICK", "HALO_SHIFT", "HALO_LEGS")


def run(ns):
    report = {}
    for name, p in PICKS.items():
        for k in KEYS:
            ns[k] = p[k]
        ns["HALO_Y"] = ns["HALO_ONE_LEG_Y"] = 0.0          # the part's own frame: the attach point is the origin
        both = ns["halos"]()
        bm = bmesh.new(); bm.from_mesh(both.data)
        bm.verts.ensure_lookup_table(); bm.verts.index_update()
        seen, islands = set(), []
        for v in bm.verts:
            if v in seen:
                continue
            stack, isl = [v], []
            seen.add(v)
            while stack:
                a = stack.pop(); isl.append(a)
                for e in a.link_edges:
                    b = e.other_vert(a)
                    if b not in seen:
                        seen.add(b); stack.append(b)
            islands.append(isl)
        # the arch and each blade are separate pieces: a halo is every piece on one side of the middle
        for side, sign in (("R", 1), ("L", -1)):
            other = {v for i in islands if sum(v.co.x for v in i) * sign <= 0 for v in i}
            part = bm.copy(); part.verts.ensure_lookup_table()
            bmesh.ops.delete(part, geom=[part.verts[v.index] for v in other], context='VERTS')
            me = bpy.data.meshes.new(f"halo_{side}_{name}")
            part.to_mesh(me); part.free()
            o = bpy.data.objects.new(me.name, me)
            bpy.context.scene.collection.objects.link(o)
            o["mount_y"], o["mount"], o["legs"] = p["mount_y"], p["mount"], ns["halo_legs"]()
            report.setdefault(name, {})[side] = {"tris": sum(len(q.vertices) - 2 for q in me.polygons), "x": [round(min(v.co.x for v in me.vertices), 2), round(max(v.co.x for v in me.vertices), 2)]}
        bm.free()
        bpy.data.objects.remove(both)
    return report
