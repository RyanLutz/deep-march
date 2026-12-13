"""Bake the picked kit noses (kit/<faction>/nose_params.json) one at a time: plain nose mesh with UVs, normal map and glow map.
Use through the Blender MCP:  run(ns, ids)  with ns = zenith.py exec'd. Then save_kit() writes kit/<faction>/kit_noses.blend.
Changes the open scene; reload ship.blend afterwards."""
import json, os, bpy
D = os.path.dirname(os.path.abspath(__file__)) + "/"
FACTION = "sol"          # kit folder: kit/<faction>/
K = D + "kit/" + FACTION + "/"
PICKS = json.load(open(K + "nose_params.json"))
KEYS = ("NOSE_POINT", "BODY_LENGTH", "DOT", "CIRCLE", "LINE_WIDTH", "LINE_V", "LINE_H", "LINE_PAIR", "PAIR_ANGLE")


def run(ns, bake_nose, ids):
    for i in ids:
        for k in KEYS:
            ns[k] = PICKS[str(i)][k]
        high, low, _, _ = bake_nose.bake(ns, K)
        for kind in ("normal", "glow"):
            os.replace(K + f"nose_{kind}.png", K + f"nose_{i:02d}_{kind}.png")
        low.name = f"nose_{i:02d}"
        bpy.data.objects.remove(high)
    return [o.name for o in bpy.data.objects if o.name.startswith("nose_")]
