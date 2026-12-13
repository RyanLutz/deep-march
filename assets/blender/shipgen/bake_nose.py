"""Bake the nose decoration onto the plain nose shell: a normal map and a glow mask (system-shipgen.md,
"Baked nose detail"). Use through the Blender MCP:  exec(zenith.py) into ns, then bake(ns).
Changes the open scene; reload the file afterwards. Nothing is saved to the .blend."""
import math
import bpy
import numpy as np

SIZE = 512          # pixels, both maps. Looks the same as 1024 at game distance (user 2026-12-11).
EXTRUDE = 0.35      # m the bake rays start outside the plain shell. Must clear the highest part of the lip.
SAMPLES = 16        # smooths the glow edge
DISC = 0.495        # radius of the unrolled nose on the image (the image is 1 wide)
SPARE = 0.06        # corner square for the faces with no decoration (inside wall, lip, infill)


def _image_material(obj, image):
    """A material whose active node is `image`: Cycles bakes into it."""
    m = bpy.data.materials.new("bake_target"); m.use_nodes = True
    node = m.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    m.node_tree.nodes.active = node
    obj.data.materials.clear(); obj.data.materials.append(m)


def _glow_source(obj):
    """Emit white where the face code is glow (1,1,0), black elsewhere: the green channel."""
    m = bpy.data.materials.new("glow_source"); m.use_nodes = True
    t = m.node_tree
    attr = t.nodes.new("ShaderNodeAttribute"); attr.attribute_name = "Attribute"
    split = t.nodes.new("ShaderNodeSeparateColor")
    emit = t.nodes.new("ShaderNodeEmission")
    t.links.new(attr.outputs["Color"], split.inputs["Color"])
    t.links.new(split.outputs["Green"], emit.inputs["Color"])
    t.links.new(emit.outputs["Emission"], t.nodes["Material Output"].inputs["Surface"])
    obj.data.materials.clear(); obj.data.materials.append(m)


def unroll(ns, obj):
    """UVs: the outside of the nose as one disc with the tip in the middle, distances along the surface kept
    (the same unrolling zenith.glow() draws on). All other faces are flat and share a small corner square.
    Call before flare()."""
    me = obj.data
    a, h = ns["CORE_RADIUS"] - ns["CORE_SHOWING"], ns["NOSE_RADIUS"]
    cache = {}

    def flat(p):
        q = math.atan2(p.z / h, p.x / a) if abs(p.x) + abs(p.z) > 1e-6 else 0.0
        key = round(q, 5)
        if key not in cache:
            distance_to, _ = ns["meridian"](q)
            cache[key] = (distance_to, distance_to(1e9))
        distance_to, total = cache[key]
        r = total - distance_to(p.y)
        return (r * math.cos(q), r * math.sin(q))

    mark = me.attributes["outside"].data   # set by zenith.nose_shell()
    out = [p for p in me.polygons if mark[p.index].value]
    places = {v: flat(me.vertices[v].co) for p in out for v in p.vertices}
    reach = max(math.hypot(*xy) for xy in places.values())
    uv = me.uv_layers.active or me.uv_layers.new()
    chosen = {p.index for p in out}
    for p in me.polygons:
        for i in p.loop_indices:
            v = me.loops[i].vertex_index
            if p.index in chosen:
                x, y = places[v]
                uv.data[i].uv = (0.5 + DISC * x / reach, 0.5 + DISC * y / reach)
            else:
                co = me.vertices[v].co
                uv.data[i].uv = (SPARE * (0.5 + co.x / 20), SPARE * (0.5 + (co.y + co.z) / 20))


def bake(ns, out_dir):
    """Returns (detailed nose, plain nose with UVs, normal image, glow image). PNGs go to out_dir."""
    high = ns["nose_shell"](); ns["paint"](high, ns["PRIMARY"]); ns["glow"](high); ns["flare"](high)
    high.name = "nose_detailed"
    low = ns["nose_shell"](); ns["paint"](low, ns["PRIMARY"])
    unroll(ns, low)
    ns["flare"](low)
    low.name = "nose_plain"
    for o in bpy.context.scene.objects:
        o.hide_render = o not in (high, low)
        o.select_set(False)

    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = SAMPLES
    _glow_source(high)
    images = []
    for name, kind in (("nose_normal", 'NORMAL'), ("nose_glow", 'EMIT')):
        img = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
        img.colorspace_settings.name = 'Non-Color'
        _image_material(low, img)
        high.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=EXTRUDE,
                            max_ray_distance=2 * EXTRUDE, margin=8)
        # the corner square: flat normal, no glow (rays from the hidden faces there hit the decoration)
        px = np.empty(SIZE * SIZE * 4, dtype=np.float32); img.pixels.foreach_get(px)
        px = px.reshape(SIZE, SIZE, 4)
        k = int(SPARE * SIZE) + 2
        px[:k, :k] = (0.5, 0.5, 1, 1) if kind == 'NORMAL' else (0, 0, 0, 1)
        img.pixels.foreach_set(px.ravel())
        img.filepath_raw = out_dir + name + ".png"
        img.file_format = 'PNG'
        img.save()
        images.append(img)
    return high, low, images[0], images[1]
