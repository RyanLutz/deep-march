"""Split a faction station parts.blend into one .blend + .glb per part.

Run once per old parts file:
  Blender -b content/station_modules/<faction>/parts.blend --python tools/blender/split_station_parts.py -- <json map>
The json map is {object_name: "<folder>"}; each part goes to
content/station_modules/<faction>/<folder>/<folder>.blend and .glb.
Kept per part: the top object, its children (sockets, spin) and its
<part>-hitbox<n>-convcolonly objects.
"""
import json
import os
import sys

import bpy

mapping = json.loads(sys.argv[sys.argv.index("--") + 1])
src = bpy.data.filepath
base = os.path.dirname(src)

for part, folder in mapping.items():
    bpy.ops.wm.open_mainfile(filepath=src)
    top = bpy.data.objects.get(part)
    if top is None:
        raise RuntimeError(f"part '{part}' not found in {src}")
    keep = {top, *top.children_recursive}
    keep |= {o for o in bpy.data.objects if o.name.startswith(part + "-hitbox")}
    for o in [o for o in bpy.data.objects if o not in keep]:
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.orphans_purge(do_recursive=True)
    out_dir = os.path.join(base, folder)
    os.makedirs(out_dir, exist_ok=True)
    blend = os.path.join(out_dir, folder + ".blend")
    if os.path.exists(blend):
        raise RuntimeError(f"refusing to overwrite {blend}")
    bpy.ops.wm.save_as_mainfile(filepath=blend, copy=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, folder + ".glb"),
                              export_format='GLB', export_yup=True)
    print("SPLIT", part, "->", folder, len(keep), "objects")
