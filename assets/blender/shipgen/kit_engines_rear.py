"""Kit of the picked Luminary engines: each one mesh with hitbox. Origin at the core centre, exhaust toward -Y.
ShipFactory makes the engine points from the engine-glow (blue) faces.
The game mesh is coarse, with a simple copy of each flare. A fine mesh of the same engine is baked into a normal map.
Run:  Blender -b --python kit_engines_rear.py    Writes kit/<faction>/kit_engines_rear.blend, engine_rear_params.json,
engine_<id>_normal.png and journal/engines_rear_kit.png. A part is engine_<cap row>_<cap column><layout>, e.g. 1.2c is engine_1_2c."""
import json, math, os, sys
import bmesh, bpy, mathutils
D = os.path.dirname(os.path.abspath(__file__)) + "/"
sys.path.insert(0, D)
import kit_hulls
V = mathutils.Vector
exec(open(D + "weld_rear.py").read().replace("\nmain()\n", "\n").replace('D = os.path.dirname(os.path.abspath(__file__)) + "/"\n', ""))

FACTION = "sol"
K = D + "kit/" + FACTION + "/"
PICKS = ("1.1a 1.1b 1.2c 1.4a 1.5a 1.5d 2.1b 2.1c 2.1d 2.1e 3.1b 3.1c 3.1d 3.1e "
         "4.1a 4.1b 4.1c 4.1d 4.2a").split()
MAP = 512                           # pixels of each normal map
PRIMARY, ENGINE = (1.0, 0.0, 0.0, 1.0), (0.0, 0.0, 1.0, 1.0)


def check(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    out = sum(len(e.link_faces) != 2 for e in bm.edges), sum(len(f.verts) - 2 for f in bm.faces)
    bm.free()
    return out


def bake(low, high, name):
    """UVs on the coarse mesh, then the fine mesh's surface directions into a tangent-space normal map."""
    bm = bmesh.new()
    bm.from_mesh(low.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)          # the same triangles for the bake and the game
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(50) and \
            e.link_faces[0].material_index == e.link_faces[1].material_index
    bm.to_mesh(low.data)
    bm.free()
    for o in bpy.context.scene.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = low
    low.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")

    img = bpy.data.images.new(name + "_normal", MAP, MAP, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    for i, rgb in enumerate(((0.4, 0.42, 0.46, 1), (0.15, 0.75, 1.0, 1))):
        m = bpy.data.materials.new(f"{name}_{i}")
        m.use_nodes = True
        nodes, link = m.node_tree.nodes, m.node_tree.links.new
        bsdf = nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = rgb
        bsdf.inputs["Roughness"].default_value = 0.45
        tex, nmap = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeNormalMap")
        tex.image = img
        link(tex.outputs["Color"], nmap.inputs["Color"])
        nodes.active = tex                              # Cycles bakes into the active image
        low.data.materials[i] = m
    high.select_set(True)
    bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.17,
                        max_ray_distance=0.35, margin=8)
    for m in low.data.materials:                        # only now: a linked map would feed its own bake
        nodes = m.node_tree.nodes
        nmap = next(n for n in nodes if n.type == "NORMAL_MAP")
        m.node_tree.links.new(nmap.outputs["Normal"], nodes["Principled BSDF"].inputs["Normal"])
    img.filepath_raw, img.file_format = K + img.name + ".png", "PNG"
    img.save()
    bpy.data.objects.remove(high)


def sheet(parts):
    """Lit check picture with the maps, seen from behind and a little to the side."""
    sc = bpy.context.scene
    view = V((0.3, -0.9, 0.3)).normalized()
    rot = view.to_track_quat("Z", "Y")
    right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
    W, H, per_row = 5.2, 5.4, 5
    for i, (name, ob) in enumerate(parts):
        at = right * ((i % per_row) * W) - up * ((i // per_row) * H)
        copy = ob.copy()
        copy.location = at
        sc.collection.objects.link(copy)
        ob.hide_render = True
        text = bpy.data.curves.new(name, "FONT")
        text.body, text.size, text.align_x = name, 0.6, "CENTER"
        t = bpy.data.objects.new("text" + name, text)
        t.location, t.rotation_euler = at - up * 2.55 + view * 9, rot.to_euler()
        sc.collection.objects.link(t)
    rows = math.ceil(len(parts) / per_row)
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", max(per_row * W, rows * H)
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    c.location = right * (W * (per_row - 1) / 2) - up * (H * (rows - 1) / 2 + 1.0) + view * 300
    c.rotation_euler = rot.to_euler()
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.09, 0.11, 1)
    sc.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.use_shadow = 3.5, False
    lamp = bpy.data.objects.new("sun", sun)
    lamp.rotation_euler = (view + up * 0.8 - right * 0.7).to_track_quat("Z", "Y").to_euler()
    sc.collection.objects.link(lamp)
    sc.render.resolution_x, sc.render.resolution_y = 1800, int(1800 * (rows * H) / (per_row * W))
    sc.render.filepath = D + "journal/engines_rear_kit.png"
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = []
    for name, rgb in (("body", (0.4, 0.42, 0.46, 1)), ("glow", (0.15, 0.75, 1.0, 1))):
        m = bpy.data.materials.new(name)
        m.diffuse_color = rgb
        materials.append(m)
    parts, params, report = [], {}, []
    for pick in PICKS:
        name = "engine_" + pick.replace(".", "_")
        high = engine(pick, materials)
        high.name = "high"
        ob = engine(pick, materials, low=True)
        ob.name = ob.data.name = name
        bpy.context.scene.render.engine = "CYCLES"
        bpy.context.scene.cycles.samples = 8
        bake(ob, high, name)
        color = ob.data.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
        for poly in ob.data.polygons:
            for i in poly.loop_indices:
                color.data[i].color = ENGINE if poly.material_index else PRIMARY
        kit_hulls.hull(ob)
        open_edges, tris = check(ob)
        report.append((pick, tris, open_edges))
        params[pick] = [[round(v, 3) for v in s] for s in fitted(layouts(pick[:3])["abcde".index(pick[3])])[0]]
        parts.append((pick, ob))
    json.dump(params, open(K + "engine_rear_params.json", "w"))
    print("KIT", report)
    sheet(parts)
    for o in [o for o in bpy.context.scene.objects if o not in {p for _, p in parts} and "hitbox" not in o.name]:
        bpy.data.objects.remove(o)                     # the sheet's copies, text, camera and light
    for _, ob in parts:
        for i, m in enumerate(materials):
            ob.data.materials[i] = m                   # the game reads the maps from the png files
    for block in (bpy.data.images, bpy.data.materials, bpy.data.meshes):
        for item in [b for b in block if not b.users or block is bpy.data.images]:
            block.remove(item)
    bpy.ops.wm.save_as_mainfile(filepath=K + "kit_engines_rear.blend", compress=True)


main()
