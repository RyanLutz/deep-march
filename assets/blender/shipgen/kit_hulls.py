"""Collision hull for a kit part: a top-level object named `<part>-hitbox-convcolonly` (system-ship.md Collision Meshes).
The hull is built from the mesh vertex farthest out in each of DIRECTIONS evenly spread directions, so it has at most
that many points. Close to the mesh outline, and light for the physics engine. Use through the Blender MCP."""
import bpy, bmesh, math

DIRECTIONS = 96


def directions(n=DIRECTIONS):
    """Fibonacci sphere: n evenly spread unit vectors."""
    g = math.pi * (3 - math.sqrt(5))
    out = []
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - z * z)
        out.append((r * math.cos(g * i), r * math.sin(g * i), z))
    return out


def hull(obj, n=DIRECTIONS):
    old = bpy.data.objects.get(obj.name + "-hitbox-convcolonly")
    if old:
        bpy.data.objects.remove(old)
    pts = obj.data.vertices
    pick = {max(range(len(pts)), key=lambda i: pts[i].co.x * d[0] + pts[i].co.y * d[1] + pts[i].co.z * d[2]) for d in directions(n)}
    bm = bmesh.new()
    for i in sorted(pick):
        bm.verts.new(pts[i].co)
    bmesh.ops.convex_hull(bm, input=bm.verts[:], use_existing_faces=False)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(obj.name + "-hitbox")
    bm.to_mesh(me); bm.free()
    h = bpy.data.objects.new(obj.name + "-hitbox-convcolonly", me)
    h.display_type = 'WIRE'
    h.hide_render = True
    bpy.context.scene.collection.objects.link(h)
    return h
