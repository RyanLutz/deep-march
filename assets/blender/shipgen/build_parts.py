"""Build a ship's parts.blend from the kit. Run by hand, outside the game:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python build_parts.py -- <ship folder>
<ship folder> = content/ships/<faction>/<faction_name-ship_variant_name>/ and holds recipe.json:
    {"faction": "sol", "nose": "07", "engine": "C01", "halo": "F20", "core": true}
A Luminary recipe names a front crescent, a rear engine and a rear halo instead (see build_luminary):
    {"faction": "sol", "crescent": "A05", "engine_rear": "3_1c", "halo_rear": "H07", "core_radius": 2.0}
The output <ship folder>/parts.blend holds the nose, engine, left and right halo and the core, all in the ship frame
(+Y nose, +Z up, core centre at the origin), each with its `-hitbox-convcolonly` hull. The halos are already moved to
the engine's attach empty for their mount, so the empties are removed. Hardpoint empties lose their `@<engine id>`.
The kit is kit/<faction>/. Detail images sit beside parts.blend as `<part>_normal.png` and `<part>_glow.png`: the nose pair and the core normal map. The engine's motif map is shared (../shared/); the script writes it as
`detail_normals` into the variant of ../ship.tres whose `parts_file` is this folder."""
import bpy, json, os, re, sys, shutil

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
HULL = "-hitbox-convcolonly"


def append(blend, wanted):
    """Append every object whose name wanted(name) accepts, with its mesh. Returns the objects by name."""
    with bpy.data.libraries.load(blend, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if wanted(n)]
    got = {o.name: o for o in dst.objects if o}
    for o in got.values():
        bpy.context.scene.collection.objects.link(o)
    return got


def set_motif(folder, motif):
    """Point the variant that loads this folder at its engine's shared motif map."""
    folder = os.path.abspath(folder)
    tres = os.path.dirname(folder) + "/ship.tres"
    line = f'"detail_normals": {{"engine": "shared/engine_motif_{motif}_normal.png"}}, '
    key = f'"parts_file": "{os.path.basename(folder)}/parts.blend", '
    text = open(tres).read() if os.path.exists(tres) else ""
    if key not in text:
        print("ADD TO THE VARIANT IN ship.tres:", line)   # no variant for this folder yet
        return
    text = re.sub(re.escape(key) + r'("detail_normals": \{[^}]*\}, )?', lambda m: key + line, text)
    open(tres, "w").write(text)


def core(radius):
    """A complete sphere with the UV layout the sun-ray map is made for, in the core colour (secondary)."""
    import kit_hulls
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=radius)
    ob = bpy.context.object
    ob.name = ob.data.name = "core_1-orb"
    bpy.ops.object.shade_smooth()
    color = ob.data.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for d in color.data:
        d.color = (0.0, 1.0, 0.0, 1.0)
    kit_hulls.hull(ob)


def build_luminary(folder, recipe):
    """Front crescent, rear engine, rear halo and core. All share the ship origin, so nothing moves."""
    crescent, engine, halo = recipe["crescent"], recipe["engine_rear"], recipe["halo_rear"]
    KIT = HERE + "kit/" + recipe["faction"] + "/"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    part = f"crescent_{crescent}"
    c = append(KIT + "kit_crescents.blend", lambda x: x in (part, part + HULL)
               or (x.startswith("HardpointEmpty_") and x.endswith("@" + part)))
    e = append(KIT + "kit_engines_rear.blend", lambda x: x in (f"engine_{engine}", f"engine_{engine}{HULL}"))
    h = append(KIT + "kit_halos_rear.blend", lambda x: x.startswith((f"halo_L_{halo}", f"halo_R_{halo}")))
    assert part in c and f"engine_{engine}" in e and f"halo_L_{halo}" in h and f"halo_R_{halo}" in h, "pick not in kit"
    core(recipe["core_radius"])
    for o in [o for o in bpy.data.objects if "@" in o.name]:
        o.name = o.name.split("@")[0]
    for kind in ("normal", "glow"):
        shutil.copy(f"{KIT}{part}_{kind}.png", folder)
    shutil.copy(f"{KIT}engine_{engine}_normal.png", folder)
    shutil.copy(HERE + "bake/core_r2_normal.png", folder + "core_1-orb_normal.png")
    bpy.ops.wm.save_as_mainfile(filepath=folder + "parts.blend")
    print("BUILT", folder, sorted(o.name for o in bpy.data.objects))


def build(folder):
    recipe = json.load(open(folder + "recipe.json"))
    if "crescent" in recipe:
        return build_luminary(folder, recipe)
    nose, eng, halo = recipe["nose"], recipe["engine"], recipe["halo"]
    KIT = HERE + "kit/" + recipe["faction"] + "/"
    bpy.ops.wm.read_factory_settings(use_empty=True)

    n = append(KIT + "kit_noses.blend", lambda x: x in (f"nose_{nose}", f"nose_{nose}{HULL}"))
    e = append(KIT + "kit_engines.blend", lambda x: x in (f"engine_{eng}", f"engine_{eng}{HULL}")
               or (x.startswith("AttachEmpty_halo_") and x.endswith("_" + eng))
               or (x.startswith("HardpointEmpty_") and x.endswith("@" + eng)))
    h = append(KIT + "kit_halos.blend", lambda x: x.startswith(("halo_L_" + halo, "halo_R_" + halo)))
    assert f"nose_{nose}" in n and f"engine_{eng}" in e and f"halo_L_{halo}" in h and f"halo_R_{halo}" in h, "pick not in kit"
    if recipe.get("core", True):
        import kit_hulls
        c = append(HERE + "ship.blend", lambda x: x == "core_1-orb")
        kit_hulls.hull(c["core_1-orb"])

    # halos: move part and hull to the engine's empty for the part's mount
    for side in ("L", "R"):
        part = h[f"halo_{side}_{halo}"]
        empty = e[f"AttachEmpty_halo_{side.lower()}_{part['mount']}_{eng}"]
        part.location = empty.location
        h[f"halo_{side}_{halo}{HULL}"].location = empty.location
    for o in [o for n_, o in e.items() if n_.startswith("AttachEmpty_halo_")]:
        bpy.data.objects.remove(o)
    for o in [o for o in bpy.data.objects if "@" in o.name]:
        o.name = o.name.split("@")[0]
    names = [o.name for o in bpy.data.objects]
    assert len(set(names)) == len(names)

    for kind in ("normal", "glow"):
        shutil.copy(f"{KIT}nose_{nose}_{kind}.png", folder)
    if recipe.get("core", True) and os.path.exists(HERE + "bake/core_normal.png"):
        shutil.copy(HERE + "bake/core_normal.png", folder + "core_1-orb_normal.png")   # <part>_normal.png beside parts.blend
    set_motif(folder, json.load(open(KIT + "engine_params.json"))[eng]["motif"])
    bpy.ops.wm.save_as_mainfile(filepath=folder + "parts.blend")
    print("BUILT", folder, sorted(names))


if __name__ == "__main__":
    sys.path.insert(0, HERE)
    f = sys.argv[sys.argv.index("--") + 1]
    build(f if f.endswith("/") else f + "/")
