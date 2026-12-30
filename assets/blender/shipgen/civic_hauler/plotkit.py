"""Mesh helpers for hull-with-plots scripts. Call materials() after the factory reset."""
import bpy, bmesh
from mathutils import Matrix, Vector

mats = []

def materials():    # preview colours = data/factions/civic_transit_union.tres (linear)
    mats.clear()
    for name, col in (("hull", (0.4851, 0.5149, 0.5647, 1)), ("dark", (0.0437, 0.0513, 0.063, 1)), ("glow", (0.6383, 0.7874, 1.0, 1)), ("engine", (0.2633, 0.6038, 1.0, 1)),
                      ("secondary", (0.0437, 0.0513, 0.063, 1))):
        m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)


def loft(rings):
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    sides = [[bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
             for a, b in zip(vs, vs[1:])]
    caps = bm.faces.new(vs[0]), bm.faces.new(list(reversed(vs[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, sides, caps


def recess(bm, faces, rim, move, floor_z=None, mat=1):
    """Inset a face region by `rim` and push it in by `move` (or down to a flat floor); the inside is dark."""
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=faces, thickness=rim, use_even_offset=True)
    bm.normal_update()
    ext = bmesh.ops.extrude_face_region(bm, geom=faces)
    new = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMFace)]
    verts = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    if floor_z is None:
        bmesh.ops.translate(bm, verts=verts, vec=Vector(move))
    else:
        for v in verts:
            v.co.z = floor_z
    for f in new:
        f.material_index = mat
    return new


def emit(bm, name, mirror=False):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats:
        me.materials.append(m)
    for suffix, sx in (("", 1), ("_r", -1)) if mirror else (("", 1),):
        data = me if sx == 1 else me.copy()
        if sx == -1:
            data.transform(Matrix.Scale(-1, 4, (1, 0, 0))); data.flip_normals()
        bpy.context.collection.objects.link(bpy.data.objects.new(name + suffix, data))


SECONDARY = 4


def paint(bm, faces, rim=0.0, mat=SECONDARY):
    """Colour a face region. With `rim`, cut a border first and colour only the inside (flush, no depth)."""
    faces = [f for f in faces if f.is_valid]
    if rim:
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=faces, thickness=rim, use_even_offset=True)
    for f in faces:
        f.material_index = mat


def groove(bm, faces, gap=.5, width=.16, depth=.12):
    """An inset seam around a panel: a shallow groove `gap` inside the region's edge. Hull colour."""
    bm.normal_update()
    n = sum((f.normal for f in faces), Vector()).normalized()
    floor = recess(bm, faces, gap, n * -depth, mat=0)
    bm.normal_update()
    recess(bm, floor, width, n * depth, mat=0)
