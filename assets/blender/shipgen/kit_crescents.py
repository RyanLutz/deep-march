"""Kit of the picked Luminary front crescents: low-poly parts, maps, hitboxes and weapon points.
Run:  Blender -b --python kit_crescents.py
Writes kit/<faction>/kit_crescents.blend, crescent_params.json and crescent_<id>_normal.png / _glow.png."""
import json, os, sys
import bpy

D = os.path.dirname(os.path.abspath(__file__)) + "/"
sys.path.insert(0, D)
import kit_hulls

FACTION = "sol"
K = D + "kit/" + FACTION + "/"
PICKS = "A01 A04 A05 A06 B01 B03 B04 C02 C03 C06 D01 D04".split()
MAP_PIXELS = 512
# user: A05 wider, with a longer nose; its ports keep their size. a = half width, b = nose length (m)
RESIZE = {"A05": dict(a=5.0, b=5.4)}     # was 3.63, 4.14

g = {"__file__": D + "crescents.py"}
exec(open(D + "crescents.py").read().replace("\nmain()\n", "\n"), g)
g.update(NU=20, NV=64, CUTTER=(40, 20), MAP_SIZE=MAP_PIXELS)

bpy.ops.wm.read_factory_settings(use_empty=True)
sheet = json.load(open(D + "crescents_sheet.json"))
params, report = {}, []
for vid in PICKS:
    p = {**sheet[vid], **RESIZE.get(vid, {})}
    ob = g["make"]("crescent_" + vid, p, (0, 0, 0))
    for kind in ("normal", "glow"):
        img = bpy.data.images[f"crescent_{vid}_{kind}"]
        img.filepath_raw, img.file_format = K + img.name + ".png", "PNG"
        img.save()
    me = ob.data
    me.materials.clear()
    color = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")       # Sol primary
    color.data.foreach_set("color", [1.0, 0.0, 0.0, 1.0] * len(color.data))
    kit_hulls.hull(ob)
    for pid, width, centre, floor, vertical in g["ports"](p):
        size = "OMF120" if width <= 1.0 else "OMF200"
        e = bpy.data.objects.new(f"HardpointEmpty_nose_hp_{pid}_{size}@crescent_{vid}", None)
        e.empty_display_type, e.parent = "SINGLE_ARROW", ob
        face = round(floor - 0.3 * width, 3)                               # bottom of the U
        e.location = (0, face, centre) if vertical else (centre, face, 0)
        bpy.context.scene.collection.objects.link(e)
    me.calc_loop_triangles()
    params[vid] = p
    report.append((vid, len(me.loop_triangles), len(g["ports"](p))))

for block in (bpy.data.images, bpy.data.materials):
    for item in list(block):
        block.remove(item)
json.dump(params, open(K + "crescent_params.json", "w"), indent=1)
bpy.ops.wm.save_as_mainfile(filepath=K + "kit_crescents.blend", compress=True)
print("KIT", report)
