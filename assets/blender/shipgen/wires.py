"""blender -b <kit.blend> --python wires.py -- <out.png> <part> [<part> ...]: parts side by side, faces with their edges (red = sharp)."""
import bpy, sys, math
from mathutils import Vector, Matrix
out, *parts = sys.argv[sys.argv.index("--")+1:]
sc = bpy.data.scenes.new("w"); bpy.context.window.scene = sc if bpy.context.window else sc
sc.render.engine = "BLENDER_WORKBENCH"; sh = sc.display.shading
sh.light = "STUDIO"; sh.color_type = "OBJECT"; sc.render.resolution_x, sc.render.resolution_y = 2400, 1500
x = 0; big = 0; n = len(parts); cols = math.ceil(math.sqrt(n*1.6)); size = 10.0
rot = Matrix.Rotation(math.radians(-52), 4, "X") @ Matrix.Rotation(math.radians(145), 4, "Z")
for i, p in enumerate(parts):
    src = bpy.data.objects[p]; c = sum((Vector(b) for b in src.bound_box), Vector())/8; own = 9.6/max(src.dimensions)
    at = Matrix.Translation((i%cols*size, -(i//cols)*size*0.8, 0)) @ rot @ Matrix.Scale(own, 4) @ Matrix.Translation(-c)
    ob = bpy.data.objects.new("s", src.data); ob.matrix_world = at; ob.color = (.8,.8,.82,1); sc.collection.objects.link(ob)
    for sharp in (False, True):
        me = bpy.data.meshes.new("e"); m = src.data
        edges = [e.vertices[:] for e in m.edges if e.use_edge_sharp == sharp]
        r = size*(0.0026 if sharp else 0.0016)/own; vs, fs = [], []
        for a, b in edges:
            a, b = m.vertices[a].co, m.vertices[b].co; d = (b-a)
            if d.length < 1e-6: continue
            u = d.orthogonal().normalized()*r; w = d.normalized().cross(u); k = len(vs)
            for q in (a, b): vs += [q+u, q+w, q-u, q-w]
            fs += [(k+j, k+(j+1)%4, k+4+(j+1)%4, k+4+j) for j in range(4)]
        me.from_pydata(vs, [], fs); eo = bpy.data.objects.new("e", me); eo.matrix_world = at
        eo.color = (.9,.1,.05,1) if sharp else (.05,.05,.1,1); sc.collection.objects.link(eo)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
rows = math.ceil(n/cols); cam.data.type = "ORTHO"; cam.data.ortho_scale = max(cols*size, rows*size*0.8*1.6); cam.data.clip_end = 1000
cam.location = ((cols-1)*size/2, -(rows-1)*size*0.4, 300)
sc.render.filepath = out; bpy.ops.render.render(write_still=True, scene="w")
