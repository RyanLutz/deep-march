"""Test-only parts file for TurretImportCheck: the Accord s04 demo with built-in turrets, without weapon models
(the factory attaches weapons). Run:  Blender -b --python test/turret_parts/make_parts.py"""
import os, bpy
HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
bpy.ops.wm.open_mainfile(filepath=HERE + "../../assets/blender/shipgen/accord_turret_demo.blend")
for o in list(bpy.data.objects):
    if o.parent and o.parent.name.startswith("HardpointEmpty_"):
        for c in list(o.children_recursive):
            bpy.data.objects.remove(c)
        bpy.data.objects.remove(o)
for o in bpy.data.objects:
    o.hide_set(False)
    if o.name.startswith("turret_"):
        o.rotation_euler = (0, 0, 0)      # rest pose faces the nose
print("TURRETS", sorted(o.name for o in bpy.data.objects if o.name.startswith("turret_")),
      "meshes", sorted({o.data.name for o in bpy.data.objects if o.name.startswith("turret_")}))
bpy.ops.wm.save_as_mainfile(filepath=HERE + "parts.blend")
