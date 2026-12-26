"""Medium and large autocannon: the small model scaled about its mount point. First drafts.
Run: Blender -b content/weapons/autocannon-small/autocannon-small.blend --python assets/blender/shipgen/make_cannons.py"""
import os, bpy
from mathutils import Matrix

ROOT = os.path.abspath(os.path.dirname(__file__) + "/../../..") + "/content/weapons/"
done = 1.0
for size, k in (("medium", 1.6), ("large", 2.4)):
    step = k / done
    done = k
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob.data.transform(Matrix.Scale(step, 4))
        ob.location *= step
    d = f"{ROOT}autocannon-{size}/"
    os.makedirs(d, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=d + f"autocannon-{size}.glb", export_format="GLB")
